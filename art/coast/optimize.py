#!/usr/bin/env python3
"""Check shipped GLBs or stage the Tripo facades used here.

There are no network operations. Never write into the source directory.
The source filenames vary by language, so identify each known GLB by length
and SHA-256. A reduction is kept only when the pinned native exporter and
the tuned geometry settings produce the recorded intermediate.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

BASE = Path(__file__).resolve().parent
ASSETS = BASE.parents[1] / "project/assets/coast"
PLAN = json.loads((BASE / "facades.json").read_text())


def checksum(path):
    out = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(2**20), b""):
            out.update(block)
    return out.hexdigest()


def inventory(path):
    with path.open("rb") as f:
        magic, version, length, n, section = struct.unpack("<4sIII4s", f.read(20))
        if (magic, version, length, section) != (b"glTF", 2, path.stat().st_size, b"JSON") or n > length - 20:
            raise ValueError(f"Invalid GLB header in {path}")
        model = json.loads(f.read(n))
    parts = {node["name"] for node in model["nodes"] if "mesh" in node}
    counts = [model["accessors"][p["indices"]]["count"]
              for mesh in model["meshes"] for p in mesh["primitives"]]
    if not counts or any(v % 3 for v in counts):
        raise ValueError(f"Invalid triangle count in {path}")
    return parts, sum(counts) // 3


def check(names):
    before = after = 0
    for name in names:
        data = json.loads((ASSETS / (name + ".json")).read_text())
        parts, count = inventory(ASSETS / (name + ".glb"))
        meta = PLAN[name]
        if not {"ScreenWest", "ScreenEast", "Court"} <= parts:
            raise ValueError(name + " lost a moving door")
        if count != meta["playable_faces"] or count != data["triangles"]:
            raise ValueError(name + " has different triangles")
        x0, x1, y0, y1 = data["opening"]
        if x0 >= 0 or x1 <= 0 or y0 >= y1:
            raise ValueError(name + " has an invalid doorway")
        before += meta["triangles"]
        after += count
        print(f"{name:<16} {meta['triangles']:>9,} -> {count:>8,}  W {x1 - x0:.2f}  H {y1 - y0:.2f}")
    print(f"Total {before:,} -> {after:,} ({(1 - after/before)*100:.2f}% fewer triangles)")


def find_sources(root, names):
    sizes = {PLAN[k]["bytes"]: k for k in names}
    found = {}
    for candidate in sorted(root.glob("*.glb")):
        if candidate.is_symlink() or not candidate.is_file():
            continue
        key = sizes.get(candidate.stat().st_size)
        if key and checksum(candidate) == PLAN[key]["source_sha256"]:
            found[key] = candidate
    missing = sorted(set(names) - found.keys())
    if missing:
        raise FileNotFoundError("No matching local source for " + ", ".join(missing))
    return found


def stage(inputs, dest, executable):
    dest.mkdir(exist_ok=True, parents=True)
    for name, source in inputs.items():
        data = PLAN[name]
        path = dest / (name + ".glb")
        if path.exists():
            if checksum(path) != data["reduced_sha256"]:
                raise FileExistsError(f"Different output already present at {path}")
            print(f"Verified cached {name}")
            continue
        with tempfile.TemporaryDirectory(dir=dest) as work:
            result = Path(work) / path.name
            subprocess.run([executable, "-i", str(source), "-o", str(result),
                            "-noq", "-si", str(data["si"]), "-se", str(data["se"]),
                            "-sp", "-sv", "-v"], check=True)
            if checksum(result) != data["reduced_sha256"]:
                raise ValueError(f"{name} differs from the pinned reduction. Use native gltfpack 1.3 on macOS.")
            result.rename(path)
            print(f"Staged {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="*", metavar="name", help="Default: all calibrated buildings")
    parser.add_argument("--source", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--gltfpack", default="gltfpack")
    args = parser.parse_args()
    names = args.names or list(PLAN)
    if any(name not in PLAN for name in names):
        parser.error("Use names from facades.json")
    if bool(args.source) != bool(args.out):
        parser.error("Provide both --source and --out, or neither for a shipped asset check")
    if args.source:
        if args.source.resolve() == args.out.resolve():
            parser.error("Use a separate directory for the reduced models")
        packer = shutil.which(args.gltfpack)
        if not packer:
            parser.error("Pass --gltfpack with the path to gltfpack 1.3")
        stage(find_sources(args.source, names), args.out, packer)
    else:
        check(names)


if __name__ == "__main__":
    main()
