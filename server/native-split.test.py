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
            'assets/aipro_3d/lets_go_oak.glb.import': b'path="res://.godot/imported/oak.scn"',
            '.godot/imported/oak.scn': b'oak model',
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
            self.assertIn('.godot/imported/oak.scn', packs['world'])
            self.assertNotIn('actor-lets_go_oak', packs)
            self.assertIn('.godot/imported/lance.scn', packs['actor-lets_go_lance'])
            combined = {key:value for pack in packs.values() for key,value in pack.items()}
            self.assertEqual(combined, files)

if __name__ == '__main__': unittest.main()
