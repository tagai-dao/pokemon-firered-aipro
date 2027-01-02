import contextlib
import hashlib
import io
import json
from pathlib import Path
import runpy
import struct
import tempfile
import unittest
from collections import defaultdict

splitter = runpy.run_path(str(Path(__file__).with_name('split-web-pack.py')))
split = splitter['split']
HEADER = struct.Struct('<4sIIIIIQQ')
ENTRY = struct.Struct('<QQ16sI')

def read_pack(path):
    raw = path.read_bytes()
    *_, base, directory = HEADER.unpack_from(raw)
    count, = struct.unpack_from('<I', raw, directory)
    pos, result = directory + 4, {}
    for _ in range(count):
        length, = struct.unpack_from('<I', raw, pos)
        pos += 4
        name = raw[pos:pos+length].rstrip(b'\0').decode()
        pos += length
        offset, size, checksum, flags = ENTRY.unpack_from(raw, pos)
        pos += ENTRY.size
        content = raw[base+offset:base+offset+size]
        assert hashlib.md5(content).digest() == checksum
        result[name] = content
    return result


def make_pack(path, files):
    raw = bytearray(96)
    entries = []
    for key, data in files.items():
        entries.append((key.encode() + b'\0', len(raw) - 96, len(data), hashlib.md5(data).digest(), 0))
        raw.extend(data)
    splitter["write_pack"](path, raw, (b"GDPC", 4, 4, 7, 1, 2, 96, 0), 96, entries)


class NativeSplitTests(unittest.TestCase):
    def test_empty_exported_assets_are_rejected_before_compacting(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            for name in ("house.scn", "boss.ctex", "scene.gdc", "map.json"):
                pack = folder / "index.pck"
                make_pack(pack, {name: b"", "other.ctex": b"valid"})
                before = pack.read_bytes()
                with self.assertRaisesRegex(ValueError, "Empty exported resource " + name):
                    splitter["compact_web"](folder)
                self.assertEqual(pack.read_bytes(), before)

    def test_web_kit_color_budget_is_limited_to_known_jpegs_in_staging(self):
        stage = runpy.run_path(str(Path(__file__).with_name("export-web.py")))["stage_project"]
        with tempfile.TemporaryDirectory() as temp:
            source, target = Path(temp) / "editor", Path(temp) / "export"
            (source / "data").mkdir(parents=True)
            (source / "export_presets.cfg").write_text("[preset.0]\n")
            kit = Path("assets/models/celadon_kit")
            (source / kit).mkdir(parents=True)
            fields = ('importer="texture"\n[params]\ncompress/mode=0\ncompress/lossy_quality=0.7\n'
                      'detect_3d/compress_to=1\nprocess/size_limit=')
            # Original limit, expected Web limit, new colour compression.
            cases = {"store_cd_store.jpg": (0, 768, True), "stall_basecolor.jpg": (512, 512, True),
                     "wall_normal.jpg": (0, 1024, False), "wall_cd_store_mask.jpg": (0, 1024, False),
                     "stall_basecolor.png": (0, 1024, False), "shiny_palette.png": (0, 0, False)}
            for name, (before, _, _) in cases.items():
                (source / kit / (name + ".import")).write_text(fields + str(before))
            stage(source, target)
            for name, (before, after, color) in cases.items():
                path = kit / (name + ".import")
                self.assertEqual((source / path).read_text(), fields + str(before))
                result = (target / path).read_text()
                if color:
                    self.assertIn("compress/mode=1", result)
                    self.assertIn("compress/lossy_quality=0.96", result)
                    self.assertIn("detect_3d/compress_to=0", result)
                    self.assertIn("size_limit=" + str(after), result)
                else:
                    self.assertEqual(result, fields + str(after))

    def test_mobile_texture_update_retains_existing_scene_bytes(self):
        source = {"area.scn": b"original scene", "a.ctex": b"big", "b.ctexarray": b"big",
                  "c.ctex3d": b"large", "world.gdc": b"script"}
        textures = {"a.ctex": b"small", "b.ctexarray": b"small", "c.ctex3d": b"small"}
        with tempfile.TemporaryDirectory() as temp:
            desktop, mobile = Path(temp) / "desktop.pck", Path(temp) / "mobile.pck"
            make_pack(desktop, source)
            make_pack(mobile, {**source, **textures, "area.scn": b"new IDs"})
            splitter["match_desktop_assets"](desktop, mobile)
            self.assertEqual(read_pack(desktop), source)
            self.assertEqual(read_pack(mobile), {**source, **textures})
            first = mobile.read_bytes()
            splitter["match_desktop_assets"](desktop, mobile)
            self.assertEqual(mobile.read_bytes(), first)

    def test_mobile_texture_update_rejects_different_game_versions(self):
        source = {"area.scn": b"original", "world.gdc": b"old"}
        with tempfile.TemporaryDirectory() as temp:
            desktop, mobile = Path(temp) / "desktop.pck", Path(temp) / "mobile.pck"
            make_pack(desktop, source)
            for files in ({"area.scn": b"changed"}, {**source, "world.gdc": b"new"},
                          {**source, "new.ctex": b"added"}):
                make_pack(mobile, files)
                with self.assertRaisesRegex(ValueError, "Rebuild both exports"):
                    splitter["match_desktop_assets"](desktop, mobile)
                self.assertEqual(read_pack(mobile), files)

    def test_group_linked_models_and_suffix_textures(self):
        models = {"bench": ["wood.png"], "bench_blue": ["paint.jpg"],
                  "box": ["wood.png", "hinge.png"], "gate": ["hinge.png"]}
        files = {key + ".glb" for key in models} | {
            "wood.png", "paint.jpg", "hinge.png", "bench_blue_sunset.png", "bench_red.png"}
        groups = splitter["field_groups"](files, models)
        self.assertCountEqual(groups, [
            {"bench_blue.glb", "bench_blue_sunset.png", "paint.jpg"},
            {"bench.glb", "bench_red.png", "box.glb", "gate.glb", "wood.png", "hinge.png"}
        ])
        for incomplete in [files - {"hinge.png"}, files | {"new.glb"}]:
            self.assertEqual(splitter["field_groups"](incomplete, models), [])

    def test_dynamic_interiors_and_unknown_placements_keep_every_part(self):
        kit = "viridian_kit"
        city, road, room, other = "zone-viridian_city", "zone-route_1", "town-viridian", "zone-mystery"
        folder = "assets/models/" + kit + "/"
        catalog = {kit: {"lamp": ["light.png"], "house": ["brick.jpg"]}}
        files = {folder + k for k in ("lamp.glb", "light.png", "house.glb", "brick.jpg")}
        destinations = {kit: {city, road, room, other}}
        uses = {kit: defaultdict(set, {city: {"lamp", "house"}, road: {"lamp"}, other: {"unknown"}})}
        parts = splitter["partition_field_kits"](catalog, files, destinations, uses)
        self.assertEqual(parts.keys(), files)
        self.assertEqual(parts[folder + "lamp.glb"], parts[folder + "light.png"])
        self.assertEqual(destinations[parts[folder + "lamp.glb"]], {city, road, room, other})
        self.assertEqual(destinations[parts[folder + "house.glb"]], {city, room, other})

    def test_route_only_downloads_the_models_it_needs_and_their_imports(self):
        kit = "cerulean_kit"
        folder = "assets/models/" + kit + "/"
        models = {key: [key + ".png"] for key in ("notice_board", "underground_house", "market_stall")}
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            files = {"project.binary": b"game", "assets/textures/demo.png": b"world",
                     "data/maps/route_5.json": b"{}"}
            for name in models:
                for ext, target in [(".glb", ".scn"), (".png", ".ctex")]:
                    key = ".godot/imported/" + name + target
                    files[folder + name + ext + ".import"] = f'path="res://{key}"'.encode()
                    files[key] = name.encode()
            for indexed in (False, True):
                if indexed:
                    files[splitter["FIELD_CATALOG"]] = json.dumps({kit: models}).encode()
                source = root / "test.pck"
                make_pack(source, files)
                with contextlib.redirect_stdout(io.StringIO()):
                    split(source, root, native=True)
                self.assertEqual(splitter["has_field_catalog"](root / "index-boot.pck"), indexed)
                links = json.loads((root / "native-dependencies.json").read_text())
                route = {name for part in links["zone-route_5"]
                         for name in read_pack(root / f"index-{part}.pck")}
                for key in files:
                    if key.startswith((folder, ".godot/imported/")):
                        self.assertEqual(key in route, not indexed or "market_stall" not in key, key)

    def test_only_matching_embedded_images_and_import_settings_share_a_path(self):
        share = runpy.run_path(str(Path(__file__).with_name("export-web.py")))["share_kit_textures"]
        pixels = b"x" * 32768

        def model(image):
            info = {"images": [{"bufferView": 0, "mimeType": "image/jpeg", "name": "wall"}],
                    "bufferViews": [{"buffer": 0, "byteOffset": 4, "byteLength": len(image)}]}
            block = json.dumps(info).encode()
            block += b" " * (-len(block) % 4)
            binary = b"mesh" + image
            return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(block) + len(binary), len(block), b"JSON")
                    + block + struct.pack("<I4s", len(binary), b"BIN\0") + binary)

        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            for name, settings in [("a", "linear"), ("same", "linear"), ("stale", "linear"), ("other", "srgb")]:
                (folder / f"{name}_wall.jpg").write_bytes(pixels)
                (folder / f"{name}_wall.jpg.import").write_text("[params]\n" + settings)
                (folder / f"{name}.glb").write_bytes(model(b"y" * len(pixels) if name == "stale" else pixels))
            originals = {p.name: p.read_bytes() for p in folder.iterdir()}
            self.assertEqual(share(folder), 1)
            for path in folder.iterdir():
                if path.name != "same.glb":
                    self.assertEqual(path.read_bytes(), originals[path.name])
            linked = (folder / "same.glb").read_bytes()
            size, length = struct.unpack_from("<II", linked, 8)
            self.assertEqual((size, length % 4), (len(linked), 0))
            record = json.loads(linked[20:20 + length])["images"][0]
            self.assertEqual(record["uri"], "a_wall.jpg")
            self.assertNotIn("bufferView", record)
            self.assertEqual(linked[20 + length:], originals["same.glb"][-(12 + len(pixels)):])
            self.assertEqual(share(folder), 0)

    def test_only_identical_bytes_share_storage(self):
        tools = runpy.run_path(str(Path(__file__).with_name("split-web-pack.py")))
        # Deliberately give distinct inputs the same metadata in this fixture.
        raw = bytes(96) + b"abcabcxyz"
        entries = [(name, i * 3, 3, bytes(16), 0) for i, name in enumerate([b"a",b"b",b"c"])]
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "test.pck"
            tools["write_pack"](path, raw, (b"GDPC",4,4,7,1,2,96,0), 96, entries)
            packed = path.read_bytes()
            header, base, rows = tools["read_pack"](packed)
            self.assertEqual(len(rows), 3)
            self.assertEqual(rows[0][1], rows[1][1])
            self.assertNotEqual(rows[0][1], rows[2][1])
            self.assertEqual([packed[base+r[1]:base+r[1]+r[2]] for r in rows], [b"abc",b"abc",b"xyz"])

    def test_native_maps_and_import_companions_leave_boot_without_changing_content(self):
        files = {
            'assets/audio/music/workshop_ledger.ogg.import': b'path="res://.godot/imported/ledger.oggvorbisstr"',
            '.godot/imported/ledger.oggvorbisstr': b'preload from travel book',
            'assets/audio/music/garden_tide.ogg.import': b'path="res://.godot/imported/tide.oggvorbisstr"',
            '.godot/imported/tide.oggvorbisstr': b'second preload',
            'assets/audio/music/route_1.ogg.import': b'path="res://.godot/imported/route.oggvorbisstr"',
            '.godot/imported/route.oggvorbisstr': b'stream separately',
            'assets/models/pallet_kit/town_sign.glb.import': b'path="res://.godot/imported/town_sign.scn"',
            '.godot/imported/town_sign.scn': b'town sign',
            'data/maps/pallet_town.json': b'{"map":"pallet"}',
            'assets/models/ship_kit/plant01.glb.import': b'path="res://.godot/imported/plant01.scn"',
            '.godot/imported/plant01.scn': b'corridor plant',
            'project.binary': b'opening configuration',
            'data/maps/fuchsia_city.json': b'{"map":"fuchsia"}',
            'assets/models/cerulean_gym_kit/banner.png.import': b'path="res://.godot/imported/banner.ctex"',
            '.godot/imported/banner.ctex': b'large gym texture',
            'assets/aipro_3d/kanto/25_pikachu.glb.import': b'path="res://.godot/imported/pikachu.scn"',
            '.godot/imported/pikachu.scn': b'pikachu model',
            'assets/aipro_3d/kanto/149.glb.import': b'path="res://.godot/imported/flight149.scn"',
            '.godot/imported/flight149.scn': b'flight rig',
            'assets/aipro_3d/kanto/149_Image_0.jpg.import': b'path="res://.godot/imported/wing149.ctex"',
            '.godot/imported/wing149.ctex': b'wing texture',
            'assets/coast/saddle_sky.glb.import': b'path="res://.godot/imported/saddle.scn"',
            '.godot/imported/saddle.scn': b'fitted saddle',
            'assets/aipro_3d/lets_go_oak.glb.import': b'path="res://.godot/imported/oak.scn"',
            '.godot/imported/oak.scn': b'oak model',
            'assets/aipro_3d/lets_go_blue.glb.import': b'path="res://.godot/imported/blue.scn"',
            '.godot/imported/blue.scn': b'rival',
            'assets/aipro_3d/lets_go_green.glb.import': b'path="res://.godot/imported/green.scn"',
            '.godot/imported/green.scn': b'outfit',
            'assets/coast/detail/oak.res': b'coat',
            'assets/coast/detail/blue.res': b'rival mesh',
            'assets/coast/detail/green.res': b'outfit mesh',
            'assets/coast/detail/33.res': b'welcome',
            'assets/coast/detail/9.res': b'water',
            'assets/coast/detail/lance.res': b'cape',
            'assets/coast/gallery.glb.import': b'path="res://.godot/imported/gallery.scn"',
            '.godot/imported/gallery.scn': b'prologue set',
            'assets/coast/halls/honours.glb.import': b'path="res://.godot/imported/honours.scn"',
            '.godot/imported/honours.scn': b'ceremony',
            'assets/coast/academy.glb.import': b'path="res://.godot/imported/academy.scn"',
            '.godot/imported/academy.scn': b'school',
            'assets/coast/academy.json': b'{}',
            'assets/coast/academy_academy_Paint.jpg.import': b'path="res://.godot/imported/paint.ctex"',
            '.godot/imported/paint.ctex': b'paint',
            'assets/coast/pagoda.glb.import': b'path="res://.godot/imported/pagoda.scn"',
            '.godot/imported/pagoda.scn': b'courtyard',
            'assets/aipro_3d/lets_go_lance.glb.import': b'path="res://.godot/imported/lance.scn"',
            '.godot/imported/lance.scn': b'lance model',
            'assets/aipro_3d/other.glb.import': b'path="res://.godot/imported/shared.scn"',
            '.godot/imported/shared.scn': b'common world resource',
        }
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            raw = bytearray(96)
            entries = []
            for name, content in files.items():
                entries.append((name.encode()+b'\0', len(raw)-96, len(content), hashlib.md5(content).digest(),0))
                raw.extend(content)
            directory = len(raw)
            raw.extend(struct.pack('<I', len(entries)))
            for name, *entry in entries:
                raw.extend(struct.pack('<I',len(name))+name+ENTRY.pack(*entry))
            raw[:HEADER.size] = HEADER.pack(b'GDPC',4,4,7,1,2,96,directory)
            source = root/'source.pck'
            source.write_bytes(raw)
            for grouped in (False, True):
                hosted = root / ('hosted' if grouped else 'legacy')
                hosted.mkdir()
                with contextlib.redirect_stdout(io.StringIO()):
                    split(source, hosted, native=grouped)
                boot = read_pack(hosted / 'index-boot.pck')
                for key in ('assets/audio/music/workshop_ledger.ogg.import', 'assets/audio/music/garden_tide.ogg.import',
                            '.godot/imported/ledger.oggvorbisstr', '.godot/imported/tide.oggvorbisstr'):
                    self.assertIn(key, boot)
                self.assertNotIn('.godot/imported/route.oggvorbisstr', boot)
                self.assertIn('.godot/imported/route.oggvorbisstr', read_pack(hosted / 'index-music-route_1.pck'))
            with contextlib.redirect_stdout(io.StringIO()):
                split(source, root, local=True, native=True)
            packs = {path.stem.removeprefix('index-'):read_pack(path) for path in root.glob('index-*.pck')}
            self.assertNotIn('data/maps/fuchsia_city.json', packs['boot'])
            self.assertIn('data/maps/fuchsia_city.json', packs['zone-fuchsia_city'])
            self.assertIn('.godot/imported/banner.ctex', packs['kit-cerulean_gym_kit'])
            dependencies = json.loads((root/'native-dependencies.json').read_text())
            self.assertIn('kit-pallet_kit', dependencies['zone-pallet_town'])
            self.assertIn('assets/models/pallet_kit/town_sign.glb.import', packs['kit-pallet_kit'])
            self.assertIn('.godot/imported/town_sign.scn', packs['kit-pallet_kit'])
            self.assertIn('kit-ship_kit', dependencies['town-saffron'])
            self.assertIn('.godot/imported/plant01.scn', packs['kit-ship_kit'])
            self.assertIn('kit-cerulean_gym_kit', dependencies['town-cerulean'])
            self.assertIn('.godot/imported/pikachu.scn', packs['dex-25'])
            for name in ('flight149.scn', 'wing149.ctex', 'saddle.scn'):
                self.assertIn('.godot/imported/'+name, packs['world'])
            self.assertNotIn('dex-149', packs)
            for key in ('oak','blue','gallery'):
                self.assertIn('.godot/imported/'+key+'.scn', packs['boot'])
            for key in ('oak','blue','33'):
                self.assertIn('assets/coast/detail/'+key+'.res', packs['boot'])
            self.assertIn('assets/coast/detail/green.res', packs['world'])
            self.assertIn('.godot/imported/green.scn', packs['world'])
            self.assertIn('.godot/imported/pagoda.scn', packs['world'])
            self.assertIn('.godot/imported/academy.scn', packs['kit-coast-academy'])
            self.assertIn('.godot/imported/paint.ctex', packs['kit-coast-academy'])
            self.assertIn('assets/coast/academy.json', packs['kit-coast-academy'])
            for area in ['zone-viridian_city','zone-fuchsia_city']:
                self.assertIn('kit-coast-academy', dependencies[area])
            self.assertNotIn('kit-coast-academy', dependencies.get('zone-pallet_town', []))
            self.assertIn('.godot/imported/honours.scn', packs['town-indigo_plateau'])
            self.assertIn('assets/coast/detail/lance.res', packs['actor-lets_go_lance'])
            self.assertIn('assets/coast/detail/9.res', packs['dex-9'])
            self.assertNotIn('actor-lets_go_oak', packs)
            self.assertIn('.godot/imported/lance.scn', packs['actor-lets_go_lance'])
            combined = {key:value for pack in packs.values() for key,value in pack.items()}
            self.assertEqual(combined, files)

if __name__ == '__main__': unittest.main()
