import glob
import os
import shutil
import bpy

ROOT = "/Users/nought/Pokemon-firered-aipro"
BACKUP_DIR = os.path.join(ROOT, "art/blender_stage_c_backup")
DIRS = [
    os.path.join(ROOT, "project/assets/models/pallet_kit"),
    os.path.join(ROOT, "project/assets/models/forest_kit"),
]


def calibrate_prop_bsdf(mat, stem):
    if not mat or not mat.use_nodes or not mat.node_tree:
        return
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return
    s = (stem + " " + mat.name).lower()
    metallic_in = bsdf.inputs.get("Metallic")
    roughness_in = bsdf.inputs.get("Roughness")
    spec_in = bsdf.inputs.get("Specular IOR Level") or bsdf.inputs.get("Specular")

    if "lamp" in s:
        m_val, r_val, s_val = 0.28, 0.42, 0.55
    elif any(k in s for k in ("roccia", "rock", "curb")):
        m_val, r_val, s_val = 0.0, 0.84, 0.25
    elif any(k in s for k in ("bush", "hedge", "grass")):
        m_val, r_val, s_val = 0.0, 0.78, 0.28
    elif any(k in s for k in ("bench", "fence", "gate", "sign", "planter", "stump", "tronco")):
        m_val, r_val, s_val = 0.0, 0.74, 0.32
    else:
        m_val, r_val, s_val = 0.0, 0.76, 0.30

    if metallic_in and not metallic_in.is_linked:
        metallic_in.default_value = m_val
    if roughness_in and not roughness_in.is_linked:
        roughness_in.default_value = r_val
    if spec_in and not spec_in.is_linked:
        spec_in.default_value = s_val


def main():
    os.makedirs(BACKUP_DIR, exist_ok=True)
    files = []
    for d in DIRS:
        files.extend(sorted(glob.glob(os.path.join(d, "*.glb"))))

    for path in files:
        stem = os.path.splitext(os.path.basename(path))[0]
        rel_tag = os.path.basename(os.path.dirname(path)) + "_" + os.path.basename(path)
        backup = os.path.join(BACKUP_DIR, rel_tag)
        if not os.path.exists(backup):
            shutil.copy2(path, backup)

        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=path)

        tris = 0
        for obj in list(bpy.data.objects):
            if obj.type != "MESH" or not obj.data:
                continue
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.mesh.remove_doubles(threshold=0.0004)
            bpy.ops.mesh.normals_make_consistent(inside=False)
            bpy.ops.object.mode_set(mode="OBJECT")
            if hasattr(bpy.ops.object, "shade_smooth"):
                bpy.ops.object.shade_smooth()
            obj.data.calc_loop_triangles()
            tris += len(obj.data.loop_triangles)

        for mat in bpy.data.materials:
            calibrate_prop_bsdf(mat, stem)

        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
        )
        print(f"[OK] {rel_tag}: tris={tris}, mats={len(bpy.data.materials)}")


if __name__ == "__main__":
    main()
