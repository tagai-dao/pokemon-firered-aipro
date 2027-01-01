"use strict";
// Only serve the loopback export to a disposable Chromium headless shell.
// Usage: node art/coast/offscreen.cjs FULL_WEB_OR_STUDIO OUT TEST FPS [test arguments]
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const {spawnSync} = require("node:child_process");
const {chromium} = require("playwright");
const os = require("node:os");

async function run() {
  const [root, dest, test, fps="24", ...flags]=process.argv.slice(2);
  if(!root || !dest || !test) throw Error("Pass export folder, vacant destination, script and FPS");
  const scratch=fs.mkdtempSync(path.join(os.tmpdir(),"aipro-webqa-"));
  let server,browser;
  try {
    const studio=fs.existsSync(path.join(root,"streaming-report.json")) && !fs.existsSync(path.join(root,"index.pck"));
    const build=spawnSync("python3",[path.join(__dirname,studio?"studio_overlay.py":"offscreen.py"),root,test,scratch],{stdio:"inherit"});
    if(build.status!==0) throw Error("test settings generation failed");
    const {size,boundary,delayChunk}=JSON.parse(fs.readFileSync(path.join(scratch,"segment.json")));
    const prefix=fs.readFileSync(path.join(scratch,"prefix.bin"));
    const footer=fs.readFileSync(path.join(scratch,"tail.bin"));
    const args=["--fixed-fps",fps,"--","user://proof","compact","--no-analytics","--sound-test",...flags];
    let source=fs.readFileSync(path.join(studio?scratch:root,"index.html"),"utf8");
    source=source.replace('"args":[]','"args":'+JSON.stringify(args)).replace(/"index\.pck":\d+/,'"index.pck":'+size);
    if(!source.includes('user://proof')) throw Error("Expected an unmodified Godot HTML export");
    const html=Buffer.from(source);
    server=http.createServer((req,res)=>{
      const name=new URL(req.url,"http://localhost/").pathname.slice(1)||"index.html";
      const chunk=studio && /^chunks\/[0-9a-f]{64}\.bin$/.test(name);
      const extra=studio && /^(?:native-studio|game-loader|mobile-pack|pako-inflate)\.js$/.test(name);
      const filename=path.join(chunk && fs.existsSync(path.join(scratch,name))?scratch:root,name);
      if(req.method!=="GET" || (!chunk && !extra && !/^index[\w.-]*\.(?:html|js|wasm|png|pck)$/.test(name)) || !fs.existsSync(filename)) {
        res.writeHead(404);res.end();return;
      }
      const type=({".html":"text/html; charset=utf-8",".wasm":"application/wasm",".js":"application/javascript",".png":"image/png"})[path.extname(name)]||"application/octet-stream";
      const bytes=name==="index.html"?html.length:name==="index.pck"?size:fs.statSync(filename).size;
      res.writeHead(200,{"Cross-Origin-Opener-Policy":"same-origin","Cross-Origin-Embedder-Policy":"require-corp","Content-Type":type,"Content-Length":bytes,"Cache-Control":"no-store"});
      if(name==="index.html"){res.end(html);return;}
      if(name==="index.pck") {
        res.write(prefix);
        const body=fs.createReadStream(filename,{start:prefix.length,end:boundary-1});
        body.on("error",error=>res.destroy(error));
        body.on("end",()=>res.end(footer));
        body.pipe(res,{end:false});
        res.on("close",()=>body.destroy());
        return;
      }
      const stream=fs.createReadStream(filename);
      stream.on("error",err=>res.destroy(err));
      res.on("close",()=>stream.destroy());
      stream.pipe(res);
    });
    await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
    const url="http://127.0.0.1:"+server.address().port+"/";
    const hardware=process.env.AIPRO_QA_METAL==="1";
    const gpu=hardware?["--enable-gpu","--use-angle=metal"]:["--use-angle=swiftshader","--enable-unsafe-swiftshader"];
    browser=await chromium.launch({headless:true,args:["--disable-sync","--no-first-run","--mute-audio","--autoplay-policy=no-user-gesture-required","--disable-background-networking","--disable-component-update",...gpu]});
    const viewport=flags.includes("--hd")?{width:1600,height:900}:{width:640,height:360};
    const ctx=await browser.newContext({viewport,locale:"zh-CN",serviceWorkers:"block",acceptDownloads:true});
    await ctx.route(/^https?:\/\//,r=>r.request().url().startsWith(url)?r.continue():r.abort("blockedbyclient"));
    await ctx.routeWebSocket(/.*/,socket=>socket.close());
    // Hold a real Route 1 request until the sprint fixture has exercised
    // steering and the menu at the boundary. No changes to the loaded game.
    let release, begin, held;
    if (flags.includes("--delay-http")) {
      if (!studio || test!=="sprint_stream" || !/^chunks\/[a-f0-9]{64}\.bin$/.test(delayChunk))
        throw Error("HTTP delay requires a Studio sprint fixture");
      const gate=new Promise(resolve=>release=resolve);
      await ctx.route(url+delayChunk,async route=>{
        begin=Date.now();
        console.log("SPRINT_CHUNK_HOLD",delayChunk);
        await gate;
        await route.continue();
      },{times:1});
    }
    if(test==="moments_web") await ctx.addInitScript(()=>{
      window.qaMoments=[];
      window.TagClawPlayer={moments:{
        setGameplay(active){window.qaMoments.push(active);},
        capture({event,title,priority}){window.qaMoments.push([event,title,priority]);return true;}
      }};
    });
    const page=await ctx.newPage();
    let expected=-1,count=0,errors=0,fatal=false;
    const shutters=[], files=[];
    // Web album exports are browser downloads. Playwright keeps them in its
    // disposable profile, separate from the user's actual downloads folder.
    page.on("download",download=>files.push(download));
    if(fs.existsSync(dest) && fs.readdirSync(dest).length) throw Error("Pass an empty output folder");
    fs.mkdirSync(dest,{recursive:true});
    await page.exposeFunction("collectTestFile",(name,b64)=>{
      // The volume test writes only its own ConfigFile in the isolated proof directory.
      const voice = test==="field_kit" && name==="voice_only.cfg" && b64.length<4096;
      if(!voice && !/^[a-zA-Z0-9_. \-\u4e00-\u9fff]+\.(webp|png|json|csv|txt|jpg)$/i.test(name)) throw Error("Invalid fixture name "+name);
      fs.writeFileSync(path.join(dest,name),Buffer.from(b64,"base64"),{flag:"wx"});count++;
    });
    page.on("crash",()=>{fatal=true;console.error("Chromium renderer exited")});
    page.on("pageerror",e=>{fatal=true;console.error((e.stack||e.message).slice(0,2400))});
    page.on("console",msg=>{
      const line=msg.text();
      if (line==="SPRINT_RELEASE" && release) {
        held=Date.now()-begin;
        if (!(held>0)) { fatal=true;console.error("Route 1 request was not held"); }
        console.log("SPRINT_HELD_MS",held);
        release();
      }
      if(/GPU stall due to ReadPixels/.test(line)) return;
      console.log(line.slice(0,1460));
      if(/^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|[\w ]+ FAIL )/.test(line)) errors++;
      if(/Parse Error|Compile Error|Failed to load script|Aborted\(|failed to compile|Out of memory|memory access out of bounds/.test(line)) fatal=true;
      const capture=line.match(/^WEB_SHUTTER ((?:Tide|Garden)-[0-9T-]+\.png) (\d+) (\d+) (\w+)$/);
      if(capture) shutters.push({file:capture[1],width:+capture[2],height:+capture[3],label:capture[4]});
      else if (line.startsWith("WEB_SHUTTER")) errors++;
      const seen=line.match(/OFFSCREEN_DONE (\d+)/);
      if(seen)expected=+seen[1];
    });
    await page.goto(url,{timeout:180000,waitUntil:"domcontentloaded"});
    const limit=Date.now()+1000*Number(process.env.AIPRO_QA_LIMIT||1500);
    while(!fatal && Date.now()<limit && (expected<0||count<expected)) await page.waitForTimeout(300);
    if(release && !held) throw Error("Studio delay test did not release a held request");
    if(fatal || count!==expected || errors) throw Error("Test "+test+" returned "+count+" / "+expected+" files, "+errors+" error(s)");
    const until=Date.now()+5000;
    while (files.length<shutters.length && Date.now()<until) await page.waitForTimeout(120);
    if (files.length!==shutters.length) throw Error("Browser received "+files.length+" downloads for "+shutters.length+" exposures");
    for(const [i,shot] of shutters.entries()){
      const idx=files.findIndex(f=>f.suggestedFilename()===shot.file);
      if(idx<0)throw Error("Missing export "+shot.file);
      const dl=files.splice(idx,1)[0];
      const file=await dl.path();
      const buffer=fs.readFileSync(file);
      if(buffer.length<1024 || buffer.toString("hex",0,8)!=="89504e470d0a1a0a" ||
        buffer.readUInt32BE(16)!==shot.width || buffer.readUInt32BE(20)!==shot.height ||
        buffer.toString("ascii",buffer.length-8,buffer.length-4)!=="IEND")
        throw Error("Invalid or incomplete PNG "+shot.file);
      fs.writeFileSync(path.join(dest,"export-"+i+"-"+shot.label+".png"),buffer,{flag:"wx"});
      console.log("WEB_PNG",shot.label,shot.width,shot.height,buffer.length);
    }
    if(test==="moments_web") {
      const events=await page.evaluate(()=>window.qaMoments);
      while(events.length>1 && events[0]===false && events[1]===false) events.shift();
      require("node:assert/strict").deepEqual(events,[false,true,
        ["starter_received","获得初始伙伴",4],["pokemon_caught","捕获野生宝可梦",4],
        ["evolution","宝可梦进化成功",5],["trainer_victory","击败训练家",4],false]);
      console.log("MOMENTS_OK",JSON.stringify(events));
    }
    console.log("OFFSCREEN_OK",test,count,shutters.length,"downloads");
  } finally {
    if(browser)await browser.close();
    if(server) {
      server.closeAllConnections();
      await new Promise(resolve=>server.close(resolve));
    }
    // mkdtempSync above owns only this invocation's private QA overlay.
    fs.rmSync(scratch,{recursive:true,force:true});
  }
}
run().catch(e=>{console.error(e);process.exitCode=1;});
