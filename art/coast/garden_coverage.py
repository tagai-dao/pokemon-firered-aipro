"""Check the same return with and without foreground geometry on both Web builds."""
import csv
import json
from pathlib import Path
import re
import shutil

from verify_packs import ROOT, file_sha, require

TICKS = (0, 18, 24, 28, 32, 36, 40, 49, 62)
COLUMNS = ["方位角（度）", "俯仰（弧度）", "距离系数", "抛出后帧号", "参照轮廓像素",
           "修正前不含花瓣", "修正前含花瓣", "修正后不含花瓣", "修正后含花瓣"]


def counts(rows, side):
    ordinary = [r[side] / r[4] for r in rows]
    decorated = [r[side + 1] / r[4] for r in rows]
    return dict(hidden=decorated.count(0), scenery=sum(p < .995 for p in ordinary),
                combined=sum(p < .995 for p in decorated), minimum=min(ordinary),
                withPetals=min(decorated), maxPetals=max(r[side] - r[side + 1] for r in rows))


def check(table, data, folder, pck):
    require(data["pck"] == pck and pck != data["prior"], "garden pack identity")
    require(file_sha(folder / "garden-sweep.csv") == data["table"], "garden coverage file")
    settings = {tuple(pair) for pair in data["settings"]}
    rows = [(int(a), float(p), float(z), *map(int, rest)) for a,p,z,*rest in table]
    require(len(rows) == data["views"] == 1296 and len(settings) == 6, "six court lenses")
    expected = {(a,p,z,t) for a in range(0,360,15) for p,z in settings for t in TICKS}
    require({r[:4] for r in rows} == expected, "court viewpoints")
    for _,_,_,_,size,early,full,current,final in rows:
        require(48 <= size <= 320*180 and 0 <= full <= early <= size and 0 <= final <= current <= size,
                "inconsistent camera masks")
    require(counts(rows,5) == data["before"] and counts(rows,7) == data["after"], "court counts")
    require(data["before"]["hidden"] > 0 and data["after"]["scenery"] == data["after"]["hidden"] == 0,
            "court blocked by scenery")
    require(data["after"]["withPetals"] > .98, "large foreground particle")
    require(data["first"] == 18 and data["last"] == 49 and data["focus"] == 33, "toss timestamps")
    for i in range(data["first"],data["last"]+1):
        for version in ["a", "b"]:
            name = f"toss/{version}-{i:02d}.webp"
            require(file_sha(folder / name) == data["images"][name], "garden replay "+name)
    require(len(data["images"]) == 64, "toss photos")
    return data


def build(d: Path, out: Path, sha: str, previous="14", current="15"):
    receipt = dict(prior=json.loads((d / f"pack{previous}/builds.json").read_text())["indexSha256"],
                   pck=sha, script=file_sha(ROOT / "verification/garden_orbit.gd"),
                   shader=file_sha(ROOT / "project/shaders/coast_court.gdshader"),
                   first=18, last=49, focus=33, images={})
    output = out / "toss"
    output.mkdir(exist_ok=True,parents=True)
    readings = []
    schedules = []
    for tag, side, source in [(previous,"a",receipt["prior"]), (current,"b",sha)]:
        for kind, test in [("canopy","garden_orbit"), ("love","companions_reel")]:
            body = (d / (kind+tag+".log")).read_text()
            require("SOURCE_PCK "+source in body and "OFFSCREEN_OK "+test in body and
                    not re.search(r"^(?:ERROR:|SCRIPT ERROR|SHADER ERROR|BOOK FAIL|FAIL )",body,re.M),
                    "court "+kind+tag)
        sweep = json.loads((d / ("canopy"+tag) / "sweep.json").read_text())
        require(sweep["control"] == (side=="a") and len(sweep["rows"]) == sweep["views"] == 1296 and
                sweep["bearings"] == 24, "unexpected sweep "+tag)
        readings.append(sweep)
        folder = d / ("love"+tag)
        cues = json.loads((folder / "moments.json").read_text())
        schedules.append(cues)
        for i in range(receipt["first"],receipt["last"]+1):
            photo = folder / f"take-{cues['throw']+i:04d}.webp"
            name = f"toss/{side}-{i:02d}.webp"
            require(photo.stat().st_size>2400, "empty photo "+name)
            shutil.copyfile(photo, out/name)
            receipt["images"][name] = file_sha(photo)
    require(schedules[0] == schedules[1] and schedules[1]["throw"] == 350, "different return timing")
    a,b = readings
    require(a["settings"] == b["settings"], "different lens settings")
    rows = []
    for old, new in zip(a["rows"],b["rows"],strict=True):
        require(old[:4] == new[:4], "reference frames do not match")
        bearing, mode, tick, size = new[:4]
        rows.append((bearing * 15, *b["settings"][mode], tick, size, *old[4:], *new[4:]))
    table = out / "garden-sweep.csv"
    with table.open("w",encoding="utf-8-sig",newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(COLUMNS)
        writer.writerows(rows)
    receipt.update(views=len(rows), settings=b["settings"], before=counts(rows,5), after=counts(rows,7),
                   table=file_sha(table))
    for run, label in zip(readings, ["before", "after"],strict=True):
        require(receipt[label]["scenery"] == run["blocked"] and receipt[label]["combined"] == run["full_flags"],
                "unmatched totals")
    return check(rows,receipt,out,sha)
