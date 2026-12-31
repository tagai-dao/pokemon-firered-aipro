#!/usr/bin/env python3
"""Join a release's complete Kanto encounter survey with the character gallery."""
import argparse
import csv
import json
from pathlib import Path
import shutil
from verify_packs import file_sha, require, ROOT

LIVE=ROOT/"docs/coast/live"

def sample(folder,sha):
    body=folder.with_suffix(".log").read_text(errors="replace")
    require("SOURCE_PCK "+sha in body and "TEMPORARY SCRIPT" not in body, "wrong release "+folder.name)
    require("OFFSCREEN_OK opening_frames" in body and "failures=0" in body and "issues=0" in body and
            "safe=false" not in body and "ERROR:" not in body, "failed opening "+folder.name)
    found=json.loads((folder/"opening.json").read_text())
    for item in found:
        x,y,r,b=item["box"]
        w,h=item["width"],item["height"]
        item["margin"]=round(min(x,y-item["bar_top"],w-1-r,h-1-item["bar_bottom"]-b),3)
        require((w,h)==(1280,720) and item["clear"] and item["margin"]>4 and item["pixels"]>=95,
                f"{item['name']} unsafe at {item['frame']}")
    return found

def build(base,tag,out,sha):
    with (LIVE/"motion.csv").open(encoding="utf-8-sig",newline="") as handle:
        rows=list(csv.reader(handle))[1:]
    require(len(rows)==151,"roster")
    results={}
    for n in [1,31,61,91,121]:
        folder=base/f"kanto{tag}-{n}"
        for record in sample(folder,sha):
            code=record["name"]
            if code not in results:results[code]=(folder,{})
            parent,frames=results[code]
            require(folder==parent and record["frame"] not in frames,"duplicate trial "+code)
            frames[record["frame"]]=record
    require(len(results)==151,"incomplete encounter survey")
    poses=[]
    proof=[]
    sources=[]
    for n,zh,code,*_ in rows:
        folder,frames=results[code]
        require(sorted(frames)==[1,2,5], "expected frames 1, 2, 5 for "+code)
        source=folder/(code.replace("'","_")+"-01.webp")
        digest=file_sha(source)
        key=f"{int(n):03d}"
        sources.append((source,key+".webp",digest))
        poses.append({"n":int(n),"zh":zh,"name":code,"pixels":frames[1]["pixels"],"bounds":frames[1]["box"],
                      "margin":min(r["margin"] for r in frames.values()),"sha256":digest})
        for index,frame in frames.items():
            proof.append([n,zh,code,index,*frame["box"],frame["pixels"],round(frame["bar_top"],3),
                          round(frame["bar_bottom"],3),frame["margin"],digest if index==1 else ""])
    require(len(poses)==151 and len({p["sha256"] for p in poses})==151 and len(proof)==453,"incomplete images")
    folder=out/"openings"
    folder.mkdir(exist_ok=True,parents=True)
    for source,name,digest in sources:
        shutil.copyfile(source,folder/name)
        require(file_sha(folder/name)==digest,"image changed "+name)
    require(len(list(folder.glob("*.webp")))==151,"stale images")
    with (out/"openings.csv").open("w",encoding="utf-8-sig",newline="") as handle:
        writer=csv.writer(handle)
        writer.writerow(["编号","中文","物种","登场帧","左","上","右","下","主体像素","上黑边","下黑边","最小留边","首帧 SHA256"])
        writer.writerows(proof)
    bundle={"pck":sha,"count":len(poses),"frames":len(proof),"min":min(p["margin"] for p in poses),"poses":poses}
    (out/"opening-data.js").write_text("window.encounters="+json.dumps(bundle,ensure_ascii=False,separators=(",",":"))+";\n")
    print("Encounters",len(poses),"frames",len(proof),"minimum margin",bundle["min"])
    return bundle

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base",type=Path)
    parser.add_argument("tag")
    parser.add_argument("--out",type=Path,default=LIVE)
    parser.add_argument("--web",type=Path,default=ROOT/"web")
    args=parser.parse_args()
    build(args.base,args.tag,args.out,file_sha(args.web/"index.pck"))
