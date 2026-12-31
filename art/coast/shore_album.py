"""Check two coastal objects from a walkable pier and street landing."""
from pathlib import Path
import ast
import csv
import json
import re
import shutil

from verify_packs import ROOT, require, file_sha, manifest

ZONES={"chalk_1":("cerulean_city","华蓝市 · 洞口对岸"),"pilot_station":("vermilion_city","枯叶港 · 定潮楼码头")}
PROVIDERS={"studio":"shore16","web":"shoreWeb15"}


def check(snapshot,live,rows,*,write=False):
    data=snapshot["views"]
    stamps={"studio":file_sha(ROOT/"dist-preview/index.html"),
            "web":json.loads((live/"builds.json").read_text())["indexSha256"]}
    require(snapshot["builds"]==stamps and set(data)==set(stamps),"Shoreline builds")
    stock={Path(row[1]).stem:row for row in rows if row[0]=="scene"}
    lines=[["构建","地点","图录文件","模型源 SHA256","人物落脚点","地面高度","镜头位置","显隐变化像素",
            "画面范围","显示图","隐藏图","显示图 SHA256","隐藏图 SHA256"]]
    for build in PROVIDERS:
        samples=data[build]
        require(samples.keys()==ZONES.keys(),"Missing dry landing")
        for key,(place,site) in ZONES.items():
            detail=samples[key]
            pose=detail["pose"]
            signed=stock[key]
            require(detail["site"]==site and detail["place"]==pose["zone"]==place and
                    detail["kind"]=="game" and pose["period"]=="midday" and detail["drawables"]>0,
                    "Shoreline scene "+key)
            require(detail["src"].split("::")[0]=="res://"+signed[1] and signed[-2]=="world" and
                    detail["sha256"]==signed[2] and "zone-"+place in snapshot["mounts"],"Shoreline source "+key)
            actor=ast.literal_eval(pose["actor"])
            require(pose["supported"] is True and abs(pose["ground"])<.23 and
                    len(actor)==3 and abs(actor[1]-pose["ground"])<.14,key+" is not on land")
            x,y,r,b=detail["bounds"]
            require(detail["width"]==1280 and detail["height"]==720 and 0<=x<=r<1280 and 0<=y<=b<720 and
                    68<detail["pixels"]<=(1+r-x)*(1+b-y),key+" shore framing")
            names=[f"shore/{build}-{key}{tail}.webp" for tail in ("","-hidden")]
            hashes=[file_sha(live/n) for n in names]
            require(hashes==detail["files"] and hashes[0]!=hashes[1],"Shoreline captures "+key)
            lines.append([build,site,key+".glb",signed[2],pose["actor"],pose["ground"],detail["eye"],
                          detail["pixels"],detail["bounds"],*names,*hashes])
    target=live/"shore.csv"
    index=live/"shore.js"
    js="window.coastShore="+json.dumps(data,separators=(",",":"),ensure_ascii=False)+";\n"
    if write:
        index.write_text(js)
        with target.open("w",encoding="utf-8-sig",newline="") as f:
            csv.writer(f).writerows(lines)
        snapshot["csv"]=file_sha(target)
    with target.open(encoding="utf-8-sig",newline="") as f:
        require(list(csv.reader(f))==[[str(v) for v in row] for row in lines] and
                file_sha(target)==snapshot["csv"] and index.read_text()==js,"Shoreline browser data")
    return len(lines)-1


def assemble(base,live,rows):
    from scene_audit import mounted_sites
    (live/"shore").mkdir(exist_ok=True)
    stock={Path(row[1]).stem:row[2] for row in rows if row[0]=="scene"}
    data={"views":{},"builds":{},"logs":{}}
    for name,group in PROVIDERS.items():
        source=base/group
        logfile=source.with_suffix(".log")
        log=logfile.read_text()
        match=re.search(r"^SOURCE_"+("STUDIO" if name=="studio" else "PCK")+r" ([0-9a-f]{64})$",log,re.M)
        require(match and "OFFSCREEN_OK shore_path " in log and "failures=0" in log and
                not re.search(r"^(?:ERROR:|SHADER ERROR|SCRIPT ERROR|FAIL |TEMPORARY SCRIPT)",log,re.M),"Shoreline "+name)
        data["builds"][name]=match[1]
        data["logs"][name]=file_sha(logfile)
        samples=json.loads((source/"evidence.json").read_text())["rendered"]
        require(ZONES.keys()==samples.keys(),name+" shoreline checks")
        if name=="studio":
            data["mounts"]=mounted_sites(log,{k:[v] for k,v in samples.items()},manifest(ROOT/"dist-preview"))
        for key,sample in samples.items():
            pose=sample["pose"]
            require(f"LANDING {key} supported=true actor={pose['actor']} pixels={sample['pixels']}" in log,
                    "Launch ground check "+key)
            sample.update(site=ZONES[key][1],sha256=stock[key],files=[])
            for tail in ("","-hidden"):
                src=source/(key+tail+".webp")
                dest=live/"shore"/(name+"-"+src.name)
                if not dest.is_file() or file_sha(src)!=file_sha(dest):shutil.copyfile(src,dest)
                sample["files"].append(file_sha(src))
        data["views"][name]=samples
    check(data,live,rows,write=True)
    return data
