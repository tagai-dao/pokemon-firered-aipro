"""Verify the complete contact pass and prepare the offline audit table.

Usage: python3 art/coast/motion_evidence.py <baseline> <survey> <fitting>
All three arguments are isolated output folders for stance_survey.gd.
"""
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT/"docs/coast/live"
SOURCE = ROOT/"project/assets/coast/support.res"
ACTIONS = ("Idle","Walk","Run")
NOTES = {
    18: "振翅，正常离地", 41: "振翅，正常离地", 50: "钻地，保留下沉",
    51: "钻地，保留下沉", 74: "漂浮", 142: "振翅，检查尾梢", 150: "原生动画", 151: "漂浮",
}


def read(folder, full=True):
    data = json.loads((folder/"stance.json").read_text())
    rows = {r["key"]:r for r in data}
    if len(rows)!=len(data) or (full and set(rows)!=set(range(1,152))):
        raise ValueError(f"Missing or repeated species in {folder}")
    for n, row in rows.items():
        for action in ACTIONS:
            sample = row["view"][action]
            if len(sample["low"])<20 or len(sample["low"])!=len(sample["top"]):
                raise ValueError(f"Not enough samples in {n} {action}")
            if any(not math.isfinite(y) or high<=y for y,high in zip(sample["low"],sample["top"],strict=True)):
                raise ValueError(f"Bad geometry {n} {action}")
    return rows


def build(before,after,assembly,output=OUT):
    old, new, support = read(before), read(after), read(assembly,False)
    verified = hashlib.sha256(SOURCE.read_bytes()).hexdigest()
    if verified!=hashlib.sha256((assembly/"support.res").read_bytes()).hexdigest():
        raise ValueError("Support geometry does not match calibration")
    labels = json.loads((ROOT/"project/data/i18n/zh_CN.json").read_text())
    table, index = [], []
    total=0
    for n in range(1,152):
        name = new[n]["label"]
        if name!=old[n]["label"]:
            raise ValueError(f"Name mismatch for {n}")
        zh = {29:"尼多兰",32:"尼多朗",83:"大葱鸭"}.get(n, labels.get(name,name))
        old_min=min(min(old[n]["view"][a]["low"]) for a in ACTIONS)
        low=[]; high=[]; frames=0
        for action in ACTIONS:
            series=new[n]["view"][action]["low"]
            low.append(min(series))
            high.append(max(series))
            frames+=len(series)
        total+=frames
        if min(low)<-.03 and n not in (50,51):
            raise ValueError(f"Review contact {n}, {min(low)}")
        note=NOTES.get(n,"")
        table.append([n,zh,name,frames,int(n in support),old_min,*[j for pair in zip(low,high) for j in pair],note])
        index.append({"n":n,"zh":zh,"name":name,"frames":frames,"support":n in support,"lo":low,"hi":high,"prior":old_min,"note":note})
    output.mkdir(exist_ok=True,parents=True)
    with (output/"motion.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        writer=csv.writer(stream,lineterminator="\n")
        writer.writerow(["编号","中文","物种","本轮采样帧","附加接触点","修正前最低点","待机下界","待机上界","步行下界","步行上界","奔跑下界","奔跑上界","说明"])
        writer.writerows(table)
    (output/"motion-data.js").write_text("window.MOTION="+json.dumps(index,ensure_ascii=False,separators=(",",":"))+";\n")
    other=[r for r in index if r["n"] not in (50,51)]
    print(f"{len(index)} actors, {total} frames, {len(support)} rigs with sparse support, min excluding burrowers {min(min(r['lo']) for r in other):.4f}")


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    for key in ("before","after","assembly"):
        cli.add_argument(key,type=Path)
    build(**vars(cli.parse_args()))
