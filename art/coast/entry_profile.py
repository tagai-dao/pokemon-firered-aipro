#!/usr/bin/env python3
"""Compile the 26-direction posed geometry survey into a small lookup table.

The rig is modelled at one metre. The camera applies the actor's actual
global transform every frame, including facing, hover and cast scale.
"""
from pathlib import Path
import argparse
import json

DEST = Path(__file__).resolve().parents[2] / "project/scripts/coast/arrival_fit.gd"


def generate(source, output=DEST):
    rows = json.loads(source.read_text())
    if {r["id"] for r in rows} != set(range(1, 152)) or len({r["name"] for r in rows}) != len(rows) or len(rows) != 151:
        raise ValueError("Missing or duplicate species in the camera profile")
    lines = [
        "extends RefCounted",
        "## Generated from the field rigs by verification/opening_shape.gd and",
        "## art/coast/entry_profile.py. Local space, nominal height one metre.",
        "const POINTS := {",
    ]
    total = 0
    for row in sorted(rows, key=lambda r: r["id"]):
        edges = row["extrema"]
        if row["vertices"] <= 0 or not 5 <= len(edges) <= 26:
            raise ValueError(f"Invalid posed surface for {row['name']}")
        if any(len(pt) != 3 or any(not isinstance(x, int) or abs(x)>15000 for x in pt) for pt in edges):
            raise ValueError("Invalid units")
        total += len(edges)
        label = json.dumps(row["name"], ensure_ascii=False)
        lines.append(f"\t{label}:[")
        vect = ["Vector3(" + ",".join(f"{v/1000:.3f}" for v in pt) + ")," for pt in edges]
        lines.extend("\t\t"+"".join(vect[i:i+4]) for i in range(0,len(vect),4))
        lines.append("\t],")
    lines.append("}")
    output.write_text("\n".join(lines)+"\n")
    print("Stored",total,"extreme points from",len(rows),"species")


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("--out",type=Path,default=DEST)
    options=p.parse_args()
    generate(options.source,options.out)
