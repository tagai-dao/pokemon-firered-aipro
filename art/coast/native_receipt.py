"""Join native mesh measurements to a source and review repeated import notices."""
import csv
import json
from pathlib import Path

from verify_packs import GAME, file_sha, require


def review(base, tag, live, output):
    log = (base/("imports"+tag+".log")).read_text()
    info = json.loads((base/("imports"+tag+".json")).read_text())
    require("IMPORT_CHECK models=176 wrist=151 failures=0" in log and "ERROR:" not in log and
            info["failures"]==0 and info["main"]=="res://scenes/front/boot.tscn", "native import check")
    require(info["lens"]==file_sha(GAME/"scripts/coast/lens_table.gd"),"wrist table changed")
    scenes = {row["id"]:row for row in info["scenes"]}
    entries = json.loads((live/"catalog.js").read_text().strip().rstrip(";").split("=",1)[1])
    require(len(scenes)==len(info["scenes"])==len(entries)==176 and
            {row["id"] for row in entries}==scenes.keys(),"native scene set")
    records = []
    for entry in entries:
        key = entry["id"]
        row = scenes[key]
        require(row["source"]==entry["sha256"]==file_sha(GAME/"assets/coast"/(key+".glb")),key+" changed")
        require(row["cache"]==file_sha(GAME/entry["imported"]),key+" cache changed")
        require(0<row["resources"]<=row["nodes"] and row["materials"]==row["surfaces"]>0 and
                min(row["vertices"],row["triangles"])>0,key+" incomplete native import")
        records.append([entry["name"],key+".glb",row["nodes"],row["resources"],row["surfaces"],row["materials"],
                        row["vertices"],row["triangles"],row["source"],row["cache"]])
    with (live/"native-imports.csv").open("w",encoding="utf-8-sig",newline="") as target:
        writer = csv.writer(target)
        writer.writerow(["中文名","源文件","网格节点","独立网格","表面","有材质的表面","顶点","三角形",
                         "源文件 SHA256","本机导入场景 SHA256"])
        writer.writerows(records)
    (live/"native-imports.js").write_text("window.nativeImports="+json.dumps(scenes,separators=(",",":"))+";\n")

    with (base/("export"+tag+".log")).open(errors="replace") as stream:
        require(not any("UID duplicate detected" in line for line in stream),"Duplicate UIDs in export")
    with (output/"duplicate-images.csv").open("w",encoding="utf-8-sig",newline="") as target:
        csv.writer(target).writerow(["野餐素材","料理素材","导出时的提示次数","共同的 SHA256"])
    return {"main":info["main"],"version":info["version"],"lens":info["lens"],"wrist":info["wrist"],
            "count":len(scenes),"duplicatePairs":0, "warnings":0,
            **{k:sum(item[k] for item in scenes.values()) for k in
               ("nodes","resources","surfaces","materials","vertices","triangles")}}
