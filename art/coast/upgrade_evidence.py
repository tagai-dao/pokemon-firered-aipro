"""Compare three isolated, synthetic slots across the previous Web and the two local releases.

Only publish summary counts, hashes and test screenshots. Never publish a
save file, player identity, browser data or a console log.
"""
import csv
import io
import json
import re
import shutil

from verify_packs import ROOT, require, file_sha

SCRIPT=ROOT/"verification/upgrade_save.gd"
SITES=("pallet","celadon_game_corner","indigo_plateau")
LABELS=("真新镇","玉虹市游戏厅","石英高原")
VERSIONS=("source","web","studio")
SIZES=(1,5,4)
BADGES=(0,3,8)

def frame(i,key):
    return "upgrade/"+key+"-"+SITES[i]+".webp"

def sheet(rows):
    out=io.StringIO(newline="")
    w=csv.writer(out)
    w.writerow(["槽位","地点","来源版本","存档格式","徽章","队伍","原背包种类","原进度标记",
                "原有 TM03","首次恢复","使用或再次恢复后","Web 位置偏差","Studio 位置偏差","旧档 SHA256",
                "旧版截图","新版 Web","Studio"])
    for i,r in enumerate(rows):
        w.writerow([i+1,LABELS[i],r["version"],r["schema"],r["badges"],r["team"],r["items"],r["flags"],
                    *r["tm03"],*r["drift"],r["digest"],*[frame(i,key) for key in VERSIONS]])
    return out.getvalue().encode("utf-8-sig")

def check(proof,report,web):
    require(proof["web"]==web and proof["studio"]==file_sha(ROOT/"dist-preview/index.html") and
            proof["fixture"]==file_sha(SCRIPT) and proof["source"]!=web,"save test release")
    require(len(proof["slots"])==3 and sheet(proof["slots"])==(report/"upgrade.csv").read_bytes(),
            "save upgrade table")
    shots=set()
    ids=set()
    for i,r in enumerate(proof["slots"]):
        require(r["site"]==SITES[i] and r["team"]==SIZES[i] and r["badges"]==BADGES[i] and
                r["version"]=="0.2.0" and r["schema"]==1 and r["flags"]>0 and r["items"]>0 and
                r["tm03"]==([0,0,0],[0,1,0],[1,1,1])[i] and
                len(r["drift"])==2 and all(0<=x<.15 for x in r["drift"]),"bad save scenario "+str(i))
        require(re.fullmatch(r"[a-f0-9]{64}",r["digest"]),"save digest")
        ids.add(r["digest"])
        for key in VERSIONS:
            path=report/frame(i,key)
            require(path.stat().st_size>8800 and file_sha(path)==r["shots"][key],"save photo "+key)
            shots.add(r["shots"][key])
    require(len(ids)==3 and len(shots)>=6,"missing saves or captures")
    return len(ids),sum(len(r["drift"]) for r in proof["slots"]),max(max(r["drift"]) for r in proof["slots"])

def assemble(folders,report,web):
    versions=list(folders)
    require(tuple(versions)==VERSIONS,"upgrade order")
    sets={}
    proof={"fixture":file_sha(SCRIPT),"slots":[]}
    for key,path in folders.items():
        source=key=="source"
        rows=json.loads((path/"slots.json").read_text())
        text=path.with_suffix(".log").read_text()
        require(len(rows)==3 and "OFFSCREEN_OK upgrade_save "+("7" if source else "4")+" 0 downloads" in text
                and "UPGRADE_DONE role="+("source" if source else "restore")+" slots=3 failures=0" in text
                and not re.search(r"^BOOK FAIL|^(?:SCRIPT ERROR|ERROR):",text,re.M),key+" failed slot restore")
        marker="SOURCE_STUDIO" if key=="studio" else "SOURCE_PCK"
        proof[key]=re.search("^"+marker+" ([0-9a-f]{64})$",text,re.M)[1]
        if key=="studio":
            require("STUDIO_WORLD_MOUNTED" in text and "STUDIO_BOOT_VERIFIED" in text,"Studio not mounted")
        if not source:
            require(text.count("BOOK OK no duplicate on reload ")==3 and
                    text.count("BOOK OK unchanged import ")==3 and
                    text.count("BOOK OK original slot retained ")==3 and
                    text.count("BOOK OK other slot unchanged ")==3 and
                    text.count("BOOK OK second position ")==3 and
                    "BOOK OK no reissue after use" in text,key+" incomplete second pass")
        sets[key]=rows
    (report/"upgrade").mkdir(exist_ok=True)
    for i,site in enumerate(SITES):
        original=sets["source"][i]
        raw=folders["source"]/f"carry{i}.json"
        digest=file_sha(raw)
        data=json.loads(raw.read_bytes())
        require(data["state"]["flags"]["coast_restore_test"]==site and
                data["aipro_slot"]==i and original["site"]==site and original["sha256"]==digest,
                "source slot mismatch")
        record={"site":site,"digest":digest,"version":original["sourceVersion"],"schema":original["sourceSchema"],
                "team":len(original["team"]),"items":original["items"],"flags":original["flags"],
                "badges":original["badges"],"drift":[],"shots":{}}
        for key in VERSIONS:
            r=sets[key][i]
            require(all(r[field]==original[field] for field in
                        ("slot","site","money","badges","scene","team","flags","items","sha256","sourceVersion","sourceSchema","tm03Before")),
                    "changed slot "+site+" "+key)
            if key!="source":
                record["drift"].append(r["drift"])
                counts=[r["tm03Before"],r["tm03After"],r["tm03Final"]]
                require(record.setdefault("tm03",counts)==counts,"migration disagreement "+site)
            src=folders[key]/(site+".webp")
            dest=report/frame(i,key)
            shutil.copyfile(src,dest)
            record["shots"][key]=file_sha(src)
        proof["slots"].append(record)
    (report/"upgrade.csv").write_bytes(sheet(proof["slots"]))
    check(proof,report,web)
    return proof
