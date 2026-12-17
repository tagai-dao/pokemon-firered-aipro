"""One adaptive curved subdivision pass over the two original skinned field rigs.

Run python3 tools/refine_field_rigs.py. Backups stay outside the published game.
Only the source revisions below may be refined. Running again is a no-op.
"""
from collections import defaultdict
from hashlib import sha256
from math import dist, sqrt
from pathlib import Path
import json
import struct

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "project/assets/aipro_3d"
BACKUP = ROOT / ".tagclawgame/local/round13-models"
# A chord error threshold in each model's native units avoids subdividing flat
# surfaces, tiny details and hard creases that would gain no visible smoothness.
RIGS = {
    "lets_go_red.glb": ("50931bb249d8a11ac15b140a8a307eb410cba5c378a4aef491b656bbf8cf12c4", .00043),
    "kanto/7.glb": ("77e2b2d588226f49d54f99691ac4e56b9279a47a6863b782f85d1c48a2ade204", .00018),
}
CODECS = {key: struct.Struct("<" + fmt) for key, fmt in {
    "POSITION": "3f", "NORMAL": "3f", "TEXCOORD_0": "2f",
    "JOINTS_0": "4B", "WEIGHTS_0": "4f", "indices": "3H",
}.items()}


def read_glb(raw):
    magic, version, total, size, kind = struct.unpack_from("<4sIII4s", raw)
    assert (magic, version, total, kind) == (b"glTF", 2, len(raw), b"JSON")
    doc = json.loads(raw[20:20+size])
    size_bin, kind = struct.unpack_from("<I4s", raw, 20+size)
    blob = raw[28+size:]
    assert kind == b"BIN\0" and len(blob) == size_bin
    parts = []
    for view in doc["bufferViews"]:
        start = view["byteOffset"]
        assert start % 4 == 0 and view["buffer"] == 0
        parts.append(blob[start:start+view["byteLength"]])
        assert len(parts[-1]) == view["byteLength"]
    return doc, parts


def encode(doc, parts):
    blob = bytearray()
    for view, part in zip(doc["bufferViews"], parts):
        blob.extend(bytes(-len(blob) % 4))
        view.update(byteOffset=len(blob), byteLength=len(part))
        blob.extend(part)
    doc["buffers"][0]["byteLength"] = len(blob)
    blob.extend(bytes(-len(blob) % 4))
    meta = json.dumps(doc, separators=(",", ":")).encode()
    meta += b" " * (-len(meta) % 4)
    return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(meta) + len(blob),
                        len(meta), b"JSON") + meta + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def sub(x, y):
    return tuple(a-b for a, b in zip(x, y))


def dot(x, y):
    return sum(a*b for a, b in zip(x, y))


def unit(x):
    length = sqrt(dot(x, x))
    return tuple(a/length for a in x)


def mid(a, b):
    return tuple((x+y)*.5 for x, y in zip(a, b))


def face(a, b, c):
    x, y, z = sub(b, a)
    u, v, w = sub(c, a)
    return y*w-z*v, z*u-x*w, x*v-y*u


def influences(data, i, j):
    weights = defaultdict(float)
    for v in (i, j):
        for bone, weight in zip(data["JOINTS_0"][v], data["WEIGHTS_0"][v]):
            if weight:
                weights[bone] += weight*.5
    return tuple(sorted(weights.items()))


def curved_point(edge, sides, threshold):
    # Both sides must agree in bind space and during movement. UVs may differ.
    if len(sides) != 2:
        return None
    (a, b, skin, limit, bounds), (c, d, other, limit2, bounds2) = sides
    if skin != other or len(skin) > 4 or dot(a, c) < .97 or dot(b, d) < .97:
        return None
    left, right = unit(mid(a, c)), unit(mid(b, d))
    if dot(left, right) < .4:
        return None
    # Sagitta from the change in endpoint normals along the chord. Limit
    # displacement relative to both adjacent triangles' narrowest altitude.
    start, end = edge
    error = dot(sub(end, start), sub(right, left)) / 8
    cap = min(limit, limit2, .085*dist(start, end))
    offset = max(-cap, min(error, cap))
    if abs(offset) < threshold:
        return None
    direction = unit(mid(left, right))
    pos = mid(start, end)
    result = []
    for k in range(3):
        lo = max(bounds["min"][k], bounds2["min"][k])
        hi = min(bounds["max"][k], bounds2["max"][k])
        result.append(max(lo, min(pos[k] + direction[k]*offset, hi)))
    if dist(pos, result) >= threshold:
        return tuple(result)


def split(tri, cuts, pos):
    # Rotate the triangle preserving winding so it starts at the cut edge
    # (one split) or ends with the unsplit edge (two splits).
    count = sum(v is not None for v in cuts)
    if not count:
        return [tri]
    a, b, c = tri
    x, y, z = cuts
    if count == 3:
        return [(a,x,z), (x,b,y), (z,y,c), (x,y,z)]
    while x is None or z is not None:
        a, b, c = b, c, a
        x, y, z = y, z, x
    if count == 1:
        return [(a,x,c), (x,b,c)]
    if dist(pos[x], pos[c]) < dist(pos[a], pos[y]):
        return [(x,b,y), (a,x,c), (x,y,c)]
    return [(x,b,y), (a,x,y), (a,y,c)]


def refine(raw, threshold):
    doc, parts = read_glb(raw)
    edges = defaultdict(list)
    surfaces = []
    for mesh in doc["meshes"]:
        for primitive in mesh["primitives"]:
            ids = dict(primitive["attributes"], indices=primitive["indices"])
            assert ids.keys() == CODECS.keys()
            accessors = {k: doc["accessors"][v] for k, v in ids.items()}
            rows = {k: list(CODECS[k].iter_unpack(parts[v["bufferView"]])) for k, v in accessors.items()}
            tris = rows.pop("indices")
            pos, norms = rows["POSITION"], rows["NORMAL"]
            surfaces.append((accessors, rows, tris))
            for tri in tris:
                a, b, c = (pos[i] for i in tri)
                area = face(a,b,c)
                longest = max(dist(a,b), dist(b,c), dist(a,c))
                limit = .14 * sqrt(dot(area, area)) / longest if longest else 0
                for i, j in zip(tri, tri[1:]+tri[:1]):
                    if pos[i] > pos[j]:
                        i, j = j, i
                    edges[pos[i], pos[j]].append((norms[i], norms[j], influences(rows, i, j),
                                                   limit, accessors["POSITION"]))
    points = {e: point for e, sides in edges.items() if (point := curved_point(e, sides, threshold))}
    before = after = 0
    for accessors, rows, tris in surfaces:
        pos = rows["POSITION"]
        cache = {}

        def cut(i, j):
            pair = tuple(sorted((i, j)))
            if pair in cache:
                return cache[pair]
            point = points.get(tuple(sorted((pos[i],pos[j]))))
            if point is None:
                return None
            cache[pair] = len(pos)
            pos.append(CODECS["POSITION"].unpack(CODECS["POSITION"].pack(*point)))
            for k in ("NORMAL", "TEXCOORD_0"):
                value = mid(rows[k][i], rows[k][j])
                rows[k].append(unit(value) if k == "NORMAL" else value)
            joints, weights = zip(*influences(rows, i, j))
            pad = (0,)*(4-len(joints))
            rows["JOINTS_0"].append(joints+pad)
            rows["WEIGHTS_0"].append(tuple(w/sum(weights) for w in weights)+pad)
            return cache[pair]

        out = []
        for tri in tris:
            children = split(tri, [cut(i,j) for i,j in zip(tri, tri[1:]+tri[:1])], pos)
            if len(children) > 1:
                normal = face(*(pos[i] for i in tri))
                for child in children:
                    assert dot(normal, face(*(pos[i] for i in child))) > 0
            out.extend(children)
        before += len(tris)
        after += len(out)
        assert len(pos) < 65535
        assert all(abs(sum(w)-1) < .0001 for w in rows["WEIGHTS_0"])
        assert all(abs(dot(n,n)-1) < .001 for n in rows["NORMAL"])
        assert all(max(j) < len(doc["skins"][0]["joints"]) for j in rows["JOINTS_0"])
        for k, fn in (("min", min), ("max", max)):
            assert list(map(fn, zip(*pos))) == accessors["POSITION"][k]
        rows["indices"] = out
        for name, data in rows.items():
            acc = accessors[name]
            acc["count"] = len(data)*3 if name == "indices" else len(data)
            parts[acc["bufferView"]] = b"".join(CODECS[name].pack(*row) for row in data)
    assert after == before + len(points)*2
    packed = encode(doc, parts)
    assert read_glb(packed) == (doc, parts)
    print(f"{before} -> {after} triangles, {len(points)} curved edges, {len(raw)} -> {len(packed)} bytes")
    return packed


if __name__ == "__main__":
    for filename, (digest, threshold) in RIGS.items():
        target = SOURCE / filename
        backup = BACKUP / filename
        current = target.read_bytes()
        original = backup.read_bytes() if backup.exists() else current
        if sha256(original).hexdigest() != digest:
            raise ValueError(f"Unexpected original for {filename}. No changes made to this model.")
        result = refine(original, threshold)
        if current == result:
            continue
        if current != original or target.read_bytes() != current:
            raise ValueError(f"Source changed for {filename}. Refusing to overwrite it.")
        if not backup.exists():
            backup.parent.mkdir(parents=True, exist_ok=True)
            with backup.open("xb") as handle:
                handle.write(original)
        target.write_bytes(result)
