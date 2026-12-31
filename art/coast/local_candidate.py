"""Keep the checked local Worker fixture small. Rebuild duplicated files offline.
Only acts on the isolated candidate without wrangler.toml, under the local
RC directory. It never edits the server tree, calls a network or deploys.
"""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
from verify_packs import ROOT, file_sha, require

RC=ROOT/"docs/coast/rc"
BASE=Path.home()/"Library/Application Support/FireRed-AIPRO/Release-Candidates"
CANDIDATE=BASE/"v0.2.9-rc5/server"

def replay(mode,web):
    area=CANDIDATE/"static"
    require(area.resolve()==area and (CANDIDATE/"LOCAL-HOLD.txt").is_file() and
            not (CANDIDATE/"wrangler.toml").exists(),"Use only the local isolated copy")
    receipt=json.loads((RC/"worker.json").read_text())
    manifest=CANDIDATE/"build-manifest.mjs"
    require(file_sha(manifest)==receipt["manifest"] and receipt["hold"],"Manifest changed")
    files=json.loads(manifest.read_text().strip().removeprefix("export const builds = ")[:-1])[receipt["version"]]
    original=web/"index.pck"
    require(file_sha(original)==receipt["files"]["index.pck"],"Wrong source PCK")
    if mode=="restore":require(shutil.disk_usage(area).free>3100000000,"Insufficient disk space for duplicate files")
    retained=set()
    def item(name):
        p=area/name.lstrip("/")
        require(p==p.resolve() and p.is_relative_to(area),"unexpected path")
        return p
    for entry in files.values():
        retained.update(item(p["url"]) for p in entry.get("payload",[]))
    for p in retained:
        require(file_sha(p)==p.stem,p.name)
    pending=set()
    total=0
    def compare(p,body):
        nonlocal total
        if p.exists():
            require(p.read_bytes()==body,str(p))
            pending.add(p)
        elif mode=="restore":
            with p.open("xb") as stream:stream.write(body)
            require(p.read_bytes()==body,str(p))
        total+=len(body)
    for entry in files.values():
        for combo in entry.get("bundles",[]):
            target=item(combo["url"])
            if target in retained:continue
            a=combo["first"]
            body=b"".join(item(block["url"]).read_bytes() for block in entry["payload"][a:a+combo["count"]])
            require(hashlib.sha256(body).hexdigest()==target.stem,"bundle mismatch")
            compare(target,body)
    with original.open("rb") as f:
        for part in files["index.pck"]["parts"]:
            target=item(part)
            require(target.name.startswith("index.pck."),"unexpected pack name")
            compare(target,f.read(24*1024*1024))
        require(f.read(1)==b"","incomplete parts")
    if mode=="compact":
        for p in pending:p.unlink()
    print(mode,len(retained),"base blocks,",total,"reproducible bytes")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("mode",choices=("check","compact","restore"))
    p.add_argument("--web",type=Path,default=ROOT/"web")
    args=p.parse_args()
    replay(args.mode,args.web)
