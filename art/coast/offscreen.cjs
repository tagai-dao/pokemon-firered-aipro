"use strict";
// Only serve the loopback export to a disposable headless browser.
// Usage: node art/coast/offscreen.cjs FULL_WEB_OR_STUDIO OUT TEST FPS [test arguments]
const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const {spawnSync} = require("node:child_process");
const {chromium,firefox,webkit} = require("playwright");
const os = require("node:os");
const pipeLimited = require("./limited_link.cjs");

async function run() {
  const [root, dest, test, fps="24", ...flags]=process.argv.slice(2);
  if(!root || !dest || !test) throw Error("Pass export folder, vacant destination, script and FPS");
  const heapCheck=flags.includes("--heap-check");
  if (heapCheck) {
    if (test!=="sprint_stream" || flags.includes("--city-cycle") || flags.includes("--stream-buildings") ||
        process.env.AIPRO_QA_WEBKIT==="1" || process.env.AIPRO_QA_FIREFOX==="1")
      throw Error("Use --heap-check with the Chromium sprint_stream atlas run");
    for (const flag of ["--continuous","--repeat-atlas"]) if (!flags.includes(flag)) flags.push(flag);
  }
  const scratch=fs.mkdtempSync(path.join(os.tmpdir(),"aipro-webqa-"));
  let server,browser;
  try {
    const studio=fs.existsSync(path.join(root,"streaming-report.json")) && !fs.existsSync(path.join(root,"index.pck"));
    const build=spawnSync("python3",[path.join(__dirname,studio?"studio_overlay.py":"offscreen.py"),root,test,scratch],{stdio:"inherit"});
    if(build.status!==0) throw Error("test settings generation failed");
    const segment=JSON.parse(fs.readFileSync(path.join(scratch,"segment.json")));
    const {size,boundary}=segment;
    const areaChunks=new Set(segment.areaChunks);
    let slowArea=flags.includes("--slow-area"), transfers=0;
    if (slowArea) {
      if (!areaChunks.size || !flags.some(arg=>/^--arrival=[a-z0-9_]+$/.test(arg)))
        throw Error("Use --slow-area with a Studio field_arrival test and --arrival=ZONE");
      console.log("AREA_LINK",12,100);
    }
    const delayChunk=(flags.includes("--phone") && segment.mobileDelayChunk) || segment.delayChunk;
    const stall=flags.includes("--stall-http");
    const failedRequest=stall || flags.includes("--offline-http") || flags.includes("--retry-http");
    let release, begin, held, connected=false, stallMs=0;
    if (failedRequest && !flags.includes("--delay-http")) flags.push("--delay-http");
    const prefix=fs.readFileSync(path.join(scratch,"prefix.bin"));
    const footer=fs.readFileSync(path.join(scratch,"tail.bin"));
    const timing=fps==="live"?[]:["--fixed-fps",fps];
    const args=[...timing,"--","user://proof","compact","--no-analytics","--sound-test",...flags];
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
      // A real 200 that stops mid-body. Only the browser's idle timeout
      // can end this response. The retry must re-fetch the complete chunk.
      if (stall && !connected && name===delayChunk) {
        begin ??= Date.now();
        res.write(fs.readFileSync(filename).subarray(0,Math.min(8192,bytes-1)));
        return;
      }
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
      if (slowArea && areaChunks.has(name)) {
        transfers++;
        console.log("AREA_TRANSFER",bytes,name);
        pipeLimited(stream,res);
      } else stream.pipe(res);
    });
    await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
    const url="http://127.0.0.1:"+server.address().port+"/";
    const hardware=process.env.AIPRO_QA_METAL==="1";
    const gpu=hardware?["--enable-gpu","--use-angle=metal"]:["--use-angle=swiftshader","--enable-unsafe-swiftshader"];
    const useWebKit=process.env.AIPRO_QA_WEBKIT==="1";
    const useFirefox=process.env.AIPRO_QA_FIREFOX==="1";
    if(useWebKit && useFirefox)throw Error("Select one browser engine");
    const cpuRate=Number(process.env.AIPRO_QA_CPU_RATE ?? 1);
    if (!Number.isFinite(cpuRate) || cpuRate<1) throw Error("AIPRO_QA_CPU_RATE must be at least 1");
    if (cpuRate>1 && (useWebKit || useFirefox)) throw Error("CPU throttling requires Chromium");
    if(useWebKit || useFirefox)browser=await (useWebKit?webkit:firefox).launch({headless:true});
    else browser=await chromium.launch({headless:true,args:["--disable-sync","--no-first-run","--mute-audio","--autoplay-policy=no-user-gesture-required","--disable-background-networking","--disable-component-update",...gpu]});
    const phone=flags.includes("--phone");
    const viewport=phone?{width:844,height:390}:flags.includes("--hd")?{width:1600,height:900}:{width:640,height:360};
    const device=phone?{isMobile:true,hasTouch:true,deviceScaleFactor:3,
      userAgent:useWebKit ? "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1" :
        "Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 Chrome/138 Mobile Safari/537.36"}:
        {deviceScaleFactor:flags.includes("--retina")?2:1};
    const ctx=await browser.newContext({viewport,...device,locale:"zh-CN",serviceWorkers:"block",acceptDownloads:true});
    await ctx.route(/^https?:\/\//,r=>r.request().url().startsWith(url)?r.continue():r.abort("blockedbyclient"));
    await ctx.routeWebSocket(/.*/,socket=>socket.close());
    if (flags.includes("--checkpoints")) {
      if (!studio || test!=="sprint_stream") throw Error("Checkpoints require a Studio sprint fixture");
      // Exercise the real checkpoint serialization and recovery store in
      // the browser's temporary profile. No login or backend is installed.
      await ctx.addInitScript(()=>{ window.aiproPlayer="0".repeat(64); });
    }
    // Hold a real Route 1 request until the sprint fixture has exercised
    // steering and the menu at the boundary. No changes to the loaded game.
    if (flags.includes("--delay-http")) {
      if (!studio || test!=="sprint_stream" || !/^chunks\/[a-f0-9]{64}\.bin$/.test(delayChunk))
        throw Error("HTTP delay requires a Studio sprint fixture");
      if (failedRequest) {
        if (!stall) await ctx.route(url+delayChunk,async route=>{
          if (connected) return route.continue();
          begin ??= Date.now();
          return route.fulfill({status:503,body:"Unavailable"});
        });
        release=async()=>{
          const retry=page.locator("#aipro-region-retry");
          await retry.waitFor({state:"visible",timeout:stall?26000:10000});
          if (stall) {
            stallMs=Date.now()-begin;
            console.log("SPRINT_STALLED_MS",stallMs);
          }
          connected=true;
          if (flags.includes("--retry-http")) await retry.click();
          else await page.evaluate(()=>window.dispatchEvent(new Event("online")));
          await retry.waitFor({state:"hidden",timeout:10000});
          console.log("SPRINT_RETRY_RESUMED");
        };
      } else {
        const gate=new Promise(resolve=>release=resolve);
        await ctx.route(url+delayChunk,async route=>{
          begin=Date.now();
          console.log("SPRINT_CHUNK_HOLD",delayChunk);
          await gate;
          await route.continue();
        },{times:1});
      }
    }
    const doorRetry=flags.includes("--retry-door");
    const watchDoor=flags.includes("--watch-door");
    const gate=test==="field_arrival" && flags.find(arg=>arg.startsWith("--gate="));
    if(gate && slowArea) throw Error("Gate arrivals do not mount an area in advance");
    if (watchDoor && !doorRetry) throw Error("Use --watch-door with --retry-door");
    let deniedDoor=0, doorRestored=false, returnedFromGate=false;
    let releaseDoor;
    const doorGate=watchDoor && new Promise(resolve=>{releaseDoor=resolve;});
    if (doorRetry) {
      let chunk=test==="viridian_walk" && segment.doorChunk;
      if (gate) {
        const area=flags.find(arg=>arg.startsWith("--arrival="))?.slice("--arrival=".length);
        const chunks=segment.gateChunks;
        chunk=(phone && chunks?.["mobile-zone-"+area]) || chunks?.["zone-"+area];
      }
      if (!studio || !/^chunks\/[a-f0-9]{64}\.bin$/.test(chunk))
        throw Error("Expected an independent Studio door dependency");
      await ctx.route(url+chunk,async route=>{
        if (doorRestored) return route.continue();
        deniedDoor++;
        if (watchDoor && deniedDoor===1) await doorGate;
        return route.fulfill({status:503,body:"Area temporarily unavailable"});
      });
    }
    const offlineMedia=flags.includes("--offline-media");
    const unavailable=new Set();
    if (offlineMedia) {
      if (!studio || !["battle_pause","tower_media"].includes(test) || !segment.mediaChunks)
        throw Error("Expected a Studio fixture with optional media");
      await ctx.route(url+"chunks/*",route=>{
        const key=route.request().url().slice(url.length);
        const names=segment.mediaChunks[key];
        if (!names) return route.continue();
        for (const name of names) unavailable.add(name);
        return route.fulfill({status:503,body:"Optional media unavailable"});
      });
    }
    if(test==="moments_web") await ctx.addInitScript(()=>{
      window.qaMoments=[];
      window.TagClawPlayer={moments:{
        setGameplay(active){window.qaMoments.push(active);},
        capture({event,title,priority}){window.qaMoments.push([event,title,priority]);return true;}
      }};
    });
    const page=await ctx.newPage();
    const session=heapCheck || cpuRate>1 ? await ctx.newCDPSession(page) : null;
    const heapSamples=[];
    // Test a slower main thread on just this disposable page. Leave the
    // engine's clocks and the GPU untouched so frame budgets still apply.
    if (cpuRate>1) {
      await session.send("Emulation.setCPUThrottlingRate",{rate:cpuRate});
      console.log("CPU_THROTTLE",cpuRate);
    }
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
    page.on("crash",()=>{fatal=true;console.error("Browser renderer exited")});
    page.on("pageerror",e=>{fatal=true;console.error((e.stack||e.message).slice(0,2400))});
    page.on("console",msg=>{
      const line=msg.text();
      // Pallet Town is the final stop on each circuit. Observe V8 without
      // forcing collection, altering the game clock or pausing the renderer.
      if (heapCheck && line.startsWith("SPRINT_VISIT ") && line.includes(" zone=pallet_town ")) {
        const lap=line.split(" ")[1];
        heapSamples.push(session.send("Runtime.getHeapUsage").then(value=>{
          console.log("SNAP_CDP",lap,JSON.stringify(value));
        }).catch(error=>{ errors++; console.error("Heap sample failed",lap,error.message); }));
      }
      if (line.startsWith("GATE_RETURN ")) {
        returnedFromGate=true;
        if (doorRetry && !doorRestored) {
          errors++;
          console.error("Gate released before terrain retry");
        }
      }
      if (line.startsWith("ARRIVAL_MOUNT ")) slowArea=false;
      if (line==="SPRINT_RELEASE" && release) {
        held=Date.now()-begin;
        if (!(held>0)) { fatal=true;console.error("Route 1 request was not held"); }
        console.log("SPRINT_HELD_MS",held);
        Promise.resolve(release()).catch(error=>{fatal=true;console.error(error);});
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
    if (doorRetry) {
      const status=page.locator("#aipro-arrival-progress");
      if (watchDoor) {
        try {
          const until=Date.now()+150000;
          while (!deniedDoor && !fatal && Date.now()<until) await page.waitForTimeout(100);
          if (!deniedDoor) throw Error("The door did not request its dependency");
          const progress=status.locator("progress[value]");
          await progress.waitFor({state:"visible",timeout:10500});
          const [value,max]=await progress.evaluate(bar=>[bar.value,bar.max]);
          if (!(value<max) || await status.locator("button").isVisible()) throw Error("Invalid area progress");
          console.log("DOOR_PROGRESS",value,max);
          await page.screenshot({path:path.join(dest,"door-progress.png")});
        } finally { releaseDoor(); }
      }
      const retry=page.locator("#aipro-region-retry");
      await retry.waitFor({state:"visible",timeout:150000});
      if (!deniedDoor) throw Error("Door pack was not requested");
      if (watchDoor) await status.waitFor({state:"hidden",timeout:5000});
      await page.screenshot({path:path.join(dest,"door-wait.png")});
      doorRestored=true;
      if (phone) await retry.tap(); else await retry.click();
      await retry.waitFor({state:"hidden",timeout:10000});
      console.log("DOOR_RETRIED",deniedDoor,phone?"touch":"mouse");
    }
    const limit=Date.now()+1000*Number(process.env.AIPRO_QA_LIMIT||(heapCheck?6000:1500));
    while(!fatal && Date.now()<limit && (expected<0||count<expected)) await page.waitForTimeout(300);
    if (heapCheck) {
      await Promise.all(heapSamples);
      if (heapSamples.length!==10) throw Error("Missing atlas heap samples: "+heapSamples.length+" / 10");
    }
    if(gate && !returnedFromGate) throw Error("Missing gate arrival");
    if(watchDoor && await page.locator("#aipro-arrival-progress").count()) throw Error("Stale arrival panel");
    if(release && !held) throw Error("Studio delay test did not release a held request");
    if(flags.includes("--slow-area") && (slowArea || !transfers)) throw Error("Missing cold area transfer");
    if(stall && stallMs<11000) throw Error("Expected the 12-second region watchdog to fire");
    if(fatal || count!==expected || errors) throw Error("Test "+test+" returned "+count+" / "+expected+" files, "+errors+" error(s)");
    if (offlineMedia) {
      const prefix=test==="tower_media"?"portrait-":"dex-";
      if (![...unavailable].some(k=>k.startsWith(prefix)) || await page.locator("#aipro-region-retry").count())
        throw Error("Expected missing "+prefix+" media and no blocking map retry");
      console.log("MEDIA_RECOVERED",unavailable.size,[...unavailable].sort().join(" "));
    }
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
    if(flags.includes("--lose-context")) {
      // Destroy only the disposable test canvas after the gameplay assertions.
      // Give the browser a chance to surface an accidental automatic reload.
      // WebKit can round performance.timeOrigin differently on successive
      // reads. Compare the actual document across the loss event.
      const before=await page.evaluateHandle(()=>document);
      await page.evaluate(()=>{
        const gl=document.querySelector("#canvas").getContext("webgl2");
        const extension=gl.getExtension("WEBGL_lose_context");
        if(!extension)throw Error("Context loss simulation unavailable");
        extension.loseContext();
      });
      const panel=page.locator("#aipro-context-recovery");
      await panel.waitFor({state:"visible",timeout:5000});
      await page.waitForTimeout(500);
      if(!(await before.evaluate(doc=>doc===document)) ||
          !(await panel.locator("button").isVisible()) || !/未保存|unsaved/i.test(await panel.innerText()))
        throw Error("Context recovery needs a warning and a manual action");
      await before.dispose();
      console.log("CONTEXT_LOSS_OK");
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
