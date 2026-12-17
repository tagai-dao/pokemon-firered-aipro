#!/usr/bin/env python3
"""
Build high-craft 3D Bag Items library (project/assets/models/bag_items.glb)
using Blender 5.3.1 headless.

Run:
    /Applications/Blender.app/Contents/MacOS/blender --background --python tools/build_bag_items_glb.py

Produces 14 named root Mesh objects centered at origin (0, 0, 0) with
normalized bounding radius ~0.8m and clean shared semantic material slots:
    poke_ball, great_ball, ultra_ball, master_ball, premier_ball, safari_ball,
    spray, vial, berry, candy, tm, nugget, parcel, device
"""

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler


OUT_PATH = os.path.abspath("project/assets/models/bag_items.glb")
TARGET_RADIUS = 0.78


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, base_color, metallic=0.0, roughness=0.35, coat=0.0,
             coat_roughness=0.1, emission=None, emission_strength=0.0,
             alpha=1.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (base_color[0], base_color[1], base_color[2], 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    if "Coat Roughness" in bsdf.inputs:
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    return mat


def create_materials():
    return {
        "top_mat": make_mat("top_mat", (0.89, 0.21, 0.17), metallic=0.08, roughness=0.17, coat=0.85, coat_roughness=0.08),
        "bottom_mat": make_mat("bottom_mat", (0.95, 0.96, 0.97), metallic=0.05, roughness=0.20, coat=0.70, coat_roughness=0.10),
        "band_mat": make_mat("band_mat", (0.10, 0.11, 0.13), metallic=0.18, roughness=0.58, coat=0.15),
        "button_mat": make_mat("button_mat", (0.94, 0.96, 0.99), metallic=0.35, roughness=0.16, coat=0.85,
                               emission=(0.85, 0.92, 1.0), emission_strength=0.14),
        "accent_mat": make_mat("accent_mat", (0.90, 0.22, 0.20), metallic=0.14, roughness=0.20, coat=0.75),
        "tint_mat": make_mat("tint_mat", (0.61, 0.35, 0.82), metallic=0.10, roughness=0.22, coat=0.65),
        "cap_mat": make_mat("cap_mat", (0.92, 0.93, 0.96), metallic=0.12, roughness=0.28, coat=0.35),
        "label_mat": make_mat("label_mat", (0.97, 0.96, 0.92), metallic=0.0, roughness=0.45, coat=0.15),
        "glass_mat": make_mat("glass_mat", (0.88, 0.96, 1.0), metallic=0.05, roughness=0.07, coat=1.0,
                              coat_roughness=0.04, alpha=0.36),
        "stem_mat": make_mat("stem_mat", (0.36, 0.22, 0.12), metallic=0.0, roughness=0.72),
        "leaf_mat": make_mat("leaf_mat", (0.24, 0.68, 0.28), metallic=0.0, roughness=0.38, coat=0.25),
        "foil_mat": make_mat("foil_mat", (0.86, 0.90, 0.95), metallic=0.84, roughness=0.22, coat=0.40),
        "rim_mat": make_mat("rim_mat", (0.80, 0.84, 0.90), metallic=0.88, roughness=0.18, coat=0.50),
        "box_mat": make_mat("box_mat", (0.86, 0.74, 0.56), metallic=0.0, roughness=0.65),
        "screen_mat": make_mat("screen_mat", (0.16, 0.82, 0.92), metallic=0.10, roughness=0.08, coat=0.95,
                               emission=(0.18, 0.85, 0.96), emission_strength=0.90),
    }


def add_mesh_to_bm(dst_bm, src_bm, mat_idx, transform=None, smooth=True):
    """Merge src_bm geometry into dst_bm with assigned material index and optional transform."""
    if transform is not None:
        bmesh.ops.transform(src_bm, matrix=transform, verts=src_bm.verts)
    vert_map = {}
    for v in src_bm.verts:
        vert_map[v] = dst_bm.verts.new(v.co)
    for f in src_bm.faces:
        try:
            nf = dst_bm.faces.new([vert_map[v] for v in f.verts])
            nf.material_index = mat_idx
            nf.smooth = smooth
        except ValueError:
            pass
    src_bm.free()


def build_lathe_bm(profile_rz, segments=32, cap_bottom=True, cap_top=True):
    """Revolve a list of (radius, z) points around the Z axis."""
    bm = bmesh.new()
    rings = []
    for r, z in profile_rz:
        if r <= 1e-5:
            rings.append([bm.verts.new((0.0, 0.0, z))])
        else:
            ring = []
            for i in range(segments):
                a = 2.0 * math.pi * i / segments
                ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
            rings.append(ring)

    for k in range(len(rings) - 1):
        r0 = rings[k]
        r1 = rings[k + 1]
        if len(r0) == 1 and len(r1) > 1:
            for i in range(segments):
                j = (i + 1) % segments
                bm.faces.new((r0[0], r1[j], r1[i]))
        elif len(r0) > 1 and len(r1) == 1:
            for i in range(segments):
                j = (i + 1) % segments
                bm.faces.new((r0[i], r0[j], r1[0]))
        elif len(r0) > 1 and len(r1) > 1:
            for i in range(segments):
                j = (i + 1) % segments
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))

    if cap_bottom and len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and len(rings[-1]) > 1:
        bm.faces.new(rings[-1])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def make_beveled_box_bm(sx, sy, sz, bevel_w=0.04, segments=3):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel_w, segments=segments,
                    affect='EDGES', clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def make_torus_bm(major_r, minor_r, major_seg=32, minor_seg=14):
    bm = bmesh.new()
    rings = []
    for i in range(major_seg):
        theta = 2.0 * math.pi * i / major_seg
        ct, st = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_seg):
            phi = 2.0 * math.pi * j / minor_seg
            cp, sp = math.cos(phi), math.sin(phi)
            r = major_r + minor_r * cp
            ring.append(bm.verts.new((r * ct, r * st, minor_r * sp)))
        rings.append(ring)
    for i in range(major_seg):
        ni = (i + 1) % major_seg
        for j in range(minor_seg):
            nj = (j + 1) % minor_seg
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def finalize_object(name, bm, mat_list, normalize=True, target_radius=TARGET_RADIUS,
                    pre_rotation_deg=None):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    if pre_rotation_deg is not None:
        rot = Euler(tuple(math.radians(a) for a in pre_rotation_deg), 'XYZ').to_matrix().to_4x4()
        bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)

    # Center at origin (0, 0, 0) and normalize bounding radius
    coords = [v.co for v in bm.verts]
    min_v = Vector((min(c.x for c in coords), min(c.y for c in coords), min(c.z for c in coords)))
    max_v = Vector((max(c.x for c in coords), max(c.y for c in coords), max(c.z for c in coords)))
    center = (min_v + max_v) * 0.5
    bmesh.ops.translate(bm, vec=-center, verts=bm.verts)

    if normalize:
        max_dist = max(v.co.length for v in bm.verts)
        if max_dist > 1e-5:
            s = target_radius / max_dist
            bmesh.ops.scale(bm, vec=(s, s, s), verts=bm.verts)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for m in mat_list:
        mesh.materials.append(m)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = (0.0, 0.0, 0.0)
    return obj


# ============================================================================
# 1. POKE BALLS (6 iconic sculpted variants)
# ============================================================================

def _build_ball_core(mats, band_mat_key="band_mat", has_accent=False):
    """Build smooth recessed-seam Poké Ball core. Front faces -Y (glTF +Z)."""
    bm = bmesh.new()
    mat_list = [mats["top_mat"], mats["bottom_mat"], mats[band_mat_key], mats["button_mat"]]
    if has_accent:
        mat_list.append(mats["accent_mat"])

    R = 0.78
    segs = 44
    rings = 14

    # Upper dome (lat from +5.5 deg to +90 deg) with subtle inward beveled equatorial lip
    top_prof = [(R * 0.935, R * math.sin(math.radians(4.8)))]
    for k in range(rings + 1):
        lat = math.radians(5.8 + (84.2 * k / rings))
        r = R * math.cos(lat) if k < rings else 0.0
        z = R * math.sin(lat)
        top_prof.append((r, z))
    add_mesh_to_bm(bm, build_lathe_bm(top_prof, segments=segs, cap_bottom=False, cap_top=False), 0, smooth=True)

    # Lower dome (lat from -90 deg to -5.5 deg) with matching equatorial lip
    bot_prof = []
    for k in range(rings + 1):
        lat = math.radians(-90.0 + (84.2 * k / rings))
        r = 0.0 if k == 0 else R * math.cos(lat)
        z = R * math.sin(lat)
        bot_prof.append((r, z))
    bot_prof.append((R * 0.935, -R * math.sin(math.radians(4.8))))
    add_mesh_to_bm(bm, build_lathe_bm(bot_prof, segments=segs, cap_bottom=False, cap_top=False), 1, smooth=True)

    # Recessed equatorial band
    band_r = R * 0.942
    band_h = R * 0.11
    band_prof = [
        (band_r * 0.98, -band_h),
        (band_r, -band_h * 0.85),
        (band_r, band_h * 0.85),
        (band_r * 0.98, band_h),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(band_prof, segments=segs, cap_bottom=False, cap_top=False), 2, smooth=True)

    # Front button assembly facing -Y (rotate X by +90 deg so +Z becomes -Y)
    front_rot = Matrix.Rotation(math.radians(90.0), 4, 'X')
    front_pos = Matrix.Translation((0.0, -R * 0.935, 0.0)) @ front_rot

    # Dark outer bezel ring
    bezel_prof = [
        (0.0, -0.02),
        (0.245, -0.02),
        (0.255, 0.025),
        (0.235, 0.060),
        (0.185, 0.062),
        (0.175, 0.030),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(bezel_prof, segments=32, cap_bottom=False, cap_top=False), 2,
                   transform=front_pos, smooth=True)

    # Raised metallic white outer button ring
    ring_prof = [
        (0.178, 0.025),
        (0.184, 0.072),
        (0.170, 0.088),
        (0.118, 0.088),
        (0.106, 0.070),
        (0.106, 0.045),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(ring_prof, segments=32, cap_bottom=False, cap_top=False), 3,
                   transform=front_pos, smooth=True)

    # Inner recessed dark groove around inner button
    groove_prof = [
        (0.108, 0.045),
        (0.108, 0.074),
        (0.095, 0.074),
        (0.095, 0.045),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(groove_prof, segments=28, cap_bottom=False, cap_top=False), 2,
                   transform=front_pos, smooth=True)

    # Domed glowing inner button
    inner_prof = [
        (0.096, 0.050),
        (0.094, 0.088),
        (0.078, 0.104),
        (0.042, 0.112),
        (0.0, 0.114),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(inner_prof, segments=28, cap_bottom=False, cap_top=False), 3,
                   transform=front_pos, smooth=True)

    return bm, mat_list, R


def build_poke_ball(mats):
    bm, mat_list, _ = _build_ball_core(mats, has_accent=False)
    return finalize_object("poke_ball", bm, mat_list)


def build_great_ball(mats):
    bm, mat_list, R = _build_ball_core(mats, has_accent=True)
    # Two sculpted angled crimson wing ridges hugging the upper dome
    for side in (-1.0, 1.0):
        wing = make_beveled_box_bm(0.17, 0.44, 0.085, bevel_w=0.028, segments=3)
        # Curve the wing gently to hug the sphere surface
        for v in wing.verts:
            # Map local box onto curved dome patch
            x0, y0, z0 = v.co.x, v.co.y, v.co.z
            ang_y = y0 * 0.95
            ang_x = x0 * 0.95
            rad = R + 0.012 + z0 * 0.55
            # Place on upper front-side dome
            v.co = Vector((
                rad * math.sin(ang_x),
                rad * math.sin(ang_y),
                rad * math.cos(ang_x) * math.cos(ang_y)
            ))
        # Rotate to iconic Great Ball wing angle (flanking front-upper dome)
        rot = (Matrix.Rotation(math.radians(side * -34.0), 4, 'Z')
               @ Matrix.Rotation(math.radians(-46.0), 4, 'X')
               @ Matrix.Rotation(math.radians(side * 24.0), 4, 'Y'))
        add_mesh_to_bm(bm, wing, 4, transform=rot, smooth=True)
    return finalize_object("great_ball", bm, mat_list)


def build_ultra_ball(mats):
    bm, mat_list, R = _build_ball_core(mats, has_accent=True)
    # Sculpted golden H-band wrap across the dark upper dome
    band_r = R + 0.022
    # Two parallel arched straps running front-to-back along Y at x = +/- 0.25
    for side in (-1.0, 1.0):
        strap = bmesh.new()
        steps = 20
        w = 0.068
        thick = 0.028
        rings = []
        for k in range(steps + 1):
            t = -1.0 + 2.0 * k / steps  # -1 (front) to +1 (back)
            lat_angle = t * math.radians(74.0)
            x_c = side * 0.245
            rad_yz = math.sqrt(max(0.01, band_r * band_r - x_c * x_c))
            y_c = rad_yz * math.sin(lat_angle)
            z_c = rad_yz * math.cos(lat_angle)
            if z_c < R * 0.11:
                z_c = R * 0.11
            n = Vector((x_c, y_c, z_c)).normalized()
            tang_x = Vector((1.0, 0.0, 0.0))
            pts = [
                n * (R + 0.002) - tang_x * w,
                n * (R + thick) - tang_x * (w * 0.85),
                n * (R + thick) + tang_x * (w * 0.85),
                n * (R + 0.002) + tang_x * w,
            ]
            rings.append([strap.verts.new(p) for p in pts])
        for k in range(steps):
            for m in range(4):
                nm = (m + 1) % 4
                strap.faces.new((rings[k][m], rings[k][nm], rings[k + 1][nm], rings[k + 1][m]))
        strap.faces.new(list(reversed(rings[0])))
        strap.faces.new(rings[-1])
        add_mesh_to_bm(bm, strap, 4, smooth=True)

    # Cross-bar connecting the two straps over the top crown (forming the H)
    cross = bmesh.new()
    steps = 12
    w = 0.068
    thick = 0.028
    rings = []
    for k in range(steps + 1):
        x_c = -0.245 + 0.49 * k / steps
        z_c = math.sqrt(max(0.01, band_r * band_r - x_c * x_c))
        n = Vector((x_c, 0.0, z_c)).normalized()
        tang_y = Vector((0.0, 1.0, 0.0))
        pts = [
            n * (R + 0.002) - tang_y * w,
            n * (R + thick) - tang_y * (w * 0.85),
            n * (R + thick) + tang_y * (w * 0.85),
            n * (R + 0.002) + tang_y * w,
        ]
        rings.append([cross.verts.new(p) for p in pts])
    for k in range(steps):
        for m in range(4):
            nm = (m + 1) % 4
            cross.faces.new((rings[k][m], rings[k][nm], rings[k + 1][nm], rings[k + 1][m]))
    add_mesh_to_bm(bm, cross, 4, smooth=True)

    return finalize_object("ultra_ball", bm, mat_list)


def build_master_ball(mats):
    bm, mat_list, R = _build_ball_core(mats, has_accent=True)
    # Two sculpted magenta dome bumps on upper-left and upper-right flanks
    for side in (-1.0, 1.0):
        bump = bmesh.new()
        bmesh.ops.create_uvsphere(bump, u_segments=24, v_segments=14, radius=0.27)
        bmesh.ops.scale(bump, vec=(1.05, 0.92, 0.56), verts=bump.verts)
        rot = (Matrix.Rotation(math.radians(side * -38.0), 4, 'Z')
               @ Matrix.Rotation(math.radians(-42.0), 4, 'X')
               @ Matrix.Translation((0.0, 0.0, R * 0.88)))
        add_mesh_to_bm(bm, bump, 4, transform=rot, smooth=True)

    # Raised crisp white 'M' emblem crest on the front upper dome
    m_bars = [
        # (center_x, center_y, length, angle_deg)
        (-0.115, 0.0, 0.21, 8.0),
        (0.115, 0.0, 0.21, -8.0),
        (-0.055, 0.015, 0.16, -34.0),
        (0.055, 0.015, 0.16, 34.0),
    ]
    crest_tf = Matrix.Rotation(math.radians(-48.0), 4, 'X')
    for cx, cy, length, ang in m_bars:
        bar = make_beveled_box_bm(0.036, length, 0.030, bevel_w=0.008, segments=2)
        bar_tf = Matrix.Translation((cx, cy, R + 0.012)) @ Matrix.Rotation(math.radians(ang), 4, 'Z')
        bmesh.ops.transform(bar, matrix=bar_tf, verts=bar.verts)
        # Conform slightly to sphere curvature
        for v in bar.verts:
            d = Vector((v.co.x, v.co.y, v.co.z)).normalized()
            radial = R + 0.004 + max(0.0, v.co.z - R) * 1.15
            v.co = d * radial
        add_mesh_to_bm(bm, bar, 3, transform=crest_tf, smooth=True)

    return finalize_object("master_ball", bm, mat_list)


def build_premier_ball(mats):
    bm, mat_list, R = _build_ball_core(mats, has_accent=True)
    # Sleek pearl-white sphere with crisp crimson equatorial accent ring & button trim
    ring = make_torus_bm(R * 0.962, 0.036, major_seg=44, minor_seg=12)
    add_mesh_to_bm(bm, ring, 4, smooth=True)
    # Crimson button collar accent ring
    front_rot = Matrix.Rotation(math.radians(90.0), 4, 'X')
    btn_ring = make_torus_bm(0.228, 0.024, major_seg=32, minor_seg=10)
    add_mesh_to_bm(bm, btn_ring, 4,
                   transform=Matrix.Translation((0.0, -R * 0.965, 0.0)) @ front_rot,
                   smooth=True)
    return finalize_object("premier_ball", bm, mat_list)


def build_safari_ball(mats):
    bm, mat_list, R = _build_ball_core(mats, has_accent=True)
    # Camo-styled warm sand accent patches conforming to upper dome
    patches = [
        (0.0, 48.0, 0.20, 0.13, 18.0),
        (62.0, 34.0, 0.22, 0.14, -22.0),
        (-68.0, 36.0, 0.21, 0.14, 28.0),
        (135.0, 44.0, 0.23, 0.15, -14.0),
        (-138.0, 32.0, 0.19, 0.13, 32.0),
        (180.0, 58.0, 0.20, 0.14, 10.0),
    ]
    for az, elev, sx, sy, spin in patches:
        patch = bmesh.new()
        bmesh.ops.create_uvsphere(patch, u_segments=18, v_segments=10, radius=1.0)
        bmesh.ops.scale(patch, vec=(sx, sy, 0.032), verts=patch.verts)
        bmesh.ops.rotate(patch, matrix=Matrix.Rotation(math.radians(spin), 3, 'Z'), verts=patch.verts)
        # Project onto dome radius
        for v in patch.verts:
            z_off = v.co.z
            d = Vector((v.co.x, v.co.y, R)).normalized()
            v.co = d * (R + 0.008 + z_off * 0.55)
        rot = (Matrix.Rotation(math.radians(az), 4, 'Z')
               @ Matrix.Rotation(math.radians(90.0 - elev), 4, 'X'))
        add_mesh_to_bm(bm, patch, 4, transform=rot, smooth=True)
    return finalize_object("safari_ball", bm, mat_list)


# ============================================================================
# 2. SPRAY (Iconic Pokémon Potion trigger-spray bottle)
# ============================================================================

def build_spray(mats):
    bm = bmesh.new()
    mat_list = [mats["tint_mat"], mats["cap_mat"], mats["label_mat"]]

    # Curved ergonomic Potion bottle body (lathe compressed slightly front-to-back)
    body_prof = [
        (0.0, -0.58),
        (0.28, -0.58),
        (0.35, -0.54),
        (0.39, -0.42),
        (0.42, -0.18),
        (0.40, 0.06),
        (0.32, 0.24),
        (0.18, 0.36),
        (0.14, 0.44),
        (0.14, 0.50),
        (0.0, 0.50),
    ]
    body = build_lathe_bm(body_prof, segments=36, cap_bottom=False, cap_top=False)
    bmesh.ops.scale(body, vec=(1.0, 0.76, 1.0), verts=body.verts)
    add_mesh_to_bm(bm, body, 0, smooth=True)

    # Ribbed neck collar
    collar_prof = [
        (0.135, 0.44),
        (0.175, 0.45),
        (0.180, 0.52),
        (0.175, 0.59),
        (0.135, 0.60),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(collar_prof, segments=28, cap_bottom=False, cap_top=False), 1, smooth=True)

    # Spray head housing
    head = make_beveled_box_bm(0.34, 0.22, 0.19, bevel_w=0.045, segments=3)
    add_mesh_to_bm(bm, head, 1, transform=Matrix.Translation((0.06, 0.0, 0.68)), smooth=True)

    # Forward spray nozzle tip (+X)
    nozzle_prof = [
        (0.065, 0.0),
        (0.058, 0.14),
        (0.045, 0.16),
        (0.025, 0.16),
        (0.025, 0.13),
        (0.0, 0.13),
    ]
    nozzle_tf = Matrix.Translation((0.20, 0.0, 0.69)) @ Matrix.Rotation(math.radians(90.0), 4, 'Y')
    add_mesh_to_bm(bm, build_lathe_bm(nozzle_prof, segments=20, cap_bottom=False, cap_top=False), 1,
                   transform=nozzle_tf, smooth=True)

    # Ergonomic squeeze trigger lever under nozzle
    trigger = make_beveled_box_bm(0.055, 0.085, 0.24, bevel_w=0.016, segments=2)
    trig_tf = Matrix.Translation((0.22, 0.0, 0.53)) @ Matrix.Rotation(math.radians(-22.0), 4, 'Y')
    add_mesh_to_bm(bm, trigger, 1, transform=trig_tf, smooth=True)

    # Crisp front label badge on -Y side of bottle
    label = make_beveled_box_bm(0.38, 0.04, 0.30, bevel_w=0.012, segments=2)
    # Curve label slightly to conform to bottle belly
    for v in label.verts:
        curve = (v.co.x * v.co.x) * 0.42
        v.co.y += curve
    add_mesh_to_bm(bm, label, 2, transform=Matrix.Translation((0.0, -0.312, -0.14)), smooth=True)

    return finalize_object("spray", bm, mat_list, pre_rotation_deg=(0.0, 0.0, -18.0))


# ============================================================================
# 3. VIAL (Glass medicine flask with glowing tinted elixir + cork cap)
# ============================================================================

def build_vial(mats):
    bm = bmesh.new()
    mat_list = [mats["glass_mat"], mats["tint_mat"], mats["cap_mat"]]

    # Inner glowing elixir liquid (68% full, curved meniscus top)
    liq_prof = [
        (0.0, -0.47),
        (0.24, -0.47),
        (0.35, -0.40),
        (0.40, -0.22),
        (0.39, -0.02),
        (0.34, 0.12),
        (0.28, 0.14),
        (0.14, 0.125),
        (0.0, 0.12),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(liq_prof, segments=32, cap_bottom=False, cap_top=False), 1, smooth=True)

    # Outer sculpted glass flask
    glass_prof = [
        (0.0, -0.52),
        (0.28, -0.52),
        (0.40, -0.44),
        (0.45, -0.22),
        (0.44, 0.02),
        (0.36, 0.22),
        (0.19, 0.36),
        (0.17, 0.54),
        (0.22, 0.58),
        (0.22, 0.63),
        (0.16, 0.65),
        (0.14, 0.61),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(glass_prof, segments=36, cap_bottom=False, cap_top=False), 0, smooth=True)

    # Tapered cork / stopper cap
    cork_prof = [
        (0.0, 0.46),
        (0.125, 0.46),
        (0.155, 0.72),
        (0.145, 0.77),
        (0.0, 0.78),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(cork_prof, segments=28, cap_bottom=False, cap_top=False), 2, smooth=True)

    return finalize_object("vial", bm, mat_list)


# ============================================================================
# 4. BERRY (Plump sculpted stylized berry + curved stem + veined leaf)
# ============================================================================

def build_berry(mats):
    bm = bmesh.new()
    mat_list = [mats["tint_mat"], mats["stem_mat"], mats["leaf_mat"]]

    # Plump organic 5-lobed berry body
    berry = bmesh.new()
    bmesh.ops.create_uvsphere(berry, u_segments=36, v_segments=22, radius=0.58)
    for v in berry.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        ang = math.atan2(y, x)
        r_xy = math.hypot(x, y)
        # Subtle 5-lobe plumpness and slight heart/berry taper toward bottom
        lobe = 1.0 + 0.045 * math.cos(5.0 * ang) * (r_xy / 0.58)
        taper = 0.88 if z < 0.0 else 1.04
        scale_xy = lobe * (1.0 + 0.10 * (z / 0.58) * (1.0 - abs(z / 0.58))) * (0.94 + 0.06 * taper)
        # Dimple at top stem crown
        crown_dip = -0.11 * math.exp(-((r_xy / 0.22) ** 2)) if z > 0.25 else 0.0
        v.co = Vector((x * scale_xy, y * scale_xy, z * 0.96 + crown_dip - 0.08))
    add_mesh_to_bm(bm, berry, 0, smooth=True)

    # Curved woody stem
    stem = bmesh.new()
    steps = 10
    rings = []
    for k in range(steps + 1):
        t = k / steps
        px = 0.14 * (t ** 1.8)
        py = -0.04 * (t ** 1.5)
        pz = 0.36 + 0.32 * t - 0.04 * (t ** 2)
        rad = 0.055 * (1.0 - 0.30 * t)
        ring = []
        for i in range(12):
            a = 2.0 * math.pi * i / 12
            ring.append(stem.verts.new((px + rad * math.cos(a), py + rad * math.sin(a), pz)))
        rings.append(ring)
    for k in range(steps):
        for i in range(12):
            ni = (i + 1) % 12
            stem.faces.new((rings[k][i], rings[k][ni], rings[k + 1][ni], rings[k + 1][i]))
    stem.faces.new(rings[-1])
    add_mesh_to_bm(bm, stem, 1, smooth=True)

    # Arched veined leaf sprouting from stem base
    leaf = bmesh.new()
    segs_u = 12
    segs_v = 6
    grid = []
    for iu in range(segs_u + 1):
        u = iu / segs_u  # 0 at stem, 1 at leaf tip
        width = 0.24 * math.sin(math.pi * (u ** 0.78))
        arch_z = 0.44 + 0.18 * math.sin(math.pi * u * 0.85) - 0.10 * (u ** 2)
        cx = -0.04 - 0.56 * u
        row = []
        for iv in range(segs_v + 1):
            v = -1.0 + 2.0 * iv / segs_v  # -1 to +1 across width
            cy = v * width
            cup_z = 0.045 * (v * v) * math.sin(math.pi * u)
            row.append(leaf.verts.new((cx, cy, arch_z + cup_z)))
        grid.append(row)
    for iu in range(segs_u):
        for iv in range(segs_v):
            leaf.faces.new((grid[iu][iv], grid[iu + 1][iv], grid[iu + 1][iv + 1], grid[iu][iv + 1]))
    # Solidify leaf slightly so it has clean double-sided thickness
    bmesh.ops.solidify(leaf, geom=list(leaf.faces), thickness=0.022)
    bmesh.ops.recalc_face_normals(leaf, faces=leaf.faces)
    add_mesh_to_bm(bm, leaf, 2, smooth=True)

    return finalize_object("berry", bm, mat_list)


# ============================================================================
# 5. CANDY (Iconic Rare Candy wrapped in twisted metallic foil)
# ============================================================================

def build_candy(mats):
    bm = bmesh.new()
    mat_list = [mats["tint_mat"], mats["foil_mat"]]

    # Glossy central candy sphere/pillow
    core = bmesh.new()
    bmesh.ops.create_uvsphere(core, u_segments=32, v_segments=20, radius=0.42)
    bmesh.ops.scale(core, vec=(1.08, 0.88, 0.88), verts=core.verts)
    add_mesh_to_bm(bm, core, 0, smooth=True)

    # Two twisted metallic foil wrapper tails on +X and -X
    for side in (-1.0, 1.0):
        foil = bmesh.new()
        steps = 10
        segs = 20
        rings = []
        for k in range(steps + 1):
            t = k / steps
            x = side * (0.38 + 0.44 * t)
            # Pinch tightly at neck (t ~ 0.18), then flare out with crinkled pleats
            base_r = 0.13 + 0.25 * (t ** 1.35) - 0.06 * math.exp(-((t - 0.18) / 0.15) ** 2)
            twist = side * t * 1.15
            ring = []
            for i in range(segs):
                a = 2.0 * math.pi * i / segs + twist
                pleat = 1.0 + 0.16 * math.sin(6.0 * a) * (t ** 0.8)
                r = base_r * pleat
                ring.append(foil.verts.new((x, r * math.cos(a), r * math.sin(a))))
            rings.append(ring)
        for k in range(steps):
            for i in range(segs):
                ni = (i + 1) % segs
                if side > 0:
                    foil.faces.new((rings[k][i], rings[k + 1][i], rings[k + 1][ni], rings[k][ni]))
                else:
                    foil.faces.new((rings[k][i], rings[k][ni], rings[k + 1][ni], rings[k + 1][i]))
        bmesh.ops.solidify(foil, geom=list(foil.faces), thickness=0.015)
        bmesh.ops.recalc_face_normals(foil, faces=foil.faces)
        add_mesh_to_bm(bm, foil, 1, smooth=True)

    return finalize_object("candy", bm, mat_list, pre_rotation_deg=(12.0, 0.0, 22.0))


# ============================================================================
# 6. TM (Sleek iridescent metallic TM disc tilted heroically ~22 deg)
# ============================================================================

def build_tm(mats):
    bm = bmesh.new()
    mat_list = [mats["tint_mat"], mats["rim_mat"]]

    # Outer iridescent metallic disc (flat in XY, then tilted)
    # Profile goes around outer rim, top face with subtle data groove, inner hub boundary, bottom face
    disc_prof = [
        (0.28, -0.028),
        (0.74, -0.028),
        (0.78, -0.014),
        (0.78, 0.014),
        (0.74, 0.028),
        (0.56, 0.030),
        (0.53, 0.024),
        (0.50, 0.030),
        (0.28, 0.028),
        (0.28, -0.028),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(disc_prof, segments=56, cap_bottom=False, cap_top=False), 0, smooth=True)

    # Brushed chrome inner hub ring & hollow center spindle
    hub_prof = [
        (0.135, -0.036),
        (0.285, -0.036),
        (0.295, -0.022),
        (0.295, 0.022),
        (0.285, 0.036),
        (0.135, 0.036),
        (0.125, 0.022),
        (0.125, -0.022),
        (0.135, -0.036),
    ]
    add_mesh_to_bm(bm, build_lathe_bm(hub_prof, segments=40, cap_bottom=False, cap_top=False), 1, smooth=True)

    # Stand upright facing camera (-Y) and tilt heroically ~22 degrees
    return finalize_object("tm", bm, mat_list, pre_rotation_deg=(68.0, 0.0, -14.0))


# ============================================================================
# 7. NUGGET (Sculpted beveled gold ingot/nugget bar)
# ============================================================================

def build_nugget(mats):
    bm = bmesh.new()
    mat_list = [mats["tint_mat"]]

    # Trapezoidal gold bullion ingot
    ingot = bmesh.new()
    bmesh.ops.create_cube(ingot, size=1.0)
    for v in ingot.verts:
        if v.co.z > 0.0:
            v.co.x *= 0.78
            v.co.y *= 0.70
            v.co.z = 0.24
        else:
            v.co.x *= 1.12
            v.co.y *= 0.64
            v.co.z = -0.22
    bmesh.ops.bevel(ingot, geom=list(ingot.edges), offset=0.055, segments=4,
                    affect='EDGES', clamp_overlap=True)
    bmesh.ops.recalc_face_normals(ingot, faces=ingot.faces)
    add_mesh_to_bm(bm, ingot, 0, smooth=True)

    # Raised top bullion stamp ridge
    stamp = make_beveled_box_bm(0.52, 0.26, 0.032, bevel_w=0.012, segments=2)
    add_mesh_to_bm(bm, stamp, 0, transform=Matrix.Translation((0.0, 0.0, 0.245)), smooth=True)

    return finalize_object("nugget", bm, mat_list, pre_rotation_deg=(16.0, 0.0, -24.0))


# ============================================================================
# 8. PARCEL (Crisp gift-wrapped parcel box with crossed ribbon & top bow)
# ============================================================================

def build_parcel(mats):
    bm = bmesh.new()
    mat_list = [mats["box_mat"], mats["tint_mat"]]

    # Main parcel box
    box = make_beveled_box_bm(0.84, 0.68, 0.66, bevel_w=0.032, segments=3)
    add_mesh_to_bm(bm, box, 0, transform=Matrix.Translation((0.0, 0.0, -0.06)), smooth=True)

    # Subtle overhanging lid lip
    lid = make_beveled_box_bm(0.88, 0.72, 0.14, bevel_w=0.025, segments=2)
    add_mesh_to_bm(bm, lid, 0, transform=Matrix.Translation((0.0, 0.0, 0.23)), smooth=True)

    # Crossed satin ribbon bands
    rib_x = make_beveled_box_bm(0.905, 0.13, 0.715, bevel_w=0.014, segments=2)
    add_mesh_to_bm(bm, rib_x, 1, transform=Matrix.Translation((0.0, 0.0, -0.045)), smooth=True)
    rib_y = make_beveled_box_bm(0.13, 0.745, 0.715, bevel_w=0.014, segments=2)
    add_mesh_to_bm(bm, rib_y, 1, transform=Matrix.Translation((0.0, 0.0, -0.045)), smooth=True)

    # Center bow knot
    knot = make_beveled_box_bm(0.13, 0.13, 0.09, bevel_w=0.035, segments=3)
    add_mesh_to_bm(bm, knot, 1, transform=Matrix.Translation((0.0, 0.0, 0.34)), smooth=True)

    # Two plump sculpted ribbon bow loops
    for side in (-1.0, 1.0):
        loop = make_torus_bm(0.13, 0.042, major_seg=24, minor_seg=10)
        bmesh.ops.scale(loop, vec=(1.25, 0.75, 0.92), verts=loop.verts)
        tf = (Matrix.Translation((side * 0.16, 0.0, 0.40))
              @ Matrix.Rotation(math.radians(side * -24.0), 4, 'Y')
              @ Matrix.Rotation(math.radians(90.0), 4, 'X'))
        add_mesh_to_bm(bm, loop, 1, transform=tf, smooth=True)

    return finalize_object("parcel", bm, mat_list, pre_rotation_deg=(8.0, 0.0, -20.0))


# ============================================================================
# 9. DEVICE (Sleek retro-futuristic Pokémon Key Item handheld device)
# ============================================================================

def build_device(mats):
    bm = bmesh.new()
    mat_list = [mats["tint_mat"], mats["screen_mat"], mats["accent_mat"], mats["band_mat"]]

    # Main sleek handheld casing
    body = make_beveled_box_bm(0.76, 0.22, 1.04, bevel_w=0.065, segments=3)
    add_mesh_to_bm(bm, body, 0, smooth=True)

    # Dark screen bezel on front (-Y)
    bezel = make_beveled_box_bm(0.60, 0.04, 0.46, bevel_w=0.015, segments=2)
    add_mesh_to_bm(bm, bezel, 3, transform=Matrix.Translation((0.0, -0.102, 0.19)), smooth=True)

    # Recessed glowing cyan display screen
    screen = make_beveled_box_bm(0.52, 0.03, 0.38, bevel_w=0.010, segments=2)
    add_mesh_to_bm(bm, screen, 1, transform=Matrix.Translation((0.0, -0.114, 0.19)), smooth=True)

    # Tactile D-pad on lower-left
    dpad_h = make_beveled_box_bm(0.19, 0.045, 0.065, bevel_w=0.010, segments=2)
    dpad_v = make_beveled_box_bm(0.065, 0.045, 0.19, bevel_w=0.010, segments=2)
    add_mesh_to_bm(bm, dpad_h, 3, transform=Matrix.Translation((-0.17, -0.115, -0.23)), smooth=True)
    add_mesh_to_bm(bm, dpad_v, 3, transform=Matrix.Translation((-0.17, -0.115, -0.23)), smooth=True)

    # Two tactile circular accent buttons (A / B) on lower-right
    btn_rot = Matrix.Rotation(math.radians(90.0), 4, 'X')
    for bx, bz in ((0.12, -0.27), (0.24, -0.19)):
        btn = build_lathe_bm([(0.0, 0.0), (0.052, 0.0), (0.052, 0.032), (0.042, 0.044), (0.0, 0.046)],
                             segments=20, cap_bottom=False, cap_top=False)
        add_mesh_to_bm(bm, btn, 2, transform=Matrix.Translation((bx, -0.105, bz)) @ btn_rot, smooth=True)

    # Glowing status LED indicator at top-left
    led = bmesh.new()
    bmesh.ops.create_uvsphere(led, u_segments=14, v_segments=8, radius=0.032)
    add_mesh_to_bm(bm, led, 1, transform=Matrix.Translation((-0.24, -0.108, 0.45)), smooth=True)

    # Sleek top antenna / sensor nub
    ant = build_lathe_bm([(0.0, 0.0), (0.048, 0.0), (0.042, 0.13), (0.025, 0.15), (0.0, 0.15)],
                         segments=18, cap_bottom=False, cap_top=False)
    add_mesh_to_bm(bm, ant, 2, transform=Matrix.Translation((0.24, 0.0, 0.50)), smooth=True)

    return finalize_object("device", bm, mat_list, pre_rotation_deg=(-10.0, 0.0, -14.0))


def main():
    clear_scene()
    mats = create_materials()

    builders = [
        build_poke_ball,
        build_great_ball,
        build_ultra_ball,
        build_master_ball,
        build_premier_ball,
        build_safari_ball,
        build_spray,
        build_vial,
        build_berry,
        build_candy,
        build_tm,
        build_nugget,
        build_parcel,
        build_device,
    ]

    objs = []
    for fn in builders:
        obj = fn(mats)
        objs.append(obj)
        verts = len(obj.data.vertices)
        polys = len(obj.data.polygons)
        mat_names = [m.name for m in obj.data.materials]
        dims = obj.dimensions
        print(f"Built {obj.name:14s}: {verts:4d} verts, {polys:4d} polys, "
              f"dims=({dims.x:.2f}, {dims.y:.2f}, {dims.z:.2f}), mats={mat_names}")

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_PATH,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT',
    )

    size_kb = os.path.getsize(OUT_PATH) / 1024.0
    print(f"\nExported {len(objs)} items to {OUT_PATH} ({size_kb:.1f} KiB)")


if __name__ == "__main__":
    main()
