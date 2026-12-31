"""Verify optional close views alongside, and separately from, the play cameras."""
from pathlib import Path
import csv
import json
import re
import shutil

from verify_packs import ROOT, require, file_sha, manifest

TARGETS={"atlas_junk":"town_map","saddle_land":"Arcanine","saddle_sea":"Lapras","saddle_sky":"Dragonite"}


def check(snapshot,live,rows,*,write=False):
    folder=live/"studio"
    web=ROOT/"dist-preview"
    catalog=json.loads((folder/"catalog.js").read_text().split("=",1)[1].strip().removesuffix(";"))
    normal={record["id"]:record for record in catalog}
    require(snapshot["build"]==file_sha(web/"index.html") and snapshot["views"].keys()==TARGETS.keys(),
            "Close-ups refer to another Studio release")
    factory={Path(r[1]).stem:r for r in rows if r[0]=="scene"}
    lines=[["文件","模型","场景","检查视角","实际游玩像素","近景像素","画面范围","镜头位置","模型源 SHA256",
            "原图","隐藏后","原图 SHA256","隐藏后 SHA256"]]
    for key,place in TARGETS.items():
        sample=snapshot["views"][key]
        base=normal[key]
        origin=base["view"]
        row=factory[key]
        require(sample["place"]==place==origin["place"] and sample["kind"]=="inspection" and
                sample["site"]==origin["site"] and not base.get("detail"),"Unexpected site "+key)
        require(row[-2]=="world" and row[2]==base["sha256"]==sample["sha256"] and
                origin["src"]==sample["src"] and sample["src"].split("::")[0]=="res://"+row[1] and
                sample["drawables"]==origin["drawables"]>0,"Unmatched mounted node "+key)
        x,y,r,b=sample["bounds"]
        w,h=sample["width"],sample["height"]
        require(0<=x<=r<w and 0<=y<=b<h and w>=640 and h>=420 and
                max(1300,origin["pixels"])<sample["pixels"]<=(r-x+1)*(b-y+1),"Small hardware view "+key)
        names=["gear/"+key+"-detail"+tail+".webp" for tail in ("","-hidden")]
        stamps=[file_sha(folder/n) for n in names]
        require(stamps==sample["files"] and stamps[0]!=stamps[1],"Gear frame mismatch "+key)
        lines.append([key+".glb",base["name"],sample["site"],"临时检查机位",origin["pixels"],sample["pixels"],
                      sample["bounds"],sample["eye"],base["sha256"],*names,*stamps])
    csv_path=folder/"gear.csv"
    js_path=folder/"gear.js"
    source="window.coastGear="+json.dumps(snapshot["views"],ensure_ascii=False,separators=(",",":"))+";\n"
    if write:
        js_path.write_text(source)
        with csv_path.open("w",encoding="utf-8-sig",newline="") as f:
            csv.writer(f).writerows(lines)
        snapshot["csv"]=file_sha(csv_path)
    with csv_path.open(encoding="utf-8-sig",newline="") as f:
        require(file_sha(csv_path)==snapshot["csv"] and js_path.read_text()==source and
                list(csv.reader(f))==[[str(v) for v in row] for row in lines],"Gear metadata")
    return len(lines)-1


def assemble(group,live,rows):
    from scene_audit import mounted_sites
    folder=live/"studio"
    catalog=json.loads((folder/"catalog.js").read_text().split("=",1)[1].strip().removesuffix(";"))
    normal={record["id"]:record for record in catalog}
    log_path=group.with_suffix(".log")
    log=log_path.read_text()
    build=re.search(r"^SOURCE_STUDIO ([a-f0-9]{64})$",log,re.M)
    require(build and "OFFSCREEN_OK equipment_views " in log and
            "COMPLETE visible=4 captured=4 failures=0" in log and
            not re.search(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR:|FAIL |TEMPORARY SCRIPT )",log,re.M),"Gear inspection")
    data=json.loads((group/"evidence.json").read_text())["rendered"]
    require(data.keys()==TARGETS.keys(),"Equipment coverage")
    mounted=mounted_sites(log,{k:[v] for k,v in data.items()},manifest(ROOT/"dist-preview"))
    receipt=dict(views=data,build=build[1],mounts=mounted,log=file_sha(log_path))
    (folder/"gear").mkdir(exist_ok=True)
    for key,view in data.items():
        require(f"HARDWARE {key} place={view['place']} changed={view['pixels']} bounds=" in log,
                "No matching printout for "+key)
        view.update(site=normal[key]["view"]["site"],sha256=normal[key]["sha256"],files=[])
        for suffix in ("","-hidden"):
            src=group/(key+suffix+".webp")
            dest=folder/"gear"/(key+"-detail"+suffix+".webp")
            fingerprint=file_sha(src)
            if not dest.exists() or file_sha(dest)!=fingerprint:shutil.copyfile(src,dest)
            view["files"].append(fingerprint)
    check(receipt,live,rows,write=True)
    return receipt
