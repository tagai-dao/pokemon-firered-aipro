#!/usr/bin/env python3
"""Read back the Studio actor loader with real stream mounts and reversible pixels.

Run in an isolated inspection stage. This is additional evidence of the loading
and automatic mesh path, separate from the actual field and battle photographs.
"""
from __future__ import annotations
import argparse
from collections import Counter
import csv
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from verify_packs import ROOT, file_sha, require

HERE=Path(__file__).resolve().parent
LIVE=ROOT/"docs/coast/live"
STUDIO=ROOT/"dist-preview"
GDSCRIPT=ROOT/"verification/stream_cast.gd"
PARTNERS={25:"pikachu",133:"partner_eevee"}
EXTRAS={"collector_articuno":("急冻鸟 · 典藏","Articuno","fossil"),
        "collector_pikachu":("皮卡丘 · 典藏","Pikachu","tea")}
HEADER=["编号","人物或伙伴","分类","加载参数","款式","实际模型","Studio 分包","首次调用前尚未挂载",
        "拉远、靠近、再拉远","参与精化的网格数","可逆变化像素","实拍","隐藏","源模型 SHA256",
        "实拍 SHA256","隐藏 SHA256","最小留边"]


def csv_rows(file):
    with file.open(encoding="utf-8-sig",newline="") as f:
        return list(csv.reader(f))[1:]


def roster():
    """Follow the game's two dedicated partner paths instead of unused numeric aliases."""
    inventory=csv_rows(LIVE/"build-files.csv")
    parts={r[1]:r for r in inventory if r[0] in ("species","actor")}
    close={Path(r[1]).stem:r for r in inventory if r[0]=="detail"}
    roles={r[0]:r[2] for r in csv_rows(LIVE/"characters.csv") if r[1]=="人物"}
    targets={}
    for num,cn,actor,*rest in csv_rows(LIVE/"motion.csv"):
        code=PARTNERS.get(int(num),num)
        targets[code]=(cn,"伙伴",actor,"")
    for key,cn in roles.items():
        targets[key]=(cn,"人物","lets_go_"+key,"")
    for key,(cn,actor,variant) in EXTRAS.items():
        targets[key]=(cn,"典藏",actor,variant)
    require(len(targets)==223 and len(close)==214 and len(roles)==70 and len(parts)==225,"Actor roster")
    require(targets.keys()-close.keys()==set(EXTRAS)|set("92 109 110 131 132 149 150".split()),"Rig groups")
    result={}
    for k,(title,group,tag,edition) in targets.items():
        require(re.fullmatch("[a-z0-9_]+",k),"Unexpected actor ID")
        path="assets/aipro_3d/"+("kanto/" if k.isdecimal() else "lets_go_")+k+".glb"
        row=parts[path]
        if k in close:
            require(row[-2]==close[k][-2],"Mesh data in separate download "+k)
        result[k]=dict(id=k,title=title,group=group,tag=tag,edition=edition,path=path,sha256=row[2],pack=row[-2],
                       tiers="010" if k in close else "000")
    require(set(parts)-{s["path"] for s in result.values()}=={f"assets/aipro_3d/kanto/{i}.glb" for i in PARTNERS},
            "Unexpected unused asset")
    return result


def batches():
    stock=roster()
    roles=[key for key,item in stock.items() if item["group"]!="伙伴"]
    return {"west":"dex=1-75","east":"dex=76-151","people":"roles="+",".join(roles)}


def run(out,cases):
    jobs=batches()
    out.mkdir(parents=True,exist_ok=True)
    for label in cases or list(jobs):
        require(label in jobs,"Unrecognised roster group")
        dst=out/label
        logfile=dst.with_suffix(".log")
        require(not dst.exists() and not logfile.exists(),"Use an empty test directory")
        print("Checking",label,flush=True)
        env=dict(os.environ,AIPRO_QA_LIMIT="2000")
        env.setdefault("AIPRO_QA_METAL","1" if os.sys.platform=="darwin" else "0")
        with logfile.open("x") as f:
            process=subprocess.run(["node",HERE/"offscreen.cjs",STUDIO,dst,"stream_cast","15",jobs[label]],
                                   cwd=ROOT,env=env,stdout=f,stderr=subprocess.STDOUT,timeout=2050)
        require(process.returncode==0,"See "+str(logfile))
        print("Passed",label,flush=True)


def check(data,report,stream,*,create=False):
    targets=roster()
    require(data["entry"]==stream["entry"]==file_sha(STUDIO/"index.html") and
            data["test"]==file_sha(GDSCRIPT) and data["boot"]==stream["boot"],"Studio actor build")
    require({item["case"] for item in data["batches"]}==set(batches()),"Incomplete cast batches")
    keys=set()
    for item in data["batches"]:
        require(item["case"] in batches() and item["options"]==batches()[item["case"]],"Actor launch options")
        keys.update(item["mounts"])
    records=data["models"]
    require([r["id"] for r in records]==list(targets),"Missing actor or wrong order")
    rows=[HEADER]
    unique=set()
    for record in records:
        key=record["id"]
        expected=targets[key]
        require(all(record[dim]==v for dim,v in expected.items()),"Source or mesh mismatch "+key)
        if record["pack"] not in {"world","boot"}:require(record["pack"] in keys,"Absent mount "+key)
        require((record["bindings"]>0)==(record["tiers"]=="010") and record["meshes"]>0 and record["changed"]>100,
                "Visibility or binding "+key)
        a,b,c,d=record["box"]
        require(0<=a<=c<360 and 0<=b<=d<360 and record["changed"]<=(c-a+1)*(d-b+1)
                and min(a,b,359-c,359-d)==record["margin"]>=5,key+" mask")
        paths=[]
        for suffix,digest in zip(["","-hidden"],record["hashes"],strict=True):
            filename="stream-actors/"+key+suffix+".webp"
            require(file_sha(report/filename)==digest,key+" cast frame")
            paths.append(filename)
        require(record["hashes"][0]!=record["hashes"][1],"Blank image "+key)
        unique.add(record["hashes"][0])
        rows.append([key,record["title"],record["group"],record["tag"],record["edition"],record["path"],record["pack"],
                     "是" if record["cold"] else "否","基础 / 近景 / 基础" if record["tiers"]=="010" else "原有模型",
                     record["bindings"],record["changed"],*paths,record["sha256"],*record["hashes"],record["margin"]])
    require(len(unique)==len(records),"Duplicate actor previews")
    stats=dict(groups=dict(Counter(item["group"] for item in records)),total=len(records),
               high=sum(r["tiers"]=="010" for r in records),cold=sum(r["cold"] for r in records),
               minimum=min(r["changed"] for r in records),edge=min(r["margin"] for r in records))
    table=report/"stream-actors.csv"
    if create:
        with table.open("w",encoding="utf-8-sig",newline="") as f:
            csv.writer(f).writerows(rows)
        data["csv"]=file_sha(table)
        data["stats"]=stats
    require(csv_rows(table)==[[str(x) for x in line] for line in rows[1:]] and
            data["csv"]==file_sha(table) and data["stats"]==stats,"Actor check table")
    return stats


def assemble(folder,report,stream):
    dst=report/"stream-actors"
    dst.mkdir(exist_ok=True)
    entry=stream["entry"]
    inventory=roster()
    seen={}
    batch=[]
    for code,options in batches().items():
        test=folder/code
        transcript=test.with_suffix(".log")
        log=transcript.read_text()
        require(all(token in log for token in ["SOURCE_STUDIO "+entry,"SOURCE_PCK "+stream["boot"],
                "STUDIO_BOOT_VERIFIED","STUDIO_WORLD_MOUNTED","OFFSCREEN_OK stream_cast","failures=0"]) and
                not re.search(r"^(?:ERROR:|FAIL |SHADER ERROR|SCRIPT ERROR|USER ERROR|TEMPORARY SCRIPT )",log,re.M),
                "Unverified cast run "+code)
        keys=set(re.findall(r"^STUDIO_MOUNT ([-a-zA-Z0-9_]+)$",log,re.M))
        rows=json.loads((test/"cast.json").read_text())
        require(len(rows)=={"west":75,"east":76,"people":72}[code] and
                f"STUDIO_CAST {len(rows)} errors=0" in log,code+" count")
        for key,row in rows.items():
            expect=inventory[key]
            pack=expect["pack"]
            require(key not in seen and row["path"]==expect["path"] and row["name"]==expect["tag"]
                    and row["edition"]==expect["edition"] and row["tiers"]==expect["tiers"],key+" identity")
            require((pack in {"world","boot"} and not row["pack"] and not row["cold"]) or
                    (pack==row["pack"] and pack in keys),key+" live mount")
            require(f"STUDIO_RIG {key} {row['tiers']} {row['photo']['changed']} wait={row['frames']} " in log,
                    key+" streamed model")
            hashes=[]
            for suffix in ("","-hidden"):
                picture=test/(key+suffix+".webp")
                output=dst/picture.name
                digest=file_sha(picture)
                if not output.is_file() or file_sha(output)!=digest:
                    shutil.copyfile(picture,output)
                hashes.append(digest)
            seen[key]=dict(**expect,hashes=hashes,**row["photo"],cold=row["cold"],
                           bindings=row["bindings"],meshes=row["meshes"])
        batch.append(dict(case=code,options=options,log=file_sha(transcript),mounts=sorted(keys)))
    require(seen.keys()==inventory.keys(),"Missing streamed models")
    data=dict(entry=entry,boot=stream["boot"],test=file_sha(GDSCRIPT),batches=batch,models=[seen[k] for k in inventory])
    check(data,report,stream,create=True)
    return data


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out",type=Path)
    parser.add_argument("cases",nargs="*")
    args=parser.parse_args()
    run(args.out.resolve(),args.cases)
