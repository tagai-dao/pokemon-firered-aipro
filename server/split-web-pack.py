#!/usr/bin/env python3
"""Split a Godot 4.7 web PCK into opening assets and a world pack, without changing any resource."""
from collections import defaultdict
import argparse
import json
import mmap
import tempfile
import re
import struct
from pathlib import Path

U32 = struct.Struct("<I")
ENTRY = struct.Struct("<QQ16sI")
HEADER = struct.Struct("<4sIIIIIQQ")
AUDIO_OPEN = {"oak.ogg", "title.ogg"}
# The main title, Oak's welcome, and the identity selector use these species and trainers.
OPEN_DEX = {"6", "33"}
# SkyRider.fit() binds bones synchronously on mount. A newly created party,
# a loaded save or a direct flight can get here without ever showing dex 149.
# Keep the rig and its texture sidecars with the saddle, after the title.
WORLD_DEX = frozenset({"149"})
OPEN_ACTORS = ("red", "elaine", "chase", "oak", "blue")
# The live prologue builds its set and trainer accessories through load().
OPEN_COAST = frozenset({
    "gallery.glb", "folio.png", "tidewatch.glb", "bedroll.glb",
    "canteen.glb", "support.res",
})
EARLY_WORLD_ACTORS = frozenset({
    "green", "mother", "clerk_male", "clerk_female",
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
        # Keep every logical resource (including its UID and remap), but share
        # identical payloads inside this PCK only. Always compare real bytes.
        stored = {}
        for name, offset, length, md5, flags in rows:
            start = base + offset
            key = (length, md5, flags)
            previous = stored.get(key)
            if previous is not None:
                old, relative = previous
                if old == start or raw[old:old+length] == raw[start:start+length]:
                    directory.append((name, relative, length, md5, flags))
                    continue
            aligned = (-file.tell()) % 32
            file.write(b"\0" * aligned)
            relative = file.tell() - base
            stored[key] = (start, relative)
            directory.append((name, relative, length, md5, flags))
            file.write(raw[start:start+length])
        directory_offset = file.tell()
        file.write(U32.pack(len(directory)))
        for name, *entry in directory:
            file.write(U32.pack(len(name)))
            file.write(name)
            file.write(ENTRY.pack(*entry))
        file.seek(0)
        file.write(HEADER.pack(*header[:-1], directory_offset))


def read_pack(raw):
    header = HEADER.unpack_from(raw)
    magic, version, major, minor, _, flags, base, directory = header
    if (magic, version, major, minor, flags) != (b"GDPC", 4, 4, 7, 2):
        raise ValueError("Expected an unencrypted Godot 4.7 PCK with relative offsets")
    if not HEADER.size <= base <= directory <= len(raw) - U32.size:
        raise ValueError("Invalid PCK directory")
    count, = U32.unpack_from(raw, directory)
    pos = directory + U32.size
    rows = []
    for _ in range(count):
        size, = U32.unpack_from(raw, pos)
        pos += U32.size
        name = raw[pos:pos+size]
        pos += size
        offset, length, digest, file_flags = ENTRY.unpack_from(raw, pos)
        pos += ENTRY.size
        if file_flags or base + offset + length > directory:
            raise ValueError("Unsupported or invalid pack entry")
        rows.append((name, offset, length, digest, file_flags))
    return header, base, rows


def compact_web(folder):
    """Rebuild the standalone export and its progress metadata in staging."""
    source = folder / "index.pck"
    html = folder / "index.html"
    with tempfile.TemporaryDirectory(dir=folder) as work:
        new = Path(work) / source.name
        with source.open("rb") as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as raw:
            header, base, entries = read_pack(raw)
            # A failed resource read can leave a well-formed directory entry
            # for an unusable scene, script or texture. Reject it before split.
            for name, _, size, *_ in entries:
                path = name.rstrip(b"\0")
                if not size and path.endswith((b".ctex", b".ctexarray", b".ctex3d", b".gdc",
                                               b".res", b".scn", b".import", b".remap", b".json")):
                    raise ValueError(f"Empty exported resource {path.decode()}")
            write_pack(new, raw, header, base, entries)
        if new.stat().st_size >= source.stat().st_size:
            return
        page, count = re.subn(r'("index\.pck"\s*:\s*)' + str(source.stat().st_size) + r'\b',
                              lambda m: m[1] + str(new.stat().st_size), html.read_text())
        if count != 1:
            raise ValueError("Unexpected Web fileSizes metadata")
        new.replace(source)
        html.write_text(page)


def split(source, output_dir=None, local=False, native=False):
    with source.open("rb") as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as raw:
        _split(source, raw, output_dir, local, native)


# A model can depend on another model's extracted texture. Keep connected
# files together, including colour variants selected by Props at runtime.
def field_groups(files, dependencies):
    models = sorted(dependencies, key=len, reverse=True)
    if not all(re.fullmatch(r"[a-z0-9_][a-z0-9_-]*", key) for key in models):
        return []
    if set(models) != {name[:-4] for name in files if name.endswith(".glb")}:
        return []  # Preserve the original whole kit with incomplete metadata.
    groups = {name: {name + ".glb", *dependencies[name]} for name in models}
    if any(not images for images in dependencies.values()) or any(not batch <= files for batch in groups.values()):
        return []
    # A palette can be selected by model ID plus a suffix, even if it
    # does not occur in the GLB itself. Prefer the longest matching ID.
    for name in sorted(files):
        if name.endswith(".glb"):
            continue
        stem = Path(name).stem
        for model in models:
            if stem == model or stem.startswith(model + "_"):
                groups[model].add(name)
                break
    components = []
    for batch in groups.values():
        for other in components[:]:
            if not batch.isdisjoint(other):
                batch.update(other)
                components.remove(other)
        components.append(batch)
    return components


def partition_field_kits(catalog, source_files, destinations, usage):
    """Split city scenery by actual model consumers. Retain all import paths."""
    parts = {}
    for kit, models in sorted(catalog.items()):
        original = destinations[kit]
        city = "zone-" + kit.removesuffix("_kit") + "_city"
        if city not in original:
            continue
        folder = "assets/models/" + kit + "/"
        files = {path[len(folder):] for path in source_files if path.startswith(folder)}
        components = field_groups(files, models)
        if not components:
            continue
        # Interior sets can also be dressed by script. Unknown placements
        # keep all pieces of their original kit, even on a fresh direct load.
        available = set(models)
        whole = {key for key in original if not usage[kit][key] or not usage[kit][key] <= available}
        area_files = defaultdict(set)
        for component in components:
            group = {name[:-4] for name in component if name.endswith(".glb")}
            needed = {area for area in original if not usage[kit][area].isdisjoint(group)}
            area_files[frozenset(whole | (needed or {city}))].update(component)
            files -= component
        # Unreferenced source images and kit metadata stay with the home city.
        home = frozenset(whole | {city})
        area_files[home].update(files)
        if len(area_files) < 2:
            continue
        if all(city in areas for areas in area_files):
            # Keep a city's first load to one more request even when many
            # different routes borrow its benches, lamps and signposts.
            shared = set()
            for areas in list(area_files):
                if areas != home:
                    shared.update(area_files.pop(areas))
            area_files[frozenset(original)] = shared
        for areas, names in sorted(area_files.items(), key=lambda item: sorted(item[0])):
            if not names:
                continue
            suffix = "" if areas == home else "-" + min(n[:-4] for n in names if n.endswith(".glb"))
            label = kit + suffix
            destinations[label] = set(areas)
            for name in names:
                parts[folder + name] = label
    return parts

FIELD_CATALOG = "data/web_field_models.json"


def field_catalog(raw, base, entries):
    for name, offset, length, *_ in entries:
        if name.rstrip(b"\0").decode().removeprefix("res://") == FIELD_CATALOG:
            return json.loads(raw[base + offset:base + offset + length])
    return {}  # Older exports still use one pack per kit.


def has_field_catalog(path):
    with path.open("rb") as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as raw:
        _, base, entries = read_pack(raw)
        return bool(field_catalog(raw, base, entries))


def match_desktop_assets(desktop, mobile):
    """A fresh Godot import can assign new IDs to otherwise unchanged scenes.

    A mobile texture update must keep the desktop scenes and their references.
    Validate the staged packs before copying any of them into the live export.
    """
    with desktop.open("rb") as source, mobile.open("rb") as candidate, \
            mmap.mmap(source.fileno(), 0, access=mmap.ACCESS_READ) as original, \
            mmap.mmap(candidate.fileno(), 0, access=mmap.ACCESS_READ) as staged:
        _, old_base, old_rows = read_pack(original)
        header, base, rows = read_pack(staged)
        old = {row[0]: row[1:] for row in old_rows}
        if old.keys() != {row[0] for row in rows}:
            raise ValueError(f"Resource list changed in {desktop.name}. Rebuild both exports together.")
        content = None
        for i, (name, _, length, digest, flags) in enumerate(rows):
            offset, size, checksum, previous_flags = old[name]
            path = name.rstrip(b"\0")
            if (length, digest, flags) == (size, checksum, previous_flags) or \
                    path.endswith((b".ctex", b".ctex3d", b".ctexarray")):
                continue
            if not path.endswith(b".scn"):
                raise ValueError(f"{path.decode()} changed in {desktop.name}. Rebuild both exports together.")
            if content is None:
                content = bytearray(staged)
            rows[i] = (name, len(content) - base, size, checksum, previous_flags)
            content.extend(original[old_base + offset:old_base + offset + size])
    if content is not None:
        write_pack(mobile, content, header, base, rows)


def _split(source, raw, output_dir, local, native):
    header, base, entries = read_pack(raw)
    rows = []
    companions = {}
    actors = sorted((p.stem for p in (Path(__file__).resolve().parents[1] / "project/assets/aipro_3d").glob("lets_go_*.glb")), key=len, reverse=True)
    # Static script preloads must remain available before the first scene. Read
    # their literal resource paths rather than moving their imports blindly.
    preloaded = set()
    for script in (Path(__file__).resolve().parents[1] / "project/scripts").rglob("*.gd"):
        preloaded.update(re.findall(r"""preload\s*\(\s*["']res://([^"'\n]+)["']\s*\)""", script.read_text()))
    native_kits = defaultdict(set)
    coast_kits = {}
    field_parts = {}
    preloaded_kits = {p.split("/")[2] for p in preloaded if p.startswith("assets/models/")}
    if native:
        # Generated by verification/coast_regions.gd via Courtyard.plan.
        # A façade's materials, porch, measurements and mesh load together.
        coast_kits = json.loads(Path(__file__).with_name("coast-regions.json").read_text())
        project = Path(__file__).resolve().parents[1] / "project"
        kits = [p.name for p in (project / "assets/models").iterdir() if p.is_dir()]
        catalog = field_catalog(raw, base, entries)
        for kit in preloaded_kits:
            catalog.pop(kit, None)
        references = defaultdict(lambda: defaultdict(set))
        for map_path in (project / "data/maps").glob("*.json"):
            text = map_path.read_text()
            # Signposts and other placed props are exported on scene nodes.
            scene = project / "scenes/world/zones" / (map_path.stem + ".tscn")
            if scene.is_file():
                text += "\n" + scene.read_text()
            for kit in kits:
                if kit + "/" in text:
                    area = "zone-" + map_path.stem
                    native_kits[kit].add(area)
                    if kit in catalog:
                        references[kit][area].update(re.findall(re.escape(kit) + r"/([\w-]+)", text))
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
        if catalog:
            files = {name.rstrip(b"\0").decode().removeprefix("res://").removesuffix(".import")
                     for name, *_ in entries}
            field_parts = partition_field_kits(catalog, files, native_kits, references)

    def pack_for(path):
        path = path.removeprefix("res://")
        source = Path(path.removesuffix(".import"))
        original = path.removesuffix(".import").removesuffix(".remap")
        # Any entry point can pull in an autoload at boot, including the
        # travel book's two preload()s. Their import targets follow below.
        if original in preloaded:
            return "boot"
        if original.startswith("assets/coast/"):
            suffix = original.removeprefix("assets/coast/")
            if suffix in OPEN_COAST:
                return "boot"
            if suffix.startswith("detail/") and suffix.endswith(".res"):
                # The close tier is probed exactly once, when the base rig is
                # mounted. Never separate its bind data from that same pack.
                key = Path(suffix).stem
                stem = "kanto/" + key if key.isdecimal() else "lets_go_" + key
                return pack_for("assets/aipro_3d/" + stem + ".glb.import")
            if native and suffix == "halls/honours.glb":
                return "town-indigo_plateau"
            if native and "/" not in suffix:
                family = Path(suffix).stem.split("_", 1)[0]
                if family in coast_kits:
                    key = "coast-" + family
                    native_kits[key].update("zone-" + area for area in coast_kits[family])
                    return "kit-" + key
            return "world"
        if native:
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
                if kit in preloaded_kits:
                    return "boot"
                kit = field_parts.get(original, kit)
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
        # The save picker validates scene paths before mounting the world pack.
        if (local or native) and path.removesuffix(".remap").endswith(".tscn"):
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
        if path.startswith("data/web_geometry/"):
            area = source.parts[2]
            return "world" if area in {"vista", "buildings"} else "zone-" + area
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
                dex_id = number.group(1)
                return "world" if dex_id in WORLD_DEX else "dex-" + dex_id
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
    for name, offset, length, digest, file_flags in entries:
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
