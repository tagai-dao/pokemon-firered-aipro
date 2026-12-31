"""Build playable facades from Tripo's own export, in metres, with an origin at each door.
Inputs are the unquantized glTFs produced by optimize.py. The raw high-poly
asset remains untouched. See README for the command lines.
"""
from pathlib import Path
import bpy
import bmesh
import sys
import json
import math
from mathutils import Vector

BASE = Path(__file__).resolve().parent
DEST = BASE.parents[1] / 'project/assets/coast'
# Model coordinates use X east, Y up, Z faces the street. All thresholds are
# recorded against the four orthographic renders from check_facades.py.
PLAN = {
    "apricot": {
        "turn":5.4, "scale":(5.67,6.52,3.37), "front":.333,
        "door":(-.093,.116,.015,.329), "footprint":(-.388,.411,.367),
        "glass":[(-.34,-.139,.101,.255),(.158,.364,.101,.254),(-.079,.103,.04,.311)],
        "lights":[(-.126,-.089,.231,.266),(.117,.154,.231,.266)],
    },
    "academy": {
        "scale":(7.585,9.23,11.24), "front":.309, "door":(-.141,.134,.005,.242),
        "footprint":(-.422,.397,.341),
        "glass":[(-.374,-.188,.079,.242),(.181,.358,.077,.241),(-.352,.359,.364,.477),(-.133,.129,.107,.231)],
        "lights":[(-.214,-.184,.379,.418),(.181,.20,.392,.42)],
    },
    "arena": {
        "scale":(6.78,9.16,4.245), "front":.410, "door":(-.127,.115,.012,.266),
        "footprint":(-.417,.409,.416),
        "glass":[(-.139,.125,.28,.319),(-.172,.181,.527,.573),
                 (-.354,-.206,.125,.251),(.197,.341,.125,.244)],
        "lights":[],
    },
    "museum": {
        "scale":(12.66,15.45,12.12), "front":.285, "door":(-.073,.075,.004,.151),
        "footprint":(-.434,.434,.320),
        "glass":[(-.366,-.233,.013,.365),(-.159,.153,.166,.338),(.226,.363,.01,.363),(-.175,.17,.534,.558)],
        "lights":[],
    },
    "teahouse": {
        "scale": (5.32,6.61,4.18), "front":.337, "door":(-.35,-.13,.024,.344),
        "footprint":(-.39,.39,.356),
        "glass":[(-.344,-.141,.158,.334),(-.075,.352,.115,.274)],
        "lights":[(-.427,-.371,.3,.36)],
    },
    "clinic": {
        "scale": (5.52,7.03,4.32), "front":.386, "door":(-.127,.127,.021,.306),
        "footprint":(-.393,.393,.415),
        "glass":[(-.351,-.181,.098,.326),(.181,.351,.098,.326),
                 (-.115,.115,.039,.295),(-.167,.167,.659,.694)],
        "lights":[(-.298,-.234,.239,.30),(.235,.298,.239,.30)],
    },
    "observatory": {
        "turn":-90, "scale":(12.15,12.55,5.40), "front":.363,
        "door":(-.065,.098,.035,.198), "footprint":(-.275,.28,.462),
        "glass":[(-.236,-.129,.105,.215),(.166,.255,.105,.215),(-.264,.268,.284,.589)],
        "lights":[],
    },
    "qing": {
        "scale": (7.45,7.22,7.02), "front":.379, "door":(-.237,-.119,.036,.317),
        "footprint":(-.35,.341,.39),
        "glass":[(-.066,.304,.09,.302),(-.058,.300,.505,.646),
            (-.272,-.137,.562,.591),(-.222,-.138,.217,.31)],
        "lights":[(-.298,-.275,.242,.286)],
    },
    "song": {
        "scale": (7.14,9.65,7.04), "front":.281, "door":(-.2,.004,.026,.218),
        "footprint":(-.419,.443,.292),
        "glass": [(.078,.328,.062,.226)],
        "lights":[(-.259,-.236,.17,.21),(.046,.063,.17,.209)],
    },
}
def point(co):
    x,y,z=co
    return (x,z,-y)

def clip_portal(ob, spec):
    # Plane cuts interpolate the existing UV and normals before we extract
    # the two sliding leaves. No model or source textures leave this machine.
    bm=bmesh.new()
    bm.from_mesh(ob.data)
    x0,x1,y0,y1=spec['door']
    center=(x0+x1)*.5
    front=spec['front']
    planes=[(0,x0),(0,center),(0,x1),(2,y0),(2,y1)]
    for axis,position in planes:
        plane=Vector((0.,0.,0.))
        plane[axis]=position
        normal=Vector((0.,0.,0.))
        normal[axis]=1.
        edges=[e for e in bm.edges if min(v.co.y for v in e.verts)<-front+.065
            and min(v.co[axis] for v in e.verts)<position<max(v.co[axis] for v in e.verts)]
        faces={f for e in edges for f in e.link_faces}
        bmesh.ops.bisect_plane(bm, geom=list(faces)+edges, plane_co=plane, plane_no=normal, dist=1e-7)
    for f in bm.faces:
        x,y,z=point(f.calc_center_median())
        if (x0<x<x1 and y0<y<y1 and z>front-.048):
            f.material_index=1 if x<center else 2
    bmesh.ops.triangulate(bm,faces=[f for f in bm.faces if len(f.verts)>3])
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()

def split(ob, spec):
    src=ob.data.materials[0]
    for name in ['ScreenWest','ScreenEast']:
        mat=src.copy()
        mat.name=name
        ob.data.materials.append(mat)
    clip_portal(ob,spec)
    bpy.context.view_layer.objects.active=ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    return {m.data.materials[0].name:m for m in bpy.context.scene.objects if m.type=="MESH"}

def setup(source):
    name=source.stem
    spec=PLAN[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.import_scene.gltf(filepath=str(source))
    body=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    bpy.context.view_layer.objects.active=body
    body.rotation_mode="XYZ"
    body.rotation_euler.z+=math.radians(spec.get("turn",0))
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    mat=body.data.materials[0]
    mat.name="Court"
    for node in mat.node_tree.nodes:
        if node.type!='TEX_IMAGE':
            continue
        tex=node.image
        role='Paint' if tex.colorspace_settings.name=="sRGB" else ("Relief" if any(t.to_node.type=='NORMAL_MAP' for sock in node.outputs for t in sock.links) else "Surface")
        tex.name=name+"_"+role
        limit={'Paint':2048,'Relief':2048,'Surface':1024}[role]
        if max(tex.size)>limit:
            tex.scale(limit,limit)
        print("COAST map", tex.name, tex.colorspace_settings.name, list(tex.size))
        tex.filepath_raw="//"+tex.name+".jpg"
        tex.pack()
    meshes=split(body,spec)
    x0,x1,y0,y1=spec['door']
    cx=(x0+x1)*.5
    sx,sy,sz=spec['scale']
    f=spec['front']
    def px(x):return (x-cx)*sx
    def py(y):return y*sy-.024
    def pz(z):return (z-f)*sz
    for label,o in meshes.items():
        o.name=label
        o.data.name=name+'_'+label
        o.data.materials[0]=mat
        for v in o.data.vertices:
            x,y,z=point(v.co)
            v.co=(px(x),-pz(z),py(y))
        o.data.update()
        o.data.calc_loop_triangles()
        print('COAST',label,len(o.data.loop_triangles),list(o.dimensions))
    assert len(meshes)==3 and all(len(ob.data.polygons)>8 for ob in meshes.values())
    west,east,rear=spec['footprint']
    def to_meters(r):
        left,right,low,hi=r
        return [round(v,4) for v in (px(left),px(right),py(low),py(hi))]
    data={
        'opening':to_meters(spec['door']),
        'footprint':[round(x,4) for x in (px(west),px(east),pz(-rear))],
        'glass':[to_meters(w) for w in spec.get('glass',())],
        'lights':[to_meters(w) for w in spec.get('lights',())],
        'triangles':sum(len(o.data.loop_triangles) for o in meshes.values()),
    }
    (DEST/(name+'.json')).write_text(json.dumps(data,indent=2)+'\n')
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=str(DEST/(name+'.glb')),export_format='GLB',export_image_format='JPEG',export_jpeg_quality=94,export_yup=True,export_animations=False,export_extras=False,use_selection=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BASE/(name+'.blend')),compress=True)
    print("COAST Output",name,data)
if __name__=='__main__':
    for file in sys.argv[sys.argv.index('--')+1:]:
        setup(Path(file))
