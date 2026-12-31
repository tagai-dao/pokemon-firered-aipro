// Offline gallery regression in a disposable headless browser. Only DOM
// events are used. Never interact with a system input field or keyboard.
const {chromium} = require("playwright");
const fs = require("node:fs"), path = require("node:path");
const {pathToFileURL,fileURLToPath}=require("node:url");
const base=path.resolve(__dirname,"../../docs/coast");
const root=path.join(base,"live");
const args=process.argv.slice(2);
const screenshots=path.resolve(args[0]);
const upgrades=args.includes("upgrades");
const onlyStory=args.includes("story"), all=args.includes("all"), wrist=args.includes("wrist");
const models=args.includes("models"), trials=args.includes("trials"), faces=args.includes("faces");
const check=(value,msg)=>{if(!value)throw Error(msg)};
const selected=[
  ["index",176,"训练家学堂","academy","normal",["toggle","split","aim","magnify"]],
  ["actors",214,"皮卡丘","Pikachu","base",["solo","diff","dual"]],
  ["hall",151,"皮卡丘","025","portrait",["team","locate","wild","wrist","solo"]],
  ["duels",366,"坂木","giovanni_gym","picture",["left","right","all"]]
];
const errors=[];
async function run() {
  fs.mkdirSync(screenshots,{recursive:true});
  const browser=await chromium.launch({headless:true,args:["--mute-audio","--disable-gpu","--disable-background-networking","--disable-sync","--disable-component-update","--no-first-run"]});
  try {
    const context=await browser.newContext({locale:"zh-CN",viewport:{width:1440,height:944},serviceWorkers:"block",reducedMotion:"reduce"});
    await context.route(/^https?:/,route=>route.abort("blockedbyclient"));
    const page=await context.newPage();
    page.on("pageerror",error=>errors.push(error.toString()));
    page.on("requestfailed",req=>{if(req.failure()?.errorText!=="net::ERR_ABORTED")errors.push(req.url().split("/").at(-1))});
    const codecs=await page.evaluate(()=>["video/mp4; codecs=\"avc1.42E01E\"","video/webm; codecs=vp9"].map(c=>document.createElement("video").canPlayType(c)));
    console.log("Movie codecs (H.264, VP9)",JSON.stringify(codecs));
    const click=selector=>page.evaluate(s=>{
      const el=document.querySelector(s);
      if(!el||el.disabled)throw Error("Missing control "+s);
      el.click();
    },selector);
    const shot=async label=>{for(const width of [1440,1024,820,390,320]) {
      await page.setViewportSize({width,height:width>900?904:772});
      await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve()))));
      const section={"room-link":"journey","chapter-link":"film","garden-toss":"toss",
                     "strike":"strike","street-tour":"streets","load-cast":"streamCast","checks":"trials","restores":"upgrade"}[label];
      if(section)check(await page.evaluate(id=>{
        const panel=document.getElementById(id);
        panel.scrollIntoView({block:"start",behavior:"instant"});
        const rect=panel.getBoundingClientRect();
        return rect.top>=-1 && rect.top<innerHeight*.75 && rect.bottom>0;
      },section),label+" could not position at "+width);
      const overflow=await page.evaluate(()=>[innerWidth,document.documentElement.scrollWidth,[...document.querySelectorAll("body *")].filter(el=>el.getBoundingClientRect().right>innerWidth+1&&el.clientWidth&&!el.closest("#list,#places,#scenes")).map(el=>el.id||el.tagName).slice(0,7)]);
      check(overflow[1]<=overflow[0]+1,label+" overflow "+JSON.stringify(overflow));
      if (label==="room-link" || label==="chapter-link") {
        check(await page.evaluate(label=>{
          const chapter=label==="chapter-link";
          const rail=document.getElementById(chapter?"scenes":"places");
          const tile=rail.querySelector(chapter?"[aria-current=true]":"[aria-pressed=true]");
          const r=rail.getBoundingClientRect(),b=tile.getBoundingClientRect();
          return b.left>=r.left-2 && b.right<=r.right+2 && b.top>=r.top-2 && b.bottom<=r.bottom+2;
        },label),label+" selected tile outside visible area "+width);
      }
      if ([1440,390].includes(width)) await page.screenshot({path:path.join(screenshots,label+"-"+width+".png")});
    }};
    const load=async p=>{
      await page.setViewportSize({width:1440,height:904});
      await page.goto(pathToFileURL(p).href,{waitUntil:"load",timeout:60000});
      if(all||onlyStory) {
        const links=await page.evaluate(()=>Array.from(document.querySelectorAll("a[href]"),a=>a.getAttribute("href")));
        for(const url of links) if(!url.startsWith("#")){
          const target=new URL(url,pathToFileURL(p));
          check(target.protocol==="file:" && !target.host,p+" external link "+url);
          const f=fileURLToPath(target);
          check(f.startsWith(base+path.sep) && fs.existsSync(f) && fs.statSync(f).isFile(),p+" missing link "+url);
        }
      }
    };
    if(!onlyStory)for (const [label,expected,query,alternate,target,controls] of selected) {
      if (!all && (trials || upgrades || faces || (wrist && label!=="hall") || (models && label!=="index"))) continue;
      await load(path.join(root,label+".html"));
      const measured=await page.evaluate(()=>document.getElementById("list").querySelectorAll("button").length);
      check(measured===expected,label+" list "+measured+" / "+expected);
      await page.evaluate(id=>document.getElementById(id).decode(),target);
      await shot(label);
      if (label==="hall" && (all||wrist)) {
        await click("#wild");
        await page.evaluate(()=>document.getElementById("portrait").decode());
        await shot("wild");
        const urls=await page.evaluate(async()=>{
          const folders=new Set();
          for(let n=0;n<151;n++) {
            const img=document.getElementById("portrait");
            await img.decode();
            if(!img.src.includes("/openings/") || img.naturalWidth!==1280 || img.naturalHeight!==720) throw Error("Wrong frame "+img.src);
            folders.add(img.src);
            document.getElementById("next").click();
          }
          return folders.size;
        });
        check(urls===151,"unique encounter images");
        if(all)check(await page.evaluate(()=>window.wristSurvey.pck===window.encounters.pck),"wrist and encounter build mismatch");
        await click("#wrist");
        await page.evaluate(()=>document.getElementById("portrait").decode());
        await shot("wrist");
        await click("#locate");
        const views=await page.evaluate(async()=>{
          const el=id=>document.getElementById(id);
          const survey=window.wristSurvey, images=new Set();
          if(survey.count!==151 || survey.frames!==26576 || survey.extra.frames!==6912 || survey.extra.min<8 || survey.min<1)throw Error("Wrist measurements");
          const stage=el("plane").getBoundingClientRect();
          if(Math.abs(stage.width-stage.height)>1)throw Error("Wrist aspect ratio "+stage.width+"×"+stage.height);
          for(let n=0;n<151;n++){
            const entry=survey.poses[Number(el("index").textContent.match(/\d+/)[0])-1];
            const extra=survey.extra.ids.includes(entry.n);
            if(extra!==!!entry.tests.swing || parseInt(el("pixels").textContent,10)!==(extra?944:176))throw Error("Wrist sample count "+entry.n);
            const angles=Array.from(el("bearings").querySelectorAll("button"));
            for(const [j,option] of angles.entries()){
              option.click();
              const img=el("portrait");
              await img.decode();
              if(!img.src.includes("/wrist/") || img.src!==option.firstElementChild.src || img.naturalWidth!==381 || img.naturalHeight!==381 ||
              option.getAttribute("aria-pressed")!=="true")throw Error("Wrong wrist view "+img.src);
              const rect=el("target").getBoundingClientRect();
              const [x,y,r,b]=entry.views[j];
              if(Math.abs(rect.width/stage.width*381-(r-x+1))>1||Math.abs(rect.height/stage.height*381-(b-y+1))>1)throw Error("Wrong bounds "+img.src);
              const picture=img.src, value=el("footprint").textContent;
              el("fit").click();
              const scaled=el("target").getBoundingClientRect();
              const box=el("plane").getBoundingClientRect();
              const expected=Math.max(1,Math.min(4,.89*381/Math.max(r-x+1,b-y+1)));
              const full=img.getBoundingClientRect();
              if(Math.abs(box.top-stage.top)>1 || Math.abs(full.width/box.width-expected)>.01 || img.src!==picture ||
                 scaled.left<box.left-1 || scaled.right>box.right+1 || scaled.top<box.top-1 ||
                 scaled.bottom>box.bottom+1 || value!==el("footprint").textContent ||
                 Math.abs(scaled.width/rect.width-expected)>.02 ||
                 Math.abs(scaled.height/rect.height-expected)>.02) throw Error("Incorrect silhouette zoom "+picture+" "+
                   JSON.stringify({stage,box,expected,full,scaled,rect,value,label:el("footprint").textContent}));
              el("fit").click();
              if(img.style.transform!=="none") throw Error("Zoom not restored "+picture);
              images.add(img.src);
            }
            el("next").click();
          }
          return images.size;
        });
        check(views===604,"wrist views "+views);
        console.log("partners",urls,"openings",views,"wrist images");
        await click("#locate");
        await page.goto(pathToFileURL(path.join(root,"hall.html")).href+"#wrist-26");
        await click("#fit");
        await page.evaluate(()=>document.getElementById("portrait").decode());
        await shot("wrist-detail");
        await click("#fit");
        await click("#solo");
      }
      if(label==="index") {
        const routed=await page.evaluate(async()=>{
          const el=id=>document.getElementById(id), list=()=>[...el("list").querySelectorAll("button")];
          const dropdown=el("type"), options=[...dropdown.options].filter(o=>o.value.startsWith("area-"));
          const ids=new Set(), active=el("id").textContent;
          for(const option of options) {
            dropdown.value=option.value;
            dropdown.dispatchEvent(new Event("change"));
            const files=list().map(b=>b.title.replace(/\.glb$/,""));
            if(!files.length||el("area").textContent!==option.text ||
              !files.every(id=>window.coastVisits[id].area===option.text && window.coastVisits[id].text.length>12))
              throw Error("Visit filter "+option.text);
            if(!el("visit").textContent.includes(window.coastVisits[el("id").textContent.replace(/\.glb$/,"")].text))
              throw Error("Visit note "+option.text);
            files.forEach(id=>ids.add(id));
          }
          dropdown.value="";
          dropdown.dispatchEvent(new Event("change"));
          list().find(b=>b.title===active).click();
          await el("normal").decode();
          return [options.length,ids.size,list().length];
        });
        check(routed[0]>=10 && routed[1]===176 && routed[2]===176,"routes "+routed);
        console.log("Visit guide",routed);
        await page.locator(".visit").scrollIntoViewIfNeeded();
        await shot("directions");
        const native=await page.evaluate(()=>document.querySelector("#id").textContent);
        for (const platform of ["web","studio","native"]) {
          await click("#"+platform);
          const state=await page.evaluate(async()=>{
            const el=id=>document.getElementById(id);
            await Promise.all(["normal","missing"].map(id=>el(id).decode()));
            return [el("id").textContent,el("normal").src,el("missing").src,el("download").href,
              el("list").querySelectorAll("button").length,el("renderers").querySelector("[aria-pressed=true]").id,
              el("technical").textContent];
          });
          check(state[0]===native&&state[4]===expected&&state[5]===platform,
                "platform selection "+JSON.stringify(state));
          const expectedRoot=platform==="native"?"/live/":"/live/"+platform+"/";
          check(state.slice(1,4).every(href=>href.includes(expectedRoot)&&
              (platform!=="native" || !/\/live\/(?:studio|web)\//.test(href))),"engine asset mismatch");
          check(state[6].includes("Studio 分包")===(platform==="studio"),"Studio pack metadata");
          if(platform!=="native")await shot(platform);
        }
      }
      await page.setViewportSize({width:1120,height:820});
      const initial=await page.evaluate(id=>document.getElementById(id).src,target);
      await click("#next");
      await page.evaluate(id=>document.getElementById(id).decode(),target);
      check(initial!==await page.evaluate(id=>document.getElementById(id).src,target),label+" next");
      await click("#prev");
      for(const k of controls) await click("#"+k);
      const result=await page.evaluate(({query,alternate})=>{
        const f=document.getElementById("filter"), list=document.getElementById("list"), total=()=>list.querySelectorAll("button").length;
        const before=total(), old=location.hash;
        f.dispatchEvent(new CompositionEvent("compositionstart",{bubbles:true}));
        f.value="zhs";
        f.dispatchEvent(new InputEvent("input",{isComposing:true,bubbles:true}));
        let clean=total()===before;
        for(const key of ["ArrowRight","ArrowLeft"," ","Enter"]){
          const ev=new KeyboardEvent("keydown",{key,code:key===" "?"Space":key,keyCode:229,isComposing:true,bubbles:true,cancelable:true});
          clean=clean&&f.dispatchEvent(ev)&&location.hash===old;
        }
        f.value=query;
        f.dispatchEvent(new CompositionEvent("compositionend",{data:query,bubbles:true}));
        const chinese=total();
        if(!chinese){f.value=alternate;f.dispatchEvent(new InputEvent("input",{bubbles:true}))}
        const filtered=total();
        f.value="";
        f.dispatchEvent(new InputEvent("input",{bubbles:true}));
        return {clean,chinese,filtered,reset:total()};
      },{query,alternate});
      check(result.clean && result.filtered && result.filtered<expected && result.reset===expected,label+" composition "+JSON.stringify(result));
      console.log(label,expected,JSON.stringify(result));
    }
    if (onlyStory||all) {
      await load(path.join(base,"story.html"));
      await page.evaluate(async()=>{await document.getElementById("corrected").decode();await document.getElementById("early").decode();await Promise.all(Array.from(document.querySelectorAll("#scenes img"),i=>i.decode()))});
      await shot("story");
      await page.setViewportSize({width:1250,height:850});
      const n=await page.locator("#subject button").count();
      check(n===21,"unexpected comparisons "+n);
      for(let k=0;k<n;k++){
        await click("#subject button:nth-child("+(k+1)+")");
        for (const [button,value] of [["before",1000],["after",0],["both",500]]) {
          await click("#"+button);
          check(await page.evaluate(async v=>{
            await Promise.all(["early","corrected"].map(i=>document.getElementById(i).decode()));
            const index=Array.from(document.querySelectorAll("#subject button")).findIndex(el=>el.getAttribute("aria-pressed")==="true");
            return Number(document.getElementById("split").value)===v &&
              document.getElementById("subjectLink").href.endsWith("?pair="+window.storyAtlas.pairs[index].id+"#compare");
          },value),"comparison "+k+" / "+button);
        }
      }
      const rooms=new Set(), absent=new Set();
      for(let k=0;k<32;k++) {
        const two=await page.evaluate(async k=>{
          const el=id=>document.getElementById(id);
          const a=el("room"), b=el("roomVacant"), mark=el("actorBox");
          const record=window.storyAtlas.rooms[k];
          a.loading=b.loading="eager";
          await Promise.all([a.decode(),b.decode()]);
          if(!el("roomLink").href.endsWith("?room="+record.id+"#journey")||
             !a.src.endsWith("/"+record.id+".webp")||!b.src.endsWith("/"+record.id+"-actor-hidden.webp")||
             record.sha256===record.hidden||a.naturalWidth!==1280||b.naturalHeight!==720)
            throw Error("Missing room pair "+k);
          for(const name of ["locateActor","magnifyActor","hideActor"]) el(name).click();
          const box=mark.getBoundingClientRect(), stage=el("roomStage").getBoundingClientRect();
          if(mark.hidden || box.width<15 || box.height<15 || box.left<stage.left-1 || box.top<stage.top-1 ||
             box.right>stage.right+1 || box.bottom>stage.bottom+1)throw Error("Actor bounds "+k);
          if(b.hidden || getComputedStyle(b).display==="none" || el("roomSource").href!==b.src)
            throw Error("Actor toggle "+k);
          for(const name of ["hideActor","magnifyActor","locateActor"]) el(name).click();
          if(!b.hidden || el("roomSource").href!==a.src || getComputedStyle(a).visibility!=="visible")throw Error("Actor reset "+k);
          return [a.src,b.src];
        },k);
        rooms.add(two[0]); absent.add(two[1]);
        await click("#onward");
      }
      check(rooms.size===32 && absent.size===32,"room pairs "+rooms.size);
      await page.evaluate(()=>document.getElementById("journey").scrollIntoView());
      await click("#magnifyActor");
      await click("#locateActor");
      await page.screenshot({path:path.join(screenshots,"actor-focus.png")});
      await click("#locateActor");
      await click("#magnifyActor");
      await page.evaluate(()=>document.getElementById("compare").scrollIntoView());
      await page.screenshot({path:path.join(screenshots,"comparison.png")});
      const total=await page.locator("#scenes button").count();
      check(total===16,"missing chapters "+total);
      for(let i=0;i<total;i++){
        await click("#scenes button:nth-child("+(i+1)+")");
        await page.waitForFunction(k=>{
          const movie=document.querySelector("video");
          return movie.readyState>=2 && !movie.seeking && Math.abs(movie.currentTime-window.storyChapters[k].start)<1.3;
        },i,{timeout:18000});
        await page.evaluate(()=>document.querySelector("video").pause());
      }
      const address = pathToFileURL(path.join(base,"story.html")).href;
      for (const chapter of [5,10,16]) {
        await page.goto(address+"?chapter="+chapter+"#film");
        await page.waitForFunction(n=>{
          const movie=document.querySelector("video");
          return movie.readyState>=2 && movie.paused && !movie.seeking &&
            Math.abs(movie.currentTime-window.storyChapters[n-1].start)<.042 &&
            document.getElementById("chapterLink").href===location.href &&
            document.getElementById("now").textContent===window.storyChapters[n-1].title;
        },chapter,{timeout:12000});
        if(chapter===16)await shot("chapter-link");
      }
      await page.goto(address+"?room=indigo_plateau#journey");
      check(await page.evaluate(async()=>{
        const img=document.getElementById("room");
        img.loading="eager";
        await img.decode();
        return img.src.endsWith("/indigo_plateau.webp") && document.getElementById("roomLink").href===location.href &&
            document.getElementById("roomName").textContent==="石英高原";
      }),"story location link");
      await page.evaluate(()=>document.getElementById("journey").scrollIntoView());
      await shot("room-link");
      console.log("story",rooms.size,"rooms",n,"comparisons",total,"chapters");
    }
    if (all) {
      await load(path.join(base,"story","verification.html"));
      await shot("record");
      for(const key of ["harbour_beacon","academy","garden_pavilion","citrus_bar"]) {
        await click('#examples button[data-model="'+key+'"]');
        check(await page.evaluate(async k=>{
          const images=[...document.querySelectorAll("#sideBySide img")];
          await Promise.all(images.map(image=>image.decode()));
          return images.length===2 && images.every(i=>i.src.endsWith("/"+k+".webp")) &&
            document.querySelectorAll("#sideBySide .ring").length===(k==="harbour_beacon"?2:0);
        },key),"invalid model shortcut "+key);
      }
      check(await page.evaluate(()=>window.coastReport.imports.count===176&&window.coastReport.visual.watch.frames===26576&&window.coastReport.visual.watch.extra.frames===6912&&document.querySelectorAll("#bloom img").length===2),"import and watch counts");
      const paired=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id);
        const choices=el("subject");
        const seen = new Set();
        const count = {games:0,details:0};
        el("locate").click();
        for(let i=0;i<choices.length;i++) {
          const key=choices.value;
          if(seen.has(key))throw Error("Duplicate pairing "+key);
          seen.add(key);
          if(!el("individual").href.endsWith("#"+key))throw Error("Wrong gallery target "+key);
          for(const detail of [false,true]){
            if(detail&&el("zoom").disabled)continue;
            if(detail)el("zoom").click();
            for(const hidden of [false,true]){
              if(hidden)el("vanish").click();
              const imgs=Array.from(el("sideBySide").querySelectorAll("a img"));
              const record=window.coastReport.pairs.find(row=>row.id===key);
              if(imgs.length!==2)throw Error("Missing platform "+key);
              for(const [k,img] of imgs.entries()){
                const frame=(detail?record.close:record.views)[k];
                const url=(k?"/live/web/":"/live/")+"frames/"+key+(detail?"-detail":"")+(hidden?"-hidden":"")+".webp";
                await img.decode();
                const [w,h]=frame.size;
                if(img.naturalWidth!==w || img.naturalHeight!==h || !img.src.endsWith(url)
                    || img.src!==img.closest("a").href || !img.parentElement.querySelector(".ring"))
                  throw Error("Incorrect "+key+" capture "+img.src);
              }
            }
            el("vanish").click();
            if(!el("focusCrop").disabled){
              el("focusCrop").click();
              let changed=false;
              for(const img of el("sideBySide").querySelectorAll("a img")){
                const box=img.parentElement.getBoundingClientRect();
                const ring=img.parentElement.querySelector(".ring").getBoundingClientRect();
                if(ring.left<box.left-1 || ring.top<box.top-1 || ring.right>box.right+1 || ring.bottom>box.bottom+1)
                  throw Error("Position highlight clipped for "+key);
                if(img.getBoundingClientRect().width>box.width*1.09)changed=true;
              }
              if(!changed)throw Error("Could not magnify a small item "+key);
              el("focusCrop").click();
            }
            count[detail?"details":"games"]++;
          }
          el("following").click();
        }
        return count;
      });
      check(paired.games===176 && paired.details>0,"missing paired captures");
      console.log("paired",paired.games,"models",paired.details,"inspection");
      const streamed=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id), menu=el("compareSource");
        const report=window.coastReport, checks=[];
        if(report.studio.count!==176 || report.stream.models!==176 || menu.children.length!==3) throw Error("Missing Studio evidence");
        for(const [index,base] of [[1,1],[2,0]]){
          menu.children[index].click();
          const found=new Set(), close=new Set();
          for(const entry of report.pairs) {
            el("subject").value=entry.id;
            el("subject").dispatchEvent(new Event("change"));
            if(!el("individual").href.endsWith("?platform=studio#"+entry.id)) throw Error("Wrong Studio link");
            const extra=entry.details[base]&&entry.details[2];
            if(el("zoom").disabled===!!extra) throw Error("Incorrect detail setting "+entry.id);
            for(const isClose of (extra?[false,true]:[false])) {
              if(isClose) el("zoom").click();
              for(const hide of [false,true]) {
                if(hide) el("vanish").click();
                const images=[...el("sideBySide").querySelectorAll("img")];
                if(images.length!==2) throw Error("Unpaired Studio image "+entry.id);
                for(const [i,photo] of images.entries()){
                  const k=i?2:base;
                  const frame=(isClose?entry.details:entry.views)[k];
                  const suffix="/live/"+["","web/","studio/"][k]+"frames/"+entry.id+
                    (isClose?"-detail":"")+(hide?"-hidden":"")+".webp";
                  await photo.decode();
                  if(!photo.src.endsWith(suffix) || photo.src!==photo.closest("a").href ||
                      photo.naturalWidth!==frame.size[0] || photo.naturalHeight!==frame.size[1])
                    throw Error("Wrong Studio photo or viewport "+suffix);
                }
              }
              el("vanish").click();
              (isClose?close:found).add(entry.id);
            }
          }
          if(found.size!==176) throw Error("Missing Studio image pairs");
          checks.push([found.size,close.size]);
        }
        menu.children[0].click();
        return checks;
      });
      console.log("Studio compared with Web and Metal",streamed);
      await page.setViewportSize({width:1440,height:920});
      await page.evaluate(()=>document.getElementById("objects").scrollIntoView());
      await page.screenshot({path:path.join(screenshots,"platforms.png")});
      await page.evaluate(()=>scrollTo(0,0));
      for (const [group,folder] of [["machines","boot"],["steps","outfits"]]) {
        check(await page.locator("#"+group+" button").count()===3,group+" choices");
        const viewed=new Set();
        for (let k=1;k<=3;k++) {
          await click("#"+group+" button:nth-child("+k+")");
          const urls=await page.evaluate(async target=>{
            const imgs=Array.from(document.getElementById(target).querySelectorAll("a img"));
            await Promise.all(imgs.map(i=>i.decode()));
            return imgs.map(i=>i.closest("a").href===i.src ? i.src : "");
          },folder);
          check(urls.length===4&&urls.every(Boolean),"incorrect gallery "+folder);
          urls.forEach(x=>viewed.add(x));
        }
        check(viewed.size===12,"incorrect fixture count "+folder);
      }
      const activities=new Set();
      for(let k=1;k<=6;k++) {
        await click("#journeyMenu button:nth-child("+k+")");
        const frames=await page.evaluate(async()=>{
          const imgs=Array.from(document.querySelectorAll("#journeyImages img"));
          await Promise.all(imgs.map(i=>i.decode()));
          if(!imgs.every(i=>i.naturalWidth>=840 && i.src===i.closest("a").href))throw Error("Bad activities");
          return imgs.map(i=>i.src);
        });
        check(frames.length===(k===4?3:4),"wrong activity album length");
        frames.forEach(f=>activities.add(f));
      }
      check(activities.size===23,"duplicate activity captures");
      check(await page.evaluate(()=>Object.values(window.coastReport.regression).reduce((a,b)=>a+b,0)===48),"regression coverage");
      await page.evaluate(()=>{for(const el of document.querySelectorAll("details"))el.open=true});
      const firstScreens = new Set();
      for (let k=1;k<=6;++k) {
        await click("#firstSteps button:nth-child("+k+")");
        const screens = await page.evaluate(async()=>{
          const all=Array.from(document.querySelectorAll("#firstPictures img"));
          await Promise.all(all.map(i=>i.decode()));
          if (all.some(i=>i.naturalWidth!==1280 || i.naturalHeight!==720 || i.src!==i.closest("a").href) ||
              document.getElementById("firstNote").textContent.length<24) throw Error("First walk photos");
          return all.map(i=>i.src);
        });
        check(screens.length===(k<=4?4:3),"first walk group "+k);
        screens.forEach(s=>firstScreens.add(s));
        await page.evaluate(async voice=>{
          const panel=document.getElementById("guidePlayer");
          const menu=document.getElementById("cue"), el=document.getElementById("guideAudio");
          if (panel.hidden===voice || el.autoplay || !el.paused) throw Error("Unexpected guide state");
          if (!voice) return;
          if (menu.options.length!==18 || el.preload!=="none") throw Error("Guide choices");
          el.preload="metadata";
          for (const [i,clip] of window.coastReport.guide.entries()) {
            menu.selectedIndex=i;
            menu.dispatchEvent(new Event("change"));
            await new Promise((resolve,reject)=>{
              const timer=setTimeout(()=>reject(Error("Metadata timeout "+clip.key)),4000);
              el.onloadedmetadata=()=>{clearTimeout(timer); resolve()};
              el.onerror=()=>{clearTimeout(timer); reject(Error("Audio failed "+clip.key))};
              el.load();
            });
            if (!el.paused || !Number.isFinite(el.duration) || Math.abs(el.duration-clip.seconds)>.15 ||
                !el.src.endsWith("/guide/"+clip.key+".ogg") || el.src!==document.getElementById("guideFile").href ||
                menu.value!==clip.key || !menu.options[i].textContent.includes(clip.caption)) throw Error("Guide cue "+clip.key);
          }
        },k===5);
      }
      check(firstScreens.size===19,"first walk pictures "+firstScreens.size);
      check(await page.evaluate(async()=>{
        const cases=[...document.querySelectorAll("#studioCases img")];
        await Promise.all(cases.map(i=>i.decode()));
        return cases.length===4 && cases.every(i=>i.naturalWidth>=844 && i.src===i.closest("a").href);
      }),"Studio preview photos");
      check(await page.evaluate(async()=>{
        const group=Array.from(document.querySelectorAll("#flightShots img"));
        await Promise.all(group.map(i=>i.decode()));
        return group.length===3 && group.every((img,i)=>img.src.endsWith("/"+window.coastReport.flightModel.shots[i].file)
          && img.naturalWidth===(i===2?844:1280) && img.naturalHeight===(i===2?390:720)
          && img.src===img.closest("a").href);
      }),"Mounted flight comparison");
      check(await page.evaluate(async()=>{
        const seen=new Set();
        const route=window.coastReport.bookRoute.views;
        for(const [n,btn] of [...document.querySelectorAll("#bookStops button")].entries()){
          btn.click();
          const pair=document.querySelectorAll("#bookPair img"), key=route[2*n].id;
          await Promise.all([...pair].map(i=>i.decode()));
          if(pair.length!==2 || !document.getElementById("bookDirect").href.endsWith("?street="+key+"#streets"))return false;
          for(let j=0;j<2;j++){
            if(!pair[j].src.endsWith("/"+route[2*n+j].file) || pair[j].naturalWidth!==1280 ||
               pair[j].src!==pair[j].closest("a").href)return false;
            seen.add(pair[j].src);
          }
        }
        return seen.size===6;
      }),"Travel book stops");
      const streetTotal=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id), places=window.coastReport.frontages.stops;
        const menu=el("streetPlace"), frames=new Set();
        if (places.length!==11 || menu.length!==places.length) throw Error("Street locations");
        for(const stop of places){
          if(menu.value!==stop.id || el("streetRoute").textContent!==stop.route ||
             !el("streetLive").href.endsWith("?platform=studio#"+stop.id) ||
             !el("streetLink").href.endsWith("?street="+stop.id+"#streets"))
            throw Error("Street navigation "+stop.id);
          for(const lens of [1,0]){
            const side=el("streetLens").children[lens];
            side.click();
            const record=(lens?window.coastReport.streets.stops:places)[menu.selectedIndex];
            if(record.id!==stop.id || side.getAttribute("aria-pressed")!=="true"
              || !el("streetLink").href.endsWith("?street="+stop.id+(lens?"&lens=player":"")+"#streets"))
              throw Error("Wrong street camera "+stop.id);
            for(const hidden of [1,0]){
            const btn=el("streetMode").children[hidden];
            btn.click();
            const pair=Array.from(el("streetPair").querySelectorAll("img"));
            await Promise.all(pair.map(i=>i.decode()));
            if(btn.getAttribute("aria-pressed")!=="true" || pair.length!==2 || pair.some((img,i)=>
                !img.src.endsWith("/"+record.views[i].files[hidden]) || img.naturalWidth!==1280 ||
                img.naturalHeight!==720 || img.closest("a").href!==img.src))
              throw Error("Street comparison "+stop.id);
            pair.forEach(img=>frames.add(img.src));
            }
          }
          el("streetNext").click();
        }
        if(menu.selectedIndex!==0)throw Error("Street wrap");
        el("streetPrev").click();
        if(menu.value!==places.at(-1).id)throw Error("Previous street");
        menu.value=places[0].id;
        menu.dispatchEvent(new Event("change"));
        if(!el("streetRoute").textContent.includes(places[0].route))throw Error("Select a street");
        return frames.size;
      });
      check(streetTotal===88,"Street frame count");
      console.log("street pairs",streetTotal,"flight",3);
      const loadedActors=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id), images=new Set(), options=el("castSelect");
        const records=window.coastReport.streamCast.models;
        if(records.length!==223 || options.length!==records.length)throw Error("Studio cast size");
        const start=options.selectedIndex;
        let high=0;
        for(let i=0;i<records.length;i++) {
          const row=records[options.selectedIndex], key=row.id;
          const fine=row.tiers==="010";
          if(fine)high++;
          if(options.value!==key || el("castName").textContent!==row.title ||
              !el("castPermanent").href.endsWith("?cast="+key+"#streamCast") ||
              el("castCompare").hidden===fine || (fine && !el("castCompare").href.endsWith("actors.html#"+key)))
            throw Error("Wrong cast entry "+key);
          for(const state of [1,0]){
            el("castMode").children[state].click();
            const view=el("rigView");
            await view.decode();
            if(view.naturalWidth!==360 || view.naturalHeight!==360 || view.src!==el("rigFull").href ||
              !view.src.endsWith("/stream-actors/"+key+(state?"-hidden":"")+".webp"))
              throw Error("Studio actor image "+key);
            images.add(view.src);
          }
          el("castNext").click();
        }
        if(options.selectedIndex!==start || high!==214)throw Error("Cast cycle");
        el("castPrev").click();
        if(options.selectedIndex!==(start+options.length-1)%options.length)throw Error("Cast previous");
        return images.size;
      });
      check(loadedActors===446,"Studio actor photos");
      console.log("Studio character images",loadedActors);
      const brightness=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id);
        const menu=el("lightPlace"), report=window.coastReport.daylight, visited=new Set();
        for(let n=0;n<menu.length;++n) {
          const info=report.comparisons.find(item=>item.id===menu.value);
          const shots=Array.from(el("lightTriptych").querySelectorAll("img"));
          await Promise.all(shots.map(i=>i.decode()));
          const files=["/live/frames/"+info.id+".webp","/story/"+info.file,"/live/web/frames/"+info.id+".webp"];
          if (shots.length!==3 || shots.some((i,j)=>!i.src.endsWith(files[j]) || i.src!==i.closest("a").href ||
              i.naturalWidth!==960 || i.naturalHeight!==540) ||
              !el("lightDifference").textContent.includes(info.delta[1].toFixed(2)))
            throw Error("Lighting photos "+info.id);
          visited.add(info.id);
          el("lightNext").click();
        }
        if(menu.value!=="academy" || visited.size!==report.count)throw Error("Lighting photo coverage");
        return visited.size;
      });
      console.log("exposure comparisons",brightness);
      const light = new Set();
      for(let i=1;i<=5;i++) {
        await click("#skyTime button:nth-child("+i+")");
        const set = await page.evaluate(async()=>{
          const list=[...document.querySelectorAll("#skyImages img")];
          await Promise.all(list.map(el=>el.decode()));
          return list.filter(el=>el.naturalWidth===960 && el.naturalHeight===540 && el.closest("a").href===el.src).map(el=>el.src);
        });
        check(set.length===3,"time of day survey");
        set.forEach(src=>light.add(src));
      }
      check(light.size===15,"missing time of day");
      const arch = new Set();
      for(const i of [2,1]) {
        await click("#gateMode button:nth-child("+i+")");
        const set = await page.evaluate(async()=>{
          const list=[...document.querySelectorAll("#gateImages img")];
          await Promise.all(list.map(el=>el.decode()));
          return list.filter(el=>el.naturalWidth===960 && el.naturalHeight===540 && el.src===el.closest("a").href).map(el=>el.src);
        });
        check(set.length===3 && set.every(src=>src.endsWith("-actor-hidden.webp")===(i===2)),"gate visibility");
        set.forEach(src=>arch.add(src));
      }
      check(arch.size===6,"gate poses missing");
      check(await page.evaluate(()=>window.coastReport.daylight.count>=30 && document.getElementById("daylight").textContent.length>40),"daylight evidence");
      await shot("details");
      check(await page.locator("#hits tr,#mounts tr").count()===8,"measurement tables");
      const returns=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id), url=new Set(), range=el("tossRange");
        const review=async value=>{
          const pair=[...el("tossImages").querySelectorAll("img")];
          if(pair.length!==2 || range.valueAsNumber!==value ||
             el("tossPrior").disabled!==(value===18) || el("tossNext").disabled!==(value===49) ||
             !el("tossState").textContent.startsWith("出手后第 "+value+" 帧")) throw Error("Return control "+value);
          for (const [i,picture] of pair.entries()) {
            await picture.decode();
            if(picture.naturalWidth!==1280 || picture.naturalHeight!==720 ||
               !picture.src.endsWith("/toss/"+(i?"b":"a")+"-"+value+".webp") ||
               picture.src!==picture.closest("a").href) throw Error("Return frame "+value);
            url.add(picture.src);
          }
        };
        el("tossReset").click();
        await review(33);
        el("tossPrior").click();
        await review(32);
        el("tossNext").click();
        await review(33);
        for(let frame=18;frame<=49;frame++){
          range.value=String(frame);
          range.dispatchEvent(new Event("input"));
          await review(frame);
        }
        el("tossReset").click();
        await review(33);
        return url.size;
      });
      check(returns===64,"paired court frames");
      await page.locator("#toss").scrollIntoViewIfNeeded();
      await shot("garden-toss");
      const observed=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id);
        const player=el("strikeShot"), range=el("moment"), urls=new Set();
        for(const [i,name] of ["fire","water","close","spark"].entries()){
          el("strikeKinds").children[i].click();
          const seq=window.coastReport.battle[name+"Final"].replay;
          const checkFrame=async position=>{
            await player.decode();
            const ref="/strike/"+name+"-"+String(position).padStart(2,"0")+".webp";
            if(!player.src.endsWith(ref) || el("strikeImage").href!==player.src ||
               player.naturalWidth!==1280 || player.naturalHeight!==720 ||
               !el("strikePermanent").href.endsWith("?move="+name+"&frame="+(position+seq.first)+"#strike") ||
               Number(range.value)!==position || el("rewind").disabled!==(position===0) ||
               el("advance").disabled!==(position===seq.images.length-1) ||
               !el("strikeState").textContent.startsWith("第 "+(seq.first+position)+" 帧"))
              throw Error("Battle frame "+name+" "+position);
            urls.add(player.src);
          };
          await checkFrame(seq.after[1]-seq.first);
          for (let n=0;n<seq.images.length;n++) {
            range.value=String(n);
            range.dispatchEvent(new Event("input"));
            await checkFrame(n);
          }
          el("rewind").click();
          await checkFrame(seq.images.length-2);
          el("advance").click();
          await checkFrame(seq.images.length-1);
          for (const [j,index] of seq.after.entries()) {
            const marker=el("eventMarks").children[j];
            marker.click();
            await checkFrame(index-seq.first);
            if (marker.getAttribute("aria-pressed")!=="true") throw Error("Battle event "+name);
            const anchor=el("hits").rows[i].querySelectorAll("a")[j];
            if (anchor.href!==el("strikePermanent").href || Number(anchor.textContent)!==index)
              throw Error("Battle event link "+name);
            el("strikeKinds").children[(i+1)%4].click();
            anchor.click();
            await checkFrame(index-seq.first);
          }
        }
        return urls.size;
      });
      check(observed===await page.evaluate(()=>Object.values(window.coastReport.battle).reduce((sum,row)=>sum+row.replay.images.length,0)),"battle replay coverage");
      console.log("combat samples",observed);
      await page.evaluate(()=>document.getElementById("strike").scrollIntoView());
      await shot("strike");
      const resume=await page.locator("#strikePermanent").evaluate(e=>e.href);
      const frameBefore=await page.locator("#strikeShot").evaluate(e=>e.src);
      await page.goto(resume);
      check(await page.evaluate(async ref=>{
        const img=document.getElementById("strikeShot");
        await img.decode();
        return img.src===ref && document.getElementById("strikePermanent").href===location.href;
      },frameBefore),"battle event permalink");
      check(await page.locator("#returnValues dd").count()===15,"menu return checks");
      check((await page.locator("#pck").textContent()).length===64,"PCK digest");
      check(await page.locator("#sampleCount").textContent()==="453","wild frames");
      await page.goto(pathToFileURL(path.join(base,"story.html")).href+"?pair=arch#compare");
      check(await page.evaluate(async()=>{
        const img=document.getElementById("corrected");
        await img.decode();
        return img.src.endsWith("/arch-b.webp") && document.getElementById("pairName").textContent.includes("月洞门");
      }),"arch comparison link");
      await page.goto(pathToFileURL(path.join(root,"index.html")).href+"?platform=studio#museum");
      check(await page.evaluate(async()=>{
        const el=id=>document.getElementById(id);
        await el("normal").decode();
        return el("normal").src.endsWith("/studio/frames/museum.webp") &&
          el("studio").getAttribute("aria-pressed")==="true" &&
          ["zone-pewter_city","kit-coast-museum"].every(k=>el("technical").textContent.includes(k));
      }),"streamed museum scene and mount");
      await page.goto(pathToFileURL(path.join(root,"index.html")).href+"?platform=web&view=detail#harbour_beacon");
      check(await page.evaluate(async()=>{
        const normal=document.getElementById("normal");
        await normal.decode();
        return normal.src.endsWith("/web/frames/harbour_beacon-detail.webp") &&
          document.getElementById("web").getAttribute("aria-pressed")==="true";
      }),"lighthouse detail link");
      await click("#native");
      check(await page.evaluate(async()=>{
        const shot=document.getElementById("normal");
        await shot.decode();
        return shot.src.endsWith("/live/frames/harbour_beacon-detail.webp");
      }),"retain detail across renderers");
      await page.goto(pathToFileURL(path.join(root,"hall.html")).href+"#wild-18");
      check(await page.evaluate(async()=>{
        const portrait=document.getElementById("portrait");
        await portrait.decode();
        return portrait.src.endsWith("/openings/018.webp")&&document.getElementById("wild").getAttribute("aria-pressed")==="true";
      }), "encounter deep link");
      await page.goto(pathToFileURL(path.join(root,"hall.html")).href+"#wrist-54");
      await page.waitForFunction(()=>document.getElementById("wrist").getAttribute("aria-pressed")==="true",null,{timeout:6000});
      check(await page.evaluate(async()=>{
        const portrait=document.getElementById("portrait");
        await portrait.decode();
        return portrait.src.endsWith("/wrist/turn-054-00.png")&&document.getElementById("wrist").getAttribute("aria-pressed")==="true";
      }),"wrist deep link");
      await page.goto(pathToFileURL(path.join(base,"story","verification.html")).href+"?walk=outfits#firstWalk");
      check(await page.evaluate(async()=>{
        const group=document.getElementById("firstWalk");
        const shots=[...group.querySelectorAll("#firstPictures img")];
        await Promise.all(shots.map(i=>i.decode()));
        return group.open && shots.length===4 && shots.every((im,i)=>im.src.endsWith("/play-outfit-"+(i+1)+".png"));
      }),"wardrobe deep link");
      await page.setViewportSize({width:1440,height:920});
      await page.evaluate(()=>document.getElementById("firstWalk").scrollIntoView());
      await page.screenshot({path:path.join(screenshots,"wardrobe.png")});
      for(const subject of ["harbour_beacon","citrus_bar","museum"]){
        await page.goto(pathToFileURL(path.join(base,"story","verification.html")).href+"?street="+subject+"#streets");
        check(await page.evaluate(async key=>{
          const target=document.getElementById("streets"), photos=target.querySelectorAll("img");
          await Promise.all([...photos].map(img=>img.decode()));
          target.scrollIntoView();
          return target.open && document.getElementById("streetPlace").value===key &&
            photos.length===2 && photos[0].src.endsWith("/frontages/"+key+".webp");
        },subject),"street deep link "+subject);
        if(subject==="harbour_beacon")await shot("street-tour");
        else await page.screenshot({path:path.join(screenshots,"street-"+subject+".png")});
      }
      await page.goto(pathToFileURL(path.join(base,"story","verification.html")).href+"?cast=pikachu#streamCast");
      check(await page.evaluate(async()=>{
        const panel=document.getElementById("streamCast");
        const img=document.getElementById("rigView");
        await img.decode();
        panel.scrollIntoView();
        return panel.open && img.src.endsWith("/stream-actors/pikachu.webp") &&
          document.getElementById("castCompare").href.endsWith("/actors.html#pikachu");
      }),"Actor direct link");
      await shot("load-cast");
      await click('a[href="#flightMount"]');
      await page.waitForFunction(()=>document.getElementById("flightMount").open,null,{timeout:5000});
      await page.goto(pathToFileURL(path.join(root,"actors.html")).href+"#green");
      check(await page.evaluate(()=>document.getElementById("studioCast").href.endsWith("?cast=green#streamCast")),
            "Studio loader link from actors");
      console.log("record",24+activities.size+firstScreens.size,"screenshots",15,"return checks");
    }
    if (all || models) {
      for(const [id,addr] of [["citrus_bar","?street=citrus_bar#streets"],["saddle_sky","#flightMount"],
             ["tidewatch","?walk=morning#firstWalk"],["garden_ball","#toss"],["moon_gate","#archway"]]){
        await page.goto(pathToFileURL(path.join(root,"index.html")).href+"?platform=studio&test="+id+"#"+id);
        check(await page.evaluate(s=>{
          const extra=document.getElementById("nearby");
          return !extra.hidden && extra.href.endsWith(s);
        },addr),"Supplementary photo link "+id);
      }
      for (const subject of ["pilot_station","chalk_1"]) {
        const address=pathToFileURL(path.join(root,"index.html")).href;
        await page.goto(address+"?platform=studio&view=shore#"+subject);
        await page.waitForFunction(id=>document.getElementById("id").textContent===id+".glb",subject,{timeout:3500});
        for (const platform of ["studio","web"]) {
          await click("#"+platform);
          check(await page.evaluate(async([id,platform])=>{
            const el=id=>document.getElementById(id);
            const receipt=window.coastShore[platform][id];
            const img=el("normal"), hidden=el("missing");
            await Promise.all([img.decode(),hidden.decode()]);
            const prefix="/shore/"+platform+"-"+id;
            if (!receipt.pose.supported || el("shore").hidden || el("shore").getAttribute("aria-pressed")!=="true" ||
                !img.src.endsWith(prefix+".webp") || !hidden.src.endsWith(prefix+"-hidden.webp") ||
                img.naturalWidth!==1280 || hidden.naturalHeight!==720 ||
                el("pixels").textContent.replace(/[^0-9]/g,"")!==String(receipt.pixels))return false;
            el("standard").click();
            await img.decode();
            if(!img.src.endsWith("/"+platform+"/frames/"+id+".webp") || !el("tip").textContent.includes("水面"))return false;
            el("shore").click();
            await img.decode();
            el("toggle").click();
            const restored=img.src.endsWith(prefix+".webp") && Number(el("bar").value)===0;
            el("toggle").click();
            return restored && Number(el("bar").value)===1000;
          },[subject,platform]),"Dry landing "+platform+" "+subject);
        }
        if (subject==="pilot_station")await shot("shore");
        await click("#native");
        check(await page.evaluate(id=>document.getElementById("shore").hidden &&
              document.getElementById("nearby").href.endsWith("?platform=studio&view=shore#"+id),subject),
              "shore direction from native "+subject);
      }
      const inventory=pathToFileURL(path.join(root,"index.html")).href;
      for (const subject of ["atlas_junk","saddle_sky","saddle_land","saddle_sea"]) {
        await page.goto(inventory+"?platform=studio&view=detail#"+subject);
        await page.waitForFunction(id=>document.getElementById("id").textContent===id+".glb",subject,{timeout:3500});
        check(await page.evaluate(async id=>{
          const el=id=>document.getElementById(id);
          const gear=window.coastGear[id];
          const img=el("normal"), absent=el("missing");
          await Promise.all([img.decode(),absent.decode()]);
          const prefix="/studio/gear/"+id+"-detail";
          if(gear.sha256!==window.studioModels.find(x=>x.id===id).sha256 ||
              el("detail").getAttribute("aria-pressed")!=="true" || el("detail").disabled ||
              !img.src.endsWith(prefix+".webp") || !absent.src.endsWith(prefix+"-hidden.webp") ||
              img.naturalWidth!==gear.width || absent.naturalHeight!==gear.height ||
              el("pixels").textContent.replace(/[^0-9]/g,"")!==String(gear.pixels))return false;
          el("standard").click();
          await img.decode();
          if(!img.src.endsWith("/studio/frames/"+id+".webp"))return false;
          for(const name of ["web","native"]){
            el(name).click();
            const link=el("tip").querySelector("a");
            if(!el("detail").disabled || !link?.href.endsWith("?platform=studio&view=detail#"+id))return false;
          }
          el("studio").click();
          el("detail").click();
          await img.decode();
          return img.src.endsWith(prefix+".webp");
        },subject),"Gear detail "+subject);
        if (subject==="saddle_sky") await shot("sky-detail");
      }
      check(await page.evaluate(()=>{
        const el=id=>document.getElementById(id);
        let checked=0;
        for(const [platform,data] of [["studio",window.studioModels],["native",window.liveModels],["web",window.webModels]]){
          el(platform).click();
          for(const item of data) {
            if(item.view.pixels>=1300 || item.detail || platform==="studio" && window.coastGear?.[item.id])continue;
            el("list").querySelector("button[title='"+item.id+".glb']").click();
            const jump=el("tip").querySelector("a");
            if(!jump?.href.endsWith("&view=detail#"+item.id))throw Error("No larger view of "+platform+" "+item.id);
            checked++;
          }
        }
        return checked===31;
      }),"Cross-gallery links for small subjects");
      console.log("4 close-ups, 31 links across platforms and 4 shoreline views");
    }
    if(all || faces) {
      const album=pathToFileURL(path.join(root,"hall.html")).href;
      await page.goto(album+"#face-25",{waitUntil:"load"});
      await page.waitForFunction(()=>document.getElementById("face")?.getAttribute("aria-pressed")==="true",null,{timeout:7000});
      check(await page.evaluate(async()=>{
        const img=document.getElementById("portrait");
        await img.decode();
        return img.src.endsWith("/face-025-2.png") && !document.getElementById("poses").hidden &&
          window.coastExpressions.pck===window.wristSurvey.pck && document.getElementById("bearings").hidden;
      }),"facial view link or release");
      await shot("face");
      await click("#fit");
      await click("#locate");
      await click("#poses button:nth-child(3)");
      await page.evaluate(()=>document.getElementById("portrait").decode());
      await shot("face-focus");
      const total=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id);
        const data=window.coastExpressions, poses=Array.from(el("poses").children);
        const rendered=new Set(), frame=el("portrait");
        if (poses.length!==4 || data.size!==381 || data.poses.length!==151) throw Error("Facial control count");
        for(let i=0;i<151;i++){
          const n=(i+24)%151+1;
          const row=data.poses[n-1];
          if (row.n!==n || el("subject").textContent!==row.zh || el("site").textContent!==row.name ||
              el("pixels").textContent!==row.blink.pixels+" px" || el("frames").textContent!==row.greet.pixels+" px" ||
              el("footprint").textContent!==row.reset+" px") throw Error("Facial measurements "+n);
          const initial=frame.style.transform;
          for(const [j,button] of poses.entries()){
            button.click();
            await frame.decode();
            const expected="/expressions/face-"+String(n).padStart(3,"0")+"-"+[0,2,3,4][j]+".png";
            if (!frame.src.endsWith(expected) || frame.naturalWidth!==381 || frame.naturalHeight!==381 ||
                rendered.has(frame.src) || !frame.alt.includes(button.textContent) || button.getAttribute("aria-pressed")!=="true" ||
                initial!==frame.style.transform || !el("comparison").textContent.includes(button.textContent))
              throw Error("Wrong expression "+expected);
            rendered.add(frame.src);
          }
          const area=el("target").getBoundingClientRect(),plane=el("plane").getBoundingClientRect();
          if(Math.abs(plane.width-plane.height)>1 || area.width<1 || area.height<1 ||
             area.left<plane.left-1 || area.right>plane.right+1 || area.top<plane.top-1 || area.bottom>plane.bottom+1)
             throw Error("Cropped focus "+n);
          el("next").click();
        }
        for(const [key,count] of [["greet",111],["blink",6],["still",34],["",151]]){
          el("type").value=key;
          el("type").dispatchEvent(new Event("change"));
          if(el("list").querySelectorAll("button").length!==count || el("count").textContent!==count+" / 151")
            throw Error("Wrong expression filter "+key);
        }
        el("full").click();
        await el("large").decode();
        if (el("large").src!==frame.src || !el("lightbox").open) throw Error("Wrong original");
        el("close").click();
        el("wrist").click();
        if (!el("poses").hidden || el("bearings").hidden || !el("face-note").hidden) throw Error("Facial controls remained on wrist");
        return rendered.size;
      });
      check(total===604,"incomplete expressions");
      console.log("Checked",total,"expression views, focus boxes, filters and release");
      await page.goto(album+"#wave-143");
      await page.waitForFunction(()=>document.getElementById("wave").getAttribute("aria-pressed")==="true",null,{timeout:6000});
      check(await page.evaluate(async()=>{
        const img=document.getElementById("portrait");
        await img.decode();
        return img.src.endsWith("/wave-143-jump.webp") && document.getElementById("pixels").textContent.startsWith("V")
            && !document.getElementById("motions").hidden && document.getElementById("poses").hidden &&
            window.coastGreetings.pck===window.coastExpressions.pck;
      }),"body response link");
      await shot("greetings");
      await click("#alternate");
      await page.waitForFunction(()=>document.getElementById("portrait").src.endsWith("/face-143-2.png"),null,{timeout:7000});
      await click("#alternate");
      await page.waitForFunction(()=>document.getElementById("portrait").src.endsWith("/wave-143-jump.webp"),null,{timeout:7000});
      const [records,gestures]=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id), frames=new Set(), buttons=Array.from(el("motions").children);
        const photo=el("portrait"), data=window.coastGreetings.poses, faces=window.coastExpressions.poses;
        if (el("locate").getAttribute("aria-pressed")!=="true") el("locate").click();
        if (el("fit").getAttribute("aria-pressed")!=="true") el("fit").click();
        let gestures=0;
        for(let i=0;i<151;i++){
          const n=(i+142)%151+1, entry=data[n-1], fallback=entry.action==="V";
          if (entry.n!==n || entry.zh!==el("subject").textContent || fallback!==!faces[n-1].actor ||
              !el("pixels").textContent.startsWith(entry.action) ||
              el("frames").textContent!==entry.pixels.toFixed(1)+" px" || entry.rest>.0001 ||
              !el("numbers").href.endsWith("/responses.csv") || !el("alternate").href.endsWith("#face-"+n))
              throw Error("Garden measurements "+n);
          gestures+=Number(fallback);
          const zoom=photo.style.transform;
          for(const [j,button] of buttons.entries()){
            button.click(); await photo.decode();
            const expected="/responses/wave-"+String(n).padStart(3,"0")+(j?"-jump":"-start")+".webp";
            const area=el("target").getBoundingClientRect(),plane=el("plane").getBoundingClientRect();
            if (!photo.src.endsWith(expected) || photo.naturalWidth!==768 || photo.naturalHeight!==432 ||
                frames.has(photo.src) || button.getAttribute("aria-pressed")!=="true" ||
                zoom!==photo.style.transform || !photo.alt.includes(button.textContent) ||
                area.left<plane.left-1 || area.right>plane.right+1 || area.top<plane.top-1 || area.bottom>plane.bottom+1)
              throw Error("Garden comparison "+n+"/"+j);
            frames.add(photo.src);
          }
          el("next").click();
        }
        return [frames.size,gestures];
      });
      check(records===302 && gestures===34,"garden response coverage");
      console.log("Checked",records,"garden views, including",gestures,"body responses via the expression button");
    }
    if(all || upgrades) {
      const report=pathToFileURL(path.join(base,"story","verification.html")).href;
      await page.goto(report+"?slot=3&build=studio#upgrade");
      check(await page.evaluate(async()=>{
        const el=id=>document.getElementById(id);
        await Promise.all([...el("saveFrames").querySelectorAll("img")].map(i=>i.decode()));
        return el("upgrade").open && el("saveLink").href===location.href &&
          el("saveProgress").textContent==="8 枚徽章　4 位伙伴";
      }),"save upgrade deep link");
      await shot("restores");
      const restores=await page.evaluate(async()=>{
        const el=id=>document.getElementById(id), pictures=new Set();
        const slots=window.coastReport.upgrade.slots;
        let pairs=0;
        for(const [i,slot] of slots.entries()){
          el("saveScenes").children[i].click();
          for (const [j,version] of ["web","studio"].entries()) {
            el("saveTargets").children[j].click();
            const photos=[...el("saveFrames").querySelectorAll("img")];
            if (photos.length!==2 || !el("saveSlot").textContent.startsWith("存档 "+(i+1)) ||
                !el("saveLink").href.endsWith("?slot="+(i+1)+"&build="+version+"#upgrade") ||
                !el("saveOutcome").textContent.includes("TM03") ||
                !el("saveProgress").textContent.startsWith(slot.badges+" 枚徽章") ||
                el("saveShift").textContent!=="位置偏差 "+Number(slot.drift[j].toFixed(4)))
              throw Error("Wrong save details "+i+" "+version);
            for (const [k,img] of photos.entries()) {
              await img.decode();
              if (!img.src.endsWith("/upgrade/"+(k===0?"source":version)+"-"+slot.site+".webp"))
                throw Error("Wrong save image "+img.src);
              if(img.naturalHeight<320 || img.closest("a").href!==img.src)throw Error("Save original unreachable");
              pictures.add(img.src);
            }
            pairs++;
          }
        }
        return [pairs,pictures.size];
      });
      check(restores[0]===6 && restores[1]===9,"old save comparisons");
      console.log("Checked",restores[0],"restore pairs in Web and Studio");
    }
    if(all || trials) {
      const report=pathToFileURL(path.join(base,"story","verification.html")).href;
      await page.goto(report+"?case=interrupt#trials");
      check(await page.evaluate(()=>document.getElementById("trials").open &&
        document.getElementById("trialLink").href===location.href &&
        document.getElementById("trialName").textContent.includes("中途取消互动")),"case deep link");
      await shot("checks");
      const n=await page.evaluate(()=>{
        const el=id=>document.getElementById(id);
        const cases=new Map(window.coastReport.routeCases.map(entry=>[entry[1],entry]));
        const visited=new Set();
        for (const group of el("trialGroups").children) {
          group.click();
          for(const item of el("trialGrid").children) {
            item.click();
            const [name,id,phase,engine,script,flags,marker,stamp]=cases.get(item.dataset.case);
            if(visited.has(id) || !item.textContent.includes(name) ||
              el("trialName").textContent!==name+" · 通过" || item.getAttribute("aria-pressed")!=="true" ||
              el("trialSource").textContent!==phase+"　"+engine || el("trialDigest").textContent!==stamp ||
              el("trialScript").textContent!==(script+(flags?"　"+flags:"")) ||
              el("trialResult").textContent!==marker || !el("trialLink").href.endsWith("?case="+id+"#trials"))
              throw Error("Wrong route "+id);
            visited.add(id);
          }
        }
        return visited.size;
      });
      check(n===48,"Missing case details "+n);
      console.log(n,"route check records reviewed");
    }
    if (args.includes("images")) {
      const files=[];
      const dirs=onlyStory? [path.join(base,"story")]:["rigs","frames","web/frames","studio/frames","podium","duels","openings","wrist","expressions","responses","shore","studio/gear"].map(n=>path.join(root,n));
      if (all) dirs.push(path.join(base,"story"));
      function collect(dir) {
        for(const item of fs.readdirSync(dir,{withFileTypes:true})){
          const file=path.join(dir,item.name);
          if(item.isDirectory())collect(file);
          else if(item.isFile() && /\.(webp|png)$/i.test(item.name))files.push(pathToFileURL(file).href);
        }
      }
      for(const dir of dirs)collect(dir);
      for(let i=0;i<files.length;i+=32) {
        await page.evaluate(async files=>{
          for(const u of files){
            const img=new Image();
            img.src=u;
            await img.decode();
            if(img.naturalWidth<90||img.naturalHeight<54)throw Error("Bad image "+u);
            img.removeAttribute("src");
          }
        },files.slice(i,i+32));
      }
      console.log("decoded",files.length,"frames");
    }
    check(errors.length===0,JSON.stringify(errors.slice(0,10)));
  } finally {await browser.close()}
}
run().catch(e=>{console.error(e);process.exitCode=1});
