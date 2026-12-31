#!/usr/bin/env python3
"""Join runtime NPC and WebGL checks with references in the existing adventure."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import re
import shutil

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "project"
LOOKS = {"red":"赤红","green":"小绿","chase":"小驱","elaine":"小步"}


def check(condition, message):
    if not condition:
        raise ValueError(message)


def sources(defs):
    where = {k:[] for k in defs}
    for scene in sorted((PROJECT/"scenes").rglob("*.tscn")):
        for key in set(re.findall(r'^trainer_id = "([^"]+)"',scene.read_text(),re.M)):
            if key in defs:
                where[key].append(scene.relative_to(PROJECT).as_posix())
    story=(PROJECT/"scripts/story/story.gd").read_text()
    for key,paths in where.items():
        if not paths and '"'+key+'"' in story:
            paths.append("scripts/story/story.gd")
    return where


def report(captures, log, dest):
    definitions = json.loads((PROJECT/"data/trainers.json").read_text())
    definitions = {k:v for k,v in definitions.items() if not k.startswith("_")}
    table = json.loads((captures/"duels.json").read_text())
    text = log.read_text()
    check("TRAINER CARDS rows=366 models=48 failures=0" in text and "ERROR:" not in text,"unverified NPC output")
    npc = {}
    for line in text.splitlines():
        if not line.startswith("CARD\t"):continue
        _,key,model,title,role,original,local,heading,mesh,ok = line.split("\t")
        check(ok=="true" and key not in npc,"invalid trainer "+key)
        npc[key]=(model,title,role,original,local,heading,mesh)
    check(npc.keys()==definitions.keys()==table.keys() and len(table)==366,"trainer sets differ")
    refs=sources(definitions)
    rows=[]
    for key,definition in definitions.items():
        item=table[key]
        model,title,role,original,local,heading,mesh=npc[key]
        check(re.fullmatch("[a-z0-9_]+",key),key)
        pair=item["pair"]
        check(item["labels"] and len(pair)==2 and title==item["title"],"bad title "+key)
        check(item["party"]==len(definition["party"]),"party "+key)
        check(all(a["framed"] and a["top"]>1 and a["gaze"] for a in pair),"framing or gaze "+key)
        check(pair[0]["face"]=="lets_go_"+item["look"],"hero "+key)
        check(pair[1]["face"]+".glb"==mesh=="lets_go_"+item["cast"]+".glb","rig mismatch "+key)
        check(item["name"]==("Kai" if item["cast"]=="blue" else local),"local name "+key)
        file=captures/(key+".webp")
        photo=file.read_bytes()
        check(photo[:4]==b"RIFF" and photo[8:12]==b"WEBP" and len(photo)>12000,"no image "+key)
        where=refs[key]
        category="剧情" if where and where[0].endswith(".gd") else "场景" if where else "仅配置"
        rows.append(dict(id=key, name=item["name"], role=role, look=LOOKS[item["look"]],
            title=title, original=original, kind=category, source=where, model=model, mesh=mesh,
            party=item["party"], levels=[m[1] for m in definition["party"]],
            quick=item["quick"], marks=[a["top"] for a in pair],
            image="duels/"+file.name,sha256=hashlib.sha256(photo).hexdigest()))
    images=dest/"duels"
    images.mkdir(parents=True,exist_ok=True)
    for r in rows:
        src=captures/(r["id"]+".webp")
        path=dest/r["image"]
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest()!=r["sha256"]:
            shutil.copyfile(src,path)
    with (dest/"trainers.csv").open("w",encoding="utf-8-sig",newline="") as target:
        w=csv.writer(target)
        w.writerow(["配置 ID","对战姓名","身份","原文姓名","身份原文","引用方式","场景或脚本","出战数","队伍等级",
                    "玩家造型","对视","地图模型键","实际骨架文件","玩家顶部留白 px","对手顶部留白 px","WebGL 实拍","SHA256"])
        for r in rows:
            w.writerow([r["id"],r["name"],r["role"],r["original"],r["title"],r["kind"]," | ".join(r["source"]),
                r["party"]," / ".join(map(str,r["levels"])),r["look"],"快速" if r["quick"] else "完整",r["model"],
                r["mesh"],*r["marks"],r["image"],r["sha256"]])
    compact=[{k:v for k,v in row.items() if k!="sha256"} for row in rows]
    (dest/"duels-data.js").write_text("window.aiproDuels="+json.dumps(compact,ensure_ascii=False,separators=(",",":"))+";\n")
    print("DUEL EVIDENCE", len(rows),len(set(r["mesh"] for r in rows)),"rigs",
          {k:sum(a["kind"]==k for a in rows) for k in ["场景","剧情","仅配置"]})


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("captures",type=Path)
    ap.add_argument("log",type=Path)
    ap.add_argument("--output",type=Path,default=ROOT/"docs/coast/live")
    args=ap.parse_args()
    report(args.captures,args.log,args.output)
