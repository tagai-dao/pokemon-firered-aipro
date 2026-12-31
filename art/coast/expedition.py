"""Field accessories for the local trainer rigs. Blender -b -P art/coast/expedition.py
All source arms are selected by skin weight from the project's actual trainers.
After export the archive stores the cropped hand poses and their mechanical dial together.
"""
import bpy
import bmesh
import sys
import json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_coast import (ROOT, SOURCE, OUT, V, UP, SIDE, FRONT, Part, export,
                         lit, color, rotation, INVENTORY, tau, sin, cos, pi)

bpy.context.preferences.filepaths.save_version=0
STEEL = '253741'
STRAP = '0C4A4B'
JADE = '187976'
LACQUER = '11373F'
OLIVE = '326053'
HIDE = '965332'
GOLD = 'DCAB61'
BRASS = 'A96B34'
CHROME = 'D4D7BF'
SILK = 'F8EBC4'
LEMON = 'FFD377'
GLASS = '0E2F38'
NEON = '69F8DF'
SEAFOAM = '2DC9BD'

def round_case():
    p=Part('Enamel','copper')
    dial=Part('Phosphor','glazing')
    # Band axis is X, parallel to the forearm. Buckle underneath, stem to right.
    for x0,x1,r,c in [(-.030,.03,.038,STRAP),(-.026,.026,.0388,JADE),
            (-.032,-.028,.0396,LACQUER),(.028,.032,.0396,LACQUER),
            (-.024,-.023,.0392,CHROME),(.023,.024,.0392,CHROME)]:
        p.tube(SIDE*x0,SIDE*x1,r,r,c,36)
    for i in range(22):
        d=V((0,cos(i*tau/22),sin(i*tau/22)))
        for side in [-1,1]:
            a=.0195*side
            b=d.cross(SIDE)*.0031
            c=SIDE*a+d*.0388
            p.tube(c-b,c+b,.00058,.00058,'C7BA8D',4)
    for i in [-1,1]:
        for j in [-1,1]:
            p.box((i*.019,.032,j*.026),(.012,.017,.018),BRASS,rotation(SIDE,23*j))
            p.tube((i*.019,.037,j*.032),(i*.019,.041,j*.032),.002,.002,CHROME,10)
    p.box((0,-.038,0),(.039,.007,.031),STEEL)
    for j in [-1,1]:
        p.box((.021*j,-.04,0),(.004,.004,.034),CHROME)
    for y,h,r0,r1,c in [
        (.035,.006,.032,.038,LACQUER),(.041,.003,.038,.039,BRASS),
        (.044,.005,.039,.0385,GOLD),(.049,.003,.039,.039,STEEL),
        (.052,.003,.039,.036,GOLD),(.055,.001,.0356,.0355,LACQUER),
        (.056,.001,.03,.03,JADE),(.057,.001,.0288,.0289,GLASS)]:
        p.tube(UP*y,UP*(y+h),r0,r1,c,56)
    p.tube((.035,.046,0),(.041,.046,0),.005,.005,STEEL,12)
    p.tube((.041,.046,0),(.045,.046,0),.006,.006,GOLD,14)
    for i in range(48):
        a=tau*i/48.
        d=V((sin(a),0,-cos(a)))
        c=UP*.05668 + d*.03285
        p.box(c,(.0011 if i%4==0 else .00054,.0009,.004 if i%4==0 else .002),SILK if not i%4 else BRASS,rotation(UP,-i*7.5))
    for i in range(48):
        if i%12<2:continue
        a=tau*i/48.
        d=V((sin(a),0,-cos(a)))
        dial.box(UP*.058+d*.025,(.00355,.001,.0014),NEON if i<31 else JADE,rotation(UP,-i*7.5))
    # A north star divided into warm and cool facets, repeated on the saddle bag.
    for j in [0,1,2,3]:
        a=tau*j/4.
        d=V((sin(a),0,-cos(a)))
        e=d.cross(UP)
        c=UP*.0584
        tip=c+d*(.020 if j%2==0 else .014)
        for i in [-1,1]:
            dial.prism([c,c+.005*d+e*i*.005,tip],(0,.0006,0),
                (NEON if i==-1 else SEAFOAM) if j else (LEMON if i==-1 else GOLD))
    p.tube(UP*.05855,UP*.060,.0042,.0036,GOLD,16)
    dial.tube(UP*.05997,UP*.0605,.00255,.0025,NEON,16)
    export("tidewatch",[p,dial],(0,0,0))

def hiking_kit():
    p=Part("Oilcloth","joinery",.0012)
    # Compact rolled oilcloth, two harnesses and small field thermos.
    for x0,x1,r,c in [(-.139,.139,.041,JADE),(-.141,-.139,.04,LACQUER),(.139,.141,.04,LACQUER),
                      (-.143,-.14,.031,STRAP),(.14,.143,.031,STRAP),(-.144,-.143,.02,JADE),(.143,.144,.02,JADE)]:
        p.tube((x0,0,0),(x1,0,0),r,r,c,18)
    for s in [-1,1]:
        x=.093*s
        p.tube((x-.009,0,0),(x+.009,0,0),.043,.043,HIDE,18)
        p.box((x,-.032,-.032),(.018,.066,.009),HIDE,rotation(SIDE,10))
        p.box((x,-.015,-.044),(.023,.026,.005),GOLD)
        p.box((x,-.015,-.048),(.014,.018,.004),HIDE)
        for j in [-1,1]:
            p.tube((x+j*.008,0,0),(x+j*.008+.001,0,0),.0435,.0435,'EBCA84',18)
    export("bedroll",[p],(0,.35,0))
    p=Part("Flask","brass")
    for lo,hi,r,s,c in [(-.065,.04,.029,.029,OLIVE),(.04,.052,.029,.018,JADE),(.052,.061,.018,.018,STEEL),
            (.06,.076,.023,.023,GOLD),(-.065,-.056,.03,.03,STEEL),(-.038,-.022,.031,.031,HIDE),(.025,.032,.03,.03,HIDE)]:
        p.tube((0,lo,0),(0,hi,0),r,s,c,14)
    p.tube((0,-.002,-.025),(0,-.002,-.03),.012,.012,SILK,14)
    p.tube((0,-.002,-.03),(0,-.002,-.032),.006,.006,JADE,12)
    export("canteen",[p],(.2,.37,0))

def arm(skin,j):
    source=ROOT/'project/assets/aipro_3d'/('lets_go_'+skin+'.glb')
    if not source.exists():return
    before=set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(source),import_pack_images=True)
    new=set(bpy.context.scene.objects)-before
    rig=next(ob for ob in new if ob.type=='ARMATURE')
    def pt(bone):return rig.matrix_world @ rig.data.bones[bone].head_local
    wrist=pt('LHand')
    elbow=pt('LForeArm')
    x=(wrist-elbow).normalized()
    z=(pt('LFingerB1')-pt('LFingerE1')).normalized()
    y=z.cross(x).normalized()
    z=x.cross(y)
    c=wrist-x*.038
    limb=[]
    for ob in new:
        if ob.type!='MESH':continue
        groups={g.index for g in ob.vertex_groups if g.name.startswith(('LHand','LFinger','LForeArm'))}
        if not groups:continue
        pick={v.index for v in ob.data.vertices if sum(m.weight for m in v.groups if m.group in groups)>.50}
        if len(pick)<10:continue
        mesh=ob.data.copy()
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index not in pick],context='VERTS')
        for v in bm.verts:
            off=ob.matrix_world @ v.co-c
            v.co=(x.dot(off),-z.dot(off),y.dot(off))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        if not mesh.polygons: continue
        obj=bpy.data.objects.new("Palm_"+skin,mesh)
        bpy.context.collection.objects.link(obj)
        limb.append(obj)
        print('COAST arm',skin,len(mesh.polygons),[m.name for m in mesh.materials],list(obj.dimensions),flush=True)
    for obj in new:bpy.data.objects.remove(obj,do_unlink=True)
    assert limb,skin
    bpy.ops.object.select_all(action='DESELECT')
    for ob in limb:ob.select_set(True)
    bpy.context.view_layer.objects.active=limb[0]
    bpy.ops.export_scene.gltf(filepath=str(OUT/('sleeve_'+skin+'.glb')),use_selection=True,export_format='GLB',export_animations=False,export_skins=False,export_morph=False)
    for ob in limb:ob.location=(0,j*.22,0)

round_case()
hiking_kit()
for i,skin in enumerate(['red','green','chase','elaine']):arm(skin,i)
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'expedition.blend'),compress=True)
(SOURCE/'expedition.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')
