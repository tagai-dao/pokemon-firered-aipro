import math
import os
import random
import bpy
import bmesh
from mathutils import Matrix, Vector

OUT_DIR = "/Users/nought/Pokemon-firered-aipro/project/assets/aipro_3d/remaster_buildings"
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.75, metallic=0.0, emission=None, emission_strength=0.0, clearcoat=0.0):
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


def add_sphere(col, name, center, radius, scale, segs, rings, mat, noise_amp=0.0, seed=0):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    if noise_amp > 0.0:
        rng = random.Random(seed)
        for v in bm.verts:
            f = 1.0 + rng.uniform(-noise_amp, noise_amp)
            v.co.x *= scale[0] * f
            v.co.y *= scale[1] * f
            v.co.z *= scale[2] * f
    else:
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


def add_gable_prism(col, name, center, width, height, depth, mat):
    # Blender Z-up: width along X, depth along Y, height along Z
    hw, hd = width * 0.5, depth * 0.5
    verts = [
        (-hw, -hd, 0.0), (hw, -hd, 0.0), (0.0, -hd, height),
        (-hw,  hd, 0.0), (hw,  hd, 0.0), (0.0,  hd, height),
    ]
    faces = [
        (0, 1, 2), (5, 4, 3),
        (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0),
    ]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = center
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def export_glb(path):
    # Convert Blender Z-up (+Y forward or -Y forward -> glTF +Z forward, +Y up handled by exporter)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"[BUILT] {os.path.basename(path)} ({os.path.getsize(path)//1024} KB)")


def build_house(filename, roof_rgb, shutter_rgb, flower_rgb):
    clear_scene()
    col = bpy.context.scene.collection

    # Materials (Blender Z-up, front of house faces -Y so glTF export maps -Y -> +Z!)
    m_wall = make_mat("WallClapboard", (0.88, 0.84, 0.75), roughness=0.78)
    m_wall_alt = make_mat("WallClapboardAlt", (0.83, 0.79, 0.70), roughness=0.80)
    m_stone = make_mat("StoneBase", (0.56, 0.54, 0.50), roughness=0.86)
    m_stone_dark = make_mat("StoneDark", (0.44, 0.43, 0.40), roughness=0.88)
    m_trim = make_mat("WoodTrim", (0.94, 0.91, 0.85), roughness=0.68)
    m_roof = make_mat("RoofTile", roof_rgb, roughness=0.62)
    m_roof_dark = make_mat("RoofTileDark", (roof_rgb[0]*0.78, roof_rgb[1]*0.78, roof_rgb[2]*0.78), roughness=0.66)
    m_wood = make_mat("DarkTimber", (0.34, 0.22, 0.14), roughness=0.72)
    m_door = make_mat("FrontDoor", (0.28, 0.36, 0.44), roughness=0.58)
    m_brass = make_mat("Brass", (0.86, 0.68, 0.28), roughness=0.28, metallic=0.85)
    m_shutter = make_mat("Shutter", shutter_rgb, roughness=0.70)
    m_glass = make_mat("WarmGlass", (0.28, 0.48, 0.62), roughness=0.14, metallic=0.12,
                       emission=(1.0, 0.80, 0.44), emission_strength=0.65, clearcoat=0.9)
    m_lantern = make_mat("LanternGlow", (1.0, 0.94, 0.78), roughness=0.20,
                         emission=(1.0, 0.74, 0.30), emission_strength=2.6)
    m_iron = make_mat("WroughtIron", (0.14, 0.15, 0.17), roughness=0.40, metallic=0.82)
    m_brick = make_mat("ChimneyBrick", (0.62, 0.34, 0.26), roughness=0.84)
    m_leaf = make_mat("PlanterLeaf", (0.20, 0.50, 0.22), roughness=0.76)
    m_flower = make_mat("PlanterFlower", flower_rgb, roughness=0.65)

    # Unit normalized house: W=1.0 (X), D=1.0 (Y), H=1.0 (Z), base at Z=0
    wall_h = 0.62
    # 1. Stone foundation plinth + beveled corner stones
    add_box(col, "Foundation", (0, 0, 0.055), (1.03, 1.03, 0.11), m_stone, bevel=0.008)
    for i in range(6):
        fx = -0.44 + i * 0.176
        add_box(col, f"AshlarF_{i}", (fx, -0.518, 0.055), (0.155, 0.018, 0.082), m_stone_dark if i % 2 else m_stone, bevel=0.005)
        add_box(col, f"AshlarB_{i}", (fx,  0.518, 0.055), (0.155, 0.018, 0.082), m_stone if i % 2 else m_stone_dark, bevel=0.005)

    # 2. Main structural core + 3D overlapping wooden clapboard siding planks
    add_box(col, "WallCore", (0, 0, 0.11 + (wall_h - 0.11) * 0.5), (0.98, 0.98, wall_h - 0.11), m_wall)
    planks = 9
    plank_h = (wall_h - 0.12) / planks
    for i in range(planks):
        pz = 0.12 + (i + 0.5) * plank_h
        pm = m_wall if i % 2 == 0 else m_wall_alt
        add_box(col, f"PlankF_{i}", (0, -0.496, pz), (1.005, 0.016, plank_h * 0.92), pm, rot=(0.06, 0, 0))
        add_box(col, f"PlankB_{i}", (0,  0.496, pz), (1.005, 0.016, plank_h * 0.92), pm, rot=(-0.06, 0, 0))
        add_box(col, f"PlankL_{i}", (-0.496, 0, pz), (0.016, 1.005, plank_h * 0.92), pm, rot=(0, -0.06, 0))
        add_box(col, f"PlankR_{i}", ( 0.496, 0, pz), (0.016, 1.005, plank_h * 0.92), pm, rot=(0,  0.06, 0))

    # 3. Beveled corner pilasters & top fascia trim
    for sx in (-0.495, 0.495):
        for sy in (-0.495, 0.495):
            add_box(col, f"Corner_{sx}_{sy}", (sx, sy, wall_h * 0.5), (0.048, 0.048, wall_h), m_trim, bevel=0.006)
    add_box(col, "EaveTrim", (0, 0, wall_h), (1.08, 1.08, 0.036), m_trim, bevel=0.005)

    # 4. Gable wall infill + 3D layered overlapping roof tile courses!
    roof_h = 0.36
    add_gable_prism(col, "GableCore", (0, 0, wall_h + 0.01), 0.98, roof_h - 0.02, 0.98, m_wall)
    slope_angle = math.atan2(roof_h, 0.56)
    slope_len = math.hypot(0.56, roof_h)
    courses = 8
    for side in (-1.0, 1.0):
        # Under-roof sheathing
        cx = side * 0.285
        cz = wall_h + roof_h * 0.5 + 0.01
        add_box(col, f"RoofDeck_{side}", (cx, 0, cz), (slope_len + 0.04, 1.14, 0.024), m_roof_dark,
                rot=(0.0, side * slope_angle, 0.0))
        # Individual sculpted overlapping roof tile rows
        for c in range(courses):
            t = (c + 0.5) / courses
            tx = side * (0.56 * (1.0 - t) + 0.01)
            tz = wall_h + roof_h * t + 0.028
            tm = m_roof if c % 2 == 0 else m_roof_dark
            add_box(col, f"TileRow_{side}_{c}", (tx, 0, tz), (slope_len / courses * 1.18, 1.16, 0.018), tm,
                    rot=(0.0, side * (slope_angle - 0.08), 0.0), bevel=0.003)
        # Decorative gable bargeboards at front & back
        for fy in (-0.56, 0.56):
            add_box(col, f"Barge_{side}_{fy}", (cx, fy, cz + 0.01), (slope_len + 0.05, 0.028, 0.036), m_trim,
                    rot=(0.0, side * slope_angle, 0.0), bevel=0.004)
    # Sculpted ridge cap beam
    add_box(col, "RidgeCap", (0, 0, wall_h + roof_h + 0.026), (0.075, 1.18, 0.048), m_roof_dark, bevel=0.010)

    # 5. Rooftop Dormer Window (front slope right side — huge architectural upgrade!)
    dx, dy, dz = 0.22, -0.34, wall_h + 0.14
    add_box(col, "DormerBody", (dx, dy, dz), (0.20, 0.22, 0.15), m_wall, bevel=0.004)
    add_gable_prism(col, "DormerRoof", (dx, dy - 0.02, dz + 0.075), 0.25, 0.09, 0.26, m_roof)
    add_box(col, "DormerGlass", (dx, dy - 0.112, dz), (0.12, 0.016, 0.095), m_glass)
    add_box(col, "DormerFrame", (dx, dy - 0.115, dz), (0.14, 0.012, 0.014), m_trim)
    add_box(col, "DormerMullion", (dx, dy - 0.115, dz), (0.014, 0.012, 0.10), m_trim)

    # 6. Stepped Brick Chimney
    add_box(col, "ChimneyShaft", (-0.28, 0.22, wall_h + 0.24), (0.13, 0.14, 0.34), m_brick, bevel=0.006)
    add_box(col, "ChimneyCrown", (-0.28, 0.22, wall_h + 0.42), (0.17, 0.18, 0.036), m_stone, bevel=0.006)
    add_cyl(col, "ChimneyFlue", (-0.28, 0.22, wall_h + 0.455), 0.038, 0.032, 0.045, 10, m_stone_dark)

    # 7. Front Entrance Porch (left-center, stone steps, columns, canopy, paneled door, wrought-iron lantern)
    door_x = -0.18
    add_box(col, "PorchStep1", (door_x, -0.58, 0.035), (0.34, 0.18, 0.07), m_stone, bevel=0.006)
    add_box(col, "PorchStep2", (door_x, -0.55, 0.085), (0.29, 0.12, 0.04), m_stone_dark, bevel=0.005)
    add_box(col, "DoorFrame", (door_x, -0.506, 0.28), (0.23, 0.032, 0.36), m_trim, bevel=0.005)
    add_box(col, "DoorLeaf", (door_x, -0.512, 0.275), (0.185, 0.024, 0.335), m_door, bevel=0.004)
    add_box(col, "DoorWindow", (door_x, -0.522, 0.35), (0.10, 0.012, 0.095), m_glass)
    add_sphere(col, "DoorKnob", (door_x + 0.062, -0.528, 0.25), 0.014, (1, 1, 1), 8, 6, m_brass)
    # Porch canopy & chamfered timber pillars
    add_box(col, "PorchCanopy", (door_x, -0.60, 0.49), (0.36, 0.22, 0.036), m_roof, rot=(0.24, 0, 0), bevel=0.005)
    for px in (door_x - 0.145, door_x + 0.145):
        add_box(col, f"PorchPillar_{px}", (px, -0.66, 0.265), (0.028, 0.028, 0.41), m_trim, bevel=0.004)
    # Hanging wrought-iron lantern beside door
    lx = door_x + 0.165
    add_box(col, "LanternBracket", (lx, -0.535, 0.42), (0.016, 0.075, 0.016), m_iron)
    add_box(col, "LanternCap", (lx, -0.565, 0.405), (0.052, 0.052, 0.018), m_iron, bevel=0.003)
    add_box(col, "LanternGlass", (lx, -0.565, 0.372), (0.038, 0.038, 0.052), m_lantern)
    add_box(col, "LanternBase", (lx, -0.565, 0.342), (0.044, 0.044, 0.012), m_iron)

    # 8. Recessed Multi-Pane Windows + Wooden Shutters + 3D Flower Boxes (front right & sides)
    win_specs = [
        (0.24, -0.506, 0.36, 0.0),      # Front right
        (-0.24, 0.506, 0.36, math.pi),  # Back left
        (0.24,  0.506, 0.36, math.pi),  # Back right
    ]
    for idx, (wx, wy, wz, yaw) in enumerate(win_specs):
        s_dir = -1.0 if wy < 0 else 1.0
        add_box(col, f"WinFrame_{idx}", (wx, wy, wz), (0.24, 0.036, 0.23), m_trim, bevel=0.005)
        add_box(col, f"WinGlass_{idx}", (wx, wy + s_dir * 0.008, wz), (0.19, 0.020, 0.185), m_glass)
        add_box(col, f"WinMulV_{idx}", (wx, wy + s_dir * 0.016, wz), (0.016, 0.014, 0.19), m_trim)
        add_box(col, f"WinMulH_{idx}", (wx, wy + s_dir * 0.016, wz), (0.195, 0.014, 0.016), m_trim)
        add_box(col, f"WinSill_{idx}", (wx, wy + s_dir * 0.025, wz - 0.12), (0.27, 0.058, 0.024), m_trim, bevel=0.004)
        # Left & right louvered wooden shutters
        for side in (-1.0, 1.0):
            add_box(col, f"Shutter_{idx}_{side}", (wx + side * 0.155, wy + s_dir * 0.014, wz), (0.062, 0.018, 0.215), m_shutter, bevel=0.003)
        # Front 3D wooden flower box with sculpted leaves & blossoms
        if wy < 0:
            add_box(col, f"FlowerBox_{idx}", (wx, wy - 0.048, wz - 0.155), (0.25, 0.068, 0.058), m_wood, bevel=0.005)
            for fi in range(5):
                fx = wx - 0.088 + fi * 0.044
                add_sphere(col, f"FLeaf_{idx}_{fi}", (fx, wy - 0.052, wz - 0.118), 0.026, (1.1, 0.9, 0.85), 7, 5, m_leaf)
                add_sphere(col, f"FBloom_{idx}_{fi}", (fx + (0.008 if fi % 2 else -0.008), wy - 0.066, wz - 0.102), 0.018, (1, 1, 0.9), 7, 5, m_flower)

    export_glb(os.path.join(OUT_DIR, filename))


def build_oaks_lab():
    clear_scene()
    col = bpy.context.scene.collection

    m_wall = make_mat("LabWall", (0.86, 0.89, 0.88), roughness=0.72)
    m_panel = make_mat("LabPanel", (0.74, 0.80, 0.80), roughness=0.68)
    m_stone = make_mat("LabStone", (0.52, 0.56, 0.58), roughness=0.82)
    m_trim = make_mat("LabTrim", (0.34, 0.46, 0.54), roughness=0.58)
    m_dome = make_mat("LabDome", (0.84, 0.88, 0.92), roughness=0.30, metallic=0.65)
    m_steel = make_mat("LabSteel", (0.48, 0.54, 0.60), roughness=0.32, metallic=0.78)
    m_glass = make_mat("LabGlass", (0.32, 0.58, 0.72), roughness=0.12, metallic=0.15,
                       emission=(0.86, 0.95, 1.0), emission_strength=0.45, clearcoat=0.9)
    m_warm = make_mat("LabWarm", (1.0, 0.88, 0.62), roughness=0.16,
                      emission=(1.0, 0.80, 0.42), emission_strength=0.85, clearcoat=0.85)

    # Unit normalized lab (W=1.0, D=1.0, H=1.0)
    add_box(col, "LabBase", (0, 0, 0.05), (1.03, 1.03, 0.10), m_stone, bevel=0.008)
    add_box(col, "LabMain", (0, 0, 0.39), (0.98, 0.96, 0.58), m_wall, bevel=0.008)
    # Horizontal architectural reveal bands
    for rz in (0.24, 0.46, 0.66):
        add_box(col, f"Band_{rz}", (0, 0, rz), (1.01, 0.99, 0.028), m_trim, bevel=0.004)
    # Rooftop parapet & upper lab penthouse
    add_box(col, "RoofParapet", (0, 0, 0.70), (1.02, 1.00, 0.045), m_panel, bevel=0.006)
    add_box(col, "UpperLab", (-0.12, 0.06, 0.78), (0.64, 0.66, 0.14), m_wall, bevel=0.008)
    # Iconic Brushed-Steel Observatory Dome + viewing slit + wind vane mast
    add_sphere(col, "ObsDome", (0.22, -0.06, 0.76), 0.19, (1.0, 1.0, 0.95), 20, 12, m_dome)
    add_box(col, "DomeSlit", (0.22, -0.17, 0.85), (0.045, 0.16, 0.15), m_steel, rot=(0.45, 0, 0))
    add_cyl(col, "WindMast", (-0.34, 0.24, 0.90), 0.012, 0.008, 0.18, 8, m_steel)
    add_box(col, "WindVane", (-0.34, 0.24, 0.97), (0.14, 0.016, 0.032), m_trim)
    # Greenhouse glass skylight on upper roof
    add_gable_prism(col, "Skylight", (-0.16, 0.04, 0.85), 0.34, 0.10, 0.38, m_glass)
    # Front stone colonnade portico + glass atrium entrance
    add_box(col, "PorticoRoof", (0, -0.54, 0.44), (0.42, 0.16, 0.045), m_trim, bevel=0.006)
    for cx in (-0.17, -0.08, 0.08, 0.17):
        add_cyl(col, f"Col_{cx}", (cx, -0.58, 0.24), 0.022, 0.020, 0.38, 10, m_panel)
    add_box(col, "EntryGlass", (0, -0.49, 0.25), (0.24, 0.03, 0.32), m_warm)
    add_box(col, "EntryFrame", (0, -0.50, 0.25), (0.018, 0.036, 0.33), m_steel)
    # Ribbon laboratory windows (front + left/right side walls for 360-degree detail)
    for wx in (-0.34, 0.34):
        for wz in (0.34, 0.55):
            add_box(col, f"WinF_{wx}_{wz}", (wx, -0.49, wz), (0.22, 0.028, 0.13), m_trim, bevel=0.004)
            add_box(col, f"WinG_{wx}_{wz}", (wx, -0.50, wz), (0.19, 0.018, 0.10), m_warm if wz < 0.4 else m_glass)
    for side_x in (-0.495, 0.495):
        out_x = side_x + (-0.012 if side_x < 0 else 0.012)
        for wy in (-0.26, 0.18):
            for wz in (0.34, 0.55):
                add_box(col, f"WinS_{side_x}_{wy}_{wz}", (side_x, wy, wz), (0.028, 0.28, 0.13), m_trim, bevel=0.004)
                add_box(col, f"WinSG_{side_x}_{wy}_{wz}", (out_x, wy, wz), (0.018, 0.24, 0.10), m_warm if wz < 0.4 else m_glass)
        for py in (-0.44, -0.04, 0.42):
            add_box(col, f"Pilaster_{side_x}_{py}", (side_x, py, 0.39), (0.036, 0.048, 0.58), m_panel, bevel=0.005)
    # Iconic Pallet Town rooftop windmill cross-blades
    add_box(col, "WindBladeA", (-0.34, 0.22, 0.97), (0.22, 0.014, 0.032), m_warm, rot=(0, 0.45, 0))
    add_box(col, "WindBladeB", (-0.34, 0.22, 0.97), (0.22, 0.014, 0.032), m_warm, rot=(0, -1.12, 0))

    export_glb(os.path.join(OUT_DIR, "oaks_lab.glb"))


def build_pokecenter():
    clear_scene()
    col = bpy.context.scene.collection

    m_wall = make_mat("PCWall", (0.95, 0.93, 0.90), roughness=0.62)
    m_red = make_mat("PCRedRoof", (0.82, 0.24, 0.20), roughness=0.45, clearcoat=0.4)
    m_red_dark = make_mat("PCRedDark", (0.66, 0.18, 0.15), roughness=0.52)
    m_white = make_mat("PCWhite", (0.98, 0.98, 0.98), roughness=0.48)
    m_dark = make_mat("PCDark", (0.16, 0.18, 0.22), roughness=0.40, metallic=0.35)
    m_glass = make_mat("PCGlass", (0.42, 0.72, 0.86), roughness=0.10, metallic=0.12,
                       emission=(1.0, 0.92, 0.78), emission_strength=0.65, clearcoat=0.95)
    m_glow = make_mat("PCGlow", (1.0, 0.96, 0.88), roughness=0.15,
                      emission=(1.0, 0.90, 0.72), emission_strength=2.2)

    add_box(col, "PCBase", (0, 0, 0.045), (1.03, 1.03, 0.09), m_dark, bevel=0.008)
    add_box(col, "PCBody", (0, 0, 0.34), (0.98, 0.96, 0.50), m_wall, bevel=0.012)
    # Iconic curved dome-like red roof
    add_box(col, "PCEave", (0, 0, 0.59), (1.08, 1.06, 0.048), m_white, bevel=0.008)
    add_sphere(col, "PCRoofDome", (0, 0, 0.58), 0.56, (0.96, 0.94, 0.64), 24, 12, m_red)
    # Iconic 3D Pokeball emblem on the front roof!
    add_sphere(col, "BallTop", (0, -0.42, 0.78), 0.13, (1.0, 0.55, 1.0), 16, 10, m_red)
    add_sphere(col, "BallBot", (0, -0.42, 0.76), 0.128, (1.0, 0.55, 0.85), 16, 10, m_white)
    add_box(col, "BallBand", (0, -0.45, 0.77), (0.26, 0.06, 0.032), m_dark)
    add_sphere(col, "BallBtn", (0, -0.49, 0.77), 0.042, (1.0, 0.6, 1.0), 12, 8, m_glow)
    # Wrap-around glass facade & sliding entrance doors
    add_box(col, "GlassFront", (0, -0.49, 0.30), (0.84, 0.025, 0.28), m_glass)
    add_box(col, "Canopy", (0, -0.55, 0.45), (0.42, 0.16, 0.035), m_red_dark, bevel=0.005)
    add_box(col, "DoorFrame", (0, -0.505, 0.23), (0.28, 0.03, 0.34), m_white, bevel=0.004)
    add_box(col, "DoorGlass", (0, -0.51, 0.22), (0.24, 0.02, 0.31), m_glass)

    export_glb(os.path.join(OUT_DIR, "pokecenter.glb"))


def build_tree_3d(filename, seed=42, conifer=False):
    clear_scene()
    col = bpy.context.scene.collection
    rng = random.Random(seed)

    m_bark = make_mat("Bark", (0.34, 0.22, 0.14), roughness=0.90)
    m_bark_dark = make_mat("BarkDark", (0.24, 0.15, 0.10), roughness=0.92)
    m_leaf_deep = make_mat("LeafDeep", (0.11, 0.34, 0.14), roughness=0.82)
    m_leaf_mid = make_mat("LeafMid", (0.18, 0.48, 0.19), roughness=0.78)
    m_leaf_sun = make_mat("LeafSun", (0.30, 0.62, 0.22), roughness=0.74)

    # Normalized height = 1.0 (Z from 0.0 to 1.0)
    # 1. Flared organic root buttresses
    for i in range(5):
        a = TAU_F * i / 5.0 + rng.uniform(-0.2, 0.2)
        add_cyl(col, f"Root_{i}", (math.cos(a)*0.075, math.sin(a)*0.075, 0.045),
                0.048, 0.022, 0.14, 8, m_bark_dark, rot=(math.sin(a)*0.55, -math.cos(a)*0.55, 0.0))

    # 2. Tapered main trunk with slight organic bend + upper branches
    add_cyl(col, "TrunkLow", (0.0, 0.0, 0.18), 0.105, 0.072, 0.36, 12, m_bark)
    add_cyl(col, "TrunkHigh", (0.012, -0.008, 0.42), 0.072, 0.042, 0.26, 10, m_bark, rot=(0.05, 0.06, 0.0))
    for i in range(4):
        a = TAU_F * i / 4.0 + 0.4
        add_cyl(col, f"Branch_{i}", (math.cos(a)*0.11, math.sin(a)*0.11, 0.50),
                0.036, 0.016, 0.24, 8, m_bark, rot=(math.sin(a)*0.65, -math.cos(a)*0.65, 0.0))

    # 3. Multi-layered lush volumetric 3D foliage canopy (28 sculpted leaf puffs!)
    if not conifer:
        # Deep shaded core puffs
        for i in range(8):
            a = TAU_F * i / 8.0 + rng.uniform(-0.2, 0.2)
            r = rng.uniform(0.14, 0.25)
            z = rng.uniform(0.48, 0.60)
            s = rng.uniform(0.14, 0.19)
            add_sphere(col, f"LeafDeep_{i}", (math.cos(a)*r, math.sin(a)*r, z), 1.0,
                       (s*1.15, s*1.15, s*0.88), 10, 7, m_leaf_deep, noise_amp=0.12, seed=seed+i)
        # Main lush mid-green canopy ring
        for i in range(12):
            a = TAU_F * i / 12.0 + rng.uniform(-0.18, 0.18)
            r = rng.uniform(0.18, 0.33)
            z = rng.uniform(0.58, 0.76)
            s = rng.uniform(0.14, 0.20)
            add_sphere(col, f"LeafMid_{i}", (math.cos(a)*r, math.sin(a)*r, z), 1.0,
                       (s*1.12, s*1.12, s*0.92), 10, 7, m_leaf_mid, noise_amp=0.14, seed=seed+100+i)
        # Sunlit golden-green upper crown tufts
        for i in range(8):
            a = TAU_F * i / 8.0 + rng.uniform(-0.22, 0.22)
            r = rng.uniform(0.06, 0.21)
            z = rng.uniform(0.76, 0.90)
            s = rng.uniform(0.12, 0.17)
            add_sphere(col, f"LeafSun_{i}", (math.cos(a)*r, math.sin(a)*r, z), 1.0,
                       (s*1.1, s*1.1, s*0.85), 10, 7, m_leaf_sun, noise_amp=0.13, seed=seed+200+i)
        # Top crown cap
        add_sphere(col, "LeafTop", (0, 0, 0.90), 1.0, (0.18, 0.18, 0.12), 12, 8, m_leaf_sun, noise_amp=0.10, seed=seed+300)
    else:
        # Layered pine/evergreen tiers
        for tier, (z, rad, m) in enumerate([
            (0.42, 0.36, m_leaf_deep), (0.58, 0.30, m_leaf_mid),
            (0.73, 0.23, m_leaf_mid),  (0.86, 0.15, m_leaf_sun),
        ]):
            for i in range(6):
                a = TAU_F * i / 6.0 + tier * 0.5
                add_sphere(col, f"Pine_{tier}_{i}", (math.cos(a)*rad*0.52, math.sin(a)*rad*0.52, z),
                           1.0, (rad*0.58, rad*0.58, 0.11), 9, 6, m, noise_amp=0.12, seed=seed+tier*20+i)
        add_sphere(col, "PineTop", (0, 0, 0.94), 1.0, (0.11, 0.11, 0.09), 9, 6, m_leaf_sun, noise_amp=0.1, seed=seed+99)

    export_glb(os.path.join(OUT_DIR, filename))


TAU_F = math.pi * 2.0

if __name__ == "__main__":
    build_house("house_red.glb",  (0.76, 0.26, 0.20), (0.28, 0.44, 0.36), (0.94, 0.36, 0.44))
    build_house("house_blue.glb", (0.24, 0.44, 0.66), (0.36, 0.48, 0.62), (0.96, 0.78, 0.26))
    build_oaks_lab()
    build_pokecenter()
    build_tree_3d("tree_oak_3d.glb",  seed=101, conifer=False)
    build_tree_3d("tree_pine_3d.glb", seed=202, conifer=True)
