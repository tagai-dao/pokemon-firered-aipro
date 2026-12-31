#!/usr/bin/env python3
"""Build a privacy-safe record from rendered frames, pack manifests and tests.

Keep only measured values. Do not publish personal paths, save contents, raw
console logs or player session identifiers. Verifies linkage before writing.
"""
from __future__ import annotations
import argparse
import csv
import hashlib
import json
import runpy
import re
import shutil
from collections import Counter
from pathlib import Path
from verify_packs import file_sha, require, ROOT
from entry_evidence import sample, build as encounter_evidence
from native_receipt import review as import_review
from wrist_evidence import build as wrist_evidence
from light_readings import check_framing, compare_daylight, measure as light_readings
from route_report import regression, trips as activity_photos
from first_walk import measure as check_walk
from formal_checks import write_report as formal_report
from detail_audit import report as detail_report
from strike_replay import sequence as strike_sequence
from garden_coverage import build as garden_coverage
from visit_guide import write as visit_guide
from stream_evidence import loads as stream_ledger, exposure as stream_light

LIVE=ROOT/"docs/coast/live"
REPORT=LIVE.parent/"story"

def table(folder,name):
    with (folder/(name+".csv")).open(encoding="utf-8-sig",newline="") as src:
        return list(csv.reader(src))[1:]

def log(path,*tokens):
    source=path.with_suffix(".log").read_text(errors="replace")
    require(not re.search(r"^(?:ERROR:|SCRIPT ERROR|SHADER ERROR|FAIL |Error calling method )",source,re.M),
            path.name+" has errors")
    for token in tokens: require(token in source,path.name+" needs "+token)
    return source

def game_catalogue(folder,stock,manifest=None):
    name="studioModels" if folder.name=="studio" else ("webModels" if manifest else "liveModels")
    js=(folder/"catalog.js").read_text().strip().rstrip(";")
    require(js.startswith("window."+name),"Unexpected index file")
    items=json.loads(js.split("=",1)[1])
    rows=table(folder,"models")
    require(len(stock)==len(items)==len(rows)==176,"Expected 176 rows")
    seen=set()
    images=set()
    for item,row in zip(items,rows):
        key=item["id"]
        require(key not in seen and stock[key]==item["sha256"]==row[14],key+" source")
        require(item["view"]["kind"]=="game" and row[4]==key+".glb" and
                int(row[6])==item["view"]["pixels"]>=68, key+" game view")
        seen.add(key)
        for mode in ("view","detail"):
            if mode not in item: continue
            entry=item[mode]
            require(mode=="view" or entry["kind"]=="inspection",key+" wrong mode")
            lx,ly,hx,hy=entry["bounds"]
            require(0<=lx<=hx<entry["width"] and 0<=ly<=hy<entry["height"],key+" bounds")
            stem=key+("-detail" if mode=="detail" else "")
            pair=[folder/"frames"/(stem+x+".webp") for x in ("","-hidden")]
            a,b=map(file_sha,pair)
            require(a!=b,key+" duplicate pair")
            images.update(pair)
            if manifest:
                actual=manifest[key]
                if mode=="detail":
                    actual=actual["inspection"]
                    require((actual["case"]=="angles")==bool(entry.get("survey")),key+" unverified alternative angle")
                require((a,b,entry["pixels"])==(actual["visible"],actual["hidden"],actual["pixels"]),
                        "Unrelated capture for "+key)
        if manifest:
            require(("detail" in item)==("inspection" in manifest[key]),key+" missing closeup")
    require(seen==set(stock),"Inventory mismatch")
    require(images==set((folder/"frames").glob("*.webp")),"Unexpected or stale images in "+str(folder))
    return {"count":len(items),"detail":sum('detail' in m for m in items),
            "min":min(m["view"]["pixels"] for m in items),"frames":len(images)}

def paired_sources(stock,rows):
    """Put each in-game photo pair and all four packaging paths on one row."""
    def read(folder):
        data=json.loads((folder/"catalog.js").read_text().split("=",1)[1].strip().rstrip(";"))
        return {r["id"]:r for r in data}
    def capture(item,mode):
        view=item[mode]
        return dict(site=view["site"], size=[view["width"],view["height"]],
                    pixels=view["pixels"], box=view["bounds"])
    metal,web=read(LIVE), read(LIVE/"web")
    stage=read(LIVE/"studio") if (LIVE/"studio/catalog.js").is_file() else {}
    if stage:
        require(stage.keys()==stock.keys(),"Studio inventory mismatch")
    packs={Path(row[1]).stem:row for row in rows if row[0]=="scene"}
    require(metal.keys()==web.keys()==stock.keys()==packs.keys(), "scene source mismatch")
    columns=["模型","分类","文件名","本机地点","本机改变像素","本机视口","Web 地点","Web 改变像素",
             "Web 视口","本机截图","本机隐藏","Web 截图","Web 隐藏","GLB SHA-256",
             "整包","桌面分包","移动分包","Studio 分包"]
    if stage:
        columns+=["Studio 地点","Studio 改变像素","Studio 视口","Studio 截图","Studio 隐藏"]
    matrix=[]
    pairs=[]
    for key,item in metal.items():
        other=web[key]
        require(item["name"]==other["name"] and item["category"]==other["category"], "label mismatch "+key)
        left,right=capture(item,"view"),capture(other,"view")
        pack=packs[key]
        names=[folder+key+suffix+".webp" for folder in ("frames/","web/frames/") for suffix in ("","-hidden")]
        matrix.append([item["name"],item["category"],key+".glb",left["site"],left["pixels"],
                       " × ".join(map(str,left["size"])),right["site"],right["pixels"],
                       " × ".join(map(str,right["size"])),*names,stock[key],*pack[3::2]])
        pair=dict(id=key,title=item["name"],category=item["category"],views=[left,right])
        if "detail" in item and "detail" in other:
            pair["close"]=[capture(entry,"detail") for entry in (item,other)]
        if stage:
            third=stage[key]
            require(third["name"]==item["name"] and third["sha256"]==stock[key],"Studio source "+key)
            shot=capture(third,"view")
            matrix[-1].extend([shot["site"],shot["pixels"]," × ".join(map(str,shot["size"])),
                               "studio/frames/"+key+".webp","studio/frames/"+key+"-hidden.webp"])
            pair["views"].append(shot)
            pair["details"]=[capture(obj,"detail") if "detail" in obj else None for obj in (item,other,third)]
        pairs.append(pair)
    require(len(matrix)==176 and all(len(r)==len(columns) for r in matrix),"paired inventory")
    with (LIVE/"scene-checks.csv").open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.writer(f)
        writer.writerow(columns)
        writer.writerows(matrix)
    return pairs

def frame_set():
    sources=[]
    for root in (LIVE,REPORT):
        for item in root.rglob("*"):
            if item.is_file() and item.suffix.lower() in (".png",".webp",".mp4",".webm"):
                sources.append(item)
    combined=hashlib.sha256()
    for item in sorted(sources):
        name=item.relative_to(LIVE.parent).as_posix()
        combined.update((name+"\t"+file_sha(item)+"\n").encode())
    return {"files":len(sources),"sha256":combined.hexdigest()}

def synced_entries():
    """Check every byte again at the three paths a local player can use."""
    folder=json.loads((ROOT/"tagclawgame.json").read_text())["nativeRelease"]["directory"]
    require(folder=="dist-streamed-0.2.18","Studio entry changed")
    preview=runpy.run_path(str(ROOT/"server/local-preview.py"))
    require(preview["is_streamed_build_fresh"](),"newer edits than preview")
    def index(path):
        return {p.relative_to(path).as_posix():file_sha(p) for p in path.rglob("*") if p.is_file()}
    originals=index(ROOT/folder)
    inventory=json.loads((LIVE/"builds.json").read_text())["Studio"]
    require(len(originals)==inventory["files"]<=512,"Studio file count")
    for name in ["dist","dist-preview"]:
        require(index(ROOT/name)==originals,"Studio changed "+name)
    digest=hashlib.sha256()
    for name,sha in sorted(originals.items()):
        digest.update((name+"\t"+sha+"\n").encode())
    return {"names":[folder,"dist","dist-preview"],"files":len(originals),"sha256":digest.hexdigest()}

def pack_proof(batch):
    inventory=json.loads((LIVE/"builds.json").read_text())
    stamp=json.loads((batch/"audit.json").read_text())
    rows=table(LIVE,"build-files")
    require(stamp["pck"]==inventory["indexSha256"] and not stamp["failed"] and not stamp["missing"],"wrong release")
    require(len(rows)==sum(inventory["assets"].values()),"resource inventory mismatch")
    require(len(inventory["syncedWeb"])==9,"local Web sync missing")
    for key,info in stamp["checks"].items():
        require(file_sha(batch/(key+".log"))==info["log"],key+" changed after audit")
    stock={}
    for row in rows:
        require(len(row)==11 and all(row),row[1]+" incomplete")
        require(file_sha(ROOT/"project"/row[1])==row[2],row[1]+" source changed")
        if row[0]=="scene":
            stock[Path(row[1]).stem]=row[2]
    native=game_catalogue(LIVE,stock)
    web=game_catalogue(LIVE/"web",stock,stamp["evidence"])
    shutil.copyfile(batch/"audit.json",LIVE/"web"/"audit.json")
    return {"pck":stamp["pck"],"native":native,"web":web,"counts":inventory["assets"],
            "builds":{k:inventory[k] for k in ("Web","Web desktop","Web mobile","Studio")},
            "resources":len(rows),"local":synced_entries(),"pairs":paired_sources(stock,rows),
            "framing":[check_framing(LIVE),check_framing(LIVE/"web")],
            "light":light_readings(LIVE,LIVE/"web",stamp,LIVE/"light.csv")}

def daylight_proof(d,batch,sha):
    logtext=log(d/"day15","SOURCE_PCK "+sha,"DAYLIGHT frames=10 failures=0","OFFSCREEN_OK daylight_match")
    require("TEMPORARY SCRIPT" not in logtext,"game code override in lighting test")
    old=json.loads((d/"verify12"/"audit.json").read_text())
    baseline=log(d/"dayGrade12","SOURCE_PCK "+old["pck"],"OFFSCREEN_OK daylight_match")
    def metering(text):
        return {(spot,hour):(float(direct),float(ambient))
                for spot,hour,direct,ambient in re.findall(
                    r"^PERIOD (\w+) (\w+) direct=([\d.]+) scale=[\d.]+ ambient=([\d.]+)",text,re.M)}
    prior,now=map(metering,(baseline,logtext))
    moments=[]
    for hour in ("morning","midday","afternoon","sunset","night"):
        scenes=[]
        for place in ("qing","academy","citrus_bar"):
            key=(place,hour)
            direct,ambient=now[key]
            require(direct>0 and abs(ambient-prior[key][1])<.001 and
                    (abs(direct-prior[key][0])<.001 if hour=="night" else direct<prior[key][0]),
                    "light energy "+place+" "+hour)
            filename="sky-"+place+"-"+hour+".webp"
            src=d/"day15"/(place+"-"+hour+".webp")
            shutil.copyfile(src,REPORT/filename)
            scenes.append(dict(file=filename,sha256=file_sha(src),before=prior[key][0],after=direct,ambient=ambient))
        moments.append(dict(time=hour,views=scenes))
    records=re.findall(r"^GATE (approach|under|clear) actor=(\d+) gate=(\d+) faded=(true|false) x=([\d.]+)",logtext,re.M)
    require([(k,x) for k,_,_,x,_ in records]==[("approach","false"),("under","true"),("clear","false")],
            "crossing of moon gate")
    result=compare_daylight(LIVE,d/"verify12",batch)
    comparisons=[]
    for site,key,shift,metal,prior_level,present,before_delta,after_delta in table(LIVE,"daylight"):
        src=d/"verify12"/"gallery"/"web"/"frames"/(key+".webp")
        dst=REPORT/("sun-prior-"+key+".webp")
        digest=old["evidence"][key]["visible"]
        require(file_sha(src)==digest,"prior camera "+key)
        shutil.copyfile(src,dst)
        require(file_sha(dst)==digest,"prior photo "+key)
        comparisons.append(dict(site=site,id=key,file=dst.name,sha256=digest,
            light=list(map(float,(metal,prior_level,present))),delta=list(map(float,(before_delta,after_delta)))))
    require(len(comparisons)==result["count"],"missing light comparisons")
    result["comparisons"]=comparisons
    result["periods"]=moments
    result["walk"]=[]
    for key,actor,gate,_,pos in records:
        require(int(actor)>256 and int(gate)>68,key+" too small")
        name="gate-"+key
        for suffix in ("","-actor-hidden"):
            src=d/"day15"/(name+suffix+".webp")
            shutil.copyfile(src,REPORT/src.name)
        require(file_sha(REPORT/(name+".webp"))!=file_sha(REPORT/(name+"-actor-hidden.webp")),key+" unchanged")
        result["walk"].append(dict(file=name,actor=int(actor),gate=int(gate),x=round(float(pos),2)))
    return result


def launch_proof(d):
    results=[]
    for key,kind,target,name in [("wboot15","Web 整包","web","web"),("daywalk16","Studio 桌面","dist","desktop"),
                                ("touch16","Studio 触控模拟","dist-preview","touch")]:
        log(d/key,"LAUNCH_OK")
        data=json.loads((d/key/"launch.json").read_text())
        require(data["arrived"] and not data["errors"] and not data["blockedOrigins"],key+" failed to arrive")
        require(data["entrySha256"]==file_sha(ROOT/target/"index.html"),key+" different entry")
        if data["mobile"]:require(data.get("touch") and "mobile-zone-pallet_town" in data["packs"],"mobile map")
        elif data["studio"]:require("zone-pallet_town" in data["packs"],"desktop map")
        if data["studio"]:
            require({"kit-coast-ajisai","kit-coast-song","kit-coast-observatory","kit-coast-qing"}.issubset(data["packs"]),"street kits")
        require([r["name"] for r in data["shots"] if not r["name"].startswith("05-")]==
                ["01-opening","02-title","03-slots","04-welcome","06-field"],key+" startup stages")
        for shot in ["02-title","03-slots","04-welcome","06-field"]:
            shutil.copyfile(d/key/(shot+".png"),REPORT/(name+"-"+shot+".png"))
        results.append({"title":kind,"key":name,"size":data["shots"][-1]["canvas"],"index":data["entrySha256"],
                        "packs":data["packs"],"requests":data["requests"],"touch":data.get("touch",False)})
    return results

def studio_checks(d):
    result=[]
    for key,mobile,needs,title in [
        ("duel",False,{"town-indigo_plateau","kit-indigo_arena_kit","dex-18","dex-26"},"石英高原 · 冠军战"),
        ("surf",True,{"zone-route_19","mobile-zone-fuchsia_city"},"19 号水道 · 冲浪"),
        ("flight",False,{"zone-route_1","zone-viridian_city","kit-coast-academy"},"1 号道路 · 空中骑乘"),
        ("coast",False,{"zone-pallet_town","kit-coast-qing","kit-coast-song","dex-7"},"真新镇 · 同行伙伴"),
    ]:
        source=d/(key+"16")
        log(source,"LAUNCH_OK studio")
        data=json.loads((source/"launch.json").read_text())
        require(data["studio"] and data["arrived"] and data["checkpoint"]==key and data["mobile"]==mobile,
                key+" checkpoint")
        require(not data["errors"] and not data["blockedOrigins"],key+" errors")
        require(data["entrySha256"]==file_sha(ROOT/"dist/index.html"),key+" entry")
        require(needs.union({"engine","boot","world"}).issubset(data["packs"]),key+" packs")
        require(data["shots"][-1]["name"]==key and data["shots"][-1]["world"],key+" world")
        f="studio-"+key+".png"
        shutil.copyfile(source/(key+".png"),REPORT/f)
        result.append({"title":title,"file":f,"sha256":file_sha(REPORT/f),"size":data["shots"][-1]["canvas"],
                       "packs":data["packs"],"requests":data["requests"],"mobile":mobile})
    return result

def studio_flight(d):
    prior=json.loads((d/"pack15/builds.json").read_text())
    now=json.loads((LIVE/"builds.json").read_text())
    before,after=prior["Studio"],now["Studio"]
    require(prior["indexSha256"]==now["indexSha256"] and
            before["initial"]["boot"]==after["initial"]["boot"] and
            before["initial"]["engine"]==after["initial"]["engine"],"Title changed in flight fix")
    logs=[(d/("fieldStudio"+tag)/"harbour.log").read_text() for tag in ("15","16")]
    require("ERROR: LIVE Dragonite visible saddle" in logs[0] and
            "PROOF saddle_sky Dragonite " not in logs[0] and
            "OFFSCREEN_OK live_activities" in logs[1] and "failures=0" in logs[1],"Wrong flight comparison")
    measure=re.search(r"(?m)^PROOF saddle_sky Dragonite (\d+)$",logs[1])
    require(measure and int(measure[1])>=68,"Missing saddle proof")
    entry=file_sha(ROOT/"dist-preview/index.html")
    require("SOURCE_STUDIO "+entry in logs[1],"Wrong Studio harbour build")
    pictures=[]
    for key,name,label in [("flight15","flight-prior","旧分包"),("flight16","flight-rig","本轮桌面"),
                           ("flightTouch16","flight-rig-touch","本轮触屏模拟")]:
        folder=d/key
        launch=json.loads((folder/"launch.json").read_text())
        log(folder,"LAUNCH_OK studio")
        require(launch["checkpoint"]=="flight" and launch["arrived"] and "world" in launch["packs"] and
                not launch["errors"] and not launch["blockedOrigins"] and launch["mobile"]==(key=="flightTouch16")
                and (launch["entrySha256"]==entry)==(key!="flight15"),key+" wrong flight entry")
        output=name+".png"
        shutil.copyfile(folder/"flight.png",REPORT/output)
        pictures.append(dict(file=output,sha256=file_sha(REPORT/output),label=label,entry=launch["entrySha256"]))
    require(len({p["sha256"] for p in pictures})==3,"Repeated launch photograph")
    return dict(shots=pictures,changed=int(measure[1]),initial=after["initial"]["boot"],
                added=after["initial"]["world"]-before["initial"]["world"])

def guide_audio():
    """Check the existing short Mandarin clips without using an audio device."""
    from array import array
    import subprocess
    root=ROOT/"project"
    folder=root/"assets/coast/sound/zh"
    script=(root/"scripts/coast/guide_voice.gd").read_text()
    lines=json.loads(script.split("const LINES := ",1)[1].split("const ROOT",1)[0])
    require(len(lines)==18 and set(lines)=={p.stem for p in folder.glob("*.ogg")},"guide clip names")
    clips=[]
    target=REPORT/"guide"
    target.mkdir(exist_ok=True)
    for cue,text in lines.items():
        source=folder/(cue+".ogg")
        raw=subprocess.check_output(["ffmpeg","-nostdin","-v","error","-xerror","-threads","1","-filter_threads","1",
                                     "-i",str(source),"-map","0:a:0","-ac","1","-ar","16000","-f","s16le","-"])
        level=array("h",raw)
        duration=len(level)/16000.
        require(.35<duration<12 and max(map(abs,level))>512 and text.strip(),"empty guide cue "+cue)
        preview=target/source.name
        if not preview.exists() or file_sha(preview)!=file_sha(source):
            shutil.copyfile(source,preview)
        require(file_sha(preview)==file_sha(source),"guide audio copy "+cue)
        clips.append({"key":cue,"caption":text,"seconds":round(duration,3),
                      "file":source.relative_to(root).as_posix(),"sha256":file_sha(source)})
    require(len({c["sha256"] for c in clips})==len(clips),"duplicate guide cue")
    return clips


def first_walk(d):
    """Screens taken with virtual canvas events from the unchanged Studio release."""
    steps=[]
    used=set()
    groups={
        "daywalk16": ["field-watch","guide-off","guide-on","outfit-1","outfit-2","outfit-3","outfit-4","field-return","field-journal"],
        "coast16": ["companion-watch","companion-garden"]
    }
    for label,names in groups.items():
        folder=d/label
        data=json.loads((folder/"launch.json").read_text())
        require(data["studio"] and data["arrived"] and not data["touch"] and not data["errors"] and
                not data["blockedOrigins"] and data["entrySha256"]==file_sha(ROOT/"dist/index.html"),label+" entry")
        require(data["checkpoint"]==("coast" if label=="coast16" else "") and
                [shot["name"] for shot in data["play"]]==names,label+" order")
        log(folder,"LAUNCH_OK studio")
        check_walk(folder)
        entries=list(data["play"])
        if label=="daywalk16":
            require(data.get("journey")=={"woods":True,"night":True,"wake":True} and data["variant"]=="zh",label+" prologue")
            require({"zone-pallet_town","zone-pallet_woods","town-pallet"}.issubset(data["packs"]),label+" rooms")
            path=["06-field","lane","west-26","clearing","flypast","rival","morning"]
            story=[s for s in data["shots"]+data["story"] if s["name"] in path]
            require([s["name"] for s in story]==path,label+" prologue images")
            log(folder,"[zones] active: pallet_town","[zones] active: pallet_woods","[story] mew_night")
            entries=story+entries
        for shot in entries:
            name=shot["name"]
            require(shot["world"] and not shot["status"] and shot["canvas"]==[1280,720],name+" field not ready")
            file="play-"+name+".png"
            src=folder/(name+".png")
            digest=file_sha(src)
            require(digest not in used,name+" repeated capture")
            used.add(digest)
            shutil.copyfile(src,REPORT/file)
            steps.append({"step":name,"file":file,"sha256":digest,"requests":shot["requests"],
                          "preview":data["checkpoint"] or "","size":shot["canvas"]})
    require(len(steps)==18,"first walk captures")
    return steps


def trips(batch):
    come_back=log(batch/"return","OFFSCREEN_OK curtain","failures=0")
    sessions=log(batch/"harbour","OFFSCREEN_OK live_activities","failures=0")
    menus={label:int(n) for label,n in re.findall(r"^REPAINT (\w+) pixels=(\d+)",come_back,re.M)}
    port={label:int(n) for label,n in re.findall(r"^RETURN (\w+) .*?pixels=(\d+)",sessions,re.M)}
    require(len(menus)==8 and len(port)==7 and min([*menus.values(),*port.values()])>60,"field still frozen")
    gear=log(batch/"gear","OFFSCREEN_OK kit_views","failures=0")
    clothes={}
    for key,n,roll,bottle,sway in re.findall(r"^STRIDE (\w+) active=(\d+) rollGap=(\S+) flaskGap=(\S+) sway=(\S+)",gear,re.M):
        require(max(float(roll),float(bottle))<.002 and float(sway)>.03 and int(n)>=14,"moving kit "+key)
        clothes[key]={"frames":int(n),"maxErrorMM":round(1000*max(float(roll),float(bottle)),4)}
        for view in ("180","-walk","-run"):
            shutil.copyfile(batch/"gear"/(key+view+".webp"),REPORT/("pack-"+key+view+".webp"))
    require(len(clothes)==4,"four field styles")
    log(batch/"dress","STORY restore","OFFSCREEN_OK style_story")
    log(batch/"relay","PROOF skimmer","PROOF kite_wings","OFFSCREEN_OK live_pass")
    return {"menus":menus,"port":port,"styles":clothes}
def story(d,formal,sha):
    manifest=formal_report(formal,REPORT/"formal.csv")
    first=log(formal/"story_continuity","STORY ACCEPTANCE full=true visual=true","STORY ZONE route_3")
    m=re.search(r"VISUAL CHECK (\d+) frames, (\d+) dialogue/cutscene frames, (\d+) player instances, 0 fallback contexts", first)
    require(m,"new game route missing")
    middle=log(formal/"moon_to_cerulean","MOON BEAT earth_badge","MOON BEAT silph_finale_won")
    n=re.search(r"MOON VISUAL (\d+) frames, 0 sprite fallback frames",middle)
    require(n,"story checkpoints")
    badges=log(formal/"badge_league_chain","PASS champion restore 2 without duplicate payout or title")
    names=re.findall(r"^PASS badge (\w+)",badges,re.M)
    require(len(names)==len(set(names))==8,"badge count")
    league=log(formal/"league_story_072","LEAGUE STORY 0.7.2 passed","sprite fallback=0","Hall of Fame=1")
    finale=log(d/"hall15","SOURCE_PCK "+sha,"OFFSCREEN_OK finale","LEAGUE members=6","fallback=0","RELOAD true","COMPLETE story=true")
    require(len(re.findall(r"^REGISTRATION solo\d+",finale,re.M))==6,"registration")
    log(formal/"interior_rooms","ROOMS 334 loaded; 0 failed")
    log(formal/"trainer_cards","TRAINER CARDS rows=366 models=48 failures=0")
    log(formal/"battle_pause","BATTLE PAUSE passed")
    log(formal/"fighter_sightline","SIGHT passed")
    cover=log(formal/"cover_camera","Cover camera and model overlay checks passed")
    masks=re.findall(r"^COVER behind=(true|false) masked=(true|false) meshes=(\d+) shapes=(\d+)",cover,re.M)
    require([(p,q) for p,q,_,_ in masks]==[("false","false"),("true","true"),("false","false")] and
            len({(m,n) for _,_,m,n in masks})==1,"facade cut-away did not recover")
    log(formal/"companion_motion","PASS walk, run, reverse and stop")
    log(formal/"impact_motion","IMPACT 30 failed=false","IMPACT 60 failed=false","IMPACT 120 failed=false")
    log(formal/"victory_switches","PASS Victory Road reload")
    log(formal/"coast_regions","FACADE PLAN 59 plots, 10 shared groups")
    log(formal/"rescue_cleanup","SWARM lose grouped=true gone=true")
    for starter in [7,8,9]: log(d/f"teach{starter}","failures=0")
    log(d/"lesson15","SOURCE_PCK "+sha,"OFFSCREEN_OK lesson_story","failures=0")
    log(d/"first15","STORY_BOOT res://scenes/front/boot.tscn","SOURCE_PCK "+sha,"OFFSCREEN_OK first_story",
        "FIRST field pallet_town slot 0 input true","failures=0")
    chapters=table(REPORT,"film")
    rendered=0
    for item in chapters:
        require(len(item)==9 and int(item[6])==rendered,"chapter index "+item[0])
        require(item[8]==sha,"film source "+item[0])
        rendered+=int(item[7])
    require(len({item[0] for item in chapters})==16 and rendered>1800,"film coverage")
    structures=log(d/"shell6","SHELLS ")
    shell=json.loads(re.search(r"^SHELLS (\{.*?\}) ",structures,re.M)[1])
    counts=[tuple(map(int,row)) for row in re.findall(r"^DRAW \S+ count=\d+ groups=\d+ before=(\d+) after=(\d+)",log(d/"rocks7","failures=0"),re.M)]
    require(len(counts)==8,"rock captures")
    rooms=table(REPORT,"checkpoints")
    require(len(rooms)==32 and len({r[0] for r in rooms})==32,"checkpoint count")
    log(d/"zoom15","SOURCE_PCK "+sha,"OFFSCREEN_OK story_views","FIELD_ZOOM indigo_plateau from=0.0 to=3.48",
        "steps=6","failures=0")
    tight=json.loads((d/"journey15/rooms.json").read_text())
    poses={v["id"]:v for v in tight}
    prior=poses["indigo_plateau"]["actor_bounds"]
    wide,=json.loads((d/"zoom15/rooms.json").read_text())
    poses[wide["id"]]=wide
    border=min(min(x,y,1279-u,719-v) for data in poses.values() for x,y,u,v in [data["actor_bounds"]])
    angles={"min":border,"steps":6,"oldMargin":719-prior[3],"newMargin":719-wide["actor_bounds"][3]}
    require(len(poses)==32 and border>0 and angles["newMargin"]>angles["oldMargin"],"field camera framing")
    require(file_sha(d/"zoom15/indigo_plateau-arrival.webp")==file_sha(REPORT/"plateau-a.webp"),"plateau arrival")
    for row in rooms:
        area=poses[row[0]]
        capture=d/("zoom15" if row[0]=="indigo_plateau" else "journey15")
        require(int(row[5])==area["actor_pixels"] and json.loads(row[6])==area["actor_bounds"],"actor bounds "+row[0])
        require(len(row)==10 and int(row[5])>256 and row[-2]!=row[-1],"actor in "+row[0])
        for tail,digest in zip([".webp","-actor-hidden.webp"],row[-2:]):
            require(file_sha(capture/(row[0]+tail))==file_sha(REPORT/(row[0]+tail))==digest,"actor layer "+row[0])
    return {"formal":manifest,"startFrames":int(m[1]),"dialogue":int(m[2]),"playerInstances":int(m[3]),
            "middleFrames":int(n[1]),"leagueFrames":int(re.search(r"player frames=(\d+)",league)[1]),
            "finaleFrames":int(re.search(r"COMPLETE story=true frames=(\d+)",finale)[1]),
            "badges":names,"shell":shell,"draws":[sum(x) for x in zip(*counts)],
            "sites":len(rooms),"framing":angles,"reel":rendered,"cover":{"meshes":int(masks[0][2]),"shapes":int(masks[0][3])}}

def actors(d):
    cast=table(LIVE,"characters")
    hall=table(LIVE,"hall")
    motion=table(LIVE,"motion")
    opponents=table(LIVE,"trainers")
    log(d/"sheet6","COMPLETE actors=214 / 214 failures=0")
    log(d/"podium4","PODIUM 151 / 151 failures=0")
    log(d/"stand6","COMPLETE sampled=151 failures=0")
    log(d/"fitting2","COMPLETE sampled=70 failures=0")
    require(len(cast)==214 and len(hall)==len(motion)==151 and len(opponents)==366,"roster sizes")
    require(len(set(row[0] for row in opponents))==366,"opponents must be unique")
    for row in cast:
        for idx in (3,5):require(file_sha(ROOT/"project"/row[idx])==row[idx+1],"mesh "+row[2])
    for row in opponents:
        require(file_sha(LIVE/row[-2])==row[-1],"opponent "+row[0])
    return {"automatic":detail_report(d/"automatic15",REPORT/"automatic.csv"),
            "roster":dict(Counter(r[1] for r in cast)),"trainers":dict(Counter(r[5] for r in opponents)),
            "motion":sum(int(r[3]) for r in motion),"ceremony":sum(int(r[3]) for r in hall),
            "extraSoles":sum(int(r[4])>0 for r in motion),
            "faces":len(set(r[12] for r in opponents))}

def moves(d,sha):
    results={}
    for case in ["fireFinal","waterFinal","closeFinal","sparkFinal"]:
        s=log(d/(case.removesuffix("Final")+"15"),"SOURCE_PCK "+sha,"COMPLETE visible=", "failures=0","OFFSCREEN_OK field_match","CLIPPED 0")
        require("TEMPORARY SCRIPT" not in s and "restored=true" in s,"battle return "+case)
        events=re.findall(r"^CONTACT (\d+) (\w+) -> (\w+) .*?\"move\": \"(\w+)\"",s,re.M)
        require(events,case+" missing hit")
        m=re.search(r"^JET_PROOF (\d+) clear=(\d+)",s,re.M)
        if m:require(m[1]==m[2] and int(m[1])>0,"jet endpoint")
        results[case]={"cast":int(re.search(r"^CAST (\d+)",s,re.M)[1]),"contacts":events,
                       "protected":int(re.search(r"^PROTECTED (\d+)",s,re.M)[1]),
                       "jet":int(m[1]) if m else 0}
        key=case.removesuffix("Final")
        results[case]["replay"]=strike_sequence(s,d/(key+"15"),REPORT,key,results[case])
    return results

def visuals(d,sha):
    def current(case,*tokens):
        return log(d/case,"SOURCE_PCK "+sha,"OFFSCREEN_OK",*tokens)
    watch=wrist_evidence(d,"15",LIVE,sha,REPORT)
    court=current("garden15","COAST_COURT_LENS_DONE failures=0 views=4832 clipped=0 returns=151")
    current("journey15","failures=0")
    current("love15","CUE pet","CUE throw","failures=0")
    current("activity15","CUE airborne","CUE port","failures=0")
    air=current("fly15","WING_CHECK","clipped=0","failures=0")
    log(d/"reefs2","REEF_CHECK failures=0")
    heading=next(line for line in air.splitlines() if line.startswith("WING_CHECK"))
    flight={key:float(value) for key,value in re.findall(r"(\w+)=([\d.]+)",heading)}
    require(flight["samples"]>=20 and flight["clipped"]==0 and flight["jump"]<.74,"air over reef")
    trials=[]
    for code in ["baseline15","large15"]:
        current(code,"OPENINGS 6 checks=42 issues=0","failures=0")
        trials.extend(sample(d/code,sha))
    require(len(trials)==84 and len({r["name"] for r in trials})==12 and all(r["clear"] for r in trials),"intro views")
    shapes=json.loads((d/"shapeData"/"extrema.json").read_text())
    require(len(shapes)==151,"source camera measurements")
    for case,count in [("standard15",49),("launchphase15",45)]:
        extra=sample(d/case,sha)
        require(len(extra)==count,case+" samples")
        if case=="launchphase15":
            require(len(set((r["name"],r["cycle"]) for r in extra))==15,"phase count")
        trials.extend(extra)
    species={r["name"] for r in trials}
    require(len(trials)==178 and len(species)==18 and all(
        {row["frame"] for row in trials if row["name"]==name}=={1,2,3,5,8,12,16} for name in species),"opening timeline")
    encounter=encounter_evidence(d,"15",LIVE,sha)
    with (REPORT/"framing.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        writer=csv.writer(stream)
        writer.writerow(["对手","登场第几帧","轮廓边界","像素数","上黑边高度","下黑边高度","轮廓入镜","起伏轮次"])
        writer.writerows([[r[k] for k in ["name","frame","box","pixels","bar_top","bar_bottom","clear","cycle"]] for r in trials])
    return {"flight":flight,"entry":len(trials),"entrySpecies":len(species),"shapes":len(shapes),"points":sum(len(r["extrema"]) for r in shapes),
            "wild":{k:v for k,v in encounter.items() if k!="poses"},
            "wrist":watch["tests"]["wrist"]["frames"],
            "watch":{k:v for k,v in watch.items() if k!="poses"},
            "court":garden_coverage(d,REPORT,sha),
            "garden":int(re.search(r"COAST_COURT_LENS_DONE failures=0 views=(\d+)",court)[1])}

def main(d,batch,formal):
    proof=pack_proof(batch)
    rows=table(LIVE,"build-files")
    stock={Path(r[1]).stem:r[2] for r in rows if r[0]=="scene"}
    studio_stamp=json.loads((LIVE/"studio/audit.json").read_text())
    proof["studio"]=game_catalogue(LIVE/"studio",stock,studio_stamp["evidence"])
    proof["framing"].append(check_framing(LIVE/"studio"))
    proof["stream"]=stream_ledger(LIVE/"studio",ROOT/"dist-preview",rows)
    proof["streamLight"]=stream_light(LIVE,create=True)
    proof["flightModel"]=studio_flight(d)
    from street_album import assemble as street_tour, direct_tour
    proof["streets"]=street_tour(d/"street16",LIVE,REPORT,rows)
    proof["frontages"]=street_tour(d/"corners16",LIVE,REPORT,rows,side=True)
    proof["bookRoute"]=direct_tour(d/"map16",REPORT,proof["stream"])
    from shore_album import assemble as shore_tour
    proof["shore"]=shore_tour(d,LIVE,rows)
    from equipment_album import assemble as gear_tour
    proof["gear"]=gear_tour(d/"fit16b",LIVE,rows)
    from expression_album import assemble as expression_tour
    proof["expressions"]=expression_tour(d/"looks16",LIVE,proof["pck"])
    from garden_responses import assemble as garden_greetings
    proof["greetings"]=garden_greetings(d/"wave16b",LIVE,proof["pck"])
    from upgrade_evidence import assemble as upgrade_check
    proof["upgrade"]=upgrade_check({"source":d/"carrySource17","web":d/"carryWeb17","studio":d/"carryStudio17"},
                                    REPORT,proof["pck"])
    from stream_cast import assemble as stream_models
    proof["streamCast"]=stream_models(d/"cast16",REPORT,proof["stream"])
    proof["daylight"]=daylight_proof(d,batch,proof["pck"])
    proof["imports"]=import_review(d,"15",LIVE,REPORT)
    proof["visits"]=visit_guide()
    stream=log(d/"stream16all","Ran 1 test","Ran 3 tests","pass 24","fail 0","skipped 0","cancelled 0")
    require(len(re.findall(r"^OK$",stream,re.M))==2,"local packaging checks")
    proof["loadTests"]={"python":4,"node":24,"sha256":file_sha(d/"stream16all.log")}
    log(d/"packSynced16",f"PASS {proof['resources']} resources verified in 4 builds")
    text=(d/"back15-progress").read_text()
    require("RESULT 5 of 5 passed" in text,"missing route replay")
    for key in ["blocks","directory","book","juice-gl","rider-gl"]:
        log(d/"back15"/key,"SOURCE_PCK "+proof["pck"],"OFFSCREEN_OK","failures=0")
    proof.update(launch=launch_proof(d),checks=studio_checks(d),firstWalk=first_walk(d),guide=guide_audio(),travel=trips(batch),story=story(d,formal,proof["pck"]),actors=actors(d),
                 battle=moves(d,proof["pck"]),visual=visuals(d,proof["pck"]))
    proof.update(regression=regression(d,REPORT,proof["pck"]),albums=activity_photos(d, REPORT))
    proof["regressionSha256"]=file_sha(REPORT/"regression.csv")
    proof["routeCases"]=table(REPORT,"regression")
    proof["webFiles"]={p.name:file_sha(p) for p in sorted((ROOT/"web").glob("index.*")) if p.is_file()}
    require(len(proof["webFiles"])==9 and proof["webFiles"]["index.pck"]==proof["pck"],"Web release changed")
    proof["media"]=frame_set()
    (REPORT/"verification.json").write_text(json.dumps(proof,ensure_ascii=False,indent=2)+"\n")
    (REPORT/"results.js").write_text("window.coastReport="+json.dumps(proof,ensure_ascii=False,separators=(",",":"))+";\n")
    print("VERIFIED",proof["native"],proof["web"],proof["actors"],proof["resources"],proof["pck"])

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base",type=Path)
    parser.add_argument("--batch",default="verify15")
    parser.add_argument("--formal",default="formal15")
    a=parser.parse_args()
    main(a.base,a.base/a.batch,a.base/a.formal)
