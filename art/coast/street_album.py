"""Check the building tour separately from the standard 176 model checks."""
import ast
import csv
import json
import math
from pathlib import Path
import re
import shutil

from verify_packs import ROOT, file_sha, manifest, require

PLACES={"harbour_beacon":"vermilion_city","citrus_bar":"windward_cape",
        "qing":"pallet_town","song":"pallet_town","observatory":"pallet_town",
        "clinic":"viridian_city","teahouse":"viridian_city","academy":"viridian_city",
        "arena":"viridian_city","museum":"pewter_city","apricot":"cerulean_city"}
HOURS=[("day","midday","","正午"),("night","night","-night","夜晚")]
HEADER=["模型","所在城镇","GLB","资源包","时段","角色位置","游戏镜头位置","水平角","仰角",
        "缩放","可逆变化像素","像素范围","显示图","隐藏图","显示图 SHA256","隐藏图 SHA256","GLB SHA256"]


def catalog(live):
    raw=(live/"studio/catalog.js").read_text().split("=",1)[1].strip().rstrip(";")
    return {x["id"]:x for x in json.loads(raw)}


def check(data,live,report,rows,*,create=False,side=False):
    album="frontages" if side else "streets"
    items=catalog(live)
    entry=file_sha(ROOT/"dist-preview/index.html")
    require(entry==data["entry"] and len(data["stops"])==len(PLACES),"Street tour build")
    require(tuple(s["id"] for s in data["stops"])==tuple(PLACES),"Street tour order")
    packs=manifest(ROOT/"dist-preview")
    sources={Path(row[1]).stem:row for row in rows if row[0]=="scene"}
    table=[HEADER]
    unique=set()
    for stop in data["stops"]:
        key=stop["id"]
        place=PLACES[key]
        model=items[key]
        row=sources[key]
        pack=row[-2]
        require(row[2]==model["sha256"]==stop["sha256"] and model["name"]==stop["name"] and
                stop["pack"]==pack and pack in packs and stop["zone"]==place,key+" model")
        if pack!="world":
            region="zone-"+place
            require(pack=="kit-coast-"+key and pack in packs[region].get("requires",[]) and
                    {region,pack}<=set(data["mounts"]),key+" loading")
        require(len(stop["views"])==2,key+" time of day")
        for view,(_,time,suffix,hour) in zip(stop["views"],HOURS,strict=True):
            pose=view["pose"]
            x,y,right,bottom=view["bounds"]
            require(view["pixels"]>=68 and pose["period"]==time and pose["zone"]==place and
                    -23.01<=pose["pitch"]<=43.01 and -180.01<=pose["yaw"]<=180.01 and
                    abs(pose["zoom"]-((-0.58 if key=="citrus_bar" else 0.) if side else -1.17))<.001 and
                    0<=x<=right<1280 and 0<=y<=bottom<720 and
                    view["pixels"]<=(1+right-x)*(1+bottom-y),key+" framing")
            if side:
                require(min(x,y,1279-right,719-bottom)>0,key+" facade touches frame edge")
            for i,ending in enumerate(("", "-hidden")):
                name=album+"/"+key+suffix+ending+".webp"
                require(view["files"][i]==name and file_sha(report/name)==view["hashes"][i],
                        key+" frame "+name)
                unique.add(view["hashes"][i])
            table.append([stop["name"],stop["site"],key+".glb",pack,hour,pose["actor"],view["eye"],
                          pose["yaw"],pose["pitch"],pose["zoom"],view["pixels"],
                          " ".join(map(str,view["bounds"])),*view["files"],*view["hashes"],row[2]])
        day,night=stop["views"]
        for point in ("actor","eye"):
            def xyz(view):
                return ast.literal_eval(view["pose"]["actor"] if point=="actor" else view["eye"])
            require(math.dist(xyz(day),xyz(night))<.065,key+" view drift "+point)
        for angle in ("pitch","yaw","zoom"):
            require(abs(day["pose"][angle]-night["pose"][angle])<.01,key+" camera rotation")
    require(len(unique)==44,"Repeated street photo")
    path=report/(album+".csv")
    if create:
        with path.open("w",encoding="utf-8-sig",newline="") as f:
            csv.writer(f).writerows(table)
        data["csv"]=file_sha(path)
    with path.open(encoding="utf-8-sig",newline="") as f:
        require(list(csv.reader(f))==[[str(i) for i in row] for row in table] and
                data["csv"]==file_sha(path),"Street tour table")
    return len(unique)


def assemble(folder,live,report,rows,*,side=False):
    script="frontages" if side else "streetlight"
    from scene_audit import mounted_sites
    entry=file_sha(ROOT/"dist-preview/index.html")
    text=folder.with_suffix(".log").read_text()
    require("SOURCE_STUDIO "+entry in text and f"OFFSCREEN_OK {script} " in text and
            "failures=0" in text and not re.search(r"^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|FAIL |TEMPORARY SCRIPT)",text,re.M),
            "Street tour log")
    shots=json.loads((folder/"street.json").read_text())
    require(shots.keys()==PLACES.keys(),"Missing street views")
    original=json.loads((folder/"evidence.json").read_text())["rendered"]
    require(original=={k:v["day"] for k,v in shots.items()},"Street camera report")
    mounts=mounted_sites(text,{k:list(v.values()) for k,v in shots.items()},manifest(ROOT/"dist-preview"))
    report_dir=report/("frontages" if side else "streets")
    report_dir.mkdir(exist_ok=True)
    items=catalog(live)
    sources={Path(row[1]).stem:row for row in rows if row[0]=="scene"}
    with (live/"visits.csv").open(encoding="utf-8-sig",newline="") as f:
        paths={Path(r[2]).stem:r[3] for r in list(csv.reader(f))[1:]}
    places={"vermilion_city":"枯叶市","windward_cape":"听澜岬","pallet_town":"真新镇",
            "viridian_city":"常青市","pewter_city":"深灰市","cerulean_city":"华蓝市"}
    stops=[]
    for key,zone in PLACES.items():
        views=[]
        for tag,_,suffix,_ in HOURS:
            sample=shots[key][tag]
            require(sample["kind"]=="game" and sample["place"]==zone and sample["drawables"]>0 and
                    [sample["width"],sample["height"]]==[1280,720] and
                    sample["src"].startswith("res://assets/coast/"+key+".glb::"),key+" original scene")
            pair=[]
            hashes=[]
            for ending in ("","-hidden"):
                file=folder/(key+suffix+ending+".webp")
                target=report_dir/file.name
                digest=file_sha(file)
                if not target.is_file() or file_sha(target)!=digest:
                    shutil.copyfile(file,target)
                pair.append(target.relative_to(report).as_posix())
                hashes.append(digest)
            views.append(dict(files=pair,hashes=hashes,**{k:sample[k] for k in ("pose","eye","bounds","pixels")}))
        require(f"STREET {key} {zone} day={views[0]['pixels']} night={views[1]['pixels']} " in text,key+" measurements")
        stops.append(dict(id=key,name=items[key]["name"],site=places[zone],zone=zone,route=paths[key],
                          sha256=sources[key][2],pack=sources[key][-2],views=views))
    data=dict(entry=entry,mounts=mounts,stops=stops,log=file_sha(folder.with_suffix(".log")))
    check(data,live,report,rows,create=True,side=side)
    return data


LANDMARKS=(("museum","pewter_city"),("harbour_beacon","vermilion_city"),("citrus_bar","windward_cape"))


def direct_tour(folder,report,stream):
    """Save the actual unmodified bookmark launch alongside the controlled comparisons."""
    raw=json.loads((folder/"launch.json").read_text())
    log=folder.with_suffix(".log").read_text()
    require(raw.get("tour") and raw["arrived"] and raw["studio"] and raw["entrySha256"]==stream["entry"]
            and raw["checkpoint"]=="coast" and not raw["mobile"] and not raw["errors"] and
            not raw["blockedOrigins"] and "LAUNCH_OK studio" in log,"Raw Studio tour")
    require(len(raw["play"])==6 and "kit-coast-museum" in raw["packs"],"Museum package")
    pictures=[]
    for n,(key,zone) in enumerate(LANDMARKS):
        require("VISITED "+key+" "+zone in log and zone in raw["areas"],"Travel to "+zone)
        for j,prefix in enumerate(("book-","stop-")):
            frame=raw["play"][n*2+j]
            require(frame["name"]==prefix+key and frame["world"] and frame["canvas"]==[1280,720],key+" tour shot")
            f=folder/(frame["name"]+".png")
            name="streets/"+f.name
            shutil.copyfile(f,report/name)
            pictures.append(dict(id=key,file=name,sha256=file_sha(f)))
    return dict(views=pictures,entry=raw["entrySha256"],log=file_sha(folder.with_suffix(".log")))


def check_tour(data,report,stream):
    require(data["entry"]==stream["entry"] and len({s["sha256"] for s in data["views"]})==6,
            "Changed travel book")
    for item,(key,prefix) in zip(data["views"],[(k,p) for k,_ in LANDMARKS for p in ("book-","stop-")],strict=True):
        require(item["id"]==key and item["file"]=="streets/"+prefix+key+".png" and
                file_sha(report/item["file"])==item["sha256"],"Travel image "+key)
