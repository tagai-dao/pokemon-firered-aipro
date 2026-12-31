"""Validate the read-only browser storage rehearsals against the installed editions."""
import argparse
import json
from pathlib import Path
import re
import shutil

from verify_packs import ROOT, require, file_sha

SCRIPT=Path(__file__).with_name("reload_check.cjs")
GALLERY=ROOT/"docs/coast/browser-update"
SHOTS=("previous-slots","previous-pallet","current-slots","current-pallet")

def check(folder,release):
    results=json.loads((folder/"records.json").read_text())
    require(set(results)=={"web","studio"},"Missing browser edition")
    project=(ROOT/"project/project.godot").read_text()
    savedir=re.search(r'^config/custom_user_dir_name="([^"]+)"',project,re.M)[1]
    for edition,proof in results.items():
        old,new=proof["older"],proof["newer"]
        studio=edition=="studio"
        build=ROOT/("dist-preview" if studio else "web")
        pack=file_sha(build/"streaming-report.json") if studio else release["pck"]
        require(proof["edition"]==edition and proof["source"]==file_sha(SCRIPT) and proof["sameOrigin"] is True
                and proof["network"]=="loopback" and proof["cache"]=="no-store"
                and proof["storage"]=="IndexedDB /userfs","Browser test settings")
        require(old["html"]!=new["html"]==file_sha(build/"index.html") and
                old["pack"]!=new["pack"]==pack,"Reloaded build "+edition)
        if not studio:
            require(old["pack"]==release["upgrade"]["source"],"Different older Web pack")
        require(not old["existing"] and new["existing"] and old["arrived"] and new["arrived"] and
                min(old["requests"],new["requests"])>=(26 if studio else 4),"First and second launch")
        record=old["record"]
        require(record==new["record"] and record["key"]=="/userfs/"+savedir+"/save.json" and
                record["schema"]==1 and record["slot"]==0 and record["bytes"]>0 and
                re.fullmatch("[a-f0-9]{64}",record["sha256"]) and record["valid"] and
                record["scene"]=="res://scenes/world/overworld.tscn","Browser save "+edition)
        require(set(proof["images"])==set(SHOTS),"Unexpected browser images")
        for key in SHOTS:
            image=folder/(edition+"-"+key+".png")
            with image.open("rb") as stream:header=stream.read(24)
            require(header.startswith(b"\x89PNG\r\n\x1a\n") and header[16:]==bytes.fromhex("00000500000002d0")
                    and file_sha(image)==proof["images"][key],"Changed browser screenshot "+key)
        require(len(set(proof["images"].values()))==4,"Duplicate screenshot")
    return {edition:(p["older"]["record"]["version"],p["older"]["record"]["bytes"]) for edition,p in results.items()}

def collect(web,studio,dest):
    # Accept only the two explicitly selected test output folders. Never copy
    # player profiles, screenshots of errors or any of the browser's databases.
    dest.mkdir(parents=True,exist_ok=False)
    results={}
    for edition,folder in [("web",web),("studio",studio)]:
        proof=json.loads((folder/"reload.json").read_text())
        proof["images"]={}
        for key in SHOTS:
            path=folder/(key+".png")
            proof["images"][key]=file_sha(path)
            shutil.copyfile(path,dest/(edition+"-"+key+".png"))
        results[edition]=proof
    (dest/"records.json").write_text(json.dumps(results,indent=2,ensure_ascii=False)+"\n")
    release=json.loads((ROOT/"docs/coast/story/verification.json").read_text())
    print("Reloads",check(dest,release))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("web","studio","dest"):
        parser.add_argument(name,type=Path)
    args=parser.parse_args()
    collect(args.web,args.studio,args.dest)
