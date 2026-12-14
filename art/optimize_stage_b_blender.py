import os
import shutil
import bpy

ROOT = "/Users/nought/Pokemon-firered-aipro"
BACKUP_DIR = os.path.join(ROOT, "art/blender_stage_b_backup")

STAGE_B_MODELS = [
    ("女主 Elaine", "project/assets/aipro_3d/lets_go_elaine.glb", "character"),
    ("劲敌 Blue", "project/assets/aipro_3d/lets_go_blue.glb", "character"),
    ("大木博士 Oak", "project/assets/aipro_3d/lets_go_oak.glb", "character"),
    ("搭档伊布", "project/assets/aipro_3d/lets_go_partner_eevee.glb", "pokemon"),
    ("小火龙 (#4)", "project/assets/aipro_3d/kanto/4.glb", "pokemon"),
    ("喷火龙 (#6)", "project/assets/aipro_3d/kanto/6.glb", "pokemon"),
    ("杰尼龟 (#7)", "project/assets/aipro_3d/kanto/7.glb", "pokemon"),
    ("皮卡丘 (#25)", "project/assets/aipro_3d/kanto/25.glb", "pokemon"),
    ("快龙 (#149)", "project/assets/aipro_3d/kanto/149.glb", "pokemon"),
]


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
    coat_in = bsdf.inputs.get("Coat Weight") or bsdf.inputs.get("Clearcoat")

    if any(k in name for k in ("eye", "iris", "pupil", "cornea", "lens")):
        m_val, r_val, s_val, c_val = 0.0, 0.18, 0.72, 0.85
    elif any(k in name for k in ("metal", "steel", "iron", "gold", "silver", "buckle", "badge", "ring")):
        m_val, r_val, s_val, c_val = 0.65, 0.30, 0.62, 0.0
    elif "hair" in name:
        m_val, r_val, s_val, c_val = 0.0, 0.54, 0.45, 0.0
    elif any(k in name for k in ("skin", "face", "mouth")):
        m_val, r_val, s_val, c_val = 0.0, 0.66, 0.35, 0.0
    elif any(k in name for k in ("fire", "flame", "ember")):
        m_val, r_val, s_val, c_val = 0.0, 0.50, 0.40, 0.0
    elif any(k in name for k in ("shell", "horn", "claw", "tooth")):
        m_val, r_val, s_val, c_val = 0.0, 0.48, 0.48, 0.15
    elif kind == "character":
        m_val, r_val, s_val, c_val = 0.0, 0.75, 0.28, 0.0
    else:
        m_val, r_val, s_val, c_val = 0.0, 0.70, 0.36, 0.0

    if metallic_in and not metallic_in.is_linked:
        metallic_in.default_value = m_val
    if roughness_in and not roughness_in.is_linked:
        roughness_in.default_value = r_val
    if spec_in and not spec_in.is_linked:
        spec_in.default_value = s_val
    if coat_in and not coat_in.is_linked and c_val > 0.0:
        coat_in.default_value = c_val


def main():
    os.makedirs(BACKUP_DIR, exist_ok=True)
    for label, rel_path, kind in STAGE_B_MODELS:
        full_path = os.path.join(ROOT, rel_path)
        if not os.path.isfile(full_path):
            print(f"[SKIP] Missing {rel_path}")
            continue
        backup_path = os.path.join(BACKUP_DIR, os.path.basename(rel_path))
        if not os.path.exists(backup_path):
            shutil.copy2(full_path, backup_path)

        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=full_path)

        armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
        actions = len(bpy.data.actions)

        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and obj.data:
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                if hasattr(bpy.ops.object, "shade_smooth"):
                    bpy.ops.object.shade_smooth()

        for mat in bpy.data.materials:
            calibrate_bsdf(mat, kind)

        bpy.ops.export_scene.gltf(
            filepath=full_path,
            export_format="GLB",
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_skins=True,
            export_animations=True,
        )
        print(f"[OK] {label}: armatures={len(armatures)}, actions={actions}, mats={len(bpy.data.materials)}")


if __name__ == "__main__":
    main()
