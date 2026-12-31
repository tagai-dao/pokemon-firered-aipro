#!/usr/bin/env python3
"""Check the 151 wrist projections against one build and preserve four raw views per model."""
import argparse
import csv
import json
import re
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

from verify_packs import file_sha, require, ROOT

LIVE = ROOT/"docs/coast/live"
TESTS = (("wrist",96,"转身与动作"),("summit",32,"跳跃与歪头"),("gesture",48,"左右歪头与抬耳"))
ANGLES = (0,4,8,12)
SWAY = (44,53,65,78,82,85,87,127,150)
EXTRA = 16*12*4


def read_log(path, roster, sha, frames):
    body = path.with_suffix(".log").read_text(errors="replace")
    require(body.count("SOURCE_PCK "+sha)==1 and "TEMPORARY SCRIPT" not in body, path.name+" source")
    require(f"COAST_LENS_DONE models={len(roster)} frames={len(roster)*frames} clipped=0 failures=0" in body and
            "OFFSCREEN_OK lens" in body and "ERROR:" not in body and "EMPTY " not in body, path.name+" failed")
    series = re.findall(r"^LENS (\d+) (.+?) span ([\d.]+) min ([\d.]+) margin (\d+)$", body, re.M)
    require([(r[0],r[1]) for r in series]==[(r[0],r[2]) for r in roster],path.name+" roster")
    margins = {}
    for n, code, high, low, edge in series:
        require(0<float(low)<=float(high)<1 and int(edge)>0, path.name+" "+code)
        margins[code] = {"min":float(low),"max":float(high),"margin":int(edge)}
    require(f"LENS_MIN_MARGIN {min(r['margin'] for r in margins.values())}\n" in body,path.name+" min")
    samples = json.loads((path/"silhouettes.json").read_text())
    require(samples.keys()==margins.keys() and all(len(v)==frames for v in samples.values()),path.name+" samples")
    return margins


def alpha_bounds(paths):
    """Decode alpha for measurements only. All saved files are byte copies."""
    command = ["ffmpeg","-nostdin","-v","error","-threads","1","-f","image2pipe","-c:v","png","-i","-",
               "-filter_threads","1","-vf","alphaextract","-pix_fmt","gray","-f","rawvideo","-"]
    with tempfile.TemporaryFile() as source, tempfile.TemporaryFile() as masks:
        for path in paths:
            image = path.read_bytes()
            require(image.startswith(b"\x89PNG\r\n\x1a\n") and struct.unpack(">II",image[16:24])==(381,381),
                    f"unexpected projection {path.name}")
            source.write(image)
        source.seek(0)
        subprocess.run(command,stdin=source,stdout=masks,check=True)
        masks.seek(0)
        for path in paths:
            alpha = masks.read(381*381)
            require(len(alpha)==381*381 and alpha.strip(b"\0"),"empty image "+path.name)
            rows = [alpha[i:i+381] for i in range(0,len(alpha),381)]
            left = 381-max(len(r.lstrip(b"\0")) for r in rows)
            right = max(len(r.rstrip(b"\0")) for r in rows)-1
            top = (len(alpha)-len(alpha.lstrip(b"\0")))//381
            bottom = (len(alpha.rstrip(b"\0"))-1)//381
            yield [left,top,right,bottom]
        require(not masks.read(1),"surplus wrist frame")


def copy(source,target):
    digest = file_sha(source)
    shutil.copyfile(source,target)
    require(file_sha(target)==digest,"image changed "+target.name)
    return digest


def build(base,tag,out,sha,compare=None):
    with (LIVE/"motion.csv").open(encoding="utf-8-sig",newline="") as handle:
        roster = list(csv.reader(handle))[1:]
    require([int(r[0]) for r in roster]==list(range(1,152)),"roster order")
    stats = {k:read_log(base/(k+tag),roster,sha,num) for k,num,_ in TESTS}
    narrow = [r for r in roster if int(r[0]) in SWAY]
    sweep = read_log(base/("swing"+tag),narrow,sha,EXTRA)
    sweep_min = min(s["margin"] for s in sweep.values())
    require(len(sweep)==9 and sweep_min>=8,"insufficient room for moving tips")
    folder = out/"wrist"
    folder.mkdir(exist_ok=True,parents=True)
    sources = [base/("wrist"+tag)/f"turn-{n:03d}-{a:02d}.png" for n in range(1,152) for a in ANGLES]
    masks = list(alpha_bounds(sources))
    require(len(masks)==len(sources)==604,"wrist image count")
    poses, proof = [], []
    for n,zh,code,*_ in roster:
        frames = {key:stats[key][code] for key,_,_ in TESTS}
        if code in sweep:
            frames["swing"]=sweep[code]
        edge = min(s["margin"] for s in frames.values())
        views = []
        row = [n,zh,code,edge]
        for k,num,_ in TESTS:
            item = frames[k]
            row.extend([num,item["min"],item["max"],item["margin"]])
        for i,a in enumerate(ANGLES):
            index = (int(n)-1)*4+i
            path = sources[index]
            box = masks[index]
            x,y,r,b = box
            require(min(x,y,380-r,380-b)>=frames["wrist"]["margin"],"independent edge check "+path.name)
            digest = copy(path,folder/path.name)
            views.append(box)
            row.extend([path.name,*box,digest])
        row.extend([EXTRA,sweep[code]["min"],sweep[code]["max"],sweep[code]["margin"]] if code in sweep else [0,"","",""])
        proof.append(row)
        poses.append({"n":int(n),"margin":edge,"tests":frames,"views":views})
    require(len(list(folder.glob("*.png")))==604,"stale wrist frames")
    with (out/"wrist.csv").open("w",encoding="utf-8-sig",newline="") as handle:
        writer = csv.writer(handle)
        labels = ["编号","中文","物种","全组最小留边 px"]
        for _,_,title in TESTS:
            labels.extend([title+k for k in ["帧数","最小占比","最大占比","最小留边 px"]])
        for i in range(4):
            labels.extend([f"视图{i+1}"+k for k in ["文件","左","上","右","下"," SHA256"]])
        labels.extend(["摆动加测"+k for k in ["帧数","最小占比","最大占比","最小留边 px"]])
        writer.writerow(labels)
        writer.writerows(proof)
    data = {"pck":sha,"count":len(poses),"images":len(masks),"frames":sum(q[1] for q in TESTS)*len(poses),
            "min":min(p["margin"] for p in poses),"poses":poses,"size":381,
            "extra":{"frames":len(sweep)*EXTRA,"min":sweep_min,"ids":SWAY,"per":EXTRA},
            "tests":{k:{"frames":num*len(poses),"min":min(r["margin"] for r in stats[k].values())} for k,num,_ in TESTS}}
    if compare:
        prior = (base/"peakBefore.log").read_text()
        require("CLOSE_EDGE 54 15 margin=0" in prior and "TEMPORARY SCRIPT" not in prior,"missing earlier framing")
        pair = [base/"peakBefore/pose-15.png",base/("summit"+tag)/"pose-15.png"]
        bounds = list(alpha_bounds(pair))
        require(bounds[0][1]==0 and bounds[1][1]>0,"jump before / after")
        data["jump"] = [{"box":box,"sha256":copy(path,compare/("wrist-"+key+".png"))}
                        for path,box,key in zip(pair,bounds,["old","new"])]
        prior = (base/"summit13.log").read_text()
        require("CLOSE_EDGE 44 31 margin=0" in prior and "TEMPORARY SCRIPT" not in prior,"missing earlier tilt")
        pair = [base/"summit13/clip044.png",base/("summit"+tag)/"bloom.png"]
        bounds = list(alpha_bounds(pair))
        require(bounds[0][2]==380 and bounds[1][2]<=372,"petal before / after")
        data["bloom"] = [{"box":box,"sha256":copy(path,compare/("bloom-"+key+".png"))}
                         for path,box,key in zip(pair,bounds,["old","new"])]
    (out/"wrist-data.js").write_text("window.wristSurvey="+json.dumps(data,ensure_ascii=False,separators=(",",":"))+";\n")
    print("Wrist",data["count"],"frames",data["frames"],"images",data["images"],"min",data["min"],"sweep",data["extra"])
    return data


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base",type=Path)
    parser.add_argument("tag")
    parser.add_argument("--out",type=Path,default=LIVE)
    parser.add_argument("--web",type=Path,default=ROOT/"web")
    parser.add_argument("--compare",type=Path)
    args = parser.parse_args()
    build(args.base,args.tag,args.out,file_sha(args.web/"index.pck"),args.compare)
