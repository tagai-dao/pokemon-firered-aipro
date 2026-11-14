"""Build the in-game wordmark, flame emblem and static engine startup image."""
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

PROJECT = Path(__file__).resolve().parents[2] / "project"
BRAND = PROJECT / "assets" / "branding"


def material(name, hex_color, metallic=0.0, roughness=.36):
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    linear = tuple(((c + .055) / 1.055) ** 2.4 if c > .04045 else c / 12.92 for c in rgb)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*linear, 1)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return mat


def flame(name, points, depth, mat, inset=1.0):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "2D"
    curve.fill_mode = "BOTH"
    curve.resolution_u = 18
    curve.extrude = .065
    curve.bevel_depth = .038
    curve.bevel_resolution = 4
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for point, (x, y, sharp) in zip(spline.bezier_points, points):
        point.co = (x * inset, y * inset, 0)
        point.handle_left_type = point.handle_right_type = "VECTOR" if sharp else "AUTO"
    spline.use_cyclic_u = True
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.location.z = depth
    curve.materials.append(mat)


def shell(name, top, mat):
    segments, rings = 80, 22
    vertices = []
    for ring in range(rings + 1):
        theta = .074 + (pi / 2 - .125) * (ring + .001) / (rings + .002)
        for segment in range(segments):
            phi = tau * segment / segments
            vertices.append((.69 * sin(theta) * cos(phi),
                             -.21 + (.69 if top else -.69) * cos(theta),
                             .30 + .69 * sin(theta) * sin(phi)))
    faces = []
    for ring in range(rings):
        for j in range(segments):
            a = ring * segments + j
            b = ring * segments + (j + 1) % segments
            face = (a, a + segments, b + segments, b)
            faces.append(tuple(reversed(face)) if top else face)
    faces.append(tuple(reversed(range(segments))) if top else tuple(range(segments)))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    for face in mesh.polygons:
        face.use_smooth = True


def sphere(name, location, scale, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True


def emblem():
    silhouette = [(-.99,-.34,False),(-.88,.34,False),(-.62,.91,True),(-.49,.52,False),
                  (-.28,.78,False),(.29,1.49,True),(.21,.99,False),(.46,.57,False),
                  (.69,.95,True),(.77,.50,False),(.99,-.28,False),(.70,-.92,False),
                  (0,-1.16,False),(-.69,-.91,False)]
    flame("Midnight enamel edge", silhouette, -.15, material("Midnight", "202a46", .26))
    flame("Orange flame", silhouette, -.025, material("Ember orange", "f16827", .15), .93)
    flame("Gold flame", silhouette, .10, material("Flame gold", "ffc24d", .24), .79)
    dark = material("Poké Ball belt", "1c2338", .20)
    sphere("Poké Ball core", (0,-.21,.30), (.652,.652,.652), dark)
    shell("Scarlet enamel", True, material("Scarlet", "da3028", .15))
    shell("Ivory enamel", False, material("Ivory", "ffeedb", .12))
    sphere("Button rim", (0,-.21,.94), (.194,.194,.093), dark)
    sphere("Button", (0,-.21,1.017), (.121,.121,.060), material("Ivory button", "fff9e5", .13))


def letters(name, text, width, y, color, edge, font):
    bpy.ops.object.text_add(location=(0,y,0))
    obj = bpy.context.object
    obj.name = name
    obj.data.body = text
    obj.data.font = font
    obj.data.align_x = "CENTER"
    obj.data.align_y = "CENTER"
    obj.data.extrude = .077
    obj.data.bevel_depth = .025
    obj.data.bevel_resolution = 5
    obj.data.materials.append(material(name, color, .12))
    bpy.context.view_layer.update()
    obj.scale *= width / obj.dimensions.x
    border = obj.copy()
    border.data = obj.data.copy()
    bpy.context.collection.objects.link(border)
    border.name = name + " outline"
    border.location.z = -.125
    border.data.offset = .032
    border.data.materials[0] = material(border.name, edge, .20)


def export(name):
    # Blender text and curves face +Z. Rotate them into the XY plane of glTF.
    bpy.ops.object.select_all(action="DESELECT")
    rotation = Matrix.Rotation(pi / 2, 4, "X")
    objects = [obj for obj in bpy.context.scene.objects if obj.type in {"FONT", "CURVE", "MESH"}]
    for obj in objects:
        obj.matrix_world = rotation @ obj.matrix_world
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(BRAND / (name + ".glb")),
                             export_format="GLB", export_animations=False, use_selection=True)


def light(name, position, target, power, size, color):
    data = bpy.data.lights.new(name, "AREA")
    data.energy, data.size, data.color = power, size, color
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.location = position
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


bpy.ops.wm.read_factory_settings(use_empty=True)
emblem()
scene = bpy.context.scene
bpy.ops.object.camera_add(location=(1.1, .72, 8))
camera = bpy.context.object
back = (camera.location - Vector((0,.13,.18))).normalized()
right = Vector((0,1,0)).cross(back).normalized()
up = back.cross(right)
camera.rotation_euler = Matrix((right, up, back)).transposed().to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 3.34
scene.camera = camera
light("Softbox", (-3,4,5), (0,0,0), 490, 4.0, (1,.83,.66))
light("Fill", (4,.5,4), (0,0,0), 240, 4.0, (.64,.81,1))
light("Rim", (-1,3,-2), (0,0,0), 300, 2.7, (1,.39,.15))
scene.world = bpy.data.worlds.new("Studio")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = .6
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 512
scene.render.resolution_percentage = 100
scene.render.filepath = str(BRAND / "firered_startup.png")
bpy.ops.render.render(write_still=True)
export("firered_emblem")

bpy.ops.wm.read_factory_settings(use_empty=True)
font = bpy.data.fonts.load(str(PROJECT / "assets/fonts/ChakraPetch-Bold.ttf"))
letters("Pokémon", "Pokémon", 5.72, .57, "ffd951", "222f65", font)
letters("FireRed AIPRO", "FireRed AIPRO", 4.6, -.69, "ff7740", "622a25", font)
export("firered_wordmark")
