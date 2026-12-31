"use strict";
// Start the unchanged local production index.html with no real profile,
// no OS input, no external connections and no access to the user's browser.
// node launch_check.cjs {web or Studio root} {vacant proof directory}
const fs = require("node:fs");
const {execFileSync} = require("node:child_process");
const http = require("node:http");
const {createHash} = require("node:crypto");
const path = require("node:path");
const { chromium } = require("playwright");

const options=process.argv.slice(2);
const wardrobe=options.includes("--wardrobe");
const tour=options.includes("--tour");
const [source, destination, variant, checkpoint=""] = options.filter(s=>!["--wardrobe","--tour"].includes(s));
if(tour && (checkpoint!=="coast" || variant!=="desktop")) throw Error("Use --tour after desktop coast");
if(wardrobe && (checkpoint || variant!=="zh")) throw Error("Use --wardrobe after a new desktop game in Chinese");
if(checkpoint && !["duel","surf","flight","coast"].includes(checkpoint)) throw Error("Unknown local test scene");
if (!source || !destination) throw Error("Specify a local build and an empty capture path");
const root = path.resolve(source), out = path.resolve(destination);
if (fs.existsSync(out) && fs.readdirSync(out).length) throw Error("Existing capture directory");
if (!fs.existsSync(path.join(root,"index.html"))) throw Error("Missing index.html");
fs.mkdirSync(out,{recursive:true});
const studio = fs.existsSync(path.join(root,"chunks"));
const seen = new Set(), shots = [], play = [], errors = [], blocked = new Set();
const server = http.createServer((req,res) => {
  const name = new URL(req.url,"http://localhost").pathname.slice(1) || "index.html";
  const fail = () => { res.writeHead(404); res.end(); };
  if (!/^(?:(?:index|native-studio|game-loader|mobile-pack|pako-inflate)(?:[\w.-]+)|chunks\/[0-9a-f]{64}\.bin)$/.test(name))
    return fail();
  const file = path.join(root,name);
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) return fail();
  seen.add(name);
  const type = {".html":"text/html; charset=utf-8",".js":"application/javascript",
    ".wasm":"application/wasm",".png":"image/png"}[path.extname(file)] || "application/octet-stream";
  res.writeHead(200,{"Cross-Origin-Opener-Policy":"same-origin","Cross-Origin-Embedder-Policy":"require-corp",
    "Content-Type":type,"Content-Length":fs.statSync(file).size,"Cache-Control":"no-store"});
  const stream = fs.createReadStream(file);
  stream.on("error",e=>res.destroy(e));
  res.on("close",()=>stream.destroy());
  stream.pipe(res);
});

async function run() {
  let browser, page, arrived = false, ready = false;
  let woods=false, night=false, wake=false;
  const areas=[];
  const touch = variant === "touch";
  const mobile = variant === "mobile" || touch;
  try {
    await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
    const url = "http://127.0.0.1:"+server.address().port+"/";
    const gpu = process.platform==="darwin" ? ["--enable-gpu","--use-angle=metal"] :
      ["--use-angle=swiftshader","--enable-unsafe-swiftshader"];
    browser = await chromium.launch({headless:true,args:[...gpu,"--no-first-run","--disable-background-networking",
      "--disable-component-update","--disable-sync","--mute-audio","--autoplay-policy=no-user-gesture-required"]});
    const ctx = await browser.newContext({viewport:mobile?{width:844,height:390}:{width:1280,height:720},
      locale:"zh-CN",serviceWorkers:"block",isMobile:mobile,hasTouch:mobile,
      ...(mobile?{userAgent:"Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 Chrome/138 Mobile Safari/537.36"}:{})});
    await ctx.route(/^https?:\/\//,route=>{
      const req = route.request();
      if (req.url().startsWith(url) && req.method()==="GET" && !new URL(req.url()).pathname.startsWith("/api/")) return route.continue();
      blocked.add(new URL(req.url()).origin);
      return route.abort("blockedbyclient");
    });
    await ctx.routeWebSocket(/.*/,ws=>ws.close());
    page = await ctx.newPage();
    page.on("console",msg=>{
      const line = msg.text();
      if (/^Godot Engine v/.test(line)) ready=true;
      const target = {duel:/\[duel\] ready/, surf:/\[zones\] active: route_19\b/,
        flight:/\[zones\] active: route_1\b/}[checkpoint] || /\[zones\] active: pallet_town/;
      if (target.test(line)) arrived=true;
      const area=/\[zones\] active: (\w+)/.exec(line);
      if(area)areas.push(area[1]);
      if (/\[zones\] active: pallet_woods\b/.test(line)) woods=true;
      if (/\[story\] mew_night/.test(line)) night=true;
      if (night && /\[transitions\] freed /.test(line)) wake=true;
      if (/^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|USER ERROR|FATAL|ERROR |Error calling method |Uncaught |RuntimeError:)/.test(line)) errors.push(line.slice(0,350));
      if (!/GPU stall due to ReadPixels|ERR_BLOCKED_BY_CLIENT/.test(line)) console.log(line.slice(0,460));
    });
    page.on("pageerror",e=>{errors.push(e.message);console.error(String(e.stack).slice(0,550))});
    page.on("crash",()=>errors.push("test renderer crashed"));
    const pause = (ms)=>page.waitForTimeout(ms);
    async function shot(name, group=shots) {
      const state = await page.evaluate(()=>({world:window.aiproWorldReady??null,
        status:document.querySelector("#status-notice")?.textContent||"",
        canvas:[document.querySelector("canvas")?.width,document.querySelector("canvas")?.height]}));
      group.push({name,...state,requests:seen.size});
      console.log("FRAME",name,JSON.stringify(state),seen.size);
      await page.screenshot({path:path.join(out,name+".png"),timeout:150000});
    }
    // DOM events go solely to this disposable page's game canvas.
    async function press(code, duration=0, state="tap") {
      await page.evaluate(async ([c,ms,mode])=>{
        const canvas = document.querySelector("#canvas");
        const key = c==="Space"?" ":(c==="Tab" || c.startsWith("Arrow"))?c:c.slice(3).toLowerCase();
        const number = {ArrowLeft:37,ArrowRight:39,ArrowDown:40,ArrowUp:38,Tab:9}[c] || key.toUpperCase().charCodeAt(0);
        const send=type=>canvas.dispatchEvent(new KeyboardEvent(type,{key,code:c,bubbles:true,
          cancelable:true,composed:true,keyCode:number,which:number}));
        if (mode!=="up") send("keydown");
        if (mode==="tap") await new Promise(done=>ms>0 ? setTimeout(done,ms) : requestAnimationFrame(()=>requestAnimationFrame(done)));
        if (mode!=="down") send("keyup");
      },[code,duration,state]);
    }
    async function tap(x,y) {
      // Synthetic touches are scoped to this page. Nothing is sent to macOS.
      await page.evaluate(async ([x,y])=>{
        const canvas=document.querySelector("#canvas"),box=canvas.getBoundingClientRect();
        const pos={identifier:27,target:canvas,clientX:box.x+x*box.width,clientY:box.y+y*box.height};
        const finger=new Touch({...pos,pageX:pos.clientX,pageY:pos.clientY,screenX:pos.clientX,screenY:pos.clientY});
        const event=down=>new TouchEvent(down?"touchstart":"touchend",{
          bubbles:true,cancelable:true,changedTouches:[finger],touches:down?[finger]:[],targetTouches:down?[finger]:[]
        });
        canvas.dispatchEvent(event(true));
        await new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done)));
        canvas.dispatchEvent(event(false));
      },[x,y]);
    }
    await page.goto(url+(checkpoint?"?preview="+checkpoint:""),{waitUntil:"domcontentloaded",timeout:60000});
    const end = Date.now()+200000;
    while ((!ready || await page.locator("#status").count()) && Date.now()<end && !errors.length) await pause(250);
    if(!checkpoint) {
      await pause(1400);
      await shot("01-opening");
      if (!ready || errors.length) throw Error("Startup did not complete");
      if(touch) await tap(.895,.707); else await press("Space");
      await pause(4200);
      await shot("02-title");
      if(touch) await tap(.895,.707); else await press("KeyS");
      await pause(1500);
      if(variant==="zh") {
        await press("ArrowRight");
        await pause(490);
        await press("KeyS");
        await pause(1260);
        await press("ArrowLeft");
        await pause(490);
      }
      await shot("03-slots");
      if(touch) await tap(.895,.707); else await press("KeyS");
      await pause(3450);
      await shot("04-welcome");
      if(touch) await tap(.767,.756); else await press("KeyA");
    }
    for (let j=0; j<280 && !arrived && !errors.length; ++j) {
      await pause(940);
      if (j%10===0) console.log("LOADING",j,"requests",seen.size);
      if ([110,222].includes(j)) await shot("05-stage-"+j);
    }
    await pause(checkpoint && checkpoint!=="duel"?4600:2600);
    await shot(checkpoint || "06-field");
    if (!arrived) throw Error((checkpoint||"Pallet Town")+" not observed");
    // Start from the same in-game field as the launch check. These are
    // key events in a blank temporary profile, with no script overlays.
    async function record(code,name,settle=2500) {
      await press(code);
      await pause(settle);
      await shot(name,play);
    }
    const story=[];
    if(wardrobe) {
      // The game deliberately locks menus during the night prologue.
      // Walk from the doorstep to the lane, then west to the clearing.
      await pause(3600);
      await press("ArrowDown",555);
      await pause(380);
      await shot("lane",story);
      await press("ArrowLeft",0,"down");
      try {
        for(let i=0;i<160 && !night && !errors.length;i++) {
          await pause(220);
          if(i===26 || i===83) await shot("west-"+i,story);
        }
      } finally { await press("ArrowLeft",0,"up"); }
      if (!woods || !night) {
        await shot("stopped",story);
        throw Error("Night encounter not reached");
      }
      await pause(4650);
      await shot("clearing",story);
      await pause(5200);
      await shot("flypast",story);
      await pause(10100);
      await shot("rival",story);
      for(let i=0;i<70 && !wake && !errors.length;i++) {
        await press("KeyS");
        await pause(750);
        if(i===11 || i===39) await shot("night-"+i,story);
      }
      if (!wake) throw Error("Did not leave the night encounter");
      await pause(7500);
      await shot("morning",story);
      await record("KeyI","field-watch");
      // Only the game's guide channel, in this disposable profile. The
      // browser stays muted. Both confirmations should appear on the dial.
      await record("KeyV","guide-off",480);
      await record("KeyV","guide-on",480);
      await record("KeyU","outfit-1",3500);
      for (const i of [2,3,4]) await record("ArrowRight","outfit-"+i,3700);
      await record("KeyS","field-return",3000);
      await press("KeyI");
      await pause(1800);
      await record("KeyM","field-journal",3000);
    }
    if(tour) {
      // Pick the existing travel stops through the in-game book. Use the
      // ordinary preview launch, with a new profile and no QA package.
      await pause(3400);
      for (const [key,steps,times,zone] of [["museum",6,0,"pewter_city"],
                    ["harbour_beacon",2,2,"vermilion_city"],["citrus_bar",-6,1,"windward_cape"]]) {
        await press("KeyM");
        await pause(1300);
        for(let i=0;i<Math.abs(steps);i++){
          await press(steps>0?"ArrowDown":"ArrowUp");
          await pause(200);
        }
        for(let i=0;i<times;i++) {
          await press("ArrowRight");
          await pause(170);
        }
        await pause(780);
        await shot("book-"+key,play);
        const start=areas.length;
        await press("KeyS");
        for(let turn=0;turn<90 && !areas.slice(start).includes(zone) && !errors.length;turn++)await pause(670);
        await pause(6500);
        await shot("stop-"+key,play);
        if(!areas.slice(start).includes(zone))throw Error("Tour did not reach "+zone);
        console.log("VISITED",key,zone);
      }
    } else if(checkpoint==="coast") {
      await pause(3500);
      await record("KeyI","companion-watch",4500);
      await record("KeyC","companion-garden",8000);
    }
    const packs = await page.evaluate(files=>{
      const fetched = new Set(files), names=[];
      const all={...window.aiproRegions};
      if(window.aiproBuildPayload) ["engine","boot","world"].forEach((k,i)=>all[k]=window.aiproBuildPayload[i]);
      for (const [k,spec] of Object.entries(all)) if (spec.parts.every(p=>fetched.has(p.url))) names.push(k);
      return names.sort();
    },[...seen]);
    const entrySha256=createHash("sha256").update(fs.readFileSync(path.join(root,"index.html"))).digest("hex");
    const result = {studio,mobile,touch,arrived,...(tour?{tour,areas}:{}),checkpoint,variant:variant||"base",entrySha256,requests:seen.size,
      shots,play,story,journey:{woods,night,wake},packs,errors,blockedOrigins:[...blocked]};
    fs.writeFileSync(path.join(out,"launch.json"),JSON.stringify(result,null,2)+"\n");
    const required=["engine","boot","world", mobile?"mobile-zone-pallet_town":"zone-pallet_town",
      "kit-pallet_kit","kit-coast-qing","kit-coast-song","kit-coast-ajisai","kit-coast-observatory"];
    if (checkpoint && checkpoint!=="coast") {
      required.splice(3);
      if(checkpoint!=="duel") {
        // Identical mobile and desktop maps share their ordinary region key.
        // Prefer a mobile variant whenever the shipped manifest defines one.
        const base="zone-"+(checkpoint==="surf"?"route_19":"route_1");
        const separate = mobile && await page.evaluate(key=>
          Object.prototype.hasOwnProperty.call(window.aiproRegions || {},"mobile-"+key), base);
        required.push((separate?"mobile-":"")+base);
      }
    }
    if(tour)required.push("zone-pewter_city","kit-coast-museum","zone-vermilion_city","zone-windward_cape");
    const missing=required.filter(k=>!packs.includes(k));
    if (studio && missing.length) throw Error("Missing startup packs "+missing.join(", "));
    if(errors.length) throw Error("Errors in released game: "+errors.length);
    if (wardrobe || (checkpoint==="coast" && !tour)) {
      execFileSync("python3",[path.join(__dirname,"first_walk.py"),out],{stdio:"inherit"});
    }
    console.log("LAUNCH_OK",studio?"studio":"web",seen.size,packs.join(" "));
  } finally {
    if (browser) await browser.close();
    server.closeAllConnections();
    await new Promise(done=>server.close(done));
  }
}
run().catch(e=>{console.error(e);process.exitCode=1;});
