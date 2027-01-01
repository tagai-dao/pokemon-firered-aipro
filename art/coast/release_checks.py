#!/usr/bin/env python3
"""Local-only preflight. Never deploy, create login sessions, or read a real profile.

Run from the game root. The server suite uses local doubles. Each native
case gets an isolated temporary profile. SQLite migration testing uses an
in-memory database with synthetic data and cannot attest to a live D1.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import tempfile

from verify_packs import ROOT, file_sha, require

SERVER=ROOT/"server"
CASES={
    "local_pair":"PAIR trades=2 inputs=120 snapshots=80 failures=0",
    "cloud_saves_test":"RESULT: PASS (0 failure(s))",
    "cloud_conflict":"Cloud third-slot discovery, resume, queue retry, conflicts and local recovery: true",
    "save_roundtrip":"ROUNDTRIP failures=0",
}

def run(cmd,folder):
    env=os.environ.copy()
    home=str(folder.resolve())
    env.update(HOME=home,CFFIXED_USER_HOME=home,TMPDIR=home+"/",XDG_DATA_HOME=home+"/data",
               XDG_CONFIG_HOME=home+"/config",XDG_CACHE_HOME=home+"/cache")
    result=subprocess.run(cmd,cwd=ROOT,env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                          timeout=360,text=True,errors="replace")
    if result.returncode:
        print("\n".join(line[:150] for line in result.stdout.splitlines() if
              line.startswith(("ERROR","SCRIPT ERROR","FAILED","FAIL","not ok")))[:1200])
        raise RuntimeError("Local test failed "+cmd[0]+" "+cmd[-1])
    return result.stdout

def run_save(key):
    with tempfile.TemporaryDirectory(prefix="aipro-restore-") as folder:
        path=ROOT/"verification"/(key+".gd")
        text=run(["godot","--headless","--audio-driver","Dummy","--path",str(ROOT/"project"),
                  "--script",str(path),"--","--no-analytics"],Path(folder))
        errors=[line[:180] for line in text.splitlines() if re.search(
            r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR|USER ERROR|FATAL):|^FAIL|ObjectDB instances .*leaked|in use at exit",
            line)]
        require(CASES[key] in text and not errors,"Unexpected result in "+key+"\n"+"\n".join(errors[:6]))
        print(key,CASES[key],flush=True)
        return {"fixture":file_sha(path),"marker":CASES[key]}

def server_tests():
    with tempfile.TemporaryDirectory(prefix="aipro-offline-") as folder:
        base=Path(folder)
        guard=base/"offline.cjs"
        guard.write_text("""'use strict';
const deny=()=>{ throw Error('Network disabled in local tests'); };
require('node:net').Socket.prototype.connect=deny;
globalThis.fetch=async()=>deny();
""")
        files=sorted(SERVER.glob("*.test.mjs"))
        text=run(["node","--require",str(guard),"--test","--test-concurrency=1","--test-reporter=tap",
                  *[str(p) for p in files]],base)
        counts={k:int(n) for k,n in re.findall(r"^# (tests|pass|fail|skipped|cancelled|todo) (\d+)$",text,re.M)}
        require(counts["tests"]==counts["pass"]>0 and
                all(counts[k]==0 for k in ("fail","skipped","cancelled","todo")),"Server test failures")
        print("Offline Node tests",counts["pass"],"in",len(files),"files",flush=True)
        return counts

def migrations():
    files=sorted((SERVER/"migrations").glob("*.sql"))
    require([int(p.stem.split("_")[0]) for p in files]==list(range(1,len(files)+1)),"migration order")
    db=sqlite3.connect(":memory:")
    try:
        db.execute("PRAGMA foreign_keys=ON")
        seed=[(f"local-{name}",slot,1,json.dumps({"scene":"synthetic","marker":name+str(slot)}))
              for name in ("a","b") for slot in range(3)]
        for i,file in enumerate(files):
            db.executescript(file.read_text())
            if i==0:
                db.executemany("INSERT INTO saves (player,slot,revision,snapshot) VALUES (?,?,?,?)",seed)
        cols="player,slot,revision,snapshot"
        require(db.execute("SELECT "+cols+" FROM saves ORDER BY player,slot").fetchall()==seed,"save upgrade")
        db.execute("UPDATE saves SET revision=2, snapshot=? WHERE player=? AND slot=?",('{"step":"test"}',"local-a",2))
        require(db.execute("SELECT "+cols+" FROM previous_saves").fetchall()==[seed[2]],"history trigger")
        require(db.execute("SELECT "+cols+" FROM saves WHERE revision=1 ORDER BY player,slot").fetchall()==seed[:2]+seed[3:],
                "other slots changed")
        require(db.execute("PRAGMA integrity_check").fetchall()==[("ok",)] and
                not db.execute("PRAGMA foreign_key_check").fetchall(),"SQLite integrity")
        count=db.execute("SELECT count(*) FROM sqlite_schema WHERE type='table'").fetchone()[0]
        print("SQLite migrations",len(files),"tables",count,"preserved slots",len(seed),"history OK",flush=True)
        return {"files":len(files),"tables":count,"preserved":len(seed),"history":True}
    finally:
        db.close()

def local_assets():
    """A byte-count mismatch rules out a match. Equal counts never prove one."""
    import tomllib
    manifest=SERVER/"build-manifest.mjs"
    config=SERVER/"wrangler.toml"
    tag=tomllib.loads(config.read_text())["vars"]["ASSET_PREFIX"]
    manifest_text=manifest.read_text().strip()
    require(manifest_text.startswith("export const builds = ") and manifest_text.endswith(";"),"manifest format")
    releases=json.loads(manifest_text.removeprefix("export const builds = ")[:-1])
    packages=releases.get(tag,{})
    digest=file_sha(ROOT/"web/index.pck")
    from local_sync import REPORT as current
    reports=[json.loads(path.read_text()) for path in
             (current,ROOT/"docs/coast/local-sync/builds.json",ROOT/"docs/coast/rc/builds.json",
              ROOT/"docs/coast/live/builds.json") if path.is_file()]
    report=next((r for r in reports if r["indexSha256"]==digest),None)
    require(report is not None,"unexpected Web build")
    studio=json.loads((ROOT/"tagclawgame.json").read_text())["nativeRelease"]["directory"]
    require((ROOT/studio/"streaming-report.json").is_file(),"local Studio version")
    checks={}
    for filename,key,field in [
        ("index.pck","Web","bytes"),
        ("index-boot.pck","Web desktop","boot"),
        ("index-world.pck","Web desktop","world"),
        ("index-mobile-boot.pck","Web mobile","boot"),
        ("index-mobile-world.pck","Web mobile","world")]:
        known=packages.get(filename,{}).get("size")
        # A local single-pack build has no matching Worker desktop/mobile
        # split release. Never use the Studio stream as a substitute.
        local=None if report.get("scope")=="local-only" and key!="Web" else report[key][field]
        checks[filename]={"manifestBytes":known,"localBytes":local,"different":local is None or known!=local}
    version=re.search(r'^config/version="([^"]+)"',(ROOT/"project/project.godot").read_text(),re.M)[1]
    print("Worker manifest on disk",tag,"Studio",studio,"Godot",version,flush=True)
    changed=[k for k,v in checks.items() if v["different"]]
    print("Different sizes or absent",changed,"(not a live-site check)",flush=True)
    return {"prefix":tag,"manifest":file_sha(manifest),"config":file_sha(config),"web":report["indexSha256"],
            "studio":studio,"project":version,"sizes":checks,"mismatches":len(changed)}

def source_digest():
    # No environment or private config. Include the same files when rechecking.
    sources=[*SERVER.glob("*.mjs"),*(SERVER/"migrations").glob("*.sql"),
             *(SERVER/"public").glob("*.js"),*(ROOT/"project/scripts").rglob("*.gd"),
             ROOT/"verification/compact.gd", ROOT/"verification/cloud_conflict_case.gd",
             *(ROOT/"verification"/(case+".gd") for case in CASES)]
    h=hashlib.sha256()
    for p in sorted(set(sources)):
        h.update(f"{p.relative_to(ROOT)} {file_sha(p)}\n".encode())
    return h.hexdigest()

def verify_record(path,assets):
    record=json.loads(path.read_text())
    require(record["assets"]==assets and record["checks"]["source"]==source_digest() and
            record["checks"]["script"]==file_sha(Path(__file__)),"Recorded files changed since release checks")
    require(record["sqlite"]==migrations() and set(record["saves"])==set(CASES),"Migrations or save cases")
    for case,expected in CASES.items():
        row=record["saves"][case]
        require(row["fixture"]==file_sha(ROOT/"verification"/(case+".gd")) and row["marker"]==expected,case)
    counts=record["node"]
    require(counts["pass"]==counts["tests"]>0 and all(counts[k]==0 for k in
            ("fail","skipped","cancelled","todo")),"Incomplete Node tests")
    print("Verified offline receipt",counts["pass"],"server tests,",len(CASES),"save checks.")
    return record

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    outputs=parser.add_mutually_exclusive_group()
    outputs.add_argument("--record",type=Path,help="Optional local JSON file, no account, paths or raw logs")
    outputs.add_argument("--verify",type=Path,help="Verify a saved receipt against current files, no game launch")
    args=parser.parse_args()
    assets=local_assets()
    if args.verify:
        record=verify_record(args.verify,assets)
    else:
        stamp=source_digest()
        record={"assets":assets,"sqlite":migrations(),"node":server_tests(),
                "saves":{case:run_save(case) for case in CASES}}
        require(stamp==source_digest(),"Project changed while running release checks")
        record["checks"]={"source":stamp,"script":file_sha(Path(__file__))}
        if args.record:
            args.record.write_text(json.dumps(record,indent=2,ensure_ascii=False)+"\n")
    print("Local exercise complete. No live service tested or changed.")
    if record["assets"]["mismatches"]:
        print("HOLD. The configured Worker manifest cannot identify these local packs.")
    else:
        print("Check release hashes and staging separately. Size alone cannot qualify a release.")

if __name__=="__main__":
    main()
