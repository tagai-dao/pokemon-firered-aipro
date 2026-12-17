#!/usr/bin/env python3
"""
Build a sculpted multi-tiered volcanic basalt cliff pedestal for the FireRed
title screen (`project/assets/models/title_rock.glb`) using Blender 5.3.1.

Run headless:
    /Applications/Blender.app/Contents/MacOS/blender --background --python tools/build_title_rock_glb.py

Coordinate convention:
    Blender Z-up -> glTF Y-up (`export_yup=True`).
    Flat sculpted landing plateau sits at Z = 0.0 (Y = 0.0 in Godot) so
    Charizard's claws and ContactShadow disc plant solidly on top.
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, noise


REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_PATH = os.path.join(REPO_ROOT, "project", "assets", "models", "title_rock.glb")


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgb(h: str):
    h = h.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b))


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def fbm3(p: Vector, octaves: int = 4) -> float:
    val = 0.0
    amp = 0.5
    freq = 1.0
    for _ in range(octaves):
        val += amp * noise.noise(p * freq)
        freq *= 2.05
        amp *= 0.5
    return val


def generate_rock_textures(size: int = 256):
    """Generate procedural seamless volcanic basalt albedo, normal, and roughness maps."""
    albedo_img = bpy.data.images.new("BasaltAlbedo", width=size, height=size, alpha=False)
    normal_img = bpy.data.images.new("BasaltNormal", width=size, height=size, alpha=False)
    rough_img = bpy.data.images.new("BasaltRoughness", width=size, height=size, alpha=False)

    # Precompute tileable height field using 4D-like torus mapping in 3D noise
    heights = [[0.0] * size for _ in range(size)]
    cracks = [[0.0] * size for _ in range(size)]
    twopi = math.tau

    for y in range(size):
        v = y / size
        av = v * twopi
        cy, sy = math.cos(av), math.sin(av)
        for x in range(size):
            u = x / size
            au = u * twopi
            cx, sx = math.cos(au), math.sin(au)
            # Seamless torus coordinates in 3D
            p1 = Vector((cx * 1.6 + 2.3, sx * 1.6 - 1.1, cy * 1.6 + sy * 0.7))
            p2 = Vector((cy * 2.4 - 0.7, sy * 2.4 + 1.9, cx * 2.4 - sx * 0.9))

            h_macro = fbm3(p1 * 1.35, 4)
            h_micro = fbm3(p2 * 3.8, 3)
            # Ridged fracture lines for basalt strata cracks
            ridge = 1.0 - abs(noise.noise(p1 * 2.7 + Vector((0.4, -0.8, 1.2))))
            crack = max(0.0, (ridge - 0.74) / 0.26) ** 1.6

            heights[y][x] = 0.5 + h_macro * 0.36 + h_micro * 0.16 - crack * 0.28
            cracks[y][x] = crack

    albedo_px = [0.0] * (size * size * 4)
    normal_px = [0.0] * (size * size * 4)
    rough_px = [0.0] * (size * size * 4)

    # High-value neutral basalt grain/crack modulation texture (multiplied with COLOR_0 in glTF 2.0)
    # Kept bright (0.72..1.00 sRGB) so multiplying by vertex colors adds crisp stone detail without darkening!
    c_crevice = (0.74, 0.70, 0.76)   # Subtle cool-violet stone fissure
    c_base = (0.90, 0.88, 0.90)      # Neutral basalt grain
    c_warm = (1.00, 0.95, 0.91)      # Warm mineral fleck highlight

    normal_strength = 3.4
    idx = 0
    for y in range(size):
        ym = (y - 1) % size
        yp = (y + 1) % size
        for x in range(size):
            xm = (x - 1) % size
            xp = (x + 1) % size

            h = heights[y][x]
            c = cracks[y][x]
            t = max(0.0, min(1.0, (h - 0.22) / 0.60))

            if t < 0.5:
                k = t * 2.0
                r = c_crevice[0] + (c_base[0] - c_crevice[0]) * k
                g = c_crevice[1] + (c_base[1] - c_crevice[1]) * k
                b = c_crevice[2] + (c_base[2] - c_crevice[2]) * k
            else:
                k = (t - 0.5) * 2.0
                r = c_base[0] + (c_warm[0] - c_base[0]) * k
                g = c_base[1] + (c_warm[1] - c_base[1]) * k
                b = c_base[2] + (c_warm[2] - c_base[2]) * k

            # Subtle darkening inside fracture cracks (never near-black)
            crack_mul = 1.0 - c * 0.22
            albedo_px[idx] = max(0.58, min(1.0, r * crack_mul))
            albedo_px[idx + 1] = max(0.54, min(1.0, g * crack_mul))
            albedo_px[idx + 2] = max(0.60, min(1.0, b * crack_mul))
            albedo_px[idx + 3] = 1.0

            # Sobel-like normal from height field
            dx = (heights[y][xp] - heights[y][xm]) * normal_strength
            dy = (heights[yp][x] - heights[ym][x]) * normal_strength
            n = Vector((-dx, -dy, 1.0)).normalized()
            normal_px[idx] = n.x * 0.5 + 0.5
            normal_px[idx + 1] = n.y * 0.5 + 0.5
            normal_px[idx + 2] = n.z * 0.5 + 0.5
            normal_px[idx + 3] = 1.0

            # Roughness: 0.78 on worn rock ridges, 0.94 in deep cracks
            rough = max(0.76, min(0.96, 0.85 + c * 0.10 - (t - 0.5) * 0.12))
            rough_px[idx] = rough
            rough_px[idx + 1] = rough
            rough_px[idx + 2] = rough
            rough_px[idx + 3] = 1.0

            idx += 4

    albedo_img.pixels = albedo_px
    normal_img.pixels = normal_px
    rough_img.pixels = rough_px

    normal_img.colorspace_settings.name = "Non-Color"
    rough_img.colorspace_settings.name = "Non-Color"

    albedo_img.pack()
    normal_img.pack()
    rough_img.pack()
    return albedo_img, normal_img, rough_img


def create_basalt_material(albedo_img, normal_img, rough_img):
    """Create a PBR volcanic basalt material blending vertex color + procedural rock maps."""
    mat = bpy.data.materials.new(name="VolcanicBasalt")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (600, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (260, 0)
    bsdf.inputs["Metallic"].default_value = 0.03
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.36
    # Subtle warm twilight bounce so front cliff faces never crush to near-black (#0A0808)
    if "Emission Color" in bsdf.inputs:
        ec = hex_to_linear_rgb("#3A2538")
        bsdf.inputs["Emission Color"].default_value = (ec[0], ec[1], ec[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = 0.42

    # Vertex color (height + sunlit top rim + crevice AO)
    vcol = nt.nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Col"
    vcol.location = (-360, 260)

    # Rock albedo texture
    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = albedo_img
    tex_alb.location = (-360, 40)

    # Multiply vertex color with high-value basalt grain texture (native glTF 2.0 COLOR_0 * baseColorTexture)
    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"
    mix_col.blend_type = "MULTIPLY"
    mix_col.inputs["Factor"].default_value = 1.0
    mix_col.location = (-40, 180)

    nt.links.new(vcol.outputs["Color"], mix_col.inputs[6])
    nt.links.new(tex_alb.outputs["Color"], mix_col.inputs[7])
    nt.links.new(mix_col.outputs[2], bsdf.inputs["Base Color"])

    # Roughness texture
    tex_rough = nt.nodes.new("ShaderNodeTexImage")
    tex_rough.image = rough_img
    tex_rough.location = (-360, -240)
    nt.links.new(tex_rough.outputs["Color"], bsdf.inputs["Roughness"])

    # Normal map
    tex_norm = nt.nodes.new("ShaderNodeTexImage")
    tex_norm.image = normal_img
    tex_norm.location = (-360, -520)

    norm_map = nt.nodes.new("ShaderNodeNormalMap")
    norm_map.inputs["Strength"].default_value = 0.85
    norm_map.location = (-40, -480)
    nt.links.new(tex_norm.outputs["Color"], norm_map.inputs["Color"])
    nt.links.new(norm_map.outputs["Normal"], bsdf.inputs["Normal"])

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_beveled_column(
    bm: bmesh.types.BMesh,
    center_xy: Vector,
    z_top: float,
    z_bot: float,
    radius_top: float,
    radius_bot: float,
    sides: int = 6,
    rot_z: float = 0.0,
    tilt_xy: Vector = Vector((0.0, 0.0)),
    bevel_width: float = 0.045,
    seed: float = 0.0,
    z_rings: int = 3,
):
    """Create a sculpted, organically displaced, beveled basalt column/ledge in bmesh."""
    rings = []
    for r_idx in range(z_rings + 1):
        t = r_idx / z_rings
        z = z_top + (z_bot - z_top) * t
        rad = radius_top + (radius_bot - radius_top) * (t ** 0.85)
        offset = tilt_xy * t
        ring_verts = []
        for s in range(sides):
            ang = rot_z + (s / sides) * math.tau
            # Organic basalt polygon irregularity
            ang_jitter = math.sin(ang * 2.0 + seed) * 0.08
            r_var = 1.0 + math.sin(ang * 3.0 + seed * 1.7) * 0.11 + math.cos(ang * 5.0 - seed) * 0.06
            # Subtle vertical strata step
            step = math.sin(t * math.pi * 2.0 + seed) * 0.045 * (1.0 - abs(t - 0.5))
            r_here = rad * r_var + step
            vx = center_xy.x + offset.x + math.cos(ang + ang_jitter) * r_here
            vy = center_xy.y + offset.y + math.sin(ang + ang_jitter) * r_here
            vz = z
            if r_idx == 0:
                # Gently slope top face slightly away from center
                vz += math.sin(ang * 2.0 + seed) * 0.014
            v = bm.verts.new((vx, vy, vz))
            ring_verts.append(v)
        rings.append(ring_verts)

    new_faces = []
    # Side quads
    for r_idx in range(z_rings):
        r0 = rings[r_idx]
        r1 = rings[r_idx + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            new_faces.append(f)

    # Top cap
    top_center = bm.verts.new((center_xy.x, center_xy.y, z_top + 0.012))
    for s in range(sides):
        sn = (s + 1) % sides
        f = bm.faces.new((top_center, rings[0][s], rings[0][sn]))
        new_faces.append(f)

    # Bottom cap
    bot_center = bm.verts.new((center_xy.x + tilt_xy.x, center_xy.y + tilt_xy.y, z_bot))
    for s in range(sides):
        sn = (s + 1) % sides
        f = bm.faces.new((bot_center, rings[-1][sn], rings[-1][s]))
        new_faces.append(f)

    # Collect top rim & vertical edges to bevel for crisp specular rock catchlights
    edges_to_bevel = set()
    for s in range(sides):
        sn = (s + 1) % sides
        e_top = bm.edges.get((rings[0][s], rings[0][sn]))
        if e_top:
            edges_to_bevel.add(e_top)
        for r_idx in range(z_rings):
            e_vert = bm.edges.get((rings[r_idx][s], rings[r_idx + 1][s]))
            if e_vert:
                edges_to_bevel.add(e_vert)

    if edges_to_bevel:
        bmesh.ops.bevel(
            bm,
            geom=list(edges_to_bevel),
            offset=bevel_width,
            segments=2,
            affect="EDGES",
            clamp_overlap=True,
        )


def build_plateau_slab(bm: bmesh.types.BMesh):
    """Build the main flat-topped volcanic landing plateau at Z = 0.0 with beveled rim."""
    sides = 20
    # Concentric top rings so top surface is flat for claws + smoothly sculpted toward rim
    center_v = bm.verts.new((0.0, 0.0, 0.0))

    inner_ring = []
    rim_ring = []
    upper_skirt = []
    mid_skirt = []
    lower_skirt = []
    base_skirt = []

    for i in range(sides):
        ang = (i / sides) * math.tau
        # Natural jagged volcanic promontory profile
        n1 = math.sin(ang * 3.0 + 0.45) * 0.085
        n2 = math.cos(ang * 5.0 - 0.8) * 0.055
        n3 = math.sin(ang * 7.0 + 1.9) * 0.028
        prof = 1.0 + n1 + n2 + n3

        r_in = 0.62 * (1.0 + n1 * 0.45)
        r_rim = 1.02 * prof
        r_up = 1.18 * (prof + 0.04 * math.cos(ang * 4.0 + 0.6))
        r_mid = 1.46 * (prof + 0.07 * math.sin(ang * 3.0 + 1.4))
        r_low = 1.82 * (prof + 0.09 * math.cos(ang * 4.0 - 0.9))
        r_base = 2.24 * (prof + 0.11 * math.sin(ang * 3.0 + 2.2))

        ca, sa = math.cos(ang), math.sin(ang)

        # Keep inner ring and rim very close to Z=0.0 so Charizard's claws plant solidly
        inner_ring.append(bm.verts.new((ca * r_in, sa * r_in, 0.002)))
        rim_z = -0.010 + math.sin(ang * 4.0 + 0.5) * 0.008
        rim_ring.append(bm.verts.new((ca * r_rim, sa * r_rim, rim_z)))
        upper_skirt.append(bm.verts.new((ca * r_up, sa * r_up, -0.22 + math.cos(ang * 5.0) * 0.03)))
        mid_skirt.append(bm.verts.new((ca * r_mid, sa * r_mid, -0.58 + math.sin(ang * 4.0 + 1.1) * 0.05)))
        lower_skirt.append(bm.verts.new((ca * r_low, sa * r_low, -1.18 + math.cos(ang * 3.0 + 0.4) * 0.07)))
        base_skirt.append(bm.verts.new((ca * r_base, sa * r_base, -1.90)))

    # Top inner fan
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((center_v, inner_ring[i], inner_ring[j]))

    # Concentric quads from inner_ring -> rim_ring -> skirts
    ring_seq = [inner_ring, rim_ring, upper_skirt, mid_skirt, lower_skirt, base_skirt]
    for r_i in range(len(ring_seq) - 1):
        ra = ring_seq[r_i]
        rb = ring_seq[r_i + 1]
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((ra[i], rb[i], rb[j], ra[j]))

    # Bottom cap
    bot_c = bm.verts.new((0.0, 0.0, -1.90))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((bot_c, base_skirt[j], base_skirt[i]))

    # Bevel the main plateau rim and stepped cliff ledges
    rim_edges = []
    for ring in (rim_ring, upper_skirt, mid_skirt):
        for i in range(sides):
            j = (i + 1) % sides
            e = bm.edges.get((ring[i], ring[j]))
            if e:
                rim_edges.append(e)

    bmesh.ops.bevel(
        bm,
        geom=rim_edges,
        offset=0.055,
        segments=2,
        affect="EDGES",
        clamp_overlap=True,
    )


def apply_rock_displacement_and_uvs(bm: bmesh.types.BMesh):
    """Apply organic volcanic noise displacement (protecting flat top plateau) + triplanar UVs + vertex colors."""
    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.verify()

    # 1. Organic stone displacement (zero displacement on flat landing pad z > -0.015 & r < 0.85)
    for v in bm.verts:
        p = v.co
        r_xy = math.hypot(p.x, p.y)
        # Protect landing plateau surface so claws & contact shadow sit flush
        top_mask = 1.0
        if p.z > -0.04 and r_xy < 0.92:
            top_mask = max(0.0, (r_xy - 0.62) / 0.30) * max(0.0, (-p.z) / 0.04)
            top_mask = min(1.0, top_mask)
        if top_mask > 0.001:
            n_val = fbm3(p * 1.9 + Vector((1.3, -2.1, 0.7)), 3)
            strata = math.sin(p.z * 9.5 + n_val * 2.4) * 0.025
            radial = Vector((p.x, p.y, 0.0))
            if radial.length > 0.001:
                radial.normalize()
            disp = (n_val * 0.075 + strata) * top_mask
            v.co += radial * disp + Vector((0.0, 0.0, n_val * 0.022 * top_mask))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()

    # 2. Box-projected UVs + rich warm-violet-umber vertex colors (NEVER crushed black!)
    # Slightly lifted so when multiplied with basalt grain texture & scene lighting,
    # final rendered rock hits #261A26 crevices, #3A2834 base, #5C3B3A+ sunlit top rim.
    c_crevice = hex_to_linear_rgb("#312132")
    c_base = hex_to_linear_rgb("#483342")
    c_sun_rim = hex_to_linear_rgb("#7A4F48")

    # Sunset light direction in Blender Z-up (coming from back-right-above)
    sun_dir = Vector((0.55, -0.45, 0.70)).normalized()

    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            vn = loop.vert.normal

            # Box-projection UVs scaled cleanly for basalt grain
            uv_scale = 0.55
            if az >= ax and az >= ay:
                u, v = co.x * uv_scale, co.y * uv_scale
            elif ax >= ay:
                u, v = co.y * uv_scale, co.z * uv_scale
            else:
                u, v = co.x * uv_scale, co.z * uv_scale
            loop[uv_layer].uv = (u, v)

            # Height factor: 1.0 at plateau top (z=0), 0.0 at bottom skirt (z=-1.85)
            h_t = max(0.0, min(1.0, (co.z + 1.65) / 1.65))
            # Upward-facing bevels & top rim catch warm sunset glow
            up_t = max(0.0, vn.z)
            sun_t = max(0.0, vn.dot(sun_dir))
            # Subtle per-vertex rock mottling
            mottle = fbm3(co * 2.6 + Vector((3.1, 1.7, -0.5)), 2) * 0.14

            # Blend crevice -> base -> sunlit top rim
            rim_weight = max(0.0, min(1.0, up_t * 0.58 + sun_t * 0.34 + h_t * 0.28 - 0.18 + mottle))
            # Lower cliff gently shifts toward warm twilight plum crevice
            crevice_weight = max(0.0, min(1.0, (1.0 - h_t) * 0.70 + (1.0 - up_t) * 0.22 - mottle * 0.5))

            r = c_base[0] * (1.0 - crevice_weight) + c_crevice[0] * crevice_weight
            g = c_base[1] * (1.0 - crevice_weight) + c_crevice[1] * crevice_weight
            b = c_base[2] * (1.0 - crevice_weight) + c_crevice[2] * crevice_weight

            r = r * (1.0 - rim_weight) + c_sun_rim[0] * rim_weight
            g = g * (1.0 - rim_weight) + c_sun_rim[1] * rim_weight
            b = b * (1.0 - rim_weight) + c_sun_rim[2] * rim_weight

            loop[col_layer] = (r, g, b, 1.0)


def build_title_rock():
    clear_scene()
    random.seed(42)

    bm = bmesh.new()

    # 1. Core flat-topped sculpted volcanic promontory
    build_plateau_slab(bm)

    # 2. Ring of 12 interlocking hexagonal/pentagonal basalt columns forming craggy ledges
    col_specs = [
        # (angle_deg, dist, z_top, z_bot, r_top, r_bot, sides, tilt_mag, bevel)
        (15,   1.04, -0.09, -1.65, 0.34, 0.54, 6, 0.24, 0.036),
        (48,   0.98, -0.14, -1.70, 0.36, 0.58, 6, 0.28, 0.038),
        (82,   1.06, -0.07, -1.60, 0.32, 0.50, 5, 0.22, 0.034),
        (114,  1.00, -0.18, -1.75, 0.38, 0.62, 6, 0.30, 0.040),
        (146,  1.05, -0.10, -1.68, 0.35, 0.56, 6, 0.26, 0.036),
        (178,  1.02, -0.06, -1.62, 0.33, 0.52, 5, 0.24, 0.035),
        (208,  1.08, -0.16, -1.74, 0.38, 0.60, 6, 0.28, 0.038),
        (238,  0.96, -0.12, -1.72, 0.36, 0.58, 6, 0.26, 0.036),
        (268,  1.04, -0.20, -1.80, 0.40, 0.64, 6, 0.32, 0.042),
        (298,  1.02, -0.11, -1.68, 0.34, 0.56, 5, 0.25, 0.036),
        (328,  0.98, -0.15, -1.72, 0.36, 0.58, 6, 0.28, 0.038),
        (350,  1.12, -0.24, -1.82, 0.34, 0.54, 6, 0.30, 0.036),
    ]
    for idx, (ang_d, dist, zt, zb, rt, rb, sides, tilt, bev) in enumerate(col_specs):
        rad = math.radians(ang_d)
        cx, cy = math.cos(rad) * dist, math.sin(rad) * dist
        tilt_vec = Vector((math.cos(rad) * tilt, math.sin(rad) * tilt))
        make_beveled_column(
            bm,
            center_xy=Vector((cx, cy)),
            z_top=zt,
            z_bot=zb,
            radius_top=rt,
            radius_bot=rb,
            sides=sides,
            rot_z=rad + idx * 0.41,
            tilt_xy=tilt_vec,
            bevel_width=bev,
            seed=idx * 1.37 + 0.5,
            z_rings=3,
        )

    # 3. Sculpted lower flanking basalt buttresses for dramatic mountain-peak silhouette
    buttress_specs = [
        # Left foreground shoulder (visible under Charizard's right wing/claw side)
        (Vector((-1.26, 0.34)), -0.32, -1.88, 0.36, 0.68, 6, Vector((-0.34, 0.14)), 0.042, 4.1),
        # Right foreground shoulder (under tail side)
        (Vector((1.28, 0.28)),  -0.28, -1.86, 0.38, 0.70, 6, Vector((0.36, 0.12)),  0.042, 7.3),
        # Front-center stepped crag ledge catching rim highlights
        (Vector((0.14, 1.18)),  -0.36, -1.84, 0.42, 0.74, 7, Vector((0.08, 0.34)),  0.044, 10.7),
        # Front-left accent basalt boulder shard (stays below Z=-0.04 so claws stay clear)
        (Vector((-0.94, 0.68)), -0.14, -1.35, 0.26, 0.46, 5, Vector((-0.18, 0.16)), 0.032, 13.2),
        # Front-right accent basalt boulder shard
        (Vector((0.92, 0.64)),  -0.16, -1.38, 0.28, 0.48, 5, Vector((0.18, 0.14)),  0.032, 16.5),
    ]
    for cxy, zt, zb, rt, rb, sides, tilt_v, bev, seed in buttress_specs:
        make_beveled_column(
            bm,
            center_xy=cxy,
            z_top=zt,
            z_bot=zb,
            radius_top=rt,
            radius_bot=rb,
            sides=sides,
            rot_z=seed * 0.7,
            tilt_xy=tilt_v,
            bevel_width=bev,
            seed=seed,
            z_rings=3,
        )

    # 4. Displace organically, generate box UVs, and bake warm twilight-umber vertex colors
    apply_rock_displacement_and_uvs(bm)

    # Convert bmesh to Blender mesh object
    mesh = bpy.data.meshes.new("VolcanicBasaltCliffMesh")
    bm.to_mesh(mesh)
    bm.free()

    # Hybrid smooth-flat shading: smooth normals across beveled curves, crisp silhouette
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()

    obj = bpy.data.objects.new("VolcanicBasaltCliff", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    # Weighted Normal modifier for clean bevel-driven smooth-flat hybrid shading
    wn = obj.modifiers.new(name="WeightedNormal", type="WEIGHTED_NORMAL")
    wn.keep_sharp = False
    bpy.ops.object.modifier_apply(modifier=wn.name)

    # Procedural textures + PBR material
    albedo_img, normal_img, rough_img = generate_rock_textures(size=256)
    mat = create_basalt_material(albedo_img, normal_img, rough_img)
    obj.data.materials.append(mat)

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_PATH,
        export_format="GLB",
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        use_selection=True,
    )

    size_kb = os.path.getsize(OUT_PATH) / 1024.0
    print(f"[build_title_rock_glb] Exported {OUT_PATH} ({size_kb:.1f} KiB, verts={len(mesh.vertices)}, polys={len(mesh.polygons)})")


if __name__ == "__main__":
    build_title_rock()
