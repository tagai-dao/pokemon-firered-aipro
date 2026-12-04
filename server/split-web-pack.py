#!/usr/bin/env python3
"""Split a Godot 4.7 web PCK into opening assets and a world pack, without changing any resource."""
from collections import defaultdict
import argparse
import re
import struct
from pathlib import Path

U32 = struct.Struct("<I")
ENTRY = struct.Struct("<QQ16sI")
HEADER = struct.Struct("<4sIIIIIQQ")
AUDIO_OPEN = {"oak.ogg", "title.ogg"}
# The main title, Oak's welcome, and the identity selector use these species and trainers.
OPEN_DEX = {"6", "33"}
OPEN_ACTORS = ("red", "elaine", "chase")


def deferred(name):
    name = name.removeprefix("res://").removesuffix(".import").removesuffix(".remap")
    if name.startswith("assets/audio/music/"):
        return Path(name).suffix in {".ogg", ".wav", ".mp3"} and Path(name).name not in AUDIO_OPEN
    if not name.startswith("assets/aipro_3d/"):
        return False
    if name.startswith("assets/aipro_3d/kanto/"):
        number = re.match(r"^(\d+)[_.]", Path(name).name)
        return not number or number.group(1) not in OPEN_DEX
    leaf = Path(name).name
    return not leaf.startswith(("charizard.", "nidorino.", *(
        prefix for actor in OPEN_ACTORS for prefix in (f"lets_go_{actor}.", f"lets_go_{actor}_")
    )))


def write_pack(out, raw, header, base, rows):
    with out.open("wb") as file:
        file.write(raw[:base])
        directory = []
        for name, offset, length, md5, flags in rows:
            aligned = (-file.tell()) % 32
            file.write(b"\0" * aligned)
            directory.append((name, file.tell()-base, length, md5, flags))
            file.write(raw[base + offset:base + offset + length])
        directory_offset = file.tell()
        file.write(U32.pack(len(directory)))
        for name, *entry in directory:
            file.write(U32.pack(len(name)))
            file.write(name)
            file.write(ENTRY.pack(*entry))
        file.seek(0)
        file.write(HEADER.pack(*header[:-1], directory_offset))


def split(source, output_dir=None, local=False):
    raw = source.read_bytes()
    header = HEADER.unpack_from(raw)
    magic, version, major, minor, _, flags, base, directory = header
    if (magic, version, major, minor, flags) != (b"GDPC", 4, 4, 7, 2):
        raise ValueError("Expected an unencrypted Godot 4.7 PCK with relative offsets")
    if not HEADER.size <= base <= directory <= len(raw) - U32.size:
        raise ValueError("Invalid PCK directory")
    count, = U32.unpack_from(raw, directory)
    pos = directory + U32.size
    rows = []
    companions = {}
    actors = sorted((p.stem for p in (Path(__file__).resolve().parents[1] / "project/assets/aipro_3d").glob("lets_go_*.glb")), key=len, reverse=True)
    def pack_for(path):
        path = path.removeprefix("res://")
        source = Path(path.removesuffix(".import"))
        # The local save picker validates scene paths before mounting the world pack.
        if local and path.removesuffix(".remap").endswith(".tscn"):
            return "boot"
        if local and path.startswith("data/zone_foliage/") and source.stem in {
            "pallet_town", "pallet_woods", "route_1", "route_21"
        }:
            return "world"
        if local and path.startswith("assets/models/indigo_kit/"):
            return "zone-indigo_plateau"
        if local and path.startswith(("assets/models/indigo_arena_kit/", "assets/models/indigo_hall_kit/")):
            return "town-indigo_plateau"
        if local and path.startswith(("assets/models/cave_kit/",
                                      "assets/models/cerulean_kit/", "assets/models/celadon_kit/",
                                      "assets/models/vermilion_kit/", "assets/models/powerplant_kit/")):
            return "world"
        if path.startswith("data/mobile_foliage/"):
            return "mobile-zone-" + source.stem
        if path.startswith("data/zone_foliage/"):
            return "zone-" + source.stem
        if path.startswith(("assets/sprites/foliage/", "assets/models/pewter_kit/", "assets/models/viridian_kit/", "assets/models/rock_kit/", "assets/models/pallet_kit/")):
            return "world"
        if path.startswith("new 3d assets/") or path.startswith("assets/pokemon/") and ("pmd_shiny/" in path or "_shiny.png" in path):
            return "world"
        if path.startswith("assets/ui/portraits/trainers/") and source.suffix == ".png":
            return "portrait-" + source.stem
        if deferred(path) and path.startswith("assets/aipro_3d/kanto/"):
            number = re.match(r"^(\d+)[_.]", source.name)
            if number:
                return "dex-" + number.group(1)
        if deferred(path) and path.startswith("assets/aipro_3d/lets_go_"):
            for actor in actors:
                if source.stem == actor or source.stem.startswith(actor + "_"):
                    return "actor-" + actor

        if path.startswith("assets/audio/music/") and source.stem in {
            "celadon", "cerulean", "cinnabar", "cave", "game_corner", "indoors", "lab", "lavender_town",
            "pallet_town", "pelago", "pewter_gym", "rocket_hideout", "silph_co", "viridian", "viridian_forest",
            "route_1", "route_3", "route_11", "route_24", "vermilion", "saffron"
        }:
            return "music-" + source.stem
        scene = path.removesuffix(".remap")
        if scene.startswith("scenes/world/zones/") and scene.endswith(".tscn"):
            return "zone-" + Path(scene).stem
        if scene.startswith("scenes/interiors/") and len(scene.split("/")) == 4 and scene.endswith(".tscn"):
            return "town-" + scene.split("/")[2]
        return "world" if deferred(path) else "boot"
    for _ in range(count):
        size, = U32.unpack_from(raw, pos)
        pos += U32.size
        name = raw[pos:pos+size]
        pos += size
        offset, length, digest, file_flags = ENTRY.unpack_from(raw, pos)
        pos += ENTRY.size
        if file_flags or base + offset + length > directory:
            raise ValueError("Unsupported or invalid pack entry")
        path = name.rstrip(b"\0").decode()
        rows.append((path, (name, offset, length, digest, file_flags)))
        if path.endswith((".import", ".remap")):
            content = raw[base + offset:base + offset + length]
            for value in re.findall(rb'"res://(\.godot/[^"]+)"', content):
                key = value.decode()
                owner = pack_for(path)
                companions[key] = owner if companions.get(key, owner) == owner else 'boot'

    groups = defaultdict(list)
    mobile_zones = {pack_for(path) for path, row in rows if path.removeprefix("res://").startswith("data/mobile_foliage/")}
    for path, row in rows:
        key = path.removeprefix("res://")
        owner = companions.get(key, pack_for(path))
        groups[owner].append(row)
        if "mobile-" + owner in mobile_zones and not key.startswith("data/zone_foliage/"):
            groups["mobile-" + owner].append(row)
    if not groups["world"] or not groups["boot"]:
        raise ValueError("Expected two nonempty packs")
    for suffix, entries in groups.items():
        target = (output_dir or source.parent) / f"index-{suffix}.pck"
        write_pack(target, raw, header, base, entries)
        print(f"{target}: {len(entries)} entries, {target.stat().st_size / 2**20:.1f} MiB")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path)
    split(parser.parse_args().pack)
