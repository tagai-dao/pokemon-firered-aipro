"""Compare the cloud bake and the embedded spray to the original mesh, stream by stream."""
import json
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parent.parent

def read(path):
    raw = (ROOT/path).read_bytes()
    magic, version, length, n, tag = struct.unpack_from("<4sIII4s",raw)
    assert magic == b"glTF" and version == 2 and length == len(raw) and tag == b"JSON"
    doc = json.loads(raw[20:20+n])
    mesh, = [m for m in doc["meshes"] if m["name"] == "spray"]
    def stream(idx):
        a = doc["accessors"][idx].copy()
        v = doc["bufferViews"][a.pop("bufferView")]
        start = 28+n+v.get("byteOffset",0)
        return a,raw[start:start+v["byteLength"]]
    result = {}
    for prim in mesh["primitives"]:
        mat = doc["materials"][prim["material"]]
        assert mat["name"] not in result
        result[mat["name"]] = (mat,stream(prim["indices"]),{k:stream(i) for k,i in prim["attributes"].items()})
    return result

base = read("verification/round23-base.glb")
baked = read("verification/round23-spray.glb")
assert len(baked) == 7 and baked == read("project/assets/models/bag_items.glb")
total = 0
for material,(_,_,attrs) in baked.items():
    a,raw = attrs.pop("COLOR_0")
    assert a["normalized"] and a["type"] == "VEC4" and a["componentType"] == 5121
    assert len(raw) == 4*a["count"] == 4*attrs["POSITION"][0]["count"]
    assert raw[0::4] == raw[1::4] == raw[2::4] and min(raw[3::4]) == 255
    assert 136 <= min(raw[0::4]) < max(raw[0::4]) <= 255, material
    total += a["count"]
assert baked == base
print("PASS spray geometry, materials and embedded linear occlusion",total)
