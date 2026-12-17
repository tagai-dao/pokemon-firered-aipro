"""Build only the field spray. Run Blender -b --factory-startup -P tools/refine_spray.py,
export art/spray.blend to a temporary GLB with the Blender Assets export_glb.py,
then run python3 tools/refine_spray.py --install <temporary.glb>. The last step
replaces just the spray, preserving the other meshes' original binary streams.
"""
from pathlib import Path
import json
import math
import struct
import sys

ROOT = Path(__file__).resolve().parents[1]
LIBRARY = ROOT / 'project/assets/models/bag_items.glb'


def read_glb(path):
    data = path.read_bytes()
    magic, version, total, length, kind = struct.unpack_from('<4sIII4s', data)
    assert (magic, version, total, kind) == (b'glTF', 2, len(data), b'JSON')
    assert data[24 + length:28 + length] == b'BIN\0'
    return json.loads(data[20:20 + length]), data[28 + length:]


def install(path):
    doc, binary = read_glb(LIBRARY)
    src, buf = read_glb(path)
    assert len(src['meshes']) == 1 and src['nodes'] == [{'name':'spray', 'mesh':0}]
    assert all('TEXCOORD_0' in p['attributes'] for p in src['meshes'][0]['primitives'])
    # This library has static untextured meshes with one stream per accessor.
    assert not any(k in d for d in (doc, src) for k in ('images', 'skins', 'animations'))
    payload = bytearray()
    accessors, views, materials, ids = [], [], [], {}
    shared = {}
    for i, mesh in enumerate(doc['meshes']):
        spray = mesh['name'] == 'spray'
        data, stream = (src, buf) if spray else (doc, binary)
        if spray:
            mesh = doc['meshes'][i] = src['meshes'][0]
        for p in mesh['primitives']:
            key = (spray, p['material'])
            if key not in ids:
                ids[key] = len(materials)
                materials.append(data['materials'][p['material']])
            p['material'] = ids[key]
            for dest, channel in [(p, 'indices')] + [(p['attributes'], k) for k in p['attributes']]:
                acc = data['accessors'][dest[channel]].copy()
                view = data['bufferViews'][acc.pop('bufferView')].copy()
                start = view.pop('byteOffset', 0)
                raw = stream[start:start + view['byteLength']]
                # Several existing items share exactly the same index buffer.
                signature = (json.dumps([acc, view], sort_keys=True), raw)
                if signature in shared:
                    dest[channel] = shared[signature]
                    continue
                shared[signature] = len(accessors)
                view['byteOffset'] = len(payload)
                payload.extend(raw)
                payload.extend(bytes(-len(payload) % 4))
                acc['bufferView'] = len(views)
                dest[channel] = len(accessors)
                accessors.append(acc)
                views.append(view)
    doc.update(accessors=accessors, bufferViews=views, materials=materials,
               buffers=[{'byteLength':len(payload)}])
    doc['extensionsUsed'] = sorted(set(doc.get('extensionsUsed', [])) | set(src.get('extensionsUsed', [])))
    header = json.dumps(doc, separators=(',', ':')).encode()
    header += b' ' * (-len(header) % 4)
    out = struct.pack('<4sIII4s', b'glTF', 2, 28+len(header)+len(payload), len(header), b'JSON')
    out += header + struct.pack('<I4s', len(payload), b'BIN\0') + payload
    assert sum(m['name']=='spray' for m in doc['meshes']) == 1
    temp = LIBRARY.with_suffix('.spray.tmp')
    temp.write_bytes(out)
    temp.replace(LIBRARY)
    print('Installed', len(out), 'bytes')


if '--install' in sys.argv:
    install(Path(sys.argv[sys.argv.index('--install')+1]))
    sys.exit()

import bpy
import bmesh
from mathutils import Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.context.preferences.filepaths.save_version = 0
bm = bmesh.new()
materials = []
T = Matrix.Translation


def R(axis, angle):
    return Matrix.Rotation(math.radians(angle), 4, axis)


def material(name, color, rough, metal=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    shader = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    rgb = [((v / 255 + .055) / 1.055)**2.4 for v in bytes.fromhex(color)]
    mat.diffuse_color = (*rgb, 1)
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Roughness'].default_value = rough
    shader.inputs['Metallic'].default_value = metal
    materials.append(mat)
    return len(materials)-1


body = material('tint_mat_spray', '9b59d0', .31)
milk = material('Spray porcelain', 'f4fbff', .33)
slate = material('Spray rubber', '203552', .51)
aqua = material('Spray enamel', '03a7ae', .28)
steel = material('Spray alloy', '9cbad1', .31, .24)
gold = material('Spray signal', 'ffb243', .33)


def surface(vs, mat, smooth=True):
    face = bm.faces.new(vs)
    face.material_index = mat
    face.smooth = smooth


def spin(mat, profile, transform=Matrix.Identity(4), n=32, depth=1):
    """Closed turned section, optional oval cross-section. Profile is radius, height."""
    prev = None
    for radius, z in profile:
        ring = []
        for i in range(n):
            a = 2*math.pi*i/n
            ring.append(bm.verts.new(transform @ Vector((radius*math.cos(a), radius*math.sin(a)*depth, z))))
        if prev is None:
            surface(list(reversed(ring)), mat, False)
        else:
            for i in range(n):
                surface([prev[i-1], prev[i], ring[i], ring[i-1]], mat)
        prev = ring
    surface(prev, mat, False)


def slab(mat, contour, width, bevel, pose, steps=2):
    """Profile in the XZ plane. The thickness axis is Y."""
    part = bmesh.new()
    loops = [[part.verts.new((x, y, z)) for x, z in contour] for y in (-width/2, width/2)]
    for loop in loops:
        part.faces.new(loop)
    for i in range(len(contour)):
        part.faces.new([loops[0][i-1], loops[0][i], loops[1][i], loops[1][i-1]])
    bmesh.ops.recalc_face_normals(part, faces=list(part.faces))
    bmesh.ops.bevel(part, geom=list(part.edges), offset=bevel, segments=steps,
                    affect='EDGES', clamp_overlap=True)
    verts = {v:bm.verts.new(pose @ v.co) for v in part.verts}
    for face in part.faces:
        surface([verts[v] for v in face.verts], mat, face.calc_area() < bevel*bevel*3)
    part.free()


def block(mat, w, d, h, bevel, pose, steps=2):
    slab(mat, [(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)], d, bevel, pose, steps)


# Rounded shoulder, short inset waist and stacked shock-absorbing foot.
spin(body, [(.29,-.688),(.343,-.680),(.402,-.629),(.421,-.566),(.424,-.53),
            (.411,-.495),(.41,-.466),(.429,-.366),(.435,-.225),(.431,-.107),
            (.416,-.036),(.413,-.013),(.426,.014),(.425,.055),(.405,.111),
            (.365,.165),(.299,.212),(.219,.249),(.182,.277),(.171,.304),(.171,.365)],
     n=48,depth=.775)
spin(slate, [(.283,-.717),(.340,-.715),(.371,-.694),(.384,-.657),(.369,-.644)], depth=.775)
spin(steel, [(.369,-.664),(.393,-.653),(.404,-.630),(.397,-.622)], depth=.775)
spin(milk, [(.425,-.405),(.432,-.394),(.442,-.255),(.439,-.143),(.430,-.103),(.425,-.101)],
     depth=.775, n=48)
spin(aqua, [(.429,-.396),(.434,-.388),(.436,-.365),(.429,-.36)], depth=.775,n=48)
# Raised double-sided medallions, beveled medical inlay and side graduations.
cross = [(-.045,.119),(.045,.119),(.045,.045),(.119,.045),(.119,-.045),(.045,-.045),
         (.045,-.119),(-.045,-.119),(-.045,-.045),(-.119,-.045),(-.119,.045),(-.045,.045)]
for angle in (0,180):
    front = R('Z',angle) @ T((0,-.331,-.243))
    spin(slate, [(.167,-.048),(.191,-.02),(.19,.012),(.179,.023)], front @ R('X',90))
    spin(milk, [(.178,.014),(.179,.023),(.168,.036),(.155,.039)], front @ R('X',90))
    spin(aqua, [(.145,.032),(.147,.037),(.141,.045)], front @ R('X',90))
    slab(milk, cross, .023, .007, front @ T((0,-.052,0)))
    side = R('Z',angle+90) @ T((0,-.439,-.234))
    block(slate,.135,.043,.398,.021,side,3)
    for j in range(-2,3):
        block(gold if j == 2 else milk,.082 if j%2==0 else .049,.012,.019,.004,
              side @ T((0,-.024,j*.061)),1)

# Two-stage knurled cap and short piston.
spin(slate, [(.162,.283),(.208,.303),(.210,.34),(.198,.364)])
spin(aqua, [(.204,.314),(.216,.321),(.216,.34),(.206,.348)])
spin(milk, [(.193,.34),(.211,.354),(.211,.426),(.197,.445),(.148,.451)])
for i in range(24):
    block(steel,.019,.019,.065,.005,R('Z',15*i) @ T((0,-.208,.389)),1)
spin(slate, [(.139,.439),(.147,.446),(.146,.466),(.105,.477)])
spin(steel, [(.096,.457),(.105,.46),(.105,.547)])
# Shaped head and curved squeeze lever with an exposed hinge.
slab(milk,[(-.218,.54),(-.209,.656),(-.14,.704),(.093,.704),(.19,.681),
           (.324,.671),(.324,.556),(.132,.544),(.055,.507),(-.123,.507)],
     .233,.032,Matrix.Identity(4),4)
block(body,.275,.179,.055,.025,T((-.048,0,.693)),3)
slab(aqua,[(.156,.589),(.238,.582),(.266,.482),(.319,.409),(.387,.374),
           (.373,.33),(.297,.349),(.241,.392),(.192,.461)],.097,.016,Matrix.Identity(4),3)
for sign in (-1,1):
    axis = T((.183,sign*.113,.609)) @ R('X',-90*sign)
    spin(slate,[(.048,-.017),(.053,.005),(.045,.015)],axis,n=20)
    spin(gold,[(.033,.009),(.032,.016),(.026,.023)],axis,n=20)
tip = T((.289,0,.614)) @ R('Y',90)
spin(slate,[(.07,0),(.084,.019),(.084,.113),(.073,.126),(.043,.126),(.039,.09)],tip)
spin(aqua,[(.082,.041),(.089,.047),(.089,.080),(.081,.085)],tip)
spin(steel,[(.056,.123),(.058,.129),(.053,.136),(.031,.136),(.028,.115)],tip)
spin(slate,[(.03,.104),(.03,.119)],tip,n=16)

bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
assert all(e.is_manifold for e in bm.edges)
mesh = bpy.data.meshes.new('spray')
bm.to_mesh(mesh)
bm.free()
for mat in materials:
    mesh.materials.append(mat)
obj = bpy.data.objects.new('spray',mesh)
scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
obj.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.0025,
                         margin_method='FRACTION',scale_to_bounds=True)
bpy.ops.object.mode_set(mode='OBJECT')
print('Spray',len(mesh.vertices),'vertices',len(mesh.loop_triangles),'triangles')
scene.world = bpy.data.worlds.new('Studio')
scene.world.color = (.09,.13,.21)


def studio_object(name, data, pos):
    ob = bpy.data.objects.new(name, data)
    scene.collection.objects.link(ob)
    ob.location = pos
    ob.rotation_euler = (Vector((0,0,0))-ob.location).to_track_quat('-Z','Y').to_euler()
    return ob


for name, pos, power, size in [('Main',(-2,-3,3),210,2.2),('Fill',(3,-2,1),105,2.4),
                               ('Rim',(1,2,3),250,1.5)]:
    light = bpy.data.lights.new(name,'AREA')
    light.energy = power
    light.size = size
    studio_object(name,light,pos)
scene.camera = studio_object('Detail',bpy.data.cameras.new('Detail'),(1.32,-3.6,.79))
scene.camera.data.lens = 77
scene.render.engine = 'CYCLES'
scene.cycles.samples = 8
scene.cycles.use_denoising = True
scene.render.resolution_x = scene.render.resolution_y = 640
scene.render.resolution_percentage = 100
scene.render.filepath = str(ROOT/'art/spray.png')
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art/spray.blend'),compress=True)
bpy.ops.render.render(write_still=True)
