#!/usr/bin/env python3
"""Check the 176 scene models against one Web or Studio release without a GUI.

The output goes to a new folder, never the Web build. --reuse skips earlier
successful cases only if the original PCK, runner and tests still match.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from time import monotonic

from evidence import metadata, inspection, ASSETS
from offscreen import sources
from verify_packs import ROOT, file_sha, require, manifest
from studio_overlay import fixture

HERE=Path(__file__).resolve().parent
JOBS=[
    ("return","curtain",20,"garden race map closet pause"),
    ("harbour","live_activities",18,"harbour wrist rides returns mounts"),
    ("dress","style_story",20,"portraits"),
    ("gear","kit_views",20,"hd visual travel proof"),
    ("coast","natural_routes",21,"hd loft coast all_wings race ocean"),
    ("relay","live_pass",18,"race"),
    ("walk","player_views",18,"towns coast roads"),
    ("enter","player_views",18,"rooms shops"),
    ("streets","live_world",18,"towns coast roads"),
    ("rooms","live_world",18,"rooms shops"),
    ("angles","angle_review",18,"towns coast"),
    ("approach","field_visit",20,"hd"),
]

# The other Web passes only take secondary angles or check menu transitions.
STUDIO_CASES=("harbour","walk","enter","dress","gear","coast","relay","approach")


def mounted_sites(lines, data, packs):
    require("STUDIO_WORLD_MOUNTED" in lines and "STUDIO_BOOT_VERIFIED" in lines and
            "STREAM_TARGETS 176" in lines, "Missing streamed entry or inventory")
    keys=set(re.findall(r"^STUDIO_MOUNT ([-a-zA-Z0-9_]+)$",lines,re.M))
    require(keys, "No regions mounted")
    # A prefetched chunk does not prove a successful Godot resource pack mount.
    families=json.loads((ROOT/"server/coast-regions.json").read_text())
    for subject, samples in data.items():
        family=subject.split("_")[0]
        if family not in families:
            continue
        for photo in samples:
            town=photo["place"]
            zone, kit="zone-"+town, "kit-coast-"+family
            require(town in families[family] and kit in packs[zone].get("requires",[]) and
                    {zone,kit}<=keys, f"{subject} outside a confirmed kit mount in {town}")
    return sorted(k for k in keys if k in packs)


def run(web,out,reuse,timeout):
    studio=(web/"streaming-report.json").is_file() and not (web/"index.pck").exists()
    primary=web/("index.html" if studio else "index.pck")
    require(web.is_dir() and primary.is_file(), "Expected a complete local Web or Studio export")
    jobs=JOBS
    runners=[HERE/"offscreen.py",HERE/"offscreen.cjs"]
    if studio:
        packs=manifest(web)
        jobs=sorted([j for j in JOBS if j[0] in STUDIO_CASES],key=lambda j:STUDIO_CASES.index(j[0]))
        runners.extend([HERE/"studio_overlay.py",web/"game-loader.js",web/"index.js",
                        web/"mobile-pack.js",web/"pako-inflate.js",web/"native-studio.js"])
    require(not any(out.is_relative_to(p) for p in (web,ROOT/'project')), "Use a separate QA folder")
    out.mkdir(parents=True,exist_ok=True)
    require(reuse or not any(out.iterdir()), "Use a new folder, or --reuse after a partial run")
    reference=file_sha(primary)
    source_tag="SOURCE_STUDIO " if studio else "SOURCE_PCK "
    print(primary.name,reference,flush=True)
    env=os.environ.copy()
    env["AIPRO_QA_LIMIT"]=str(timeout)
    env.setdefault("AIPRO_QA_METAL","1" if sys.platform=="darwin" else "0")
    inputs=[]
    failed=[]
    results={}
    for name,script,rate,options in jobs:
        folder=out/name
        log=out/(name+".log")
        # Include inherited scripts, landmarks, and capture code in the identity.
        fingerprint=hashlib.sha256(json.dumps([reference,script,rate,options]).encode())
        for f in runners:
            fingerprint.update(f.read_bytes())
        files=fixture(script) if studio else sources(script)
        for key,content in sorted(files.items()):
            fingerprint.update(key.encode()+b"\0"+content)
        condition="CASE "+fingerprint.hexdigest()
        if log.exists() or folder.exists():
            require(reuse and log.exists() and folder.is_dir() and log.read_text().splitlines()[0]==condition,
                    f"Wrong or incomplete result at {folder}. Use a new QA folder.")
        else:
            print("Running",name,script,options,flush=True)
            cmd=["node",str(HERE/"offscreen.cjs"),str(web),str(folder),script,str(rate),*options.split()]
            start=monotonic()
            with log.open('x') as f:
                print(condition,file=f,flush=True)
                status=subprocess.run(cmd,cwd=ROOT,env=env,stdout=f,stderr=subprocess.STDOUT).returncode
            print(name,"status",status,round(monotonic()-start,1),"s",flush=True)
            if status:
                failed.append(name)
                continue
        lines=log.read_text()
        if (source_tag+reference not in lines or "OFFSCREEN_OK "+script+" " not in lines
            or "TEMPORARY SCRIPT " in lines or not re.search(r"^COMPLETE .*failures=0$",lines,re.M)
            or re.search(r"^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|FAIL )",lines,re.M)):
            failed.append(name)
            continue
        stats={"script":script,"options":options,"fps":rate,"log":file_sha(log),"case":fingerprint.hexdigest()}
        if (folder/"evidence.json").is_file():
            inputs.append(folder)
            data=metadata([folder])
            stats["inGame"]=sum(v[0]["kind"]=="game" for v in data.values())
            stats["inspection"]=len(data)-stats["inGame"]
            if studio:
                stats["mounted"]=mounted_sites(lines,data,packs)
                stats["originalBoot"]=re.search(r"(?m)^SOURCE_PCK ([a-f0-9]{64})$",lines)[1]
        results[name]=stats
        print("Passed",name,stats.get("inGame",0),"in game",stats.get("inspection",0),"inspection",flush=True)
    entries=metadata(inputs)
    required={f.stem for f in ASSETS.glob("*.glb")}
    require(len(required)==176,"Check the source inventory")
    winners={}
    for key,samples in entries.items():
        natural=[r for r in samples if r["kind"]=="game"]
        if natural:
            shot=max(natural,key=lambda row:row["pixels"])
            filename=Path(shot["reference"])
            winners[key]={"case":filename.parent.name,"pixels":shot["pixels"],
                          "visible":file_sha(filename.with_suffix(".webp")),
                          "hidden":file_sha(filename.with_name(key+"-hidden.webp"))}
            detail=inspection(samples,shot)
            if detail:
                alt=Path(detail["reference"])
                winners[key]["inspection"]={
                    "case":alt.parent.name, "pixels":detail["pixels"],
                    "visible":file_sha(alt.with_suffix(".webp")),
                    "hidden":file_sha(alt.with_name(key+"-hidden.webp"))}
    missing=sorted(required-set(winners))
    ledger={("studioEntry" if studio else "pck"):reference,"checks":results,"missing":missing,"failed":failed,"evidence":winners}
    (out/"audit.json").write_text(json.dumps(ledger,indent=2,ensure_ascii=False)+"\n")
    print("CAMERAS",len(winners),"/ 176, missing",missing,"failed",failed)
    require(not missing and not failed,"Unverified assets or failed checks")
    require(file_sha(primary)==reference, "Export changed during the audit")
    flag="--studio" if studio else "--web"
    subprocess.run([sys.executable,str(HERE/"evidence.py"),flag,"--out",str(out/"gallery"),*map(str,inputs)],check=True)

if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("web",type=Path)
    cli.add_argument("out",type=Path)
    cli.add_argument("--reuse",action="store_true")
    cli.add_argument("--timeout",type=int,default=2400,help="Seconds per case")
    args=cli.parse_args()
    run(args.web.resolve(),args.out.resolve(),args.reuse,args.timeout)
