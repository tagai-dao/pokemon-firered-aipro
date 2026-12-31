"""Cross-check 151 Hall of Fame portraits against the stance survey.

Run after motion_evidence.py. The portrait verification renders at 1280×720.
"""
import argparse
import csv
import hashlib
import json
from pathlib import Path
from motion_evidence import ACTIONS, OUT, read


def validate(box, limit=1280):
    x, y, right, bottom = box
    if not (0 < x < right < limit and 0 < y < bottom < 720):
        raise ValueError(f"Portrait outside frame {box}")


def build(podium, survey):
    rows = read(survey)
    motion = json.loads((OUT/"motion-data.js").read_text().split("=",1)[1].rstrip(";\n"))
    images = json.loads((podium/"bounds.json").read_text())
    dest = OUT/"podium"
    dest.mkdir(exist_ok=True, parents=True)
    hashes, dataset, records = {}, [], []

    def copy(stem):
        if stem not in hashes:
            source = (podium/(stem+".webp")).read_bytes()
            if (source[8:16] != b"WEBPVP8 " or
                    [int.from_bytes(source[i:i+2],"little") for i in (26,28)] != [1280,720]):
                raise ValueError(f"Render {stem} expected 1280×720")
            hashes[stem] = hashlib.sha256(source).hexdigest()
            (dest/(stem+".webp")).write_bytes(source)
        return hashes[stem]

    for n in range(1,152):
        info, image, motion_row = rows[n], images[str(n)], motion[n-1]
        name = info["label"]
        if image["name"]!=name or motion_row["name"]!=name or n!=motion_row["n"]:
            raise ValueError(f"Species mismatch {n}")
        if not image["safe"] or len(image["frames"])!=6:
            raise ValueError(f"Check camera {n}")
        for frame in [*image["frames"], image["bounds"]]:
            validate(frame, 1280*.598)
        validate(image["group"])
        first = (n-1)//6*6+1
        sig = copy(f"award-{n:03d}")
        group_sig = copy(f"team-{first:03d}")
        traces = [info["view"][a]["low"] for a in ACTIONS]
        if any(min(t)!=lo or max(t)!=hi or len(t)!=40 for t,lo,hi in zip(traces,motion_row["lo"],motion_row["hi"],strict=True)):
            raise ValueError(f"Rebuild motion_evidence for {n}")
        dataset.append({"id":n, "team":first, "bounds":image["bounds"], "group":image["group"],
                        "levels":traces})
        records.append([n, motion_row["zh"], name, len(image["frames"]), *image["bounds"], first, *image["group"], sig, group_sig])
    if len(set(hashes.values()))!=177:
        raise ValueError("Repeated or missing portraits")
    (OUT/"hall-data.js").write_text("window.HALL="+json.dumps(dataset, separators=(",",":"))+";\n")
    with (OUT/"hall.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["编号","中文","物种","单人采样帧","左","上","右","下","队首编号","合影左","合影上","合影右","合影下","独照 SHA256","合影 SHA256"])
        writer.writerows(records)
    print(f"Hall verified. {len(records)} individuals, {len(hashes)-len(records)} teams, 906 portrait samples.")


if __name__=="__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for key in ("podium", "survey"):
        cli.add_argument(key, type=Path)
    build(**vars(cli.parse_args()))
