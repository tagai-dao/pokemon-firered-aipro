"""Assemble auditable evidence from completed local-only tests."""
import argparse
import json
from pathlib import Path
import re
import shutil

from check_candidate import BLOCKS, tree, evidence
from formal_checks import write_report
from rc_review import DEST, LIVE, publish, save, daylight, verify_run
from verify import SCENES, successful_marker
from verify_packs import ROOT, require, file_sha

def data(path):
    return json.loads(path.read_text())

def write(path,value):
    path.write_text(json.dumps(value,indent=2,ensure_ascii=False)+"\n")

def collect_sessions(root):
    values={"reload":{},"restore":{},"launch":{}}
    for mode in ["Web","Studio"]:
        log=(root/("reload"+mode+".log")).read_text()
        require("RELOAD_OK "+mode.lower() in log,"reload "+mode)
        values["reload"][mode]=data(root/("reload"+mode)/"reload.json")
        values["restore"][mode]=data(root/("carry"+mode)/"slots.json")
        text=(root/("carry"+mode+".log")).read_text()
        require("UPGRADE_DONE role=restore slots=3 failures=0" in text and "OFFSCREEN_OK" in text,"upgrade")
        if mode=="Studio":
            totals=re.findall(r"(?m)^(previous|current) core chunks (\d+) downloaded (\d+) previous visit (\d+)$",log)
            require(len(totals)==2 and all(int(a)==int(b)+int(c) for _,a,b,c in totals),"download coverage")
            values["core"]=totals
    for case in ["touch","surf","flight","duel","desk","daywalk","coast"]:
        label=case+"18"
        body=(root/(label+".log")).read_text()
        require("LAUNCH_OK" in body and (case not in ("daywalk","coast") or "STUDIO_INPUT_OK" in body),case)
        values["launch"][case]=data(root/label/"launch.json")
    write(DEST/"sessions.json",values)
    print("Seven launch scenarios, two in-place upgrades, two synthetic migrations")

def collect_scenes(root):
    for label in ["web","studio"]:
        folder=root/(label+"Audit")
        ledger=data(folder/"audit.json")
        require(not ledger["missing"] and not ledger["failed"] and len(ledger["evidence"])==176,label)
        dest=DEST/label
        dest.mkdir(exist_ok=True)
        for key,obj in ledger["evidence"].items():
            for state,suffix in [("visible",""),("hidden","-hidden")]:
                name=key+suffix+".webp"
                src=folder/obj["case"]/name
                require(file_sha(src)==obj[state],name)
                shutil.copyfile(src,dest/name)
        write(DEST/(label+"-audit.json"),ledger)
    names=json.loads((LIVE/"web/catalog.js").read_text().split("=",1)[1].strip().rstrip(";"))
    entries={label:data(DEST/(label+"-audit.json"))["evidence"] for label in ("web","studio")}
    publish("sites",[dict(id=m["id"],name=m["name"],area=m["view"].get("site",m["category"]),
                 **{label:entries[label][m["id"]]["pixels"] for label in entries}) for m in names])
    daylight(root/"webAudit/walk",root/"studioAudit/walk")

def collect_tests(root):
    write_report(root/"story",DEST/"formal.csv")
    pck=data(DEST/"builds.json")["indexSha256"]
    rows=[]
    for case,(script,flags,token,renderer) in SCENES.items():
        path=root/"sweep"/(case+".log")
        log=path.read_text(errors="replace")
        marks=[s for s in log.splitlines() if s.startswith(token)]
        require(len(marks)==1 and successful_marker(marks[0],token),case+" marker")
        require(not re.search(r"^(?:SCRIPT ERROR|SHADER ERROR|ERROR|USER ERROR|FATAL):.*|^.*ObjectDB instances (?:were )?leaked.*",log,re.M),case+" errors")
        if renderer not in ("native","dummy"):verify_run(root/"sweep"/case,token,pck)
        rows.append([case,script,marks[0],file_sha(ROOT/"verification"/(script+".gd")),file_sha(path)])
    write(DEST/"framing.json",data(root/"sweep/garden-lens/report.json"))
    save("regression.csv","用例 脚本 成功记录 脚本摘要 日志摘要",rows)
    print("Story 15, travel",len(rows))

def sign_local_receipt():
    evidence()
    require((DEST/"offline.json").is_file(),"run the offline checks first")
    files=[ROOT/"project/project.godot",ROOT/"tagclawgame.json",ROOT/"tagclaw-economy.mjs",
           ROOT/"server/wrangler.toml",ROOT/"server/build-manifest.mjs"]
    for pattern in ["project/assets/sprites/picnic/**/*.png.import","project/assets/ui/cooking/**/*.png.import",
                    "project/scripts/**/*.gd","project/shaders/**/*.gdshader","project/data/**/*.json",
                    "project/scenes/**/*.tscn","server/public/**/*.js","server/*.mjs","server/*.json",
                    "server/migrations/*.sql","server/*.py","art/coast/*.py","art/coast/*.mjs","art/coast/*.cjs",
                    "verification/*.gd","verification/png_uid_pairs.json","*.command"]:
        files.extend(ROOT.glob(pattern))
    sources={str(f.relative_to(ROOT)):file_sha(f) for f in sorted(set(files)) if f.is_file()}
    proofs={p.name:file_sha(p) for p in sorted(DEST.iterdir()) if p.is_file() and p.suffix in (".js",".json",".html",".csv",".png",".md")
            and p.name!="receipt.json"}
    for version in ("rc3","rc4"):
        proofs.update({version+"/"+path:digest for path,digest in tree(DEST/version).items()})
    for name in ["web","studio"]:
        require(tree(DEST/name),"missing renders")
    write(DEST/"receipt.json",dict(status="HOLD",blocks=BLOCKS,proof=proofs,sources=sources,
          web=tree(ROOT/"web"),studio=tree(ROOT/"dist-preview")))

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run",type=Path,help="Local proof folder")
    parser.add_argument("tasks",nargs="+",choices=("sessions","scenes","tests","receipt"))
    args=parser.parse_args()
    for task in args.tasks:
        if task=="receipt":sign_local_receipt()
        else:{"sessions":collect_sessions,"scenes":collect_scenes,"tests":collect_tests}[task](args.run)
