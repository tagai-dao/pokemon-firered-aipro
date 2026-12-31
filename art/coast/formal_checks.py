#!/usr/bin/env python3
"""Reproduce or check the formal game's isolated, headless story tests.

No play window, mouse, keyboard, browser account, or player save is used.
The companion and actor checks here inspect 3D node state. Visible-pixel
checks belong to the separate WebGL and native capture passes.
"""
import argparse
import csv
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from verify_packs import ROOT, file_sha, require

# key, label, script arguments, success line fragment
STORY = [
    ("night_prologue", "夜间序章与次日卧室", "", "NIGHT PROLOGUE model=true sprite=false player_fallback=false zone=bedroom"),
    ("story_continuity", "研究所到 3 号道路", "models route3 green", "STORY ACCEPTANCE full=true visual=true"),
    ("moon_to_cerulean", "月见山到第八枚徽章", "models finale", "MOON VISUAL "),
    ("badge_league_chain", "八徽章、冠军奖励与读档", "", "PASS champion restore 2 without duplicate payout or title"),
    ("league_story_072", "联盟终段与名人堂", "", "LEAGUE STORY 0.7.2 passed"),
    ("interior_rooms", "室内场景加载", "", "ROOMS 334 loaded; 0 failed"),
    ("trainer_cards", "训练家开场映射", "", "TRAINER CARDS rows=366 models=48 failures=0"),
    ("battle_pause", "对战暂停与返回", "", "BATTLE PAUSE passed"),
    ("fighter_sightline", "对战视线", "", "SIGHT passed"),
    ("cover_camera", "建筑遮挡、阴影与碰撞", "", "Cover camera and model overlay checks passed"),
    ("companion_motion", "同行、转身与停止", "", "PASS walk, run, reverse and stop"),
    ("impact_motion", "三种帧率下的命中反馈", "", "IMPACT 120 failed=false"),
    ("victory_switches", "冠军之路机关读档", "", "PASS Victory Road reload"),
    ("coast_regions", "建筑分组与地块", "", "FACADE PLAN 59 plots, 10 shared groups"),
    ("rescue_cleanup", "群体战败退场", "", "SWARM lose grouped=true gone=true")
]

def inspect(out, tests=STORY):
    rows=[]
    for case,title,flags,success in tests:
        log=out/(case+".log")
        text=log.read_text(errors="replace")
        errors=r"^(?:ERROR:|SCRIPT ERROR|SHADER ERROR|FAIL |FATAL|Error calling method |.*ObjectDB instances .*leaked|.*in use at exit)"
        require("Godot Engine v" in text and not re.search(errors,text,re.M),case+" engine failure")
        matches=[line for line in text.splitlines() if line.startswith(success)]
        require(len(matches)==1 and "/Users/" not in matches[0] and "/tmp/" not in matches[0],case+" incomplete")
        if case=="story_continuity":
            require("STORY ZONE route_3" in text and "0 fallback contexts" in text,case)
        if case=="moon_to_cerulean":
            require("MOON BEAT earth_badge" in text and "MOON BEAT silph_finale_won" in text and
                    re.search(r"MOON VISUAL [1-9]\d* frames, 0 sprite fallback frames",text),case)
        if case=="league_story_072":
            require("sprite fallback=0; Hall of Fame=1" in text,case)
        if case=="impact_motion":
            require(all(f"IMPACT {rate} failed=false" in text for rate in (30,60,120)),case)
        filename=case+".gd"
        rows.append([title,filename,flags,matches[0],file_sha(ROOT/"verification"/filename),file_sha(log)])
    return rows

def write_report(out, target, tests=STORY):
    rows=inspect(out,tests)
    with target.open("w",encoding="utf-8-sig",newline="") as stream:
        writer=csv.writer(stream)
        writer.writerow(["检查内容","测试脚本","附加参数","通过记录","脚本 SHA256","日志 SHA256"])
        writer.writerows(rows)
    return {"checks":len(rows),"sha256":file_sha(target)}

def run(out, tests, engine):
    require(Path(engine).is_file(),"Godot executable not found")
    out.mkdir(parents=True,exist_ok=True)
    require(not any(out.iterdir()),"choose a fresh test directory")
    for test in tests:
        case,_,flags,_=test
        print("Checking",case,flush=True)
        with tempfile.TemporaryDirectory(prefix="aipro-story-") as profile:
            env=dict(os.environ,HOME=profile,CFFIXED_USER_HOME=profile,TMPDIR=profile,
                     XDG_DATA_HOME=str(Path(profile)/"Data"),XDG_CONFIG_HOME=str(Path(profile)/"Settings"))
            command=[engine,"--headless","--fixed-fps","60","--audio-driver","Dummy","--path",str(ROOT/"project")]
            if case=="cover_camera":
                command+=["--quit-after","2300"]
            command+=["--script",str(ROOT/"verification"/(case+".gd")),"--","--no-analytics","--sound-test",*flags.split()]
            with (out/(case+".log")).open("x") as output:
                subprocess.run(command,cwd=ROOT,env=env,stdout=output,stderr=subprocess.STDOUT,timeout=1800,check=True)
        inspect(out,[test])
    print(write_report(out,out/"formal.csv",tests))

if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output",type=Path)
    ap.add_argument("cases",nargs="*",help="Optional scenario names, e.g. night_prologue cover_camera")
    ap.add_argument("--engine",default=shutil.which("godot") or "")
    args=ap.parse_args()
    tests=[test for test in STORY if not args.cases or test[0] in args.cases]
    if args.cases and len(tests)!=len(args.cases):ap.error("Unknown or repeated case")
    run(args.output.resolve(),tests,args.engine)
