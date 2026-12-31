#!/usr/bin/env python3
"""Read back a local RC. The optional public gate fails closed. No deploy action."""
from pathlib import Path
import argparse
import csv
import json
import runpy

from check_local import check_shared_images
from expression_album import measurements, read_plates, diff
from rc_review import DEST, LIVE, VIEWS, read, meter, REVISED
from release_checks import local_assets, verify_record
from verify import SCENES, successful_marker
from verify_packs import ROOT, Mount, file_sha, require, studio, log_assets

BLOCKS=["真机实测待补","独立外网环境待补","授权记录待核对","生产资源版本尚未切换","未收到本次发布确认"]

def load(path):
    return json.loads(path.read_text())

def table(file):
    with (DEST/file).open(encoding="utf-8-sig",newline="") as stream:
        return list(csv.reader(stream))[1:]

def tree(folder):
    return {p.relative_to(folder).as_posix():file_sha(p) for p in sorted(folder.rglob("*")) if p.is_file()}

def installed(web,preview):
    summary=load(DEST/"builds.json")
    worker=load(DEST/"worker.json")
    digest=file_sha(web/"index.pck")
    require(digest==summary["indexSha256"]==worker["files"]["index.pck"],"PCK signature")
    require(set(tree(web))==set(summary["syncedWeb"]),"Web files")
    full=Mount("Web")
    full.load("full",web/"index.pck")
    require(full.summary()==summary["Web"],"full release inventory")
    streamed,extra=studio(preview,web)
    require(streamed.verify_against(full)|extra==summary["Studio"],"Studio release inventory")
    check_shared_images(load(LIVE.parent/"story/verification.json"),[full,streamed])
    rows,groups=log_assets([full,streamed])
    ledger=table("build-files.csv")
    require(len(ledger)==len(rows)==961 and groups==summary["assets"],"inventory size")
    for row,saved in zip(rows,ledger,strict=True):
        require(row==saved[:5]+saved[-2:],"stale resource "+row[1])
    require(worker["hold"] and len(worker["files"])==487 and len(worker["routes"])==9,"Worker coverage")
    for filename,data in worker["core"].items():
        group="Web mobile" if "-mobile-" in filename else "Web desktop"
        field="boot" if "boot" in filename else "world"
        size=summary["Web"]["bytes"] if filename=="index.pck" else summary[group][field]
        require(data["size"]==size and worker["files"][filename]==data["sha256"],"Worker core "+filename)
    print("Verified 961 resource records across local Web and Studio including 176 scene assets")

def images(remeasure=False):
    people=read("partners")
    require(len(people)==151 and sum(x["fitted"] for x in people)==34,"partner count")
    require({r["n"] for r in people if r["revised"]}==REVISED,"new expression coverage")
    for n,row in enumerate(people,1):
        require(row["distinct"] and row["separation"]>0 and min(row["studio"][:3])>0 and row["studio"][3]==0,"identical poses "+str(n))
        for filename,digest in zip(row["files"][:4],row["studioHashes"],strict=True):
            require(file_sha(DEST/"studio-faces"/filename)==digest,"Studio "+filename)
        require(n==row["n"] and row["blink"] and row["greet"] and not row["reset"] and
                row["lift"]>1 and row["drift"]<=.0001 and len(row["hashes"])==6,"partner "+str(n))
        for filename,digest in zip(row["files"],row["hashes"],strict=True):
            require(file_sha(DEST/"partners"/filename)==digest,filename)
    if remeasure:
        for row,frames in read_plates(DEST/"studio-faces",people):
            m=measurements(frames)
            require([m["blink"]["pixels"],m["greet"]["pixels"],diff(frames[1],frames[2],frames[1])["pixels"],m["reset"]]==row["studio"],row["name"])
        for row,frames in read_plates(DEST/"partners",people):
            m=measurements(frames)
            require(diff(frames[1],frames[2],frames[1])["pixels"]==row["separation"],row["name"])
            require(m["reset"]==row["reset"] and m["peak"]==row["peak"] and m["blink"]["pixels"]==row["blink"]
                    and m["greet"]["pixels"]==row["greet"] and (frames[1]!=frames[2])==row["distinct"],row["name"])
    tiers=table("automatic.csv")
    require(len(tiers)==428 and len({r[2] for r in tiers})==214,"mesh switching coverage")
    for row in tiers:
        mask={"低":"001100010","高":"011110010"}[row[4]]
        require(row[5:]==["近景" if i=="1" else "基础" for i in mask],row[0]+" camera transition")
    views=read("lighting")
    require(len(views)==51 and [r["id"] for r in views if r["main"]]==VIEWS,"camera set")
    for row in views:
        k=row["id"]
        paths=[p/(k+".webp") for p in (LIVE/"frames",LIVE/"web/frames")]
        paths.extend(DEST/"daylight"/(k+"-"+label+".webp") for label in ("web","studio"))
        previous=[DEST/"rc4"/(k+"-"+label+".webp") for label in ("web","studio")]
        require(list(map(file_sha,previous))==row["priorHashes"],"RC4 "+k)
        if remeasure:require(list(map(meter,previous))==row["prior"],k+" RC4 daylight")
        require(row["gap"]<.06 and row["hashes"]==list(map(file_sha,paths)),k)
        if remeasure:require(row["luma"]==list(map(meter,paths)),k)
        if row["main"]:
            native,previous,*current=row["luma"]
            require(max(abs(v-native) for v in current)<min(5,abs(previous-native)),k+" daylight")
    for i in [0,1]:
        delta=[abs(r["luma"][i+2]-r["luma"][0]) for r in views]
        old=[abs(r["prior"][i]-r["luma"][0]) for r in views]
        require(sum(delta)<sum(old) and max(delta)<max(old),"daylight regression")
        for row,error in zip(views,delta,strict=True):
            require(error<2.0,("Web","Studio")[i]+" daylight outlier "+row["id"])
    print("Checked 1510 partner frames and 51 matched views on both builds")

def evidence():
    from interaction_checks import check as check_interactions
    check_interactions(load(DEST/"interactions.json"))
    from png_uids import check as check_pngs
    check_pngs(load(DEST/"png-uids.json"))
    sha=load(DEST/"builds.json")["indexSha256"]
    ids={Path(r[1]).stem for r in table("build-files.csv") if r[0]=="scene"}
    models=read("sites")
    require(len(models)==176 and {row["id"] for row in models}==ids,"site catalogue")
    for label,fingerprint in [("web",sha),("studio",file_sha(ROOT/"dist-preview/index.html"))]:
        audit=load(DEST/(label+"-audit.json"))
        require(audit.get("pck",audit.get("studioEntry"))==fingerprint and not audit["missing"] and not audit["failed"],label)
        require(len(ids)==176 and set(audit["evidence"])==ids,label+" sites")
        for row in models:
            require(row[label]==audit["evidence"][row["id"]]["pixels"],"in-game evidence "+row["id"])
        for k,meta in audit["evidence"].items():
            require(meta["pixels"]>0 and meta["visible"]!=meta["hidden"],k)
            for state,suffix in [("visible",""),("hidden","-hidden")]:
                require(file_sha(DEST/label/(k+suffix+".webp"))==meta[state],label+" "+k)
    tests=table("regression.csv")
    framing=load(DEST/"framing.json")
    require(len(framing)==151 and {m["id"] for m in framing.values()}==set(range(1,152)),"garden coverage")
    for name,m in framing.items():
        require(m["count"]==16 and not m["edge_hits"] and len(m["boxes"])==32,name+" camera angles")
        for x,y,w,h in m["boxes"]:
            require(x>=1 and y>=1 and w>=7 and h>=7 and x+w<384 and y+h<216,name+" camera margin")
    require(len(tests)==len(SCENES) and set(t[0] for t in tests)==set(SCENES),"travel tests")
    for name,script,marker,digest,_ in tests:
        require(script==SCENES[name][0] and successful_marker(marker,SCENES[name][2]) and
                digest==file_sha(ROOT/"verification"/(script+".gd")),name)
    story=table("formal.csv")
    require(len(story)==15,"story coverage")
    for title,script,flags,result,digest,log in story:
        require(file_sha(ROOT/"verification"/script)==digest and result and log,title)
    data=load(DEST/"sessions.json")
    for mode,key in (("Web","web"),("Studio","dist-preview")):
        restore=data["restore"][mode]
        require([x["badges"] for x in restore]==[0,3,8] and all(x["drift"]==0 for x in restore),mode)
        phase=data["reload"][mode]
        require(phase["older"]["record"]==phase["newer"]["record"] and phase["sameOrigin"] and
                phase["newer"]["html"]==file_sha(ROOT/key/"index.html"),mode+" upgrade")
    for case in ["touch","surf","flight","duel","desk","daywalk","coast"]:
        item=data["launch"][case]
        require(item["arrived"] and item["entrySha256"]==file_sha(ROOT/("dist-preview" if item["studio"] else "web")/"index.html"),case)
        if case in ["touch","surf","flight","duel"]:require(item["mobile"],case+" mobile")
    require(data["launch"]["touch"]["touch"],"touch input")
    print("Checked both model audits,",len(story),"story tests,",len(tests),"travel tests and local save migrations")

def check(remeasure=False):
    receipt=load(DEST/"receipt.json")
    require(receipt["status"]=="HOLD" and receipt["blocks"]==BLOCKS,"release gate")
    for name,digest in receipt["proof"].items():
        require(file_sha(DEST/name)==digest,"changed report "+name)
    for name,digest in receipt["sources"].items():
        require(file_sha(ROOT/name)==digest,"changed input "+name)
    require(tree(ROOT/"web")==receipt["web"],"Web files changed")
    directory=load(ROOT/"tagclawgame.json")["nativeRelease"]["directory"]
    for name in [directory,"dist","dist-preview"]:
        require(tree(ROOT/name)==receipt["studio"],"Studio files changed "+name)
    require(runpy.run_path(str(ROOT/"server/local-preview.py"))["is_streamed_build_fresh"](),"Studio rebuild needed")
    installed(ROOT/"web",ROOT/"dist-preview")
    images(remeasure)
    evidence()
    verify_record(DEST/"offline.json",local_assets())
    print("LOCAL CHECKS PASSED. PUBLIC RELEASE HOLD")
    for block in BLOCKS:print("•",block)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--remeasure",action="store_true")
    parser.add_argument("--gate",action="store_true",help="Return 2 if public release remains blocked")
    options=parser.parse_args()
    check(options.remeasure)
    if options.gate:raise SystemExit(2)
