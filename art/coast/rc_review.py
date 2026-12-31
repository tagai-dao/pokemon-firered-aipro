"""Compile offline RC evidence from the real in-game cameras."""
import argparse
import ast
import csv
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
from expression_album import read_plates, measurements, table, POSES, frame_name, diff
from light_readings import read_views, read_pixels
from verify_packs import ROOT, require, file_sha

DEST=ROOT/"docs/coast/rc"
LIVE=DEST.parent/"live"
VIEWS=["beachpea_0","islet_glow","chalk_0","chalk_2","harbour_beacon","pilot_station"]
MARKS=ROOT/"project/scripts/coast/face_marks.gd"
REVISED={50,89,94,99,102,128,129,134,135,136,149,150}

def save(file,title,rows):
    with (DEST/file).open("w",encoding="utf-8-sig",newline="") as out:
        w=csv.writer(out)
        w.writerow(title.split())
        w.writerows(rows)

def publish(name,rows):
    (DEST/(name+".js")).write_text("window."+name+"="+json.dumps(rows,ensure_ascii=False,separators=(",",":"))+";\n")

def read(name):
    return json.loads((DEST/(name+".js")).read_text().split("=",1)[1].strip().rstrip(";"))

def verify_run(folder,marker,pck):
    log=folder.with_suffix(".log").read_text()
    require(log.startswith("SOURCE_PCK "+pck+"\n") and "TEMPORARY SCRIPT" not in log
            and marker in log and "OFFSCREEN_OK" in log and "ERROR:" not in log,folder.name)
    return log

def partners(survey,garden,pck):
    verify_run(survey,"EXPRESSIONS_DONE subjects=151 control=151 failures=0",pck)
    log=verify_run(garden,"GARDEN_RESPONSE_DONE count=151 gestures=0 tight=0 errors=0",pck)
    data=json.loads((survey/"expressions.json").read_text())
    jumps=json.loads((garden/"garden-responses.json").read_text())
    require(len(data)==len(jumps)==151,"Missing partner")
    rows=[]
    gallery=DEST/"partners"
    gallery.mkdir(exist_ok=True)
    new={int(n) for n in re.findall(r"^\s*(\d+): \[",MARKS.read_text(),re.M)}
    require(len(new)==34,"Expected 34 fitted models")
    for (n,zh,name),(row,frames),jump in zip(table(LIVE),read_plates(survey,data),jumps):
        require(n==row["n"]==jump["n"] and name==row["name"]==jump["name"] and row["actor"],name)
        require(log.splitlines().count("BOOK OK V "+str(n))==4,name+" selector")
        require(jump["sounds"]==jump["bursts"]==2 and jump["height"]>.04 and jump["rest"]<=.0001,name)
        stats=measurements(frames)
        require(stats["blink"]["pixels"] and stats["greet"]["pixels"] and not stats["reset"],name+" response")
        files=[survey/frame_name(row,mode) for mode in POSES]
        files+=[garden/f"wave-{n:03d}-{key}.webp" for key in ("start","jump")]
        for f in files:shutil.copyfile(f,gallery/f.name)
        separation=diff(frames[1],frames[2],frames[1])["pixels"]
        require(separation>0,name+" identical expression")
        rows.append(dict(n=n,zh=zh,name=name,fitted=n in new,revised=n in REVISED,separation=separation,blink=stats["blink"]["pixels"],
                         greet=stats["greet"]["pixels"],peak=stats["peak"],reset=stats["reset"],
                         distinct=frames[1]!=frames[2],drift=jump["rest"],lift=round(jump["pixels"],2),
                         files=[p.name for p in files],hashes=[file_sha(p) for p in files]))
    publish("partners",rows)
    save("partners.csv","编号 中文 物种 上轮新增定位 眨眼或等效动作变化像素 回应变化像素 复原残差像素 复原最大通道差之和 跃起像素 归位偏移 本轮更新 动作与回应差异像素",
         [[r[k] for k in "n zh name fitted blink greet reset peak lift drift revised separation".split()] for r in rows])
    print(len(rows),"partners, identical blink/response PNGs",[r["n"] for r in rows if not r["distinct"]])

def studio_faces(survey,build):
    log=verify_run(survey,"EXPRESSIONS_DONE subjects=151 control=151 failures=0",manifest_boot(survey,build))
    require("STUDIO_WORLD_MOUNTED" in log,"Studio did not mount world")
    records=json.loads((survey/"expressions.json").read_text())
    people=read("partners")
    gallery=DEST/"studio-faces"
    gallery.mkdir(exist_ok=True)
    for person,(row,frames) in zip(people,read_plates(survey,records),strict=True):
        require(person['n']==row['n'] and person["name"]==row["name"],"Studio subject")
        m=measurements(frames)
        scores=[m["blink"]["pixels"],m["greet"]["pixels"],diff(frames[1],frames[2],frames[1])["pixels"],m["reset"]]
        require(min(scores[:3])>0 and scores[3]==0,"Studio expression "+row["name"])
        files=[survey/frame_name(row,index) for index in POSES]
        for path in files:shutil.copyfile(path,gallery/path.name)
        person["studio"]=scores
        person["studioHashes"]=list(map(file_sha,files))
    publish("partners",people)
    save("expression-check.csv","编号 中文 本轮更新 Web动作 Web回应 Web动作与回应差异 Web复原残差 Studio动作 Studio回应 Studio动作与回应差异 Studio复原残差",
        [[p["n"],p["zh"],p["revised"],p["blink"],p["greet"],p["separation"],p["reset"],*p["studio"]] for p in people])
    print("Independent Studio wrist checks",len(people))

def manifest_boot(survey,build):
    log=survey.with_suffix(".log").read_text()
    require("SOURCE_STUDIO "+file_sha(build/"index.html") in log,"Wrong Studio entry")
    require("STUDIO_BOOT_VERIFIED" in log,"Unknown Studio boot")
    return re.search(r"(?m)^SOURCE_PCK ([a-f0-9]{64})$",log)[1]

def meter(path):
    rgb=subprocess.check_output(["ffmpeg","-v","error","-nostdin","-threads","1","-i",str(path),
                                 "-pix_fmt","rgb24","-f","rawvideo","-"])
    return read_pixels(rgb)[0]

def daylight(web,studio):
    baseline=DEST/"rc4"
    with (baseline/"lighting.csv").open(encoding="utf-8-sig") as f:
        last={row["编号"]:[float(row["候选Web"]),float(row["候选Studio"])] for row in csv.DictReader(f)}
    previous=read_views(LIVE/"web")
    names={r["id"]:r["name"] for r in json.loads((LIVE/"web/catalog.js").read_text().split("=",1)[1].strip().rstrip(";"))}
    folders=[web,studio]
    for folder in folders:require((folder/"evidence.json").exists(),"Missing field photographs")
    cams=[json.loads((f/"evidence.json").read_text())["rendered"] for f in folders]
    rows=[]
    photos=DEST/"daylight"
    photos.mkdir(exist_ok=True)
    with (LIVE/"daylight.csv").open(encoding="utf-8-sig") as stream:
        for town,k,_,native,_,prior,*rest in list(csv.reader(stream))[1:]:
            old=previous[k]
            gaps=[]
            for cam in cams:
                v=cam[k]
                require(v["place"]==old["place"] and v["kind"]=="game" and v["pixels"]>0,k)
                require(all(abs(v["pose"][i]-old["pose"][i])<.001 for i in ("yaw","pitch","zoom")),k+" angles")
                gaps.append(math.dist(ast.literal_eval(v["eye"]),ast.literal_eval(old["eye"])))
            require(max(gaps)<.06,k+" displacement")
            sources=[p/(k+".webp") for p in [LIVE/"frames",LIVE/"web/frames",web,studio]]
            levels=list(map(meter,sources))
            require(abs(levels[0]-float(native))<.05 and abs(levels[1]-float(prior))<.05,k+" reference")
            for label,path in zip(["web","studio"],sources[2:]):shutil.copyfile(path,photos/(k+"-"+label+".webp"))
            before=[baseline/f"{k}-{label}.webp" for label in ("web","studio")]
            require(list(map(meter,before))==last[k],k+" RC4 reference")
            rows.append(dict(id=k,town=town,name=names[k],main=k in VIEWS,luma=levels,prior=last[k],priorHashes=list(map(file_sha,before)),gap=round(max(gaps),6),
                             hashes=list(map(file_sha,sources))))
    require(len(rows)==51 and sum(r['main'] for r in rows)==6,"Coverage")
    rows.sort(key=lambda r:VIEWS.index(r["id"]) if r["main"] else 6)
    publish("lighting",rows)
    save("lighting.csv","区域 物件 编号 重点 本机参考 RC4-Web RC4-Studio 候选Web 候选Studio 最大机位距离 RC4-Web绝对差 RC4-Studio绝对差 Web绝对差 Studio绝对差",
         [[r["town"],r["name"],r["id"],r["main"],r["luma"][0],*r["prior"],*r["luma"][2:],r["gap"],
           *[round(abs(v-r["luma"][0]),3) for v in r["prior"]+r["luma"][2:]]] for r in rows])
    for group in [rows[:6],rows]:
        print(len(group),"cameras")
        for i in [1,2,3]:
            errors=[abs(r['luma'][0]-r['luma'][i]) for r in group]
            print(i,round(sum(errors)/len(group),3),round(max(errors),3))

if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("kind",choices=["partners","daylight"])
    cli.add_argument("first",type=Path)
    cli.add_argument("second",type=Path)
    args=cli.parse_args()
    if args.kind=="partners":partners(args.first,args.second,json.loads((DEST/"builds.json").read_text())["indexSha256"])
    else:daylight(args.first,args.second)
