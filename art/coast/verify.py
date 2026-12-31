#!/usr/bin/env python3
"""Run serial, no-save game checks. Use an empty, writable capture directory.
Render in a disposable Chromium headless shell by default. Native window
checks are opt-in only. The WebGL driver is not a Metal regression test.
"""
import argparse
import os
from pathlib import Path
import re
import subprocess
import shutil
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SCENES = {
    # test -> runner, flags, end token, renderer
    "scripts": ("coast_load", "", "COAST_LOAD_DONE", "dummy"),
    "endurance": ("flight_endurance", "", "COAST_ENDURANCE_DONE", "dummy"),
    "gallop": ("mount_stride", "", "Support pairs ", "dummy"),
    "physics": ("regatta_physics", "", "COAST_RACE_PHYSICS_DONE", "dummy"),
    "faces": ("faces", "all", "COAST_FACES_DONE", "default"),
    "arm": ("field_kit", "guide watch menus --coast-avatar=elaine", "COAST_FIELD_DONE", "default"),
    "hands": ("contact", "0 party fast --coast-avatar=green", "COAST_CONTACT_DONE", "default"),
    "interrupt": ("contact", "0 cancel --coast-avatar=chase", "COAST_CONTACT_DONE", "default"),
    "cape": ("cape", "walk stamps photo guide juice moving --coast-cape", "COAST_CAPE_DONE", "default"),
    "wild": ("excursions", "--coast-book all pics", "COAST_TRAILS_DONE", "default"),
    "wild-gl": ("excursions", "--coast-book", "COAST_TRAILS_DONE", "gl_compatibility"),
    "board-ride": ("board_ride", "--coast-book", "COAST_BOARD_RIDE_DONE", "default"),
    "rider": ("rider_album", "", "COAST_SADDLE_DONE", "default"),
    "rider-gl": ("rider_album", "quick", "COAST_SADDLE_DONE", "gl_compatibility"),
    "book": ("book", "--coast-book race", "COAST_BOOK_DONE", "default"),
    "town-map": ("atlas_story", "", "COAST_STORY_MAP_DONE", "default"),
    "town-map-gl": ("atlas_story", "quick en", "COAST_STORY_MAP_DONE", "gl_compatibility"),
    "layout": ("layout", "--coast-book", "COAST_LAYOUT_DONE", "default"),
    "atlas": ("atlas", "--coast-book", "COAST_ATLAS_DONE", "default"),
    "atlas-gl": ("atlas", "--coast-book quick", "COAST_ATLAS_DONE", "gl_compatibility"),
    # Only the native travel book owns a hand-off to the original title and slots.
    # The two Web editions boot directly into the title in launch_check.cjs.
    "title": ("story_title", "--aipro-preview=coast --coast-book --coast-avatar=green", "COAST_TITLE_DONE", "native"),
    "stone": ("quarry", "all", "COAST_QUARRY_DONE", "default"),
    "stone-gl": ("quarry", "viridian saffron_city", "COAST_QUARRY_DONE", "gl_compatibility"),
    "beacon": ("beacon", "", "COAST_BEACON_DONE", "default"),
    "beacon-gl": ("beacon", "", "COAST_BEACON_DONE", "gl_compatibility"),
    "doors": ("door_walk", "observatory qing song bedroom", "COAST_PORTAL_DONE", "default"),
    "rooms": ("door_walk", "onlyrooms observatory qing song bedroom", "COAST_ROOMS_DONE", "default"),
    "story": ("door_walk", "onlyrooms starter", "COAST_STORY_DONE", "default"),
    "blocks": ("blocks", "all", "COAST_BLOCKS_DONE", "default"),
    "cavern": ("cavern", "all", "COAST_CAVERN_DONE", "default"),
    "workshops": ("workshop", "all stairs photos each", "COAST_WORKSHOPS_DONE", "default"),
    "directory": ("directory", "--coast-book --coast-workshops", "COAST_DIRECTORY_DONE", "default"),
    "services": ("services", "all", "COAST_SERVICES_DONE", "default"),
    "pilot": ("pilot", "arcs", "COAST_PILOT_DONE", "default"),
    "juice-gl": ("cape", "juice --coast-avatar=elaine --coast-cape", "COAST_CAPE_DONE", "gl_compatibility"),
    "pilot-gl": ("pilot", "day", "COAST_PILOT_DONE", "gl_compatibility"),
    "wayside": ("wayside", "all leaves twilight", "COAST_WAYSIDE_DONE", "default"),
    "road-doors": ("wayside_walk", "all", "COAST_WAYWALK_DONE", "default"),
    "lagoon": ("lagoon", "", "COAST_LAGOON_DONE", "default"),
    "lagoon-gl": ("lagoon", "", "COAST_LAGOON_DONE", "gl_compatibility"),
    "metro": ("metro", "all gate lanes", "METRO_DONE", "default"),
    "relay": ("relay", "--coast-relay --race-test", "COAST_RELAY_DONE", "default"),
    "relay-gl": ("relay", "--coast-relay --race-test en", "COAST_RELAY_DONE", "gl_compatibility"),
    "garden": ("garden", "--garden-test --sound-test", "COAST_GARDEN_DONE", "default"),
    "garden-gl": ("garden", "--garden-test --sound-test quick en", "COAST_GARDEN_DONE", "gl_compatibility"),
    "garden-lens": ("garden_lens", "all fine both", "COAST_COURT_LENS_DONE", "default"),
    "court": ("garden_court", "", "COAST_COURT_DONE", "default"),
    "views": ("postcards", "all", "COAST_POSTCARD_DONE", "default")
}

def successful_marker(text,token):
    """All runners declare a result, even when the rendering process exits cleanly."""
    if not text.startswith(token) or re.search(r"(?:failures|clipped)=[1-9]|passed[ =]false",text):
        return False
    return (re.search(r"\b(?:failures=0|passed[ =]true)\b",text) is not None or
            text=="COAST_BEACON_DONE 0")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output", type=Path)
    ap.add_argument("cases", nargs="*", help="Default all. Choices include "+", ".join(SCENES))
    ap.add_argument("--engine", default="godot")
    ap.add_argument("--web-source", type=Path, default=ROOT/"web", help="Local Web export under test")
    ap.add_argument("--full-window", action="store_true", help="Opt in to visible native windows instead of background WebGL")
    ap.add_argument("--timeout",type=int,default=520)
    options = ap.parse_args()
    engine = shutil.which(options.engine)
    if not engine:
        ap.error("Godot not found")
    out = options.output.resolve()
    if out.is_relative_to(ROOT / "project"):
        ap.error("Use an output outside the game")
    out.mkdir(exist_ok=True, parents=True)
    cases = options.cases or list(SCENES)
    for case in cases:
        if case not in SCENES:
            ap.error("Unknown check "+case)
        if (out / (case+".log")).exists() or (out/case).exists():
            ap.error("Already exists, choose a new folder for "+case)
    failed = []
    node = shutil.which("node")
    web = options.web_source.resolve()
    quiet = not options.full_window and any(SCENES[c][3] not in ("dummy","native") for c in cases)
    env = os.environ.copy()
    if quiet:
        if not node or not (web/"index.pck").is_file():
            ap.error("Background rendering needs Node and a local Godot Web export (--web-source)")
        env["AIPRO_QA_LIMIT"]=str(max(5,options.timeout-15))
        if sys.platform=="darwin":
            env.setdefault("AIPRO_QA_METAL","1")
        print("Windowless WebGL using",web,flush=True)
    for case in cases:
        script, flags, token, renderer = SCENES[case]
        log = out / (case + ".log")
        cmd = [engine, "--path", str(ROOT/"project"), "--audio-driver","Dummy","--verbose"]
        logic = renderer=="dummy" or (renderer=="native" and not options.full_window)
        if logic:
            cmd += ["--headless"]
            if case in ("gallop","title"):
                cmd += ["--fixed-fps", "30" if case=="gallop" else "24"]
        elif options.full_window:
            cmd += ["--resolution","1280x720","--fixed-fps","24"]
            if renderer not in ("default","native"):
                cmd += ["--rendering-method", renderer]
        if not logic and not options.full_window:
            cmd = [node,str(ROOT/"art/coast/offscreen.cjs"),str(web),str(out/case),
                   script,"24"] + flags.split()
        else:
            cmd += ["--script",str(ROOT/"verification"/(script+".gd")),"--",str(out/case),
                    "--no-analytics","--sound-test"] + flags.split()
        print("Running",case,flush=True)
        try:
            with log.open("x") as f, tempfile.TemporaryDirectory(prefix="coast-check-") as home:
                child = dict(env)
                if logic:
                    child.update(HOME=home,CFFIXED_USER_HOME=home,
                                 XDG_DATA_HOME=home+"/data",XDG_CONFIG_HOME=home+"/config")
                result = subprocess.run(cmd,cwd=ROOT,env=child,stdout=f,stderr=subprocess.STDOUT,timeout=options.timeout)
            txt = log.read_text(errors="replace")
            errors = re.findall(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR|USER ERROR|FATAL):.*|^.*ObjectDB instances (?:were )?leaked.*",txt,re.M)
            marks = [s for s in txt.splitlines() if s.startswith(token)]
            if result.returncode or len(marks)!=1 or not successful_marker(marks[0],token) or errors:
                failed.append(case)
                print("FAIL",case,result.returncode,errors[:4],str(log),flush=True)
            else:
                print(marks[-1],flush=True)
        except subprocess.TimeoutExpired:
            print("TIMEOUT",case,str(log),flush=True)
            failed.append(case)
    print("RESULT",len(cases)-len(failed),"of",len(cases),"passed. Failed",failed)
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
