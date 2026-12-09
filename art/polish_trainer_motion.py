"""Bake secondary motion into exported trainer GLBs with Blender's mathutils.

Run with Blender's Python after export_game_rigs.py. Only constant rotation
tracks are replaced; geometry, textures, and the primary gait remain authored.
"""
from functools import cache
from math import sin, tau
from pathlib import Path
from io import BytesIO
from PIL import Image
import json
import struct

import bpy
from mathutils import Matrix, Quaternion, Vector


def quat(xyzw):
    x, y, z, w = xyzw
    return Quaternion((w, x, y, z))


def chunk(data, kind, pad):
    data += pad * (-len(data) % 4)
    return struct.pack("<II", len(data), kind) + data


def bake(path):
    raw = path.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    baked = doc.get("asset", {}).get("extras", {}).get("secondaryGait")
    blob = bytearray(raw[28 + size:28 + size + doc["buffers"][0]["byteLength"]])
    nodes = doc["nodes"]
    parents = {j: i for i, node in enumerate(nodes) for j in node.get("children", [])}

    @cache
    def basis(i):
        node = nodes[i]
        local = quat(node.get("rotation", [0, 0, 0, 1]))
        if "matrix" in node:
            data = node["matrix"]
            local = Matrix([data[n:n + 4] for n in range(0, 16, 4)]).transposed().to_quaternion()
        return basis(parents[i]) @ local if i in parents else local

    changed = False
    for material in doc.get("materials", []):
        name = material.get("name", "").lower()
        pbr = material.get("pbrMetallicRoughness", {})
        texture = pbr.get("baseColorTexture")
        if material.get("alphaMode") == "BLEND" and texture and pbr.get("baseColorFactor", [1] * 4)[3] == 1:
            image = doc["images"][doc["textures"][texture["index"]]["source"]]
            if "bufferView" in image:
                view = doc["bufferViews"][image["bufferView"]]
                start = view.get("byteOffset", 0)
                with Image.open(BytesIO(blob[start:start + view["byteLength"]])) as pixels:
                    if pixels.convert("RGBA").getchannel("A").getextrema()[0] >= 254:
                        material["alphaMode"] = "OPAQUE"
                        changed = True
        if name.startswith(("body", "skin", "hair", "eye", "mouth", "face")) and pbr.get("metallicFactor", 1) != 0:
            pbr["metallicFactor"] = 0
            pbr["roughnessFactor"] = .34 if name.startswith("eye") else .78
            changed = True
    for clip in ([] if baked else doc.get("animations", [])):
        mode = clip["name"]
        if mode not in ("Walk", "Run", "Idle"):
            continue
        for channel in clip["channels"]:
            target = channel["target"]
            idx = target["node"]
            name = nodes[idx].get("name")
            if target["path"] != "rotation" or name not in ("LForeArm", "RForeArm", "LShoulder", "RShoulder", "Bag"):
                continue
            sampler = clip["samplers"][channel["sampler"]]
            track = doc["accessors"][sampler["output"]]
            if sampler["interpolation"] != "STEP" or track["count"] != 2:
                continue
            view = doc["bufferViews"][track["bufferView"]]
            start = view.get("byteOffset", 0) + track.get("byteOffset", 0)
            first = struct.unpack_from("<4f", blob, start)
            last = struct.unpack_from("<4f", blob, start + view.get("byteStride", 16))
            if abs(quat(first).dot(quat(last))) < .99999:
                continue
            # Reuse the uniformly sampled main gait timeline from Blender.
            timeline = max((s["input"] for s in clip["samplers"]), key=lambda i: doc["accessors"][i]["count"])
            samples = doc["accessors"][timeline]
            times_view = doc["bufferViews"][samples["bufferView"]]
            offset = times_view.get("byteOffset", 0) + samples.get("byteOffset", 0)
            times = struct.unpack_from(f"<{samples['count']}f", blob, offset)
            if times[-1] <= times[0]:
                continue
            shoulder = name.endswith("Shoulder")
            scale = {"Idle": .022, "Walk": .09, "Run": .17}[mode]
            sign = -1 if name.startswith("R") else 1
            axis = Vector((0, 1, 0) if shoulder else (1, 0, 0))
            local_axis = basis(idx).inverted() @ axis
            data = bytearray()
            for time in times:
                phase = tau * (time - times[0]) / (times[-1] - times[0])
                angle = sign * scale * sin(phase - (.65 if name == "Bag" else .28))
                rotation = quat(first) @ Quaternion(local_axis, angle * (.55 if shoulder else 1))
                data.extend(struct.pack("<4f", rotation.x, rotation.y, rotation.z, rotation.w))
            blob.extend(bytes(-len(blob) % 4))
            doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
            blob.extend(data)
            doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126,
                                     "count": len(times), "type": "VEC4"})
            channel["sampler"] = len(clip["samplers"])
            clip["samplers"].append({"input": timeline, "output": len(doc["accessors"]) - 1, "interpolation": "LINEAR"})
            changed = True
    if changed:
        doc["asset"].setdefault("extras", {})["secondaryGait"] = True
        doc["buffers"][0]["byteLength"] = len(blob)
        payload = chunk(json.dumps(doc, separators=(",", ":")).encode(), 0x4e4f534a, b" ") + chunk(blob, 0x004e4942, b"\0")
        path.write_bytes(struct.pack("<4sII", b"glTF", 2, len(payload) + 12) + payload)
    return changed


if __name__ == "__main__":
    assets = Path(__file__).resolve().parents[1] / "project/assets/aipro_3d"
    print("Updated trainer rigs:", sum(bake(p) for p in assets.glob("lets_go_*.glb")))
