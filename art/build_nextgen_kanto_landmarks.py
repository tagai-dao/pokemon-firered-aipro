import math
import os
import bpy
import bmesh

OUT_DIR = "/Users/nought/Pokemon-firered-aipro/project/assets/aipro_3d/remaster_buildings"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.72, metallic=0.0, emission=None, emission_strength=0.0, clearcoat=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    if clearcoat > 0.0:
        coat = bsdf.inputs.get("Coat Weight") or bsdf.inputs.get("Clearcoat")
        if coat:
            coat.default_value = clearcoat
    return mat


def add_box(col, name, center, size, mat, rot=(0.0, 0.0, 0.0), bevel=0.0):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def add_cyl(col, name, center, r1, r2, height, segs, mat, rot=(0.0, 0.0, 0.0)):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=height)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center
    obj.rotation_euler = rot
    obj.data.materials.append(mat)
    col.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def add_sphere(col, name, center, radius, scale, segs, rings, mat):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center
    obj.data.materials.append(mat)
    col.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def add_gable(col, name, center, width, height, depth, mat):
    hw, hd = width * 0.5, depth * 0.5
    verts = [
        (-hw, -hd, 0.0), (hw, -hd, 0.0), (0.0, -hd, height),
        (-hw,  hd, 0.0), (hw,  hd, 0.0), (0.0,  hd, height),
    ]
    faces = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def export_glb(path):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"[BUILT] {os.path.basename(path)} ({os.path.getsize(path)//1024} KB)")


def build_pokemart():
    clear_scene()
    col = bpy.context.scene.collection

    m_wall = make_mat("MartWall", (0.94, 0.95, 0.96), roughness=0.62)
    m_blue = make_mat("MartBlue", (0.16, 0.44, 0.80), roughness=0.42, clearcoat=0.45)
    m_blue_dark = make_mat("MartBlueDark", (0.11, 0.30, 0.58), roughness=0.48)
    m_white = make_mat("MartWhite", (0.98, 0.98, 0.99), roughness=0.50)
    m_stone = make_mat("MartBase", (0.46, 0.50, 0.54), roughness=0.80)
    m_glass = make_mat("MartGlass", (0.38, 0.68, 0.86), roughness=0.10, metallic=0.14,
                       emission=(1.0, 0.94, 0.78), emission_strength=0.72, clearcoat=0.95)
    m_sign_glow = make_mat("MartSignGlow", (0.86, 0.96, 1.0), roughness=0.18,
                           emission=(0.35, 0.78, 1.0), emission_strength=2.1)
    m_accent = make_mat("MartAccent", (0.95, 0.76, 0.24), roughness=0.45)

    # Unit normalized (W=1.0, D=1.0, H=1.0, front=-Y -> +Z in glTF)
    add_box(col, "Base", (0, 0, 0.045), (1.03, 1.03, 0.09), m_stone, bevel=0.008)
    add_box(col, "Body", (0, 0, 0.35), (0.98, 0.96, 0.52), m_wall, bevel=0.010)
    # Layered azure roof with crisp overhang & stepped modern crown
    add_box(col, "Eave", (0, 0, 0.61), (1.10, 1.08, 0.048), m_white, bevel=0.006)
    add_gable(col, "RoofMain", (0, 0, 0.635), 1.08, 0.24, 1.08, m_blue)
    add_box(col, "RidgeCap", (0, 0, 0.875), (0.09, 1.12, 0.042), m_blue_dark, bevel=0.008)
    # Iconic illuminated rooftop MART signboard
    add_box(col, "SignBoard", (0, -0.44, 0.76), (0.48, 0.075, 0.17), m_blue_dark, bevel=0.008)
    add_box(col, "SignFace", (0, -0.48, 0.76), (0.42, 0.018, 0.12), m_sign_glow)
    add_box(col, "SignAccent", (0, -0.485, 0.71), (0.44, 0.014, 0.02), m_accent)
    # Striped storefront awning + wrap-around display windows
    for i in range(7):
        ax = -0.39 + i * 0.13
        add_box(col, f"Awning_{i}", (ax, -0.54, 0.48), (0.13, 0.16, 0.032),
                m_blue if i % 2 == 0 else m_white, rot=(0.30, 0, 0), bevel=0.003)
    add_box(col, "ShopWindowL", (-0.30, -0.486, 0.28), (0.28, 0.025, 0.26), m_glass)
    add_box(col, "ShopWindowR", ( 0.30, -0.486, 0.28), (0.28, 0.025, 0.26), m_glass)
    add_box(col, "DoorFrame", (0, -0.492, 0.24), (0.26, 0.032, 0.34), m_blue_dark, bevel=0.004)
    add_box(col, "DoorGlass", (0, -0.498, 0.235), (0.22, 0.02, 0.31), m_glass)
    add_box(col, "DoorSplit", (0, -0.506, 0.235), (0.014, 0.016, 0.31), m_white)

    export_glb(os.path.join(OUT_DIR, "pokemart.glb"))


def build_gym():
    clear_scene()
    col = bpy.context.scene.collection

    m_stone = make_mat("GymStone", (0.76, 0.75, 0.72), roughness=0.76)
    m_stone_dark = make_mat("GymStoneDark", (0.42, 0.45, 0.50), roughness=0.80)
    m_roof = make_mat("GymRoof", (0.24, 0.32, 0.44), roughness=0.46, metallic=0.32)
    m_steel = make_mat("GymSteel", (0.58, 0.62, 0.68), roughness=0.32, metallic=0.76)
    m_gold = make_mat("GymGold", (0.90, 0.72, 0.26), roughness=0.28, metallic=0.86)
    m_glass = make_mat("GymGlass", (0.36, 0.62, 0.78), roughness=0.12, metallic=0.15,
                       emission=(1.0, 0.86, 0.54), emission_strength=0.68, clearcoat=0.92)
    m_glow = make_mat("GymGlow", (1.0, 0.90, 0.62), roughness=0.18,
                      emission=(1.0, 0.72, 0.24), emission_strength=2.2)

    # Grand monumental stadium base & stepped podium
    add_box(col, "Podium1", (0, 0, 0.04), (1.06, 1.06, 0.08), m_stone_dark, bevel=0.008)
    add_box(col, "Podium2", (0, 0, 0.095), (1.02, 1.02, 0.04), m_stone, bevel=0.006)
    add_box(col, "ArenaBody", (0, 0, 0.39), (0.96, 0.94, 0.56), m_stone, bevel=0.010)
    # Clerestory glowing arena windows along upper perimeter
    add_box(col, "Clerestory", (0, 0, 0.60), (0.98, 0.96, 0.08), m_glass)
    # Metallic arched stadium roof with structural ribs
    add_box(col, "Cornice", (0, 0, 0.67), (1.06, 1.04, 0.055), m_stone_dark, bevel=0.008)
    add_cyl(col, "VaultRoof", (0, 0, 0.70), 0.48, 0.48, 0.98, 20, m_roof, rot=(math.pi * 0.5, 0, 0))
    for rx in (-0.36, -0.18, 0.0, 0.18, 0.36):
        add_box(col, f"RoofRib_{rx}", (rx, 0, 0.84), (0.036, 1.02, 0.24), m_steel, bevel=0.004)
    # Monumental front portico with 6 fluted columns & golden League crest
    add_box(col, "PorticoHeader", (0, -0.52, 0.56), (0.72, 0.18, 0.09), m_stone_dark, bevel=0.008)
    add_gable(col, "Pediment", (0, -0.52, 0.605), 0.76, 0.17, 0.18, m_stone)
    # Golden Kanto Gym Crest
    add_cyl(col, "CrestDisc", (0, -0.615, 0.68), 0.085, 0.085, 0.03, 16, m_gold, rot=(math.pi * 0.5, 0, 0))
    add_sphere(col, "CrestCore", (0, -0.635, 0.68), 0.032, (1, 0.6, 1), 10, 8, m_glow)
    for cx in (-0.30, -0.20, 0.20, 0.30):
        add_cyl(col, f"Col_{cx}", (cx, -0.56, 0.31), 0.032, 0.028, 0.44, 12, m_stone)
        add_box(col, f"ColCap_{cx}", (cx, -0.56, 0.52), (0.08, 0.08, 0.03), m_gold, bevel=0.004)
    # Twin glowing entrance braziers
    for bx in (-0.42, 0.42):
        add_cyl(col, f"BrazierPed_{bx}", (bx, -0.56, 0.18), 0.045, 0.036, 0.22, 10, m_stone_dark)
        add_sphere(col, f"BrazierFlame_{bx}", (bx, -0.56, 0.32), 0.042, (1.0, 1.0, 1.25), 10, 8, m_glow)
    # Grand double entrance doors
    add_box(col, "DoorArch", (0, -0.478, 0.28), (0.28, 0.04, 0.38), m_steel, bevel=0.006)
    add_box(col, "DoorGlass", (0, -0.486, 0.27), (0.23, 0.025, 0.34), m_glass)

    export_glb(os.path.join(OUT_DIR, "gym.glb"))


def build_gatehouse():
    clear_scene()
    col = bpy.context.scene.collection

    m_masonry = make_mat("GateMasonry", (0.76, 0.73, 0.66), roughness=0.82)
    m_slate = make_mat("GateSlate", (0.26, 0.38, 0.48), roughness=0.58)
    m_trim = make_mat("GateTrim", (0.90, 0.87, 0.80), roughness=0.70)
    m_glass = make_mat("GateGlass", (0.38, 0.64, 0.78), roughness=0.14,
                       emission=(1.0, 0.84, 0.52), emission_strength=0.60, clearcoat=0.9)

    # Twin masonry towers flanking a central passage
    for sx in (-0.34, 0.34):
        add_box(col, f"Tower_{sx}", (sx, 0, 0.38), (0.32, 0.94, 0.76), m_masonry, bevel=0.008)
        add_box(col, f"TowerBase_{sx}", (sx, 0, 0.05), (0.35, 0.98, 0.10), m_slate, bevel=0.006)
        add_box(col, f"TowerWin_{sx}", (sx, -0.475, 0.48), (0.15, 0.025, 0.18), m_glass)
        add_box(col, f"TowerWinB_{sx}", (sx,  0.475, 0.48), (0.15, 0.025, 0.18), m_glass)
    # Central bridge & pitched slate roof
    add_box(col, "Bridge", (0, 0, 0.62), (0.40, 0.92, 0.28), m_masonry, bevel=0.006)
    add_box(col, "BridgeTrim", (0, 0, 0.76), (1.06, 1.04, 0.045), m_trim, bevel=0.006)
    add_gable(col, "GateRoof", (0, 0, 0.78), 1.08, 0.22, 1.06, m_slate)
    add_box(col, "PassGlassF", (0, -0.46, 0.24), (0.28, 0.02, 0.42), m_glass)
    add_box(col, "PassGlassB", (0,  0.46, 0.24), (0.28, 0.02, 0.42), m_glass)

    export_glb(os.path.join(OUT_DIR, "gatehouse.glb"))


def build_museum():
    clear_scene()
    col = bpy.context.scene.collection

    m_marble = make_mat("MuseumMarble", (0.86, 0.82, 0.74), roughness=0.68)
    m_stone = make_mat("MuseumStone", (0.64, 0.61, 0.56), roughness=0.80)
    m_copper = make_mat("MuseumCopper", (0.32, 0.56, 0.52), roughness=0.40, metallic=0.58)
    m_glass = make_mat("MuseumGlass", (0.42, 0.68, 0.80), roughness=0.12,
                       emission=(1.0, 0.90, 0.66), emission_strength=0.55, clearcoat=0.9)

    add_box(col, "Base", (0, 0, 0.05), (1.05, 1.04, 0.10), m_stone, bevel=0.008)
    add_box(col, "Hall", (0, 0, 0.38), (0.98, 0.94, 0.56), m_marble, bevel=0.010)
    add_box(col, "Cornice", (0, 0, 0.68), (1.04, 1.00, 0.055), m_stone, bevel=0.006)
    # Oxidized copper classical dome + lantern cupola
    add_sphere(col, "CopperDome", (0, 0.04, 0.70), 0.34, (1.0, 0.95, 0.78), 22, 12, m_copper)
    add_cyl(col, "Cupola", (0, 0.04, 0.95), 0.06, 0.05, 0.09, 10, m_marble)
    # Classical front portico
    add_gable(col, "Pediment", (0, -0.50, 0.66), 0.64, 0.16, 0.18, m_marble)
    for cx in (-0.26, -0.14, 0.14, 0.26):
        add_cyl(col, f"Col_{cx}", (cx, -0.54, 0.36), 0.028, 0.024, 0.54, 12, m_marble)
    for wx in (-0.36, 0.36):
        add_box(col, f"Win_{wx}", (wx, -0.478, 0.38), (0.16, 0.025, 0.28), m_glass)
    add_box(col, "Door", (0, -0.478, 0.26), (0.20, 0.025, 0.34), m_glass)

    export_glb(os.path.join(OUT_DIR, "museum.glb"))


if __name__ == "__main__":
    build_pokemart()
    build_gym()
    build_gatehouse()
    build_museum()
