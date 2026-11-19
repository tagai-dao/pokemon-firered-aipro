#!/usr/bin/env python3
"""Export the web build from a temporary copy with compact trainer textures."""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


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
            sidecar = project / "data/zone_foliage" / path.name
            sidecar.parent.mkdir(exist_ok=True)
            cards = data.pop("foliage_cards")
            sidecar.write_text(json.dumps(cards, separators=(",", ":")))
            mobile = project / "data/mobile_foliage" / path.name
            mobile.parent.mkdir(exist_ok=True)
            mobile.write_text(json.dumps(cards[::5], separators=(",", ":")))
            data["mobile_foliage_file"] = "res://data/mobile_foliage/" + path.name
            data["foliage_file"] = "res://data/zone_foliage/" + path.name
        path.write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False))

    portraits = project / "assets/ui/portraits"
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
    for sidecar in [*portraits.glob("*.png.import"), *color_maps, *actors]:
        text = sidecar.read_text()
        if "compress/mode=0\n" not in text:
            continue
        text = text.replace("compress/mode=0\n", "compress/mode=1\n")
        text = re.sub(r"(?m)^compress/lossy_quality=.*$", "compress/lossy_quality=0.86", text)
        text = re.sub(r"(?m)^detect_3d/compress_to=.*$", "detect_3d/compress_to=0", text)
        if sidecar.parent == portraits:
            text = text.replace("process/size_limit=0", "process/size_limit=512")
        sidecar.write_text(text)
        for relative in re.findall(r'path="res://(\.godot/imported/[^"]+\.ctex)"', text):
            texture = project / relative
            texture.unlink(missing_ok=True)
            texture.with_suffix(".md5").unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="directory that will receive index.html et al.")
    parser.add_argument("--godot", default="godot", help="Godot 4.7.1 executable")
    args = parser.parse_args()
    source = Path(__file__).resolve().parents[1] / "project"
    output = args.output.resolve()
    if output.is_relative_to(source):
        parser.error("Keep the output directory outside the project.")
    with tempfile.TemporaryDirectory(prefix="aipro-web-export-") as folder:
        copy = Path(folder) / "project"
        shutil.copytree(source, copy)
        configure_web_copy(copy)
        output.mkdir(parents=True, exist_ok=True)
        cmd = [args.godot, "--headless", "--path", str(copy)]
        subprocess.run(cmd + ["--import"], check=True)
        subprocess.run(cmd + ["--export-release", "Web Local", str(output / "index.html")], check=True)
    subprocess.run(
        [sys.executable, str(Path(__file__).with_name("split-web-pack.py")), str(output / "index.pck")],
        check=True,
    )


if __name__ == "__main__":
    main()
