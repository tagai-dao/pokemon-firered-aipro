"use strict";
// Browser update rehearsal. Two UNMODIFIED game exports, a single fresh
// browser context and one random loopback port. The old game creates its own
// save and the current game has to load it from the usual title menu. No
// profile import, save injection, API server, browser extension or OS input.
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const {createHash} = require("node:crypto");
const assert = require("node:assert/strict");
const {chromium} = require("playwright");

const [previous, current, dest] = process.argv.slice(2);
assert(previous && current && dest, "Usage: node reload_check.cjs previous-build current-build vacant-directory");
const roots = [previous,current].map(dir=>fs.realpathSync(dir));
const out = path.resolve(dest);
assert(roots[0] !== roots[1]);
assert(!fs.existsSync(out), "Capture directory already exists");
const studio = fs.existsSync(path.join(roots[0],"chunks"));
for (const root of roots) {
  assert.equal(fs.existsSync(path.join(root,"chunks")),studio,"Use two builds of the same edition");
  for (const f of ["index.html","index.js",...(studio?[]:["index.pck"])]) assert(fs.statSync(path.join(root,f)).isFile());
}
fs.mkdirSync(out,{recursive:true});
const sha = data=>createHash("sha256").update(data).digest("hex");
async function packDigest(root) {
  const hash=createHash("sha256");
  for await(const data of fs.createReadStream(path.join(root,studio?"streaming-report.json":"index.pck"))) hash.update(data);
  return hash.digest("hex");
}
let step = 0;
const requests = [new Set(),new Set()];
const errors = [];
const server = http.createServer((req,res)=>{
  const file = new URL(req.url,"http://localhost").pathname.slice(1)||"index.html";
  const at = step;
  const deny = ()=>{res.writeHead(404);res.end()};
  if(req.method!=="GET" || !/^(?:(?:index|native-studio|game-loader|mobile-pack|pako-inflate)(?:[\w.-]+)|chunks\/[0-9a-f]{64}\.bin)$/.test(file)) return deny();
  const full = path.join(roots[at],file);
  if (!fs.existsSync(full) || !fs.statSync(full).isFile() || fs.realpathSync(full)!==full) return deny();
  const types = {".html":"text/html; charset=utf-8",".js":"application/javascript",".wasm":"application/wasm",".png":"image/png"};
  res.writeHead(200,{"Content-Type":types[path.extname(file)]||"application/octet-stream",
    "Content-Length":fs.statSync(full).size,"Cross-Origin-Opener-Policy":"same-origin",
    "Cross-Origin-Embedder-Policy":"require-corp","Cache-Control":"no-store"});
  const stream = fs.createReadStream(full);
  stream.on("error",e=>res.destroy(e));
  res.on("finish",()=>requests[at].add(file));
  res.on("close",()=>stream.destroy());
  stream.pipe(res);
});

// Read-only inspection in the empty, disposable context. Don't even open a
// database until the engine creates it. Do not return names or save data.
async function inspect(page) {
  return page.evaluate(async()=>{
    const databases=await indexedDB.databases();
    const name = databases.find(row=>row.name==="/userfs")?.name;
    if (!name) return null;
    const resolveRequest = request=>new Promise((resolve,reject)=>{
      request.onsuccess=()=>resolve(request.result);
      request.onerror=()=>reject(request.error);
    });
    const db=await resolveRequest(indexedDB.open(name));
    try {
      const store=db.transaction("FILE_DATA","readonly").objectStore("FILE_DATA");
      const keys=await resolveRequest(store.getAllKeys());
      // A custom Godot user data directory inserts a game-specific path
      // between /userfs and save.json. Resolve it from this fresh DB only.
      const files=keys.filter(f=>typeof f==="string" && f.startsWith("/userfs/") && f.endsWith("/save.json"));
      if(!files.length) return null;
      if(files.length!==1) throw Error("Ambiguous slot");
      const entry=await resolveRequest(db.transaction("FILE_DATA","readonly").objectStore("FILE_DATA").get(files[0]));
      if(!entry) return null;
      const bytes=new Uint8Array(entry.contents);
      const data=JSON.parse(new TextDecoder().decode(bytes));
      const hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",bytes)),b=>b.toString(16).padStart(2,"0")).join("");
      return {key:files[0],bytes:bytes.length,sha256:hash,version:data.game_version,slot:data.aipro_slot,
        schema:data.save_schema,scene:data.scene,valid:Array.isArray(data.pos)&&data.pos.length===3&&!!data.state};
    } finally {db.close()}
  });
}

async function press(page,code) {
  await page.evaluate(async c=>{
    const key=c==="Space"?" ":c.slice(3).toLowerCase();
    const keyCode=key.toUpperCase().charCodeAt(0);
    const send=type=>document.querySelector("#canvas").dispatchEvent(new KeyboardEvent(type,
      {key,code:c,bubbles:true,cancelable:true,composed:true,keyCode,which:keyCode}));
    send("keydown");
    await new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done)));
    send("keyup");
  },code);
}

async function play(context,origin,previousSave) {
  const page=await context.newPage();
  const label=step?"current":"previous";
  let ready=false, arrived=false, existing=null;
  page.on("console",msg=>{
    const line=msg.text();
    if(/^Godot Engine v/.test(line)) ready=true;
    if(/\[zones\] active: pallet_town\b/.test(line)) arrived=true;
    const match=line.match(/\[save\] path=user:\/\/save\.json exists=(true|false)/);
    if(match) existing=match[1]==="true";
    if(/^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|USER ERROR|FATAL|ERROR |Error calling method |Uncaught |RuntimeError:)/.test(line)) errors.push(line.slice(0,260));
    if(/^\[save\] path=|^\[zones\] active:|^Godot Engine v/.test(line)) console.log(label,line.slice(0,141));
  });
  page.on("crash",()=>errors.push("Renderer crash"));
  page.on("pageerror",e=>errors.push(e.message.slice(0,160)));
  const pause=ms=>page.waitForTimeout(ms);
  async function waitFor(fn,seconds,message){
    const stop=Date.now()+seconds*1000;
    while(Date.now()<stop) {
      assert.deepEqual(errors,[]);
      if(await fn())return;
      await pause(340);
    }
    throw Error(message);
  }
  const shot=name=>page.screenshot({path:path.join(out,label+"-"+name+".png"),timeout:50000});
  try {
    await page.goto(origin,{waitUntil:"domcontentloaded",timeout:60000});
    await waitFor(async()=>ready && !(await page.locator("#status").count()),205,"Engine startup");
    await pause(1650);
    if(step) assert.deepEqual(await inspect(page),previousSave,"Old slot before title");
    else assert.equal(await inspect(page),null,"Browser must be fresh");
    await press(page,"Space");
    await pause(4500);
    await press(page,"KeyS");
    await pause(2000);
    await shot("slots");
    assert.equal(existing,Boolean(step),"Game's own save lookup at title");
    await press(page,"KeyS");
    if(!step){
      await pause(4000);
      await press(page,"KeyA"); // Only the first, new game skips the introduction.
    }
    await waitFor(()=>arrived,170,"Did not arrive via title menu");
    await pause(5200);
    await shot("pallet");
    let record;
    await waitFor(async()=>Boolean(record=await inspect(page)),22,"No autosave in IndexedDB");
    assert(record.valid && record.slot===0 && record.schema===1 && record.scene.endsWith("/overworld.tscn"));
    if(step) assert.deepEqual(record,previousSave,"The first load must not rewrite the previous save");
    assert.deepEqual(errors,[]);
    const fetched=requests[step];
    assert(fetched.has("index.html") && fetched.has("index.js"));
    if(studio) {
      // An update can reuse immutable content from the preceding visit.
      // Prove the exact engine, boot and world bytes available to this page.
      const html=fs.readFileSync(path.join(roots[step],"index.html"),"utf8");
      const packs=JSON.parse(html.split("window.aiproBuildPayload=")[1].split(";")[0]);
      assert.equal(packs.length,3);
      const needed=new Set(packs.flatMap(pack=>pack.parts.map(p=>p.url)));
      let downloaded=0;
      for(const file of needed){
        assert.match(file,/^chunks\/[a-f0-9]{64}\.bin$/);
        assert.equal(file,"chunks/"+sha(fs.readFileSync(path.join(roots[step],file)))+".bin");
        if(fetched.has(file))downloaded++;
        else assert(step===1 && requests[0].has(file),"Missing required chunk "+file);
      }
      assert(needed.size>0);
      console.log(label,"core chunks",needed.size,"downloaded",downloaded,"previous visit",needed.size-downloaded);
    }
    else assert(fetched.has("index.pck") && fetched.has("index.wasm"));
    console.log(label,"Pallet Town, persisted",record.version,"slot",record.slot+1,record.bytes,"bytes,",fetched.size,"requests");
    return {record,html:sha(fs.readFileSync(path.join(roots[step],"index.html"))),requests:fetched.size,existing,arrived};
  } catch(e) {
    await shot("stopped").catch(()=>{});
    throw e;
  } finally {
    await page.close();
  }
}

async function main() {
  let browser;
  try {
    await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
    const origin="http://127.0.0.1:"+server.address().port+"/";
    const gpu=process.platform==="darwin"?["--enable-gpu","--use-angle=metal"]:
      ["--use-angle=swiftshader","--enable-unsafe-swiftshader"];
    browser=await chromium.launch({headless:true,args:[...gpu,"--no-first-run","--disable-background-networking",
      "--disable-component-update","--disable-sync","--mute-audio","--autoplay-policy=no-user-gesture-required"]});
    const context=await browser.newContext({viewport:{width:1280,height:720},locale:"zh-CN",serviceWorkers:"block"});
    await context.route(/^https?:\/\//,route=>{
      const request=route.request();
      if(request.method()==="GET" && request.url().startsWith(origin) &&
          !new URL(request.url()).pathname.startsWith("/api/")) return route.continue();
      return route.abort("blockedbyclient");
    });
    await context.routeWebSocket(/.*/,socket=>socket.close());
    const older=await play(context,origin,null);
    older.pack=await packDigest(roots[0]);
    assert.equal(context.pages().length,0);
    step=1;
    const newer=await play(context,origin,older.record);
    newer.pack=await packDigest(roots[1]);
    assert.notEqual(older.pack,newer.pack,"Identical game packages");
    assert.notEqual(older.html,newer.html,"Identical entry files");
    const result={edition:studio?"studio":"web",storage:"IndexedDB /userfs",sameOrigin:true,
      network:"loopback",cache:"no-store",source:sha(fs.readFileSync(__filename)),older,newer};
    fs.writeFileSync(path.join(out,"reload.json"),JSON.stringify(result,null,2)+"\n");
    console.log("RELOAD_OK",result.edition,older.record.sha256);
  } finally {
    if(browser) await browser.close();
    server.closeAllConnections();
    await new Promise(resolve=>server.close(resolve));
  }
}
main().catch(e=>{console.error(e);process.exitCode=1;});
