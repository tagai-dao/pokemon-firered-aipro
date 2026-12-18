#!/usr/bin/env python3
"""Split a Godot 4.7 web PCK into opening assets and a world pack, without changing any resource."""
from collections import defaultdict
import argparse
import json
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
EARLY_WORLD_ACTORS = frozenset({
    "oak", "blue", "mother", "clerk_male", "clerk_female",
    "youngster", "lass", "gentleman", "scientist", "nurse_joy",
})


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


def split(source, output_dir=None, local=False, native=False):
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
    # Static script preloads must remain available before the first scene. Read
    # their literal resource paths rather than moving their imports blindly.
    preloaded = set()
    if native:
        for script in (Path(__file__).resolve().parents[1] / "project/scripts").rglob("*.gd"):
            preloaded.update(re.findall(r'preload\("res://([^"\n]+)"\)', script.read_text()))
    native_kits = defaultdict(set)
    if native:
        project = Path(__file__).resolve().parents[1] / "project"
        kits = [p.name for p in (project / "assets/models").iterdir() if p.is_dir()]
        for map_path in (project / "data/maps").glob("*.json"):
            text = map_path.read_text()
            # Signposts and other placed props are exported on scene nodes.
            scene = project / "scenes/world/zones" / (map_path.stem + ".tscn")
            if scene.is_file():
                text += "\n" + scene.read_text()
            for kit in kits:
                if kit + "/" in text:
                    native_kits[kit].add("zone-" + map_path.stem)
        for scene in (project / "scenes/interiors").rglob("*.tscn"):
            relative = scene.relative_to(project / "scenes/interiors")
            if len(relative.parts) < 2:
                continue
            text = scene.read_text()
            for script in re.findall(r'path="res://(scripts/interiors/[^"\n]+\.gd)"', text):
                script_path = project / script
                if script_path.exists():
                    source_text = script_path.read_text()
                    text += source_text
                    # Interior directors can furnish rooms dynamically, outside the scene.
                    for director in re.findall(r'preload\("res://(scripts/story/[^"]+\.gd)"\)', source_text):
                        if (project / director).is_file():
                            text += (project / director).read_text()
            for kit in kits:
                if kit + "/" in text:
                    native_kits[kit].add("town-" + relative.parts[0])
    def pack_for(path):
        path = path.removeprefix("res://")
        source = Path(path.removesuffix(".import"))
        if native:
            original = path.removesuffix(".import").removesuffix(".remap")
            if original in preloaded:
                return "boot"
            if path.startswith("data/maps/") and path.endswith(".json"):
                return "zone-" + source.stem
            if original.startswith("assets/models/title_rock"):
                return "boot"
            if path.startswith("assets/models/"):
                kit = path.split("/")[2]
                if kit in {"kenney", "gym_kit"}:
                    return "world"
                regional = {"cerulean_gym_kit": "town-cerulean",
                            "indigo_kit": "zone-indigo_plateau",
                            "indigo_arena_kit": "town-indigo_plateau",
                            "indigo_hall_kit": "town-indigo_plateau"}
                if any(p.startswith("assets/models/" + kit + "/") for p in preloaded):
                    return "boot"
                if kit in regional:
                    native_kits[kit].add(regional[kit])
                return "kit-" + kit if native_kits[kit] else "world"
            if original == "assets/textures/weather_empty.png" or original.startswith("assets/textures/interior/rock/rock_face_03_"):
                return "boot"
            if (original.startswith((
                "assets/textures/",
                "assets/sprites/indigo/",
                "assets/sprites/picnic/",
                "assets/vfx/moves/",
                "assets/ui/town_map/",
                "assets/ui/cooking/",
                "assets/ui/badges/",
                "assets/evolution/",
                "data/wiki/",
            )) or original in {
                "assets/ui/league_bracket.png",
                "assets/ui/league_ranking.png",
                "assets/ui/portraits/vs.png",
                "assets/ui/portraits/blue_battle.png",
                "assets/ui/portraits/blue_possessed_battle.png",
                "assets/ui/portraits/green_battle.png",
                "assets/ui/portraits/red_battle.png",
            }):
                return "world"
            if original.startswith("assets/pokemon/") and not original.startswith("assets/pokemon/nidorino/") and (
                "/pmd/" in original or Path(original).name in {"front.png", "back.png", "overworld.png"}
            ):
                return "world"
            if original.startswith("assets/audio/sfx/") and not original.startswith((
                "assets/audio/sfx/ui/",
                "assets/audio/sfx/pokemon/",
            )):
                return "world"
            if original.startswith("assets/audio/cries/") and Path(original).stem not in {"nidorino", "charizard"}:
                return "world"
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
                    if actor.removeprefix("lets_go_") in EARLY_WORLD_ACTORS:
                        return "world"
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
    if native:
        dependencies = defaultdict(list)
        for kit, areas in native_kits.items():
            if "kit-" + kit in groups:
                for area in sorted(areas):
                    dependencies[area].append("kit-" + kit)
        for area in dependencies:
            groups[area]  # A dependency-only area still needs a mountable PCK.
        ((output_dir or source.parent) / "native-dependencies.json").write_text(json.dumps(dependencies, sort_keys=True))
    for suffix, entries in groups.items():
        target = (output_dir or source.parent) / f"index-{suffix}.pck"
        write_pack(target, raw, header, base, entries)
        print(f"{target}: {len(entries)} entries, {target.stat().st_size / 2**20:.1f} MiB")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", type=Path)
    split(parser.parse_args().pack)
