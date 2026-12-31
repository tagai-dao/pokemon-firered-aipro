#!/usr/bin/env python3
"""Build offline visual comparisons from verification/close_check.gd."""
import argparse
import csv
import hashlib
import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "project"
DETAIL = PROJECT / "assets/coast/detail"
TARGET = ROOT / "docs/coast/live"
# Use the same four outfit names as the wrist menu.
TRAINERS = json.loads((PROJECT / "data/trainer_roles_zh.json").read_text())
PARTNERS = {"pikachu": "皮卡丘", "partner_eevee": "伊布"}
EXTRA = {29: "尼多兰", 32: "尼多朗", 83: "大葱鸭"}


def verify(path, reference):
    data = path.read_bytes()
    if hashlib.md5(data).hexdigest() != reference:
        raise ValueError(f"Re-render after asset change at {path}")
    return hashlib.sha256(data).hexdigest()


def build(source, output):
    rows = json.loads((source / "detail.json").read_text())
    expected = {f.stem for f in DETAIL.glob("*.res")}
    if len(rows) != len(expected) or {r["key"] for r in rows} != expected:
        raise ValueError("Incomplete or duplicated close tier")
    labels = json.loads((PROJECT / "data/i18n/zh_CN.json").read_text())
    cards = []
    indices = []
    for row in rows:
        key, subject = row["key"], row["subject"]
        path = row["source"].removeprefix("res://")
        a, b = row["triangles"]
        if a <= 0 or a * 4 != b or row["pixel_change"] <= 0 or row["side"] != 512:
            raise ValueError(f"Failed to render {key}")
        src = verify(PROJECT / path, row["source_md5"])
        hi = verify(DETAIL / f"{key}.res", row["resource_md5"])
        if key.isnumeric():
            kind, name = "图鉴", EXTRA.get(int(key), labels.get(subject))
        elif key in PARTNERS:
            kind, name = "随行", PARTNERS[key]
        else:
            kind, name = "人物", TRAINERS[key]
        if not name:
            raise ValueError(subject)
        for tag in ("", "-base"):
            if not (source / f"{key}{tag}.webp").is_file():
                raise ValueError(f"Missing {key}{tag}.webp")
        cards.append(dict(key=key, group=kind, name=name, label=subject, file=path,
                          base=a, detail=b, changed=row["pixel_change"], parts=row["surfaces"]))
        indices.append([key, kind, name, path, src, f"assets/coast/detail/{key}.res", hi,
                        a, b, row["pixel_change"], row["side"]])
    folder = output / "rigs"
    folder.mkdir(parents=True, exist_ok=True)
    for key in expected:
        for tag in ("", "-base"):
            image = f"{key}{tag}.webp"
            shutil.copyfile(source / image, folder / image)
    with (output / "characters.csv").open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.writer(f)
        writer.writerow(["编号", "分类", "名称", "源模型", "源文件 SHA256", "近景网格", "近景 SHA256",
                         "原三角面", "近景三角面", "差异像素", "边长"])
        writer.writerows(indices)
    (output / "actors-data.js").write_text(
        "const actors = " + json.dumps(cards, ensure_ascii=False, separators=(",", ":")) + ";\n")
    print(f"{len(cards)} pairs in {output}, {sum(r['detail'] for r in cards):,} triangles")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path, help="directory from close_check.gd with sheet both large")
    parser.add_argument("--output", type=Path, default=TARGET)
    args = parser.parse_args()
    build(args.source, args.output)
