"use strict";
// Start the unchanged local production index.html with no real profile,
// no OS input, no external connections and no access to the user's browser.
// node launch_check.cjs {web or Studio root} {vacant proof directory}
const fs = require("node:fs");
const {execFileSync} = require("node:child_process");
const http = require("node:http");
const pipeLimited = require("./limited_link.cjs");
const {createHash} = require("node:crypto");
const path = require("node:path");
const { chromium } = require("playwright");

const options=process.argv.slice(2);
const wardrobe=options.includes("--wardrobe");
const tour=options.includes("--tour");
const recover=options.includes("--recover-start");
const walk=options.includes("--walk");
const stallCache=options.includes("--stall-cache");
const slowLink=options.includes("--slow-link");
const historyResume=options.includes("--bfcache");
const [source, destination, variant, checkpoint=""] = options.filter(s=>!["--wardrobe","--tour","--recover-start","--walk","--stall-cache","--slow-link","--bfcache"].includes(s));
if(historyResume && !walk) throw Error("Use --bfcache with --walk");
if((walk || recover) && checkpoint) throw Error("Start recovery and first walk need a new game");
if(tour && (checkpoint!=="coast" || variant!=="desktop")) throw Error("Use --tour after desktop coast");
if(wardrobe && (checkpoint || variant!=="zh")) throw Error("Use --wardrobe after a new desktop game in Chinese");
if(checkpoint && !["duel","surf","flight","coast"].includes(checkpoint)) throw Error("Unknown local test scene");
if (!source || !destination) throw Error("Specify a local build and an empty capture path");
const root = path.resolve(source), out = path.resolve(destination);
if (fs.existsSync(out) && fs.readdirSync(out).length) throw Error("Existing capture directory");
if (!fs.existsSync(path.join(root,"index.html"))) throw Error("Missing index.html");
fs.mkdirSync(out,{recursive:true});
const studio = fs.existsSync(path.join(root,"chunks"));
if (stallCache && !studio) throw Error("The standalone PCK does not use the Studio chunk cache");
if (slowLink && (!studio || checkpoint)) throw Error("Use --slow-link for a new Studio game");
let firstChunk, cacheBypassMs, startedAt, readyMs;
const seen = new Set(), shots = [], play = [], errors = [], blocked = new Set();
const server = http.createServer((req,res) => {
  const name = new URL(req.url,"http://localhost").pathname.slice(1) || "index.html";
  if (historyResume && name==="away") {
    res.writeHead(200,{"Content-Type":"text/html"});
    res.end("<!doctype html><title>Local navigation fixture</title>");
    return;
  }
  const fail = () => { res.writeHead(404); res.end(); };
  if (!/^(?:(?:index|native-studio|game-loader|mobile-pack|pako-inflate)(?:[\w.-]+)|chunks\/[0-9a-f]{64}\.bin)$/.test(name))
    return fail();
  const file = path.join(root,name);
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) return fail();
  seen.add(name);
  if (name.startsWith("chunks/")) firstChunk ??= Date.now();
  const type = {".html":"text/html; charset=utf-8",".js":"application/javascript",
    ".wasm":"application/wasm",".png":"image/png"}[path.extname(file)] || "application/octet-stream";
  // Chromium can evict no-store pages on script-initiated requests. Only
  // the history fixture serves revalidatable HTML. Keep all assets cold.
  const policy=historyResume && name==="index.html" ? "no-cache" : "no-store";
  res.writeHead(200,{"Cross-Origin-Opener-Policy":"same-origin","Cross-Origin-Embedder-Policy":"require-corp",
    "Content-Type":type,"Content-Length":fs.statSync(file).size,"Cache-Control":policy});
  const stream = fs.createReadStream(file);
  stream.on("error",e=>res.destroy(e));
  res.on("close",()=>stream.destroy());
  if (slowLink) pipeLimited(stream,res);
  else stream.pipe(res);
});

// Hold an earlier version of the real IDBFS database in another tab of the
// disposable origin. Upgrading it must wait without opening an empty game.
async function holdSaveDatabase(ctx,url) {
  const other=await ctx.newPage();
  await other.route(url+"fixture",route=>route.fulfill({contentType:"text/html",body:"<!doctype html>"}));
  await other.goto(url+"fixture");
  await other.evaluate(()=>new Promise((resolve,reject)=>{
    const request=indexedDB.open("/userfs",1);
    request.onupgradeneeded=()=>request.result.createObjectStore("fixture").put("keep","sample");
    request.onerror=()=>reject(request.error);
    request.onsuccess=()=>{
      window.db=request.result;
      window.db.onversionchange=()=>{window.pending=true;};
      resolve();
    };
  }));
  return async page=>{
    await other.waitForFunction(()=>window.pending,null,{timeout:90000});
    const panel=page.locator("#aipro-save-recovery");
    await panel.waitFor({state:"visible",timeout:24000});
    if(!await panel.locator("button").isVisible() || !/存档|saves/i.test(await panel.innerText()))
      throw Error("Missing save wait explanation or action");
    await other.evaluate(()=>window.db.close());
    await other.close();
    await panel.waitFor({state:"detached",timeout:30000});
    const value=await page.evaluate(()=>new Promise((resolve,reject)=>{
      const request=indexedDB.open("/userfs");
      request.onerror=()=>reject(request.error);
      request.onsuccess=()=>{
        const db=request.result;
        const read=db.transaction("fixture").objectStore("fixture").get("sample");
        read.onsuccess=()=>{resolve(read.result);db.close();};
        read.onerror=()=>reject(read.error);
      };
    }));
    if(value!=="keep")throw Error("Save storage changed during recovery");
    console.log("SAVE_WAIT_RECOVERED");
  };
}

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
    browser = await chromium.launch({headless:true,
      ...(historyResume?{channel:"chromium",ignoreDefaultArgs:["--disable-back-forward-cache"]}:{}),
      args:[...gpu,"--no-first-run","--disable-background-networking",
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
    const unlock=recover && await holdSaveDatabase(ctx,url);
    let failures=0, offline=recover && studio;
    if(offline) {
      const html=fs.readFileSync(path.join(root,"index.html"),"utf8");
      const [engine,boot,world]=JSON.parse(html.match(/window\.aiproBuildPayload=(.+?);/)[1]);
      const part=world.parts.find(p=>![...engine.parts,...boot.parts].some(q=>p.url===q.url));
      if(!part)throw Error("Missing independent world chunk");
      await ctx.route(url+part.url,route=>{
        if(!offline)return route.continue();
        failures++;
        return route.fulfill({status:503,body:"World temporarily unavailable"});
      });
    }
    page = await ctx.newPage();
    // Stall only the disposable chunk cache. IDBFS must still load saves.
    if (stallCache) await page.addInitScript(()=>{
      const open=caches.open.bind(caches);
      caches.open=name=>{
        if(name!=="aipro-game-payload-v1") return open(name);
        window.__cacheBlockedAt ??= Date.now();
        return new Promise(()=>{});
      };
    });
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
      if(slowLink && /^\[AIPRO (region|world) download\]/.test(line)) errors.push(line.slice(0,350));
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
    // Reuse the same identifier after cancellation, as a phone can do.
    async function finger(type,x,y) {
      await page.evaluate(([type,x,y])=>{
        const canvas=document.querySelector("#canvas"),box=canvas.getBoundingClientRect();
        const pos={identifier:27,target:canvas,clientX:box.x+x*box.width,clientY:box.y+y*box.height};
        const finger=new Touch({...pos,pageX:pos.clientX,pageY:pos.clientY,screenX:pos.clientX,screenY:pos.clientY});
        const active=type==="touchstart" || type==="touchmove" ? [finger] : [];
        canvas.dispatchEvent(new TouchEvent(type,{
          bubbles:true,cancelable:true,changedTouches:[finger],touches:active,targetTouches:active
        }));
      },[type,x,y]);
    }
    async function tap(x,y) {
      await finger("touchstart",x,y);
      await page.evaluate(()=>new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done))));
      await finger("touchend",x,y);
    }
    async function drag(x,y) {
      await finger("touchstart",.26,.58);
      await pause(100);
      await finger("touchmove",x,y);
    }
    async function rotate(portrait,name) {
      await page.setViewportSize(portrait?{width:390,height:844}:{width:844,height:390});
      await page.waitForFunction(vertical=>{
        const canvas=document.getElementById("canvas");
        return canvas.width>0 && canvas.height>0 && (canvas.height>canvas.width)===vertical;
      },portrait,{timeout:15000});
      await pause(650);
      await shot(name,story);
    }
    startedAt=performance.now();
    await page.goto(url+(checkpoint?"?preview="+checkpoint:""),{waitUntil:"domcontentloaded",timeout:60000});
    const initial=recover && await page.evaluateHandle(()=>document);
    if (stallCache) {
      await page.waitForFunction(()=>window.__cacheBlockedAt,null,{timeout:30000});
      const since=await page.evaluate(()=>window.__cacheBlockedAt);
      while(!firstChunk && Date.now()-since<15000) await pause(50);
      if (!firstChunk) throw Error("No chunk request after "+(Date.now()-since)+" ms with cache stalled");
      cacheBypassMs=firstChunk-since;
      if (cacheBypassMs<1600) throw Error("Chunk cache was not exercised");
      console.log("CACHE_BYPASSED_MS",cacheBypassMs);
    }
    if(unlock)await unlock(page);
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
      // A zone becomes active before the first frame and shader warm-up.
      // Observe the normal gameplay signal before testing menu or movement.
      if (walk || recover || slowLink) await page.evaluate(()=>{
        const bridge=window.aiproMoments;
        const original=bridge.setGameplay.bind(bridge);
        bridge.setGameplay=active=>{
          const result=original(active);
          window.__fieldReady=active===true;
          return result;
        };
      });
      if(touch) await tap(.767,.756); else await press("KeyA");
      if(offline) {
        const retry=page.getByRole("button",{name:/^(重试|Retry)$/});
        await retry.waitFor({state:"visible",timeout:45000});
        if(!failures || arrived)throw Error("Expected an interrupted world download");
        offline=false;
        await retry.click();
        console.log("WORLD_RETRIED",failures);
      }
    }
    for (let j=0; j<280 && !arrived && !errors.length; ++j) {
      await pause(940);
      if (j%10===0) console.log("LOADING",j,"requests",seen.size);
      if (slowLink && j%10===0) {
        const progress=await page.evaluate(()=>{
          const bar=document.querySelector('[role="status"] progress');
          return bar && [bar.value,bar.max];
        });
        if (progress) console.log("WORLD_PROGRESS",...progress);
      }
      if (slowLink && j===25) await shot("05-world");
      if ([110,222].includes(j)) await shot("05-stage-"+j);
    }
    if ((walk || recover || slowLink) && arrived) {
      if (touch && !await page.evaluate(()=>window.__fieldReady)) await shot("05-loading");
      await page.waitForFunction(()=>window.__fieldReady, null, {timeout:120000});
      if (slowLink) readyMs=Math.round(performance.now()-startedAt);
      console.log("FIELD_READY");
    }
    await pause(checkpoint && checkpoint!=="duel"?4600:2600);
    await shot(checkpoint || "06-field");
    if (!arrived) throw Error((checkpoint||"Pallet Town")+" not observed");
    if(initial) {
      if(!await initial.evaluate(doc=>doc===document))throw Error("Unexpected page reload");
      await initial.dispose();
      console.log("START_RECOVERED");
    }
    // Start from the same in-game field as the launch check. These are
    // key events in a blank temporary profile, with no script overlays.
    async function record(code,name,settle=2500) {
      await press(code);
      await pause(settle);
      await shot(name,play);
    }
    const story=[];
    async function leaveAndReturn() {
      // Lose the release event while the whole page is frozen. A reload
      // could also clear the held input, so require a persisted pageshow.
      await page.evaluate(()=>{
        window.__lifecycle=[];
        for (const name of ["pagehide","visibilitychange","freeze","resume","pageshow"]) {
          window.addEventListener(name,e=>window.__lifecycle.push(
            name==="visibilitychange"?document.visibilityState:
            name.startsWith("page")?name+" "+e.persisted:name
          ),true);
        }
      });
      await page.goto(url+"away",{waitUntil:"domcontentloaded",timeout:45000});
      await pause(1600);
      await page.goBack({waitUntil:"commit",timeout:15000});
      await page.waitForFunction(()=>window.__lifecycle?.includes("pageshow true"),null,{timeout:15000});
      const events=await page.evaluate(()=>window.__lifecycle);
      console.log("PAGE_RESTORED",events.join(","));
      if (!["pagehide true","hidden","freeze","resume","visible","pageshow true"].every(e=>events.includes(e)))
        throw Error("Page did not freeze and resume in place");
      await page.locator("#canvas").focus();
    }
    if(wardrobe || walk) {
      // The game deliberately locks menus during the night prologue.
      // Walk from the doorstep to the lane, then west to the clearing.
      if (walk) {
        if (touch) await tap(.953,.9);
        else {
          await page.locator("#canvas").focus();
          await page.keyboard.press("Enter");
        }
        await pause(580);
        await shot("guide",story);
        await pause(3020);
      } else await pause(3600);
      if(touch) {
        await drag(.26,.82);
        await pause(555);
        if (historyResume) await leaveAndReturn();
        else await finger("touchcancel",.26,.82);
      } else if(walk) {
        await page.locator("#canvas").focus();
        await press("ArrowDown",0,"down");
        await pause(555);
        // Leave the physical key down across a focus change.
        if (historyResume) await leaveAndReturn();
        else await page.locator("#canvas").blur();
        await page.locator("#canvas").focus();
      } else await press("ArrowDown",555);
      // Real canvas resize between cancelling the stick and reusing its ID.
      if(touch && walk) {
        await rotate(true,"lane-portrait");
        await rotate(false,"lane-landscape");
      }
      await pause(380);
      await shot("lane",story);
      if(touch)await drag(.06,.58);
      else await press("ArrowLeft",0,"down");
      try {
        for(let i=0;i<160 && !night && !errors.length;i++) {
          await pause(220);
          if(i===26 || i===83) await shot("west-"+i,story);
        }
      } finally {
        if(touch)await finger("touchend",.06,.58);
        else await press("ArrowLeft",0,"up");
      }
      if (!woods || !night) {
        await shot("stopped",story);
        throw Error("Night encounter not reached");
      }
      if(walk)console.log("WALK_RECOVERED",historyResume?"bfcache":touch?"touchcancel":"blur");
    }
    if(wardrobe || walk) {
      await pause(4650);
      await shot("clearing",story);
      await pause(5200);
      await shot("flypast",story);
      await pause(10100);
      await shot("rival",story);
      for(let i=0;i<70 && !wake && !errors.length;i++) {
        if(touch)await tap(.895,.68);
        else await press("KeyS");
        await pause(750);
        if(i===11 || i===39) await shot("night-"+i,story);
      }
      if (!wake) throw Error("Did not leave the night encounter");
      await pause(7500);
      await shot("morning",story);
    }
    if(walk && !wardrobe) {
      if(touch)await tap(.953,.9);
      else await page.keyboard.press("Enter");
      await pause(1000);
      await shot("morning-menu",story);
      if(touch) {
        await rotate(true,"menu-portrait");
        await rotate(false,"menu-landscape");
        console.log("WALK_ROTATED");
      }
    }
    if(wardrobe) {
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
      shots,play,story,journey:{woods,night,wake},cacheBypassMs,readyMs,packs,errors,blockedOrigins:[...blocked]};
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
