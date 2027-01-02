#!/usr/bin/env python3
"""Read Godot 4.7 web exports and the local Studio stream back from disk.

This intentionally does not import the splitter. Validate the directory and each
entry against its bytes, reassemble Studio payloads from their declared chunks
and compare the mounted file sets. The two extra hall meshes are counted apart
from the 176 scene assets. No network or account access.
"""
import argparse
import csv
import gzip
import hashlib
import json
import mmap
import re
import struct
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "project"
HEADER = struct.Struct("<4sIIIIIQQ")
INT = struct.Struct("<I")
ENTRY = struct.Struct("<QQ16sI")
REMAP = re.compile(rb'(?m)^path(?:\.[\w.]+)?\s*=\s*"res://([^"]+)"')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(file):
    digest = hashlib.sha256()
    with file.open('rb') as f:
        for block in iter(lambda: f.read(1048576), b''):
            digest.update(block)
    return digest.hexdigest()


class Mount:
    def __init__(self, title):
        self.title = title
        self.files = {}
        self.owners = defaultdict(set)
        self.paths = {}
        self.action_sheets = {}
        self.field_models = {}
        self.sizes = {}
        self.duplicates = 0

    def read(self, name, whole):
        require(name not in self.sizes, f"{self.title} duplicate pack {name}")
        self.sizes[name] = len(whole)
        magic, version, major, minor, patch, flags, base, directory = HEADER.unpack_from(whole)
        require((magic,version,major,minor,flags)==(b"GDPC",4,4,7,2), f"{name} unexpected pack")
        require(HEADER.size <= base <= directory <= len(whole)-4, f"{name} invalid directory")
        count, = INT.unpack_from(whole, directory)
        ptr = directory+4
        for _ in range(count):
            size, = INT.unpack_from(whole, ptr)
            ptr += 4
            raw = whole[ptr:ptr+size]
            ptr += size
            key = raw.rstrip(b"\0").decode().removeprefix("res://")
            off, length, md5, flags = ENTRY.unpack_from(whole, ptr)
            ptr += ENTRY.size
            require(key and flags==0 and name not in self.owners.get(key, ()), f"{name} bad entry {key}")
            begin, end = base+off, base+off+length
            require(base <= begin <= end <= directory, f"{name} out of range {key}")
            with memoryview(whole)[begin:end] as body:
                require(hashlib.md5(body).digest()==md5, f"{name} invalid digest {key}")
                signature = (length, sha(body))
                if key in self.files:
                    self.duplicates += 1
                    require(signature == self.files[key], f"{self.title} conflicting duplicate {key}")
                self.files[key] = signature
                self.owners[key].add(name)
                if key.endswith((".import",".remap")):
                    self.paths[key]=[p.decode() for p in REMAP.findall(body)]
                elif key=="data/web_field_models.json":
                    self.field_models=json.loads(body.tobytes())
                    require(self.field_models, f"{self.title} empty scenery index")
                elif key.startswith("assets/pokemon/") and key.endswith(("/pmd/anims.json", "/pmd_shiny/anims.json")):
                    actions = json.loads(body.tobytes())
                    require("Idle" in actions, f"{self.title} missing idle pose in {key}")
                    self.action_sheets[key] = {str(Path(key).parent / row["file"]) for row in actions.values()}
        require(ptr==len(whole), f"{name} unexpected trailing data {len(whole)-ptr}")

    def load(self, name, file):
        with file.open('rb') as f, mmap.mmap(f.fileno(),0,access=mmap.ACCESS_READ) as data:
            self.read(name,data)

    def resolve(self, key):
        if key in self.files:
            return [key]
        for ext in (".import", ".remap"):
            if key+ext in self.files:
                dst = self.paths[key+ext]
                require(dst, f"{self.title} missing import targets {key}")
                for path in dst:
                    require(path in self.files, f"{self.title} absent resource {key} -> {path}")
                    require(self.owners[key+ext] & self.owners[path] or
                            "boot" in self.owners[path], f"{self.title} split import {key} -> {path}")
                return [key+ext]+dst
        raise ValueError(f"{self.title} missing {key}")

    def verify_against(self, reference, *, mobile=False):
        skip = set()
        if self.title=="Web desktop":
            skip={k for k in reference.files if k.startswith("data/mobile_foliage/")}
        if mobile:
            for k in reference.files:
                if k.startswith("data/zone_foliage/") and k.replace("zone_foliage/","mobile_foliage/") in reference.files:
                    skip.add(k)
        missing = reference.files.keys() - self.files.keys() - skip
        extra = self.files.keys() - reference.files.keys()
        changed = sorted(k for k,sig in self.files.items() if k in reference.files and sig!=reference.files[k])
        if mobile:
            # The reduced build reimports textures with different size limits.
            changed = [k for k in changed if not k.endswith((".ctex",".ctex3d",".ctexarray"))]
        for label, failures in [("missing",missing),("extra",extra),("different",changed)]:
            require(not failures, f"{self.title} {label} {len(failures)} entries {sorted(failures)[:6]}")
        if "data/web_scripts.json" in reference.files:
            # The browser defers individual actions. Check both the import
            # descriptors and the textures they reference before publishing.
            for table, sheets in self.action_sheets.items():
                for sheet in sheets:
                    for part in self.resolve(sheet):
                        require(self.owners[table] & self.owners[part] or "boot" in self.owners[part],
                                f"{self.title} unavailable action sheet: {table} -> {part}")
            print(self.title, "action sheets verified", sum(map(len, self.action_sheets.values())), flush=True)
            # Availability after mounting everything does not prove that
            # Godot can compile its autoloads with just the boot pack.
            preloads = set()
            for script in (GAME / "scripts").rglob("*.gd"):
                preloads.update(re.findall(r"""\bpreload\s*\(\s*['"]res://([^"'\n]+)['"]""", script.read_text()))
            for name in sorted(preloads):
                for key in self.resolve(name):
                    require("boot" in self.owners[key], f"{self.title} preload outside boot: {name} -> {key}")
            print(self.title, "boot preloads verified", len(preloads), flush=True)
        return self.summary()

    def summary(self):
        return dict(files=len(self.files), packs=len(self.sizes), duplicates=self.duplicates,
                    bytes=sum(self.sizes.values()), boot=self.sizes.get("boot"), world=self.sizes.get("world"))


def manifest(folder):
    html = (folder/"index.html").read_text()
    sections = []
    for key in ["aiproBuildPayload", "aiproRegions"]:
        marker = "window." + key + "="
        require(html.count(marker)==1, f"{key} not unique")
        obj, _ = json.JSONDecoder().raw_decode(html.partition(marker)[2])
        sections.append(obj)
    initial, regions = sections
    require(len(initial)==3, "Expected engine, boot and world")
    return dict(zip(["engine","boot","world"], initial, strict=True)) | regions


def check_field_models(mount, payloads):
    """A map loaded straight from a save cannot rely on a previous city's models."""
    if not mount.field_models:
        return {}
    owners = {}
    images = palettes = 0
    for kit, models in mount.field_models.items():
        folder = "assets/models/" + kit + "/"
        # Props._town_colour selects these by name at runtime. They are
        # not part of the model's static dependencies.
        for texture in (GAME / folder).glob("*_*.png"):
            model, colour = texture.stem.rsplit("_", 1)
            if model not in models or not colour.isalpha():
                continue
            source = mount.resolve(folder + model + ".glb")[0]
            for part in mount.resolve(folder + texture.name):
                require(mount.owners[source] <= mount.owners[part] or "boot" in mount.owners[part],
                        f"{mount.title} detached palette for {source}: {part}")
            palettes += 1
        for model, textures in models.items():
            name = kit + "/" + model
            owners[name] = set(mount.owners[mount.resolve(folder + model + ".glb")[0]])
            for texture in textures:
                for part in mount.resolve(folder + texture):
                    require(owners[name] <= mount.owners[part] or "boot" in mount.owners[part],
                            f"{mount.title} unavailable texture for {name}: {part}")
                images += 1
    # Check the source placements independently of the exporter's kit graph.
    links = 0
    pattern = re.compile(r"(?:" + "|".join(map(re.escape, mount.field_models)) + r")/[\w-]+")
    for data in (GAME / "data/maps").glob("*.json"):
        zone = "zone-" + data.stem
        scene = GAME / "scenes/world/zones" / (data.stem + ".tscn")
        names = set(pattern.findall(data.read_text()))
        if scene.is_file():
            names.update(pattern.findall(scene.read_text()))
        if names:
            available = {zone, "boot", "world", *payloads[zone].get("requires", [])}
            for name in names:
                require(name in owners and available & owners[name], f"{mount.title} missing {name} in {zone}")
            links += len(names)
    print(mount.title, "scenery verified", len(owners), images, links, palettes, flush=True)
    return dict(fieldModels=len(owners), fieldTextures=images, fieldPlacements=links, fieldPalettes=palettes)


def check_regions(mount, payloads):
    """Follow every house mesh, its descriptor and maps into actual zone requests."""
    families = json.loads((ROOT/"server/coast-regions.json").read_text())
    references = 0
    assets = 0
    for family, towns in families.items():
        pack = "kit-coast-" + family
        require(pack in payloads, f"missing {pack}")
        expected = {"zone-"+t for t in towns}
        linked = {n for n,v in payloads.items() if pack in v.get("requires",[])}
        require(linked == expected, f"bad Studio regions for {family}: {linked ^ expected}")
        references += len(linked)
        for f in (GAME/"assets/coast").glob(family+"*"):
            if f.stem.split("_")[0]!=family or f.suffix not in {".jpg", ".glb", ".json", ".png", ".webp"}:
                continue
            for key in mount.resolve(f.relative_to(GAME).as_posix()):
                require(mount.owners[key]=={pack}, f"{pack} has misplaced {key} {mount.owners[key]}")
            assets += 1
    return dict(families=len(families), assets=assets, zoneLinks=references) | check_field_models(mount, payloads)


def studio(folder, export):
    payloads=manifest(folder)
    chunk_sizes={}
    net={}
    local=Mount("Studio")
    for name, spec in payloads.items():
        pack=bytearray()
        net[name]=0
        for part in spec["parts"]:
            url=part["url"]
            require(re.fullmatch(r"chunks/[0-9a-f]{64}\.bin",url), f"{name} malformed URL {url}")
            require(part["offset"]==len(pack), f"{name} gap in file")
            data=(folder/url).read_bytes()
            require(len(data)==part["bytes"] and sha(data)==part["sha256"]==Path(url).stem, f"{name} corrupt chunk {url}")
            chunk_sizes[url]=len(data)
            net[name]+=len(data)
            inflated=gzip.decompress(data) if part["gzip"] else data
            require(len(inflated)==part["length"], f"{name} wrong unpacked length")
            pack.extend(inflated)
        require(len(pack)==spec["size"], f"{name} truncated")
        if name=="engine":
            require(sha(pack)==file_sha(export/"index.wasm"),"Studio WASM not identical to full Web build")
        else:
            local.read(name,pack)
    checked=set()
    def dependencies(name, path=()):
        require(name in payloads and name not in path,f"{name} invalid dependency graph {path}")
        if name not in checked:
            for dep in payloads[name].get("requires",[]):
                dependencies(dep,path+(name,))
            checked.add(name)
    for name in payloads:
        dependencies(name)
    all_chunks={p.relative_to(folder).as_posix() for p in (folder/"chunks").glob("*.bin")}
    require(all_chunks==chunk_sizes.keys(),"unreferenced Studio chunks")
    files=sum(1 for f in folder.rglob("*") if f.is_file())
    require(files<=512, f"Studio local folder has {files} files")
    return local,dict(chunks=len(chunk_sizes),files=files,networkBytes=sum(chunk_sizes.values()),
                      initial={k:net[k] for k in ("engine","boot","world")},
                      architecture=check_regions(local,payloads),
                      dependencies=sum(len(v.get("requires",[])) for v in payloads.values()))


def exports(folder):
    full=Mount("Web")
    full.load("full",folder/"index.pck")
    print(full.title,full.summary(),flush=True)
    split=Mount("Web desktop")
    mobile=Mount("Web mobile")
    # Modern exports provide two separate bundles. Mobile has smaller
    # textures, actors and the low-density foliage of the same area.
    for path in sorted(folder.glob("index-*.pck")):
        name=path.stem.removeprefix("index-")
        if name.startswith("mobile-"):
            mobile.load(name.removeprefix("mobile-"),path)
        else:
            split.load(name,path)
    require("boot" in split.sizes and "world" in split.sizes,"missing desktop packs")
    for name in sorted(set(split.sizes)-set(mobile.sizes)):
        # Mobile reuses the corresponding desktop pack when no texture or
        # foliage needed to be reduced for this region.
        mobile.load(name,folder/f"index-{name}.pck")
    require(set(split.sizes)==set(mobile.sizes), "desktop/mobile key mismatch")
    return full,split,mobile


def inventory():
    coast=GAME/"assets/coast"
    actors=GAME/"assets/aipro_3d"
    groups=[
        ("scene",list(coast.glob("*.glb")),176),
        ("hall",list((coast/"halls").glob("*.glb")),2),
        ("actor",list(actors.glob("lets_go_*.glb")),74),
        ("species",list((actors/"kanto").glob("*.glb")),151),
        ("detail",list((coast/"detail").glob("*.res")),214),
        ("icon",list((coast/"style").glob("*.webp")),70),
        ("coast audio",list(coast.rglob("*.ogg")),22),
        ("vocabulary",[GAME/("data/trainer_"+key+"_zh.json") for key in ("names","roles")],2),
        ("contact",[coast/"support.res"],1),
        ("geology",[GAME/"assets/models/cave_kit"/("cave-"+item+".glb")
                    for item in ("rocks","crystals")],2),
    ]
    for kind, files, expected in groups:
        require(len(files)==expected, f"unexpected {kind} count {len(files)} != {expected}")
    for kind,files in [
        ("script",list((GAME/"scripts/coast").glob("*.gd")) + [
            GAME/"scripts"/(p+".gd") for p in (
                "ui/pause_menu","hud","ui/battle_hud","ui/battle_versus","ui/battle_tutorial","ui/hall_of_fame",
                "interiors/mart_stock","interiors/interior_rooms","tall_grass","front/oak_welcome","world/tree_cards",
                "creature","creature_manager","camera_rig","vfx_status","capture_fx","ui/pokemon_model_preview","ui/fx_popups","ui/battle_intro",
                "game","settings","room","interiors/room_env","world/post_fx","world/time_of_day","aipro_model_motion",
                "projectile","vfx_projectile","battle","trainer_class_models","trainers","npc","world/world_builder",
                "world/rescue_event","aipro_model_visual","story/story","ui/kit/pk_dialog_box")]),
        ("shader",list((GAME/"shaders").glob("*.gdshader")))
    ]:
        groups.append((kind,files,len(files)))
    seen=set()
    for kind,files,_ in groups:
        for file in sorted(files):
            require(file not in seen, f"duplicate inventory item {file}")
            seen.add(file)
            require(file.is_file(), f"missing source {file}")
            yield kind, file.relative_to(GAME).as_posix()


def log_assets(mounts):
    rows=[]
    totals=defaultdict(int)
    for kind,key in inventory():
        totals[kind]+=1
        row=[kind, key, file_sha(GAME/key)]
        for mount in mounts:
            paths=mount.resolve(key)
            owner=mount.owners[paths[0]]
            if key in ("assets/aipro_3d/kanto/149.glb","assets/coast/saddle_sky.glb") and mount.title!="Web":
                require(all(mount.owners[p]=={"world"} for p in paths),
                        f"{mount.title} {key} absent on first flight")
                if key.endswith("/149.glb"):
                    for texture in (GAME/"assets/aipro_3d/kanto").glob("149_Image_*.jpg"):
                        for part in mount.resolve(texture.relative_to(GAME).as_posix()):
                            require(mount.owners[part]=={"world"}, f"{mount.title} flight texture {part}")
            if kind=="detail":
                stem=Path(key).stem
                base=("kanto/" if stem.isdecimal() else "lets_go_")+stem
                buddy=mount.resolve("assets/aipro_3d/"+base+".glb")
                available=mount.owners[buddy[0]]
                require(owner & available, f"{mount.title} {key} separate from {buddy[0]}")
            if kind in ("vocabulary","contact","detail") and paths[0]==key:
                require(mount.files[key][1]==row[2],f"{mount.title} stale {key}")
            row.extend([" ".join(sorted(owner)),mount.files[paths[-1]][1]])
        rows.append(row)
    print("Asset groups",dict(totals),flush=True)
    return rows,dict(totals)


def audit(export, target, report, raw):
    mounts=list(exports(export))
    full, split, mobile = mounts
    summary={full.title:full.summary()}
    for part in [split,mobile]:
        summary[part.title]=part.verify_against(full,mobile=part is mobile)
        index = export / "native-dependencies.json"
        if index.exists():
            deps = json.loads(index.read_text())
            for area, kits in deps.items():
                require(area in part.sizes and all(kit in part.sizes for kit in kits),
                        f"{part.title} missing area or shared resources for {area}")
            payloads = {key: {"requires": deps.get(key, [])} for key in part.sizes}
            summary[part.title]["architecture"] = check_regions(part, payloads)
        print(part.title,summary[part.title], flush=True)
    if target:
        local,extra=studio(target,export)
        summary[local.title]=local.verify_against(full)|extra
        mounts.append(local)
        print(local.title,summary[local.title],flush=True)
    if raw:
        files=[f.name for f in export.glob("index.*") if f.is_file()]
        for name in files:
            require(file_sha(export/name)==file_sha(raw/name),f"{name} not in sync")
        summary["syncedWeb"]=sorted(files)
    rows,summary["assets"]=log_assets(mounts)
    summary["indexSha256"]=file_sha(export/"index.pck")
    if report:
        report.mkdir(exist_ok=True,parents=True)
        with (report/"build-files.csv").open("w",encoding="utf-8-sig",newline="") as f:
            writer=csv.writer(f)
            writer.writerow(["类别","资源路径","原文件 SHA256"]+[
                m.title+" "+tag for m in mounts for tag in ("所在分包","成品 SHA256")])
            writer.writerows(rows)
        (report/"builds.json").write_text(json.dumps(summary,indent=2,ensure_ascii=False)+"\n")
    print("PASS",len(rows),"resources verified in",len(mounts),"builds",flush=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("export",type=Path,help="server/export-web.py output, including split packs")
    parser.add_argument("--studio",type=Path)
    parser.add_argument("--report",type=Path)
    parser.add_argument("--synced-web",type=Path)
    args=parser.parse_args()
    audit(args.export,args.studio,args.report,args.synced_web)
