#!/usr/bin/env python3
"""Export the web build from a temporary copy with compact trainer textures."""
import argparse
import gzip
import json
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def stage_project(source, destination):
    """Both the Studio preview and the full export use this isolated snapshot."""
    if destination.exists() or destination.resolve().is_relative_to(source.resolve()):
        raise ValueError("Use a new staging directory outside the project")
    if sys.platform == "darwin" and (source / ".godot/imported").is_dir():
        subprocess.run(["/bin/cp", "-cR", str(source), str(destination)], check=True)
    else:
        shutil.copytree(source, destination, ignore=shutil.ignore_patterns(".godot"))
    configure_web_copy(destination)


def write_foliage(project, folder, name, cards):
    # Keep small fixtures as JSON. For large maps preserve every coordinate
    # and the existing pack stem, using the Web preset's *.bin include.
    path = project / "data" / folder / name
    path.parent.mkdir(exist_ok=True)
    data = json.dumps(cards, separators=(",", ":")).encode()
    # Larger datasets must stay on the JSON path. The runtime caps gzip
    # expansion at 64 MiB per file to keep corrupt headers from exhausting RAM.
    if 4096 <= len(data) <= 64 * 1024 * 1024:
        compressed = gzip.compress(data, compresslevel=6, mtime=0)
        if len(compressed) < len(data):
            data = compressed
            path = path.with_suffix(".bin")
    path.write_bytes(data)
    return "res://" + path.relative_to(project).as_posix()


def configure_web_copy(project):
    presets = project / "export_presets.cfg"
    first, separator, rest = presets.read_text().partition("[preset.1]")
    first = first.replace(
        'exclude_filter="addons/webrtc_native/*"',
        'exclude_filter="addons/webrtc_native/*,marketing/*"',
    )
    presets.write_text(first + separator + rest)

    # Terrain authoring JSON in 0.5.4 contains millions of whitespace bytes.
    # Compact only the temporary copy so the editor data stays diffable.
    for path in (project / "data/maps").glob("*.json"):
        data = json.loads(path.read_text())
        if "foliage_cards" in data:
            cards = data.pop("foliage_cards")
            data["mobile_foliage_file"] = write_foliage(project, "mobile_foliage", path.name, cards[::5])
            data["foliage_file"] = write_foliage(project, "zone_foliage", path.name, cards)
        path.write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False))

    texture_dir = project / "assets/textures"
    color_maps = [
        path for path in texture_dir.rglob("*.import")
        if path.name.endswith((".jpg.import", ".png.import"))
        and not re.search(r"_(nor|normal|rough|ao|mask|metal)(?:[_.]|$)", path.name, re.I)
        and path.with_suffix("").stat().st_size >= 128 * 1024
    ]
    actors = [
        path for path in (project / "assets/aipro_3d").glob("lets_go_*.png.import")
        if re.search(r"_(col|albedo|diffuse)(?:[_.]|$)", path.name, re.I)
    ]
    # Full-size authored JPEG colour maps become disproportionately large
    # when losslessly reimported with mipmaps. Only recompress photographic
    # colour and the travel previews. Keep normal and packed channels intact.
    coast = project / "assets/coast"
    travel = set((coast / "postcards").rglob("*.webp.import"))
    travel.update(p for p in coast.glob("*.jpg.import")
                  if re.search(r"_(Paint|Colour|Cotyledon)\.jpg\.import$",p.name))
    # These full-resolution hand-painted colour maps are sampled as colour,
    # unlike swells (packed wave data) and leaf silhouettes (alpha cutouts).
    artwork = {coast / (name + ".png.import") for name in
               ("folio", "valley", "strata", "cloudbook", "bark")}
    artwork = {p for p in artwork if p.is_file()}
    for sidecar in [*color_maps, *actors, *sorted(travel | artwork)]:
        text = sidecar.read_text()
        if "compress/mode=0\n" not in text:
            continue
        text = text.replace("compress/mode=0\n", "compress/mode=1\n")
        quality = "0.96" if sidecar in artwork else "0.93" if sidecar in travel else "0.86"
        text = re.sub(r"(?m)^compress/lossy_quality=.*$", "compress/lossy_quality=" + quality, text)
        text = re.sub(r"(?m)^detect_3d/compress_to=.*$", "detect_3d/compress_to=0", text)
        sidecar.write_text(text)
        for relative in re.findall(r'path="res://(\.godot/imported/[^"]+\.ctex)"', text):
            texture = project / relative
            texture.unlink(missing_ok=True)
            texture.with_suffix(".md5").unlink(missing_ok=True)


def mobile_textures(project):
    # These textures use normalized UVs on meshes. Pixel-indexed UI and battle
    # animation sheets keep their authored dimensions.
    for folder in ["sprites/foliage", "models", "textures", "aipro_3d"]:
        limit = 256 if folder == "models" else 512
        for sidecar in (project / "assets" / folder).rglob("*.import"):
            text = sidecar.read_text()
            if 'importer="texture"' not in text:
                continue
            updated = text.replace("process/size_limit=0", f"process/size_limit={limit}")
            if updated != text:
                sidecar.write_text(updated)
                for relative in re.findall(r'path="res://(\.godot/imported/[^"]+\.ctex)"', updated):
                    (project / relative).with_suffix(".md5").unlink(missing_ok=True)


def install_standalone_query(index):
    """The single-PCK HTML has no Studio loader to read preview parameters."""
    marker = 'const GODOT_CONFIG = '
    page = index.read_text(encoding='utf-8')
    bridge = """// Standalone local preview. Studio provides its own hooks before this script.
if (typeof window.aiproPreviewParam !== "function") {
    const local = ["127.0.0.1", "localhost", "[::1]"].includes(location.hostname);
    window.aiproLocalPreview = local;
    window.aiproPreviewParam = key => local && (key === "preview" || key === "gait")
        ? new URLSearchParams(location.search).get(key) || "" : "";
}
"""
    moments = (Path(__file__).parent / "public/moments.js").read_text(encoding="utf-8")
    version = re.search(r'^config/version="([0-9.]+)"', (Path(__file__).resolve().parents[1] / "project/project.godot").read_text(), re.M)[1]
    bridge += f'window.aiproVersion = "{version}";\n' + moments
    if bridge in page:
        return
    if page.count(marker) != 1:
        raise ValueError("Unrecognized local Web entry")
    index.write_text(page.replace(marker, bridge + marker), encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="directory that will receive index.html et al.")
    parser.add_argument("--godot", default="godot", help="Godot 4.7.1 executable")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--mobile-only", action="store_true", help="add mobile packs to an existing desktop export")
    mode.add_argument("--standalone", action="store_true", help="only build the local Web folder used by Studio")
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1] / "project"
    output = args.output.resolve()
    if output.is_relative_to(source):
        parser.error("Keep the output directory outside the project.")
    with tempfile.TemporaryDirectory(prefix="aipro-web-export-") as folder:
        copy = Path(folder) / "project"
        stage_project(source, copy)
        output.mkdir(parents=True, exist_ok=True)
        cmd = [args.godot, "--headless", "--path", str(copy)]
        def export(target):
            target.mkdir(exist_ok=True)
            subprocess.run(cmd + ["--import"], check=True)
            subprocess.run(cmd + ["--export-release", "Web Local", str(target / "index.html")], check=True)
            runpy.run_path(str(Path(__file__).with_name("split-web-pack.py")))["compact_web"](target)
            if not args.standalone:
                subprocess.run([sys.executable, str(Path(__file__).with_name("split-web-pack.py")),
                                str(target / "index.pck")], check=True)

        if not args.mobile_only:
            export(output)
            install_standalone_query(output / 'index.html')
            if args.standalone:
                return
        mobile_textures(copy)
        target = Path(folder) / "mobile"
        export(target)
        for pack in target.glob("index-*.pck"):
            if pack.name.startswith("index-mobile-"):
                continue
            desktop = output / pack.name
            if desktop.read_bytes() != pack.read_bytes():
                # Existing mobile-zone files already contain the reduced foliage data.
                alternate = output / pack.name.replace("index-", "index-mobile-", 1)
                if pack.name.startswith("index-zone-") and (target / alternate.name).exists():
                    shutil.copyfile(target / alternate.name, alternate)
                else:
                    shutil.copyfile(pack, alternate)



if __name__ == "__main__":
    main()
