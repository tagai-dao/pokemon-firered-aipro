import contextlib
import hashlib
import io
import json
from pathlib import Path
import runpy
import struct
import tempfile
import unittest

split = runpy.run_path(str(Path(__file__).with_name('split-web-pack.py')))['split']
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

class NativeSplitTests(unittest.TestCase):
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
