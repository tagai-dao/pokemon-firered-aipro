"""Check the PNG namespace and replay both lookups for each historical collision."""
import json
import re
from pathlib import Path
from verify_packs import GAME, ROOT, require, file_sha

DEST=ROOT/"docs/coast/rc"
BASE=ROOT/"verification/png_uid_pairs.json"

def inventory():
    paths={}
    for entry in sorted(GAME.rglob("*.png.import")):
        if ".godot" in entry.parts:continue
        ids=re.findall(r'^uid="(uid://[a-z0-9]+)"$',entry.read_text(),re.M)
        require(len(ids)==1,"Missing or ambiguous UID "+str(entry))
        path="res://"+entry.relative_to(GAME).as_posix()[:-7]
        require(ids[0] not in paths,f"Duplicate PNG UID {paths.get(ids[0])} / {path}")
        paths[ids[0]]=path
    return {name:uid for uid,name in paths.items()}

def check(data,web_build=ROOT/"web",studio_build=ROOT/"dist-preview"):
    ids=inventory()
    require(data["total"]==len(ids) and data["warnings"]==0,"PNG import scan")
    require(data["web"]==file_sha(web_build/"index.pck") and
            data["studio"]==file_sha(studio_build/"index.html"),"PNG package identity")
    rows=[]
    expected=set()
    for filename,reference in json.loads(BASE.read_text()).items():
        left="assets/sprites/picnic/"+filename
        right="assets/ui/cooking/"+filename
        digest=reference["sha256"]
        require(file_sha(GAME/left)==file_sha(GAME/right)==digest,"PNG contents "+left)
        for name in (right,left):
            key="res://"+name
            expected.add(key)
            uid=ids[key]
            size=None
            for label in ("Native","Web","Studio"):
                records=data["runs"][label]
                matches=[item for item in records if item["path"]==key]
                require(len(records)==44 and len(matches)==1,label+" PNG coverage")
                item=matches[0]
                dims=(item["width"],item["height"])
                require(item["ok"] and item["uid"]==uid and item["resolved"]==key and
                        min(dims)>0 and (not size or size==dims),label+" "+key)
                size=dims
            rows.append([name,uid,*size,digest,"通过","通过","通过"])
        require(ids["res://"+right]==reference["cooking"],"Cooking UID moved "+right)
    require(len(expected)==len(rows)==44,"Expected all historical pairs")
    print("Unique PNGs",len(ids),"44 path and UID lookups per build, 22 original cooking IDs retained")
    return rows

def collect(root,export_log,web_build,studio_build):
    from rc_review import verify_run,manifest_boot,save
    marker="PNG_CHECK 44 failures=0"
    studio=root/"pngStudio"
    web=file_sha(web_build/"index.pck")
    verify_run(root/"pngWeb",marker,web)
    require("STUDIO_WORLD_MOUNTED" in verify_run(studio,marker,manifest_boot(studio,studio_build)),"World mount")
    require(marker in (root/"pngNative.log").read_text(),"Native PNG probe")
    data=dict(total=len(inventory()),web=web,studio=file_sha(studio_build/"index.html"),
              warnings=export_log.read_text(errors="replace").count("UID duplicate detected"),
              runs={label:json.loads((root/("png"+label)/"png.json").read_text()) for label in ("Native","Web","Studio")})
    rows=check(data,web_build,studio_build)
    save("png-uids.csv","图片 标识 宽 高 SHA256 本机 Web Studio",rows)
    (DEST/"png-uids.json").write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n")

if __name__=="__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root",type=Path)
    parser.add_argument("export_log",type=Path)
    parser.add_argument("--web",type=Path,default=ROOT/"web")
    parser.add_argument("--studio",type=Path,default=ROOT/"dist-preview")
    args=parser.parse_args()
    collect(args.root,args.export_log,args.web,args.studio)
