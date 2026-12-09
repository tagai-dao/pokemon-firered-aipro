"""Build collector GLBs from the game's rigs with one curved subdivision pass."""
from collections import defaultdict
import json
import math
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1] / "project/assets/aipro_3d"
FORMATS = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def refine(source, target):
    raw = source.read_bytes()
    length, = struct.unpack_from("<I", raw, 12)
    doc = json.loads(raw[20:20 + length])
    blob = bytearray(raw[28 + length:28 + length + doc["buffers"][0]["byteLength"]])

    def values(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        codec = struct.Struct("<" + FORMATS[a["componentType"]] * WIDTHS[a["type"]])
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = view.get("byteStride", codec.size)
        return [codec.unpack_from(blob, start + i * stride) for i in range(a["count"])]

    def store(rows, template):
        a = {key: template[key] for key in ["componentType", "normalized", "type"] if key in template}
        codec = struct.Struct("<" + FORMATS[a["componentType"]] * WIDTHS[a["type"]])
        blob.extend(bytes(-len(blob) % 4))
        a.update(bufferView=len(doc["bufferViews"]), count=len(rows))
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(rows)*codec.size})
        for row in rows:
            blob.extend(codec.pack(*row))
        if "min" in template:
            a["min"] = list(map(min, zip(*rows)))
            a["max"] = list(map(max, zip(*rows)))
        doc["accessors"].append(a)
        return len(doc["accessors"]) - 1

    # The Fossil bird source is a baked mesh. Give each wing a shoulder
    # and feather joint; inverse bind matrices use the source mesh space.
    wing_rig = source.name == "144.glb"
    if wing_rig:
        nodes = doc["nodes"]
        body = len(nodes)
        doc["nodes"][1]["children"].append(body)
        nodes.append({"name":"Body", "children":[body+1,body+3]})
        pivots = [(0,0,0)]
        for side, label in [(1,"L"),(-1,"R")]:
            tip = len(nodes)+1
            nodes.append({"name":label+"Wing1","translation":[side*0.55,2.3,0.4],"children":[tip]})
            nodes.append({"name":label+"Wing2","translation":[side*1.65,0.5,0]})
            pivots.extend([(side*0.55,2.3,0.4),(side*2.2,2.8,0.4)])
        inverse = [(1,0,0,0, 0,1,0,0, 0,0,1,0, -x,-y,-z,1) for x,y,z in pivots]
        doc["skins"] = [{"joints":list(range(body,body+5)), "skeleton":body,
                         "inverseBindMatrices":store(inverse,{"type":"MAT4","componentType":5126})}]
        nodes[0]["skin"] = 0

    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            attrs = primitive["attributes"]
            streams = {name: values(index) for name, index in attrs.items()}
            triangles = values(primitive["indices"])
            cache = {}

            def split_edge(i, j):
                edge = tuple(sorted((i, j)))
                if edge in cache:
                    return cache[edge]
                idx = len(streams["POSITION"])
                cache[edge] = idx
                midpoint = {k: [(x+y)/2 for x, y in zip(rows[i], rows[j])] for k, rows in streams.items()}
                # Project the midpoint toward both endpoint tangent planes to
                # round silhouettes without changing the original vertices.
                pos = midpoint["POSITION"].copy()
                for v in edge:
                    normal = streams["NORMAL"][v]
                    distance = sum((x-y)*n for x, y, n in zip(pos, streams["POSITION"][v], normal))
                    for axis in range(3):
                        midpoint["POSITION"][axis] -= 0.35 * distance * normal[axis]
                norm = math.sqrt(sum(x*x for x in midpoint["NORMAL"]))
                if norm > 0:
                    midpoint["NORMAL"] = [x/norm for x in midpoint["NORMAL"]]
                if "JOINTS_0" in streams:
                    weights = defaultdict(float)
                    for v in edge:
                        for joint, weight in zip(streams["JOINTS_0"][v], streams["WEIGHTS_0"][v]):
                            weights[joint] += weight
                    best = sorted(weights, key=weights.get, reverse=True)[:4]
                    total = sum(weights[k] for k in best) or 1
                    midpoint["WEIGHTS_0"] = [weights[k]/total for k in best] + [0]*(4-len(best))
                    midpoint["JOINTS_0"] = best + [0]*(4-len(best))
                for name, row in midpoint.items():
                    if doc["accessors"][attrs[name]]["componentType"] != 5126:
                        row = [round(x) for x in row]
                    streams[name].append(row)
                return idx

            indices = []
            for n in range(0,len(triangles),3):
                a,b,c = (row[0] for row in triangles[n:n+3])
                ab,bc,ca = split_edge(a,b),split_edge(b,c),split_edge(c,a)
                indices.extend((a,ab,ca,ab,b,bc,ca,bc,c,ab,bc,ca))
            for name, rows in streams.items():
                attrs[name] = store(rows, doc["accessors"][attrs[name]])
            if wing_rig:
                joints, weights = [], []
                for x, y, z in streams["POSITION"]:
                    shoulder = max(0,min(1,(abs(x)-0.5)/0.62))
                    tip = max(0,min(1,(abs(x)-1.85)/0.85))
                    side = 1 if x > 0 else 3
                    joints.append((0,side,side+1,0))
                    weights.append((1-shoulder,shoulder*(1-tip),shoulder*tip,0))
                attrs["JOINTS_0"] = store(joints,{"type":"VEC4","componentType":5121})
                attrs["WEIGHTS_0"] = store(weights,{"type":"VEC4","componentType":5126})
            primitive["indices"] = store([(v,) for v in indices], {"type":"SCALAR","componentType":5125})

    doc["buffers"][0]["byteLength"] = len(blob)
    def chunk(data, kind, pad):
        data += pad * (-len(data) % 4)
        return struct.pack("<II", len(data), kind) + data
    data = chunk(json.dumps(doc,separators=(",",":")).encode(),0x4e4f534a,b" ") + chunk(blob,0x004e4942,b"\0")
    target.write_bytes(struct.pack("<4sII",b"glTF",2,len(data)+12)+data)


if __name__ == "__main__":
    for species, original in [("pikachu","lets_go_pikachu.glb"),("articuno","kanto/144.glb")]:
        refine(ROOT / original, ROOT / f"lets_go_collector_{species}.glb")
