"""Link Studio's real pack mounts and normal-camera pairs to the installed release.

A URL fetched from the ordinary startup page is weaker evidence than a region
successfully mounted by WebRegion. Record each separately, and require the
in-game visible/hidden frame pair independently of both checks.
"""
import csv
import gzip
import hashlib
import json
import re
from collections import Counter
from pathlib import Path
from verify_packs import ROOT, file_sha, manifest, require, sha

ROUTES={"touch":"触屏开局","duel":"对战","surf":"冲浪","flight":"飞行",
        "flightTouch":"触屏飞行","coast":"听澜岬","daywalk":"中文新游戏","map":"旅行手册三站"}


def loads(folder, build, ledger, *, create=False):
    packs=manifest(build)
    entry=file_sha(build/"index.html")
    audit=json.loads((folder/"audit.json").read_text())
    require(audit["studioEntry"]==entry and not audit["failed"] and not audit["missing"],"Wrong Studio release")
    h=hashlib.sha256()
    for p in packs["boot"]["parts"]:
        require(re.fullmatch(r"chunks/[a-f0-9]{64}\.bin",p["url"]),"Bad initial payload")
        raw=(build/p["url"]).read_bytes()
        require(sha(raw)==p["sha256"]==Path(p["url"]).stem,"Wrong initial chunk")
        h.update(gzip.decompress(raw) if p["gzip"] else raw)
    initial=h.hexdigest()
    for key,item in audit["checks"].items():
        require(item["originalBoot"]==initial and item["mounted"] and
                set(item["mounted"]).issubset(packs),key+" invalid mount record")
    routes=audit["launches"]
    require(routes.keys()==ROUTES.keys(), "Expected Studio launch paths")
    fetched=set()
    for route,record in routes.items():
        keys=set(record["packs"])
        require({"world","boot","engine"}<=keys<=packs.keys() and record["entry"]==entry,route+" launch")
        fetched.update(keys)
    require({"zone-pewter_city","kit-coast-museum","zone-vermilion_city","zone-windward_cape"}<=
            set(routes["map"]["packs"]),"Missing museum or port stop")
    catalog=json.loads((folder/"catalog.js").read_text().split("=",1)[1].strip().rstrip(";"))
    sources={Path(r[1]).stem:r for r in ledger if r[0]=="scene"}
    require(len(catalog)==len(sources)==176 and sources.keys()==audit["evidence"].keys(), "Unpaired Studio models")
    info={}
    rows=[]
    counts=Counter()
    for item in catalog:
        key=item["id"]
        view=item["view"]
        case=audit["evidence"][key]["case"]
        row=sources[key]
        require(row[2]==item["sha256"] and row[-1]==row[4],key+" compiled file or source differs")
        pack=row[-2]
        counts[pack]+=1
        region=""
        if pack not in ("boot","world"):
            region="zone-"+view["place"]
            require(pack.startswith("kit-coast-") and pack in packs[region].get("requires",[]) and
                    {region,pack}<=set(audit["checks"][case]["mounted"]),key+" missing kit mount")
        visits=[title for k,title in ROUTES.items() if pack in routes[k]["packs"]]
        info[key]=dict(pack=pack,region=region,routes=visits)
        rows.append([item["name"],key+".glb",pack,region or "启动加载","、".join(visits) or "未请求",
                     view["site"],view["pixels"],"frames/"+key+".webp","frames/"+key+"-hidden.webp",case,
                     item["sha256"],row[-1]])
    require(info.keys()==sources.keys() and all(item["routes"] for item in info.values()),
            "Missing Studio entries or startup requests")
    csv_file=folder/"loads.csv"
    js_file=folder/"mounts.js"
    header=["模型","源文件","Studio 所在包","逐项取景时的挂载区域","直接启动时请求过该包的路线",
            "游戏取景","可逆变化像素","显示图","隐藏图","测试组","GLB SHA256","Studio 资源 SHA256"]
    js="window.studioMounts="+json.dumps(info,ensure_ascii=False,separators=(",",":"))+";\n"
    if create:
        js_file.write_text(js)
        with csv_file.open("w",encoding="utf-8-sig",newline="") as f:
            csv.writer(f).writerows([header,*rows])
    with csv_file.open(encoding="utf-8-sig",newline="") as f:
        require(list(csv.reader(f))==[header]+[[str(x) for x in row] for row in rows],"Changed Studio table")
    require(js_file.read_text()==js,"Changed Studio catalogue labels")
    return dict(models=len(rows),packs=dict(counts),boot=initial,entry=entry,
                regions=sum(1 for r in info.values() if r["region"]),checks=len(audit["checks"]),
                launches=len(routes),fetched=len(fetched),startup=sum(bool(r["routes"]) for r in info.values()),
                csv=file_sha(csv_file),audit=file_sha(folder/"audit.json"))


def assemble(d, batch, build, ledger, tag):
    proof=json.loads((batch/"audit.json").read_text())
    proof["launches"]={}
    for case,row in proof["checks"].items():
        f=batch/(case+".log")
        text=f.read_text()
        require(file_sha(f)==row["log"] and "STUDIO_BOOT_VERIFIED" in text and "STUDIO_WORLD_MOUNTED" in text
                and "STREAM_TARGETS 176" in text and "OFFSCREEN_OK " in text and
                set(row["mounted"])<=set(re.findall(r"^STUDIO_MOUNT ([-a-zA-Z0-9_]+)$",text,re.M)),
                case+" incomplete Studio test")
    for name in ROUTES:
        source=d/(name+tag)
        launch=json.loads((source/"launch.json").read_text())
        require(launch["arrived"] and launch["studio"] and not launch["errors"] and not launch["blockedOrigins"]
                and "LAUNCH_OK studio" in source.with_suffix(".log").read_text(), name+" launch failed")
        if name=="map":
            require(launch["tour"] and launch["checkpoint"]=="coast" and
                    {"pewter_city","vermilion_city","windward_cape"}<=set(launch["areas"]),"Incomplete travel book route")
        proof["launches"][name]=dict(entry=launch["entrySha256"],packs=launch["packs"])
    folder=batch/"gallery/studio"
    (folder/"audit.json").write_text(json.dumps(proof,ensure_ascii=False,indent=2)+"\n")
    return loads(folder,build,ledger,create=True)

def exposure(live, *, create=False):
    """Reuse the same camera filters for a like-for-like comparison of the two Web builds."""
    from statistics import mean
    folder=live/"studio"
    data=folder/"light.csv"
    if create:
        from light_readings import measure
        stamp=json.loads((folder/"audit.json").read_text())
        measure(live/"web",folder,stamp,data,names=("Web 整包","Studio 分包"))
    with data.open(encoding="utf-8-sig",newline="") as f:
        header,*rows=csv.reader(f)
    require(header[4]=="Web 整包平均亮度" and header[7]=="Studio 分包平均亮度","Web/Studio comparison labels")
    require(rows and len({r[2] for r in rows})==len(rows),"Repeated camera records")
    groups={}
    for area in ("室外","室内"):
        pairs=[r for r in rows if r[0]==area]
        require(pairs and all(float(r[3])<=.06 for r in pairs),area+" camera mismatch")
        errors=[abs(float(row[4])-float(row[7])) for row in pairs]
        groups[area]=dict(count=len(pairs),mae=round(mean(errors),3),worst=round(max(errors),3),
                          key=pairs[errors.index(max(errors))][2])
    return dict(areas=groups,csv=file_sha(data))
