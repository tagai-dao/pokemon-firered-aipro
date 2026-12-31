#!/usr/bin/env python3
"""Check automatic mesh changes on both settings using the real rig callback.

The two bit strings are observations after each stable camera state. Keep
these checks separate from actual GPU screenshots and geometry comparisons.
"""
import argparse
import csv
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from verify_packs import ROOT, require, file_sha

SCRIPT=ROOT/"verification/automatic_detail.gd"
LIVE=ROOT/"docs/coast/live"
STEPS=["远景 7%","中距 19%","近景 30%","稍退 22%","再退 12%","远景 9%","背向 30%","转回 32%","远景 9%"]
EXPECTED={"low":"001100010","high":"011110010"}

def run(folder,engine):
    require(engine and Path(engine).is_file(),"Godot executable required")
    folder=folder.resolve()
    require(not folder.is_relative_to(ROOT/"project") and not folder.exists(),"use a new test folder")
    folder.mkdir(parents=True)
    log=folder.with_suffix(".log")
    with tempfile.TemporaryDirectory(prefix="aipro-detail-") as home,log.open("x") as output:
        env=dict(os.environ,HOME=home,CFFIXED_USER_HOME=home,XDG_CONFIG_HOME=home+"/settings",XDG_DATA_HOME=home+"/data")
        cmd=[engine,"--headless","--audio-driver","Dummy","--fixed-fps","24","--path",str(ROOT/"project"),
             "--script",str(SCRIPT),"--",str(folder),"quick","--no-analytics","--sound-test"]
        subprocess.run(cmd,env=env,stdout=output,stderr=subprocess.STDOUT,check=True,timeout=900)
    return report(folder,folder/"automatic.csv")

def report(folder,out):
    body=folder.with_suffix(".log").read_text(errors="replace")
    require("COMPLETE actors=214 / 214 failures=0" in body and not re.search(
        r"^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|FAIL |.*leaked at exit|.*in use at exit)",body,re.M),"automatic detail log")
    items=json.loads((folder/"detail.json").read_text())
    index={r["file"]:r for r in items}
    with (LIVE/"characters.csv").open(encoding="utf-8-sig",newline="") as f:
        portraits=list(csv.reader(f))[1:]
    require(len(index)==len(items)==len(portraits)==214,"detail roster")
    rows=[]
    for face in portraits:
        row=index["res://"+face[5]]
        require(row["source"]=="res://"+face[3] and int(face[8])==row["triangles"] and
                row["parts"]>0 and int(face[9])>0 and row["triangles"]==int(face[7])*4,"wrong rig "+face[2])
        for mode,states in EXPECTED.items():
            require(row[mode]==states,"unexpected detail switches "+face[2])
            sequence=["近景" if x=="1" else "基础" for x in states]
            rows.append([face[2],face[1],face[5],row["parts"],"高" if mode=="high" else "低",*sequence])
    with out.open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.writer(f)
        writer.writerow(["名称","类型","近景文件","网格数","画质",*STEPS])
        writer.writerows(rows)
    return {"actors":len(items),"steps":len(rows)*len(STEPS),"settings":len(EXPECTED),
            "script":file_sha(SCRIPT),"table":file_sha(out),"log":file_sha(folder.with_suffix(".log"))}

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder",type=Path)
    parser.add_argument("--engine",default=shutil.which("godot"))
    args=parser.parse_args()
    print(run(args.folder,args.engine))
