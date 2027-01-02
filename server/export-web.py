#!/usr/bin/env python3
"""Export the web build from a temporary copy with compact trainer textures."""
import argparse
import gzip
import json
import re
import runpy
import shutil
import struct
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


def index_script_dependencies(project):
    # Exported GDScript does not expose its nested preload() dependencies
    # through ResourceLoader.get_dependencies. Record only literal scripts.
    dependencies = {}
    pattern = re.compile(r"""(?:preload\s*\(\s*|extends\s+)["'](res://[^"']+\.gd)["']""")
    for path in sorted((project / "scripts").rglob("*.gd")):
        direct = list(dict.fromkeys(pattern.findall(path.read_text())))
        if direct:
            dependencies["res://" + path.relative_to(project).as_posix()] = direct
    (project / "data/web_scripts.json").write_text(json.dumps(dependencies, separators=(",", ":")))


def share_kit_textures(folder):
    """Share identical imported images within one pack, only in the Web copy.

    Godot names an embedded image after its GLB. Even when the PCK stores
    identical bytes once, each path causes a fresh decode and GPU upload.
    Point duplicate image records at the same existing sibling file.
    """
    groups = {}
    for image in sorted(folder.iterdir()):
        if image.suffix not in (".jpg", ".png", ".webp") or image.stat().st_size < 32768:
            continue
        sidecar = image.with_name(image.name + ".import")
        if not sidecar.is_file():
            continue
        _, separator, params = sidecar.read_text().partition("[params]")
        if separator:
            groups.setdefault((image.read_bytes(), params), []).append(image.name)
    aliases = {}
    for (pixels, _), names in groups.items():
        if len(names) < 2:
            continue
        shared = min(names, key=lambda s: (len(s), s))
        if re.fullmatch(r"[A-Za-z0-9_.-]+", shared):
            for name in names:
                if name != shared:
                    aliases[name] = shared, pixels
    if not aliases:
        return 0
    changed = 0
    extensions = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}
    for model in sorted(folder.glob("*.glb")):
        raw = model.read_bytes()
        if raw[:8] != b"glTF\x02\0\0\0" or raw[16:20] != b"JSON":
            continue
        split = 20 + struct.unpack_from("<I", raw, 12)[0]
        if raw[split + 4:split + 8] != b"BIN\0":
            continue
        info = json.loads(raw[20:split])
        before = changed
        for image in info.get("images", []):
            if "bufferView" not in image or "uri" in image or image.get("mimeType") not in extensions:
                continue
            name = model.stem + "_" + image.get("name", "") + extensions[image["mimeType"]]
            if name not in aliases:
                continue
            shared, pixels = aliases[name]
            view = info["bufferViews"][image["bufferView"]]
            start = split + 8 + view.get("byteOffset", 0)
            # Stale sidecars must never redirect a newly authored image.
            if view.get("buffer", 0) != 0 or raw[start:start + view["byteLength"]] != pixels:
                continue
            del image["bufferView"]
            image["uri"] = shared
            changed += 1
        if changed != before:
            # Only the JSON chunk changes. Geometry, animations and image
            # bytes stay intact at their original offsets inside the BIN.
            block = json.dumps(info, ensure_ascii=False, separators=(",", ":")).encode()
            block += b" " * (-len(block) % 4)
            size = 20 + len(block) + len(raw) - split
            model.write_bytes(raw[:8] + struct.pack("<II", size, len(block)) + b"JSON" + block + raw[split:])
    return changed


def configure_web_copy(project):
    index_script_dependencies(project)
    shared = sum(share_kit_textures(folder) for folder in sorted((project / "assets/models").glob("*_kit"))
                 if folder.is_dir())
    print("WEB_SHARED_IMAGES", shared, flush=True)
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
    # Kit JPEGs also include normal and packed maps. Select only known
    # base colours, including the shared atlases used by several models.
    kit_colors = {p for p in (project / "assets/models").glob("*_kit/*.jpg.import")
                  if re.search(r"(^|_)(basecolor|cd_(?:store|blocks_[ab]|towers|wide|street)|"
                               r"vm_(?:anchor|dock|tower|gates|lighthouses|small_cruise|ss_anne)|"
                               r"powerplant_(?:indoor_[ab]|machines|ruins|yard)|koga_gates)\.jpg\.import$",
                               p.name)}
    for sidecar in [*color_maps, *actors, *sorted(travel | artwork | kit_colors)]:
        text = sidecar.read_text()
        if "compress/mode=0\n" not in text:
            continue
        text = text.replace("compress/mode=0\n", "compress/mode=1\n")
        quality = "0.96" if sidecar in artwork or sidecar in kit_colors else "0.93" if sidecar in travel else "0.86"
        text = re.sub(r"(?m)^compress/lossy_quality=.*$", "compress/lossy_quality=" + quality, text)
        text = re.sub(r"(?m)^detect_3d/compress_to=.*$", "detect_3d/compress_to=0", text)
        sidecar.write_text(text)
        for relative in re.findall(r'path="res://(\.godot/imported/[^"]+\.ctex)"', text):
            texture = project / relative
            texture.unlink(missing_ok=True)
            texture.with_suffix(".md5").unlink(missing_ok=True)


    # Large facade textures are decoded and uploaded synchronously by WebGL.
    # Studio and standalone share this export, including on high-DPI phones.
    # Constrain only textures sampled by UV. Leave pixel-addressed sheets,
    # palettes, UI, and the editor project intact.
    for sidecar in coast.glob("*.jpg.import"):
        limit_texture(project, sidecar, 1024 if sidecar in travel else 512)
    for sidecar in (project / "assets/models").glob("*_kit/**/*.import"):
        limit_texture(project, sidecar, 768 if sidecar in kit_colors else 1024)
    for sidecar in (project / "assets/aipro_3d").glob("lets_go_*.png.import"):
        limit_texture(project, sidecar, 512)
    # TreeCards uses these only as a fallback if both 3D meshes are missing.
    # Keep the original normalized UVs and alpha, without making the first
    # map fetch two dozen 1K+ foliage textures even on the 3D path.
    for sidecar in (project / "assets/sprites/foliage/trees").rglob("*.png.import"):
        limit_texture(project, sidecar, 512)


def limit_texture(project, sidecar, limit):
    text = sidecar.read_text()
    if 'importer="texture"' not in text or sidecar.name == "shiny_palette.png.import":
        return
    match = re.search(r"(?m)^process/size_limit=(\d+)$", text)
    if not match or 0 < int(match[1]) <= limit:
        return
    updated = text[:match.start(1)] + str(limit) + text[match.end(1):]
    sidecar.write_text(updated)
    for relative in re.findall(r'path="res://(\.godot/imported/[^"]+\.ctex)"', updated):
        (project / relative).with_suffix(".md5").unlink(missing_ok=True)


def mobile_textures(project):
    for folder in ["sprites/foliage", "models", "textures", "aipro_3d"]:
        for sidecar in (project / "assets" / folder).rglob("*.import"):
            limit_texture(project, sidecar, 256 if folder == "models" else 512)
    for sidecar in (project / "assets/coast").glob("*.jpg.import"):
        limit_texture(project, sidecar, 512)


def install_standalone_query(index):
    """The single-PCK HTML has no Studio loader to read preview parameters."""
    marker = 'const GODOT_CONFIG = '
    page = index.read_text(encoding='utf-8')
    engine = index.with_name("index.js")
    if engine.exists():
        subprocess.run(["node", str(Path(__file__).with_name("web-engine.mjs")), str(engine)], check=True)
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


def run_godot(command):
    """Godot can exit successfully even after writing unreadable assets as empty files."""
    problem = None
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          encoding="utf-8", errors="replace") as process:
        for line in process.stdout:
            sys.stdout.write(line)
            if not problem and line.startswith(("ERROR:", "SCRIPT ERROR:", "SHADER ERROR:", "USER ERROR:")):
                problem = line.strip()
        status = process.wait()
    if status:
        raise subprocess.CalledProcessError(status, command)
    if problem:
        raise RuntimeError("Godot did not finish a clean Web export. " + problem)


def import_web_project(command):
    run_godot([*command, "--import"])
    # The single-threaded Web player cannot run these builders on workers.
    run_godot([*command, "--script", str(Path(__file__).resolve().with_name("bake-web.gd")),
               "--", "--no-analytics"])


def install_export(staged, output):
    # No files in a working preview are replaced until all requested imports
    # and exports have succeeded. Keep the entry point until last.
    output.mkdir(parents=True, exist_ok=True)
    for item in sorted(staged.iterdir(), key=lambda p: p.name == "index.html"):
        item.replace(output / item.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="directory that will receive index.html et al.")
    parser.add_argument("--godot", default="godot", help="Godot 4.7.1 executable")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--mobile-only", action="store_true", help="add mobile packs to an existing desktop export")
    mode.add_argument("--standalone", action="store_true", help="only build the local Web folder used by Studio")
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1] / "project"
    destination = args.output.resolve()
    if destination.is_relative_to(source):
        parser.error("Keep the output directory outside the project.")
    # Stage beside the destination. OS temp-file cleanup can evict old
    # timestamps preserved by a cloned project during a long import.
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".aipro-web-export-", dir=destination.parent) as folder:
        copy = Path(folder) / "project"
        stage_project(source, copy)
        output = destination if args.mobile_only else Path(folder) / "desktop"
        cmd = [args.godot, "--headless", "--path", str(copy)]
        splitter = runpy.run_path(str(Path(__file__).with_name("split-web-pack.py")))
        # Hosted Web can use the same area dependencies as Studio. Keep the
        # older split layout when adding mobile textures to a legacy export.
        grouped = not args.mobile_only or (output / "native-dependencies.json").is_file()
        def export(target):
            target.mkdir(exist_ok=True)
            import_web_project(cmd)
            if args.mobile_only and (not grouped or not splitter["has_field_catalog"](output / "index-boot.pck")):
                # Match older desktop bundles which have one file per city.
                (copy / splitter["FIELD_CATALOG"]).unlink(missing_ok=True)
            run_godot(cmd + ["--export-release", "Web Local", str(target / "index.html")])
            splitter["compact_web"](target)
            if not args.standalone:
                splitter["split"](target / "index.pck", native=grouped)

        if not args.mobile_only:
            export(output)
            install_standalone_query(output / 'index.html')
            if args.standalone:
                install_export(output, destination)
                return
        mobile_textures(copy)
        target = Path(folder) / "mobile"
        export(target)
        if grouped:
            def kit_links(folder):
                links = json.loads((folder / "native-dependencies.json").read_text())
                return {area: sorted(kits) for area, kits in links.items()}

            if kit_links(output) != kit_links(target):
                raise ValueError("Desktop and mobile area dependencies differ. Rebuild both exports together.")
        if args.mobile_only:
            for pack in target.glob("index-*.pck"):
                splitter["match_desktop_assets"](output / pack.name, pack)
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
        if not args.mobile_only:
            install_export(output, destination)



if __name__ == "__main__":
    main()
