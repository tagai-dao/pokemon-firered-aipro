"""Offline validation of the local single-PCK Web export and the Studio stream."""
from pathlib import Path
import argparse
import gzip
import hashlib
import json
import mmap
import re
import runpy
from verify_packs import ROOT, GAME, Mount, file_sha, log_assets, require, studio

VERSION = re.search(r'^config/version="([0-9.]+)"', (GAME / "project.godot").read_text(), re.M)[1]
REPORT = ROOT / "docs/coast/local-sync" / VERSION / "builds.json"


def tree(folder):
    return {p.relative_to(folder).as_posix(): file_sha(p)
            for p in sorted(folder.rglob("*")) if p.is_file()}


def check_maps(pck):
    """Compare both exported densities with the editor's map data."""
    read = runpy.run_path(str(ROOT / "server/split-web-pack.py"))["read_pack"]
    with pck.open("rb") as handle, mmap.mmap(handle.fileno(), 0, access=mmap.ACCESS_READ) as raw:
        _, base, rows = read(raw)
        files = {name.rstrip(b"\0").decode().removeprefix("res://"): (base + offset, size)
                 for name, offset, size, _, _ in rows}

        def payload(name):
            start, size = files[name]
            return raw[start:start + size]

        maps = sorted((GAME / "data/maps").glob("*.json"))
        require(bool(maps), "Missing map sources")
        baked = "data/web_scripts.json" in files
        if baked:
            require(bool(json.loads(payload("data/web_scripts.json"))), "Empty script dependency list")
            require(sum(key.startswith("data/web_geometry/vista/") and key.endswith(".res")
                        for key in files) >= 3, "Missing baked skyline meshes")
        checked = 0
        for path in maps:
            source = json.loads(path.read_text())
            exported = json.loads(payload("data/maps/" + path.name))
            if baked:
                if source.get("scatter"):
                    cache = f"data/web_geometry/{source['id']}/scatter.bin"
                    require(cache in files and files[cache][1] > 0, f"Missing scatter cache {cache}")
                for plateau in source.get("plateaus", ()):
                    if "round_rim" in plateau:
                        for part in ("top", "wall"):
                            mesh = f"data/web_geometry/{source['id']}/{plateau['id']}_{part}.res"
                            require(mesh in files and files[mesh][1] > 0, f"Missing rim mesh {mesh}")
            if "foliage_cards" in source:
                cards = source.pop("foliage_cards")
                for field, folder, step in (("foliage_file", "zone_foliage", 1),
                                            ("mobile_foliage_file", "mobile_foliage", 5)):
                    key = exported.pop(field).removeprefix("res://")
                    require(key in {f"data/{folder}/{path.stem}.{ext}" for ext in ("json", "bin")},
                            f"Unexpected foliage source {key}")
                    data = payload(key)
                    if key.endswith(".bin"):
                        data = gzip.decompress(data)
                        require(len(data) <= 64 * 1024 * 1024, f"Foliage expansion limit {key}")
                    require(json.loads(data) == cards[::step], f"Foliage changed {key}")
                    if baked:
                        cache = f"data/{folder}/draw/{path.stem}.bin"
                        require(cache in files and payload(cache).startswith(b"GCPF"),
                                f"Missing or invalid draw cache {cache}")
                    checked += 1
            require(exported == source, f"Map changed {path.name}")
        print("Verified", len(maps), "maps and", checked, "foliage datasets against project sources.")


def inspect(web, target):
    full = Mount("Web")
    full.load("full", web / "index.pck")
    check_maps(web / "index.pck")
    html = (web / "index.html").read_text()
    for name in ("index.pck", "index.wasm"):
        require(re.search(r'"' + re.escape(name) + r'"\s*:\s*' +
                          str((web / name).stat().st_size) + r'\b', html), "Web progress size " + name)
    local, extra = studio(target, web)
    local.verify_against(full)
    rows, assets = log_assets([full, local])
    require(len(rows) == sum(assets.values()), "Asset count mismatch")
    scripts = hashlib.sha256()
    for p in sorted((GAME / "scripts").rglob("*.gd")):
        scripts.update(f"{p.relative_to(GAME)} {file_sha(p)}\n".encode())
    web_hashes = tree(web)
    stream_hashes = tree(target)
    ledger = json.loads((target / "streaming-report.json").read_text())
    require(ledger["version"] == VERSION == json.loads((ROOT / "tagclaw-scenes.json").read_text())["version"],
            "Game, scene and Studio versions must match")
    require(json.loads((ROOT / "tagclawgame.json").read_text())["nativeRelease"]["directory"] ==
            "dist-streamed-" + VERSION, "Incorrect Studio directory")
    public = ROOT / "server/public"
    for document in (html, (target / "index.html").read_text()):
        require(f'window.aiproVersion = "{VERSION}";' in document and
                (public / "moments.js").read_text().strip() in document, "Version or moments bridge mismatch")
    for script in ("game-loader.js", "native-studio.js", "mobile-pack.js"):
        require(stream_hashes[script] == file_sha(public / script), "Stale Studio loader " + script)
    require(ledger["totalBytes"] == extra["networkBytes"], "Studio transfer mismatch")
    require(all(name == f"chunks/{digest}.bin" for name, digest in stream_hashes.items()
                if name.startswith("chunks/")), "Studio chunk filename does not match its content")
    return {"scope":"local-only", "indexSha256":web_hashes["index.pck"], "assets":assets,
            "scripts":scripts.hexdigest(), "Web":full.summary(), "Studio":local.summary() | extra,
            "webFiles":web_hashes, "studioFiles":stream_hashes}


def verify():
    recorded = json.loads(REPORT.read_text())
    require(inspect(ROOT / "web", ROOT / "dist-preview") == recorded, "Local build or scripts changed")
    release = json.loads((ROOT / "tagclawgame.json").read_text())["nativeRelease"]["directory"]
    for name in ("dist", release):
        require(tree(ROOT / name) == recorded["studioFiles"], "Out-of-sync Studio mirror " + name)
    print("Verified local Web, Studio and both mirrors. No production release.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", nargs=3, type=Path, metavar=("WEB", "STUDIO", "OUTPUT"))
    args = parser.parse_args()
    if args.stage:
        web, target, output = args.stage
        result = inspect(web, target)
        output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print("Verified",result["Web"]["files"],"mounted entries",result["Studio"]["files"],"Studio files")
    else:
        verify()
