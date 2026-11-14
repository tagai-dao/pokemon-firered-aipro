"""Export the Dragonite flight model. Blender Z is up and -Y is forward."""
from math import pi, cos, sin
from pathlib import Path
import bpy
from mathutils import Vector

DEST = Path(__file__).resolve().parents[2] / "project/assets/aipro_3d"
bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Roughness"].default_value = .74
    return mat


orange = material("Golden scales", (.93, .43, .085))
cream = material("Ivory belly", (.98, .80, .49))
wing = material("Sea green wing", (.10, .57, .49))
ink = material("Eyes", (.035, .018, .022))
shine = material("Eye highlight", (1,.95,.80))


def mesh(name, points, faces, mat, parent=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata(points, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.data.materials.append(mat)
    for face in data.polygons:
        face.use_smooth = True
    return obj


def ellipsoid(name, center, scale, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def tube(name, rings, mat, parent=None):
    vertices = []
    for index, (center, radius) in enumerate(rings):
        prev = Vector(rings[max(0,index-1)][0])
        following = Vector(rings[min(len(rings)-1,index+1)][0])
        tangent = (following-prev).normalized()
        axis = tangent.cross(Vector((1,0,0)))
        if axis.length < .01:
            axis = tangent.cross(Vector((0,1,0)))
        axis.normalize()
        across = tangent.cross(axis).normalized()
        for i in range(12):
            angle = 2*pi*i/12
            vertices.append(Vector(center)+radius*(cos(angle)*axis+sin(angle)*across))
    faces = [(i*12+j,i*12+(j+1)%12,(i+1)*12+(j+1)%12,(i+1)*12+j)
             for i in range(len(rings)-1) for j in range(12)]
    faces.extend([tuple(reversed(range(12))),tuple(range(len(vertices)-12,len(vertices)))])
    return mesh(name, vertices, faces, mat, parent)


ellipsoid("Long flight torso", (0,.18,1.0), (.55,.94,.45), orange)
ellipsoid("Belly", (0,-.02,.79), (.44,.77,.29), cream)
tube("Neck", [((0,-.4,1.06),.34),((0,-.79,1.13),.33),((0,-1.08,1.33),.29)], orange)
ellipsoid("Head", (0,-1.16,1.40), (.40,.41,.34), orange)
ellipsoid("Muzzle", (0,-1.48,1.28), (.30,.30,.20), cream)
tube("Tail", [((0,.68,1.04),.38),((0,1.14,.95),.31),((0,1.62,.82),.23),
              ((.07,2.09,.80),.14),((.19,2.55,.90),.073),((.25,2.83,1.02),.013)], orange)
bpy.ops.object.empty_add(location=(0,.24,1.41))
bpy.context.object.name = "RiderSeat"
for sign in (-1,1):
    s = float(sign)
    ellipsoid("Eye", (s*.30,-1.43,1.48), (.073,.105,.102), ink)
    ellipsoid("Eye highlight", (s*.341,-1.491,1.52), (.022,.023,.027), shine)
    ellipsoid("Nostril", (s*.11,-1.75,1.34), (.023,.018,.012), ink)
    tube("Antenna", [((s*.21,-1.08,1.64),.053),((s*.28,-.98,1.85),.039),
                      ((s*.37,-.75,1.97),.025),((s*.46,-.64,1.94),.010)], cream)
    tube("Foreleg", [((s*.39,-.47,1.02),.18),((s*.60,-.30,.82),.15),((s*.63,-.02,.73),.097)], orange)
    tube("Tucked hind leg", [((s*.37,.57,.94),.25),((s*.66,.77,.74),.20),((s*.65,1.12,.70),.12)], orange)
    for digit in range(3):
        ellipsoid("Claw",(s*(.57+digit*.063),1.18,.68),(.034,.095,.035),cream)
    pivot = bpy.data.objects.new("Wing_L" if s > 0 else "Wing_R", None)
    bpy.context.collection.objects.link(pivot)
    pivot.location = (s*.36,-.13,1.27)
    points = [(0,0,0),(s*.63,-.35,.15),(s*1.33,-.44,.22),(s*2.04,-.14,.29),
              (s*1.60,.38,.14),(s*1.49,1.01,-.02),(s*.96,.74,-.03),
              (s*.71,1.14,-.08),(s*.32,.70,-.065),(0,.52,-.06),(s*.82,.29,.07)]
    membrane = mesh("Wing membrane", points, [(10,i,(i+1)%10) for i in range(10)], wing,pivot)
    solid = membrane.modifiers.new("Membrane thickness", "SOLIDIFY")
    solid.thickness = .027
    for path in [[0,1,2,3],[3,4,5],[1,10,5],[1,10,7],[7,8,9]]:
        tube("Wing spar",[(points[i],.065*(1-j/max(1,len(path))*.8)) for j,i in enumerate(path)],orange,pivot)

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_name("Dragonite Flight.blend")))
bpy.ops.export_scene.gltf(filepath=str(DEST/"dragonite_flight.glb"),export_format="GLB")
