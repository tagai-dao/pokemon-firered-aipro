import os
import bpy

ROOT = "/Users/nought/Pokemon-firered-aipro"

PILOT_MODELS = [
    {
        "label": "主角 Red",
        "path": os.path.join(ROOT, "project/assets/aipro_3d/lets_go_red.glb"),
        "kind": "character",
    },
    {
        "label": "搭档皮卡丘",
        "path": os.path.join(ROOT, "project/assets/aipro_3d/lets_go_pikachu.glb"),
        "kind": "pokemon",
    },
    {
        "label": "妙蛙种子 (#1)",
        "path": os.path.join(ROOT, "project/assets/aipro_3d/kanto/1.glb"),
        "kind": "pokemon",
    },
    {
        "label": "宝可梦中心柜台",
        "path": os.path.join(ROOT, "project/assets/models/center_kit/pkmncenter_counter.glb"),
        "kind": "prop",
        "target_tris": 5500,
    },
    {
        "label": "宝可梦中心治疗机",
        "path": os.path.join(ROOT, "project/assets/models/center_kit/pkmncenter_machine.glb"),
        "kind": "prop",
        "target_tris": 6000,
    },
]


def count_tris():
    total = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH" and obj.data:
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def calibrate_bsdf(mat, kind):
    if not mat or not mat.use_nodes or not mat.node_tree:
        return
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return
    name = mat.name.lower()
    metallic_in = bsdf.inputs.get("Metallic")
    roughness_in = bsdf.inputs.get("Roughness")
    spec_in = bsdf.inputs.get("Specular IOR Level") or bsdf.inputs.get("Specular")

    if any(k in name for k in ("eye", "iris", "pupil", "cornea", "lens")):
        m_val, r_val, s_val = 0.0, 0.22, 0.65
    elif any(k in name for k in ("metal", "steel", "iron", "gold", "silver", "buckle", "badge", "ring")):
        m_val, r_val, s_val = 0.65, 0.32, 0.60
    elif "hair" in name:
        m_val, r_val, s_val = 0.0, 0.56, 0.45
    elif any(k in name for k in ("skin", "face", "mouth")):
        m_val, r_val, s_val = 0.0, 0.68, 0.35
    elif kind == "prop":
        # Clean ceramic/plastic sheen for Pokemon Center counter & healing machine
        m_val, r_val, s_val = 0.06, 0.46, 0.50
    elif kind == "character":
        m_val, r_val, s_val = 0.0, 0.76, 0.28
    else:
        m_val, r_val, s_val = 0.0, 0.72, 0.35

    if metallic_in and not metallic_in.is_linked:
        metallic_in.default_value = m_val
    if roughness_in and not roughness_in.is_linked:
        roughness_in.default_value = r_val
    if spec_in and not spec_in.is_linked:
        spec_in.default_value = s_val


def optimize_prop_mesh(obj, target_tris):
    mesh = obj.data
    mesh.calc_loop_triangles()
    cur_tris = len(mesh.loop_triangles)

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)

    # Clean duplicate vertices & recalculate outward normals
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0004)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Decimate high-poly Tripo meshes to Web/Godot-friendly budget
    if cur_tris > target_tris:
        ratio = max(0.20, min(1.0, float(target_tris) / float(cur_tris)))
        mod = obj.modifiers.new(name="OptimizeDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = False
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # Smooth shading
    if hasattr(bpy.ops.object, "shade_smooth"):
        bpy.ops.object.shade_smooth()


def process_model(entry):
    path = entry["path"]
    kind = entry["kind"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)

    before_tris = count_tris()
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    actions = len(bpy.data.actions)

    for obj in list(bpy.data.objects):
        if obj.type != "MESH" or not obj.data:
            continue
        if kind == "prop":
            optimize_prop_mesh(obj, entry.get("target_tris", 6000))
        else:
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            if hasattr(bpy.ops.object, "shade_smooth"):
                bpy.ops.object.shade_smooth()

    for mat in bpy.data.materials:
        calibrate_bsdf(mat, kind)

    after_tris = count_tris()
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_skins=True,
        export_animations=True,
    )
    print(
        f"[OK] {entry['label']}: tris {before_tris} -> {after_tris}, "
        f"armatures={len(armatures)}, actions={actions}, materials={len(bpy.data.materials)}"
    )


def main():
    for entry in PILOT_MODELS:
        process_model(entry)


if __name__ == "__main__":
    main()
