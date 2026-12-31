#!/usr/bin/env python3
"""Measure corresponding game frames without changing the captured images.

One observation per camera position, not per asset. These values describe
the displayed WebP exports. They cannot diagnose clipping in a render pass
before the tone curve, resolve occlusion, or model a player's display.
"""
import ast
import csv
import hashlib
import json
from pathlib import Path
import math
import statistics
import subprocess
import tempfile
from verify_packs import require

PIXELS = 960 * 540
LEVELS = (245, 252)
MASKS = {q: bytes(int(i >= q) for i in range(256)) for q in LEVELS}


def read_views(folder):
    raw = (folder / "catalog.js").read_text().strip().rstrip(";")
    return {item["id"]: item["view"] for item in json.loads(raw.split("=", 1)[1])}


def read_pixels(frame):
    require(len(frame) == 3 * PIXELS, "Unexpected frame size")
    rgb = [frame[i::3] for i in range(3)]
    mean = sum(sum(c) * weight for c, weight in zip(rgb, (.2126, .7152, .0722))) / PIXELS
    values = [round(mean, 3)]
    for level in LEVELS:
        r, g, b = (int.from_bytes(c.translate(MASKS[level]), "little") for c in rgb)
        values.append(round((r & g & b).bit_count() * 100 / PIXELS, 5))
    return values


def measure(native, web, audit, output, names=("本机","Web")):
    left, right = read_views(native), read_views(web)
    visits = {"walk": {}, "enter": {}}
    for key, a in left.items():
        b = right[key]
        area = audit["evidence"][key]["case"]
        if area not in visits or a["place"] != b["place"]:
            continue
        if any((v["width"], v["height"]) != (960, 540) or v["kind"] != "game" for v in (a,b)):
            continue
        distance = math.dist(ast.literal_eval(a["eye"]), ast.literal_eval(b["eye"]))
        if distance > .06 or any(abs(a["pose"][k]-b["pose"][k]) > .001 for k in ("yaw","pitch","zoom")):
            continue
        visits[area].setdefault((b["place"], b["eye"]), (key, round(distance,6)))
    rows = []
    cmd = ["ffmpeg","-v","error","-nostdin","-threads","1","-f","image2pipe","-c:v","webp",
           "-i","-","-filter_threads","1","-pix_fmt","rgb24","-f","rawvideo","-"]
    labels = {"walk":"室外","enter":"室内"}
    summary = {}
    with tempfile.TemporaryFile() as images:
        for group in visits.values():
            for key,_ in group.values():
                for folder in (native,web):
                    images.write((folder/"frames"/(key+".webp")).read_bytes())
        images.seek(0)
        with subprocess.Popen(cmd, stdin=images, stdout=subprocess.PIPE) as p:
            for area, group in visits.items():
                require(group, "No comparable cameras for "+area)
                data = []
                for key, distance in group.values():
                    a,b = [read_pixels(p.stdout.read(PIXELS*3)) for _ in range(2)]
                    rows.append([labels[area],left[key]["site"],key,distance,*a,*b])
                    data.append((a,b))
                summary[area] = {
                    "count":len(data),
                    "median":[round(statistics.median(row[i][0] for row in data), 2) for i in (0,1)],
                    "peak252":[max(row[i][2] for row in data) for i in (0,1)]
                }
            require(p.stdout.read()==b"" and p.wait()==0,"Camera decode failed")
    with output.open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.writer(f)
        writer.writerow(["场景","地点","取景物件","机位距离"]+
                        [platform+measurement for platform in names
                         for measurement in ("平均亮度"," RGB≥245 (%)"," RGB≥252 (%)")])
        writer.writerows(rows)
    return summary


def compare_daylight(native, baseline, current):
    """Use a common set of outdoor views. Report arch occlusion on its own."""
    previous=baseline/"gallery/web"
    prior=json.loads((baseline/"audit.json").read_text())
    installed=json.loads((current/"audit.json").read_text())
    require(prior["pck"]!=installed["pck"],"same build in daylight comparison")
    web=native/"web"
    old_view,new_view=map(read_views,(previous,web))
    def outside(path):
        with path.open(encoding="utf-8-sig", newline="") as f:
            return {r[2]:r for r in list(csv.reader(f))[1:] if r[0]=="室外"}
    with tempfile.TemporaryDirectory() as temp:
        earlier=Path(temp)/"earlier.csv"
        measure(native,previous,prior,earlier)
        old=outside(earlier)
    new=outside(native/"light.csv")
    # Both views already matched the native eye, angles and zoom. Also check
    # the distance between Web cameras in case of drift in opposite directions.
    data=[]
    for k in sorted(old.keys() & new.keys()):
        a,b=old_view[k],new_view[k]
        delta=math.dist(ast.literal_eval(a["eye"]),ast.literal_eval(b["eye"]))
        if delta>.06 or k=="moon_gate" or any(abs(a["pose"][i]-b["pose"][i])>.001 for i in ("yaw","pitch","zoom")):
            continue
        require(old[k][4]==new[k][4],k+" native reference changed")
        for folder,receipt in [(previous,prior),(web,installed)]:
            digest=hashlib.sha256((folder/"frames"/(k+".webp")).read_bytes()).hexdigest()
            require(receipt["evidence"][k]["visible"]==digest,"unverified exposure "+k)
        ref,before,after=[float(x) for x in (new[k][4],old[k][7],new[k][7])]
        data.append([new[k][1],k,round(delta,6),ref,before,after,round(abs(ref-before),3),round(abs(ref-after),3)])
    require(len(data)>=30,"insufficient comparable outdoor frames")
    with (native/"daylight.csv").open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.writer(f)
        writer.writerow(["地点","取景物件","两次 Web 机位距离","本机亮度","调整前 Web","调整后 Web","调整前绝对差","调整后绝对差"])
        writer.writerows(data)
    return {"previous":prior["pck"],"count":len(data),"closer":sum(r[7]<r[6] for r in data),
            "mae":[round(statistics.fmean(row[i] for row in data),2) for i in (6,7)],
            "median":[round(statistics.median(row[i] for row in data),2) for i in (6,7)]}


def check_framing(folder):
    """Flag captures consistent with a camera almost entirely inside a mesh.

    The A/B/A test proves that a node contributes pixels. It can also produce
    a very large count when the eye is inside an opaque wall. Check the
    visible image, grouped by the original render size. Do not resize it.
    """
    views=read_views(folder)
    by_size={}
    for key,v in views.items():
        by_size.setdefault((v["width"],v["height"]),[]).append(key)
    cmd=["ffmpeg","-v","error","-nostdin","-threads","1","-f","image2pipe","-c:v","webp",
         "-i","-","-filter_threads","1","-pix_fmt","gray","-f","rawvideo","-"]
    records={}
    for (w,h),keys in by_size.items():
        with tempfile.TemporaryFile() as stream:
            for key in keys:
                stream.write((folder/"frames"/(key+".webp")).read_bytes())
            stream.seek(0)
            with subprocess.Popen(cmd,stdin=stream,stdout=subprocess.PIPE) as proc:
                for key in keys:
                    raw=proc.stdout.read(w*h)
                    require(len(raw)==w*h,key+" incomplete camera frame")
                    values=sorted(raw[::47])
                    offset=len(values)//20
                    spread=values[-offset]-values[offset]
                    coverage=views[key]["pixels"]*100/(w*h)
                    records[key]=(round(coverage,3),spread)
                require(proc.stdout.read()==b"" and proc.wait()==0,"Camera frame decode failed")
    suspicious=[key for key,(coverage,spread) in records.items() if coverage>=95 and spread<32]
    require(not suspicious,"Check for a blocked camera at "+", ".join(suspicious))
    return {"checked":len(records),"widest":max(r[0] for r in records.values()),
            "minSpread":min(r[1] for r in records.values()),"arch":records["moon_gate"]}
