"""Build the coastal town kit. Run Blender -b --factory-startup -t 3 -P art/coast/build_coast.py.
The little modelling functions use game coordinates in metres, Y up, +Z toward the street.
All wood, enamel and stone are painted into vertex colors. Glass has its own surface.
"""
from __future__ import annotations
import json
import math
import random
from math import cos, sin, pi, tau, sqrt
from pathlib import Path
import bpy
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'art/coast'
OUT = ROOT / 'project/assets/coast'
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
V = Vector
UP, SIDE, FRONT = V((0, 1, 0)), V((1, 0, 0)), V((0, 0, 1))
SWATCHES = {}
MATERIALS = {}
INVENTORY = {}

def color(value):
    if not isinstance(value, str):
        return value
    if value not in SWATCHES:
        values = [int(value[i:i+2], 16) / 255 for i in (0, 2, 4)]
        SWATCHES[value] = tuple(x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in values)
    return SWATCHES[value]

def lit(value, gain):
    return tuple(min(1., c * gain) for c in color(value))

def material(name):
    if name not in MATERIALS:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nt = mat.node_tree
        shader = nt.nodes.get('Principled BSDF')
        shader.inputs['Roughness'].default_value = {'brass':.38, 'glazing':.18, 'copper':.45}.get(name,.85)
        shader.inputs['Metallic'].default_value = {'brass':.56, 'glazing':.15, 'copper':.24}.get(name,0.)
        vc = nt.nodes.new('ShaderNodeVertexColor')
        vc.layer_name = 'Col'
        vc.location = (-460, 200)
        nt.links.new(vc.outputs[0],shader.inputs['Base Color'])
        MATERIALS[name] = mat
    return MATERIALS[name]

class Part:
    def __init__(self, name, mat='paint', bevel=0):
        self.name = name
        self.mat = mat
        self.vertices = []
        self.colors = []
        self.faces = []
        self.bevel = bevel
        self.smooth = set()
        self.uv = {}

    def point(self, pt, col):
        x,y,z = pt
        self.vertices.append((x,-z,y))
        self.colors.append((*color(col),1.))
        return len(self.vertices)-1

    def face(self, points, smooth=False, outward=None):
        if smooth:
            self.smooth.add(len(self.faces))
        if outward is not None:
            a,b,c = (V(self.vertices[i]) for i in points[:3])
            x,y,z = outward
            if (b-a).cross(c-a).dot(V((x,-z,y))) < 0:
                points = list(reversed(points))
        self.faces.append(points)

    def box(self, center, size, col, rot=None):
        center = V(center)
        m = rot if rot is not None else Matrix.Identity(3)
        pts = []
        for i in range(8):
            pt = V([(.5 if i & (1<<k) else -.5)*size[k] for k in range(3)])
            pts.append(self.point(center + m @ pt, lit(col,1.0 if i&2 else .85)))
        for idx in [(0,4,6,2),(1,3,7,5),(0,1,5,4),(2,6,7,3),(0,2,3,1),(4,5,7,6)]:
            self.face([pts[i] for i in idx])

    def beam(self, a, b, w, col, depth=None):
        a,b = V(a),V(b)
        d = (b-a).normalized()
        axis = FRONT if abs(d.z) < .999 else SIDE
        x = d.cross(axis).normalized()
        z = x.cross(d)
        self.box((a+b)*.5,(w,(b-a).length,depth or w),col,Matrix([x,d,z]).transposed())

    def tube(self,a,b,r0,r1,col,n=10,closed=True,smooth=True):
        a,b = V(a),V(b)
        d = (b-a).normalized()
        x = d.cross(FRONT if abs(d.z)<.96 else UP).normalized()
        z = d.cross(x)
        caps = []
        for pos,r in ((a,r0),(b,r1)):
            ring = []
            for i in range(n):
                v = x*cos(i*tau/n)+z*sin(i*tau/n)
                ring.append(self.point(pos+v*max(.0001,r), lit(col,.90 + .10*sin(i*tau/n+.3))))
            caps.append(ring)
        for i in range(n):
            self.face([caps[0][i-1],caps[0][i],caps[1][i],caps[1][i-1]],smooth)
        if closed:
            self.face(caps[0][::-1])
            self.face(caps[1])

    def bulb(self,center,rad,col,segments=8,rows=4,rough=0.,seed=0,shade=.30,smooth=True):
        c=V(center)
        rng=random.Random(seed)
        rings=[]
        for j in range(rows+1):
            theta = pi*j/rows
            h = -cos(theta)
            row=[]
            for k in range(1 if j in (0,rows) else segments):
                a = tau*(k+0.24*(j%2))/segments
                v = V((cos(a)*sin(theta)*rad[0], h*rad[1],sin(a)*sin(theta)*rad[2]))
                p = c + v * (1.0 + rng.uniform(-rough,rough))
                row.append(self.point(p,lit(col, (1+shade*h)*rng.uniform(1.-rough*.6,1.+rough*.6))))
            rings.append(row)
        for a,b in zip(rings,rings[1:]):
            for k in range(segments):
                if len(a)==1:ids=[a[0],b[k-1],b[k]]
                elif len(b)==1:ids=[a[k-1],b[0],a[k]]
                else:ids=[a[k-1],b[k-1],b[k],a[k]]
                self.face(ids,smooth)

    def prism(self,points,axis,col):
        # A convex polygon extruded along an arbitrary vector.
        axis = V(axis)
        mid = sum((V(p) for p in points), V())/len(points)
        rings = [[self.point(V(p)+axis*t,col) for p in points] for t in [0,1]]
        self.face(rings[0],outward=-axis)
        self.face(rings[1],outward=axis)
        for i in range(len(points)):
            self.face([rings[0][i-1],rings[0][i],rings[1][i],rings[1][i-1]],outward=(V(points[i])+V(points[i-1]))*.5-mid)

    def ring(self,c,r,w,depth,col,n=32,vertical=True):
        c=V(c)
        a,b = (SIDE,UP) if vertical else (SIDE,FRONT)
        normal=a.cross(b)
        for i in range(n):
            t=tau*i/n
            radial=cos(t)*a+sin(t)*b
            tangent=-sin(t)*a+cos(t)*b
            self.box(c+radial*r,(w,2*(r+w*.4)*math.tan(pi/n),depth),col,Matrix((radial,tangent,normal)).transposed())

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.vertices,[],self.faces)
        me.update()
        vcol = me.color_attributes.new(name='Col',type='FLOAT_COLOR',domain='POINT')
        vcol.data.foreach_set('color',[q for v in self.colors for q in v])
        me.color_attributes.active_color = vcol
        if self.uv:
            layer=me.uv_layers.new(name='UVMap')
            for loop in me.loops:
                layer.data[loop.index].uv = self.uv.get(loop.vertex_index,(0,0))
        me.materials.append(material(self.mat))
        for idx in self.smooth:
            me.polygons[idx].use_smooth=True
        ob=bpy.data.objects.new(self.name,me)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.objects.active=ob
        if self.bevel:
            bevel=ob.modifiers.new('Eased corners','BEVEL')
            bevel.width=self.bevel
            bevel.segments=1
            bevel.limit_method='ANGLE'
            bevel.angle_limit=math.radians(32)
            bevel.harden_normals=True
            bpy.ops.object.modifier_apply(modifier=bevel.name)
            wn=ob.modifiers.new('Face weighted normals','WEIGHTED_NORMAL')
            wn.keep_sharp=True
            bpy.ops.object.modifier_apply(modifier=wn.name)
        return ob

def export(name, parts, location=(0,0,0)):
    bpy.ops.object.select_all(action='DESELECT')
    obs=[]
    for p in parts:
        if not p.vertices:continue
        ob=p.finish()
        ob.select_set(True)
        obs.append(ob)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_vertex_color='MATERIAL',export_animations=False,export_cameras=False,export_lights=False,export_extras=False)
    for ob in obs:
        ob.data.calc_loop_triangles()
        ob.location = location
    INVENTORY[name]={'parts':len(obs),'triangles':sum(len(o.data.loop_triangles) for o in obs),'bytes':(OUT/(name+'.glb')).stat().st_size}
    print("COAST",name,INVENTORY[name],flush=True)

def rotation(axis,degrees):
    return Matrix.Rotation(math.radians(degrees),3,axis)

def conifer(tier, kind):
    rng=random.Random(71)
    p=Part(kind+'_'+str(tier),'woodland')
    bark = '835437' if kind=='elm' else '704837'
    n=[9,6,5][tier]
    p.tube((0,-.046,0),(-.018,.24,.01),.075,.042,bark,n)
    p.tube((-.018,.23,.01),(.018,.57,-.017),.043,.024,bark,n)
    if tier==0:
        for i in range(6):
            a=tau*i/6
            p.tube((-.008,.135,0),(.139*cos(a),-.008,.139*sin(a)),.036,.012,lit(bark,.84),5)
    if kind=='fir':
        for j in range(5 if tier<2 else 3):
            f=j/(4 if tier<2 else 2)
            h=.315+f*.49
            r=.30-.17*f
            c=lit('2D8362',.63+.49*f)
            p.tube((0,h,0),(0,h+.24,0),r,.013,c, [11,7,6][tier],smooth=False)
            if tier==2:continue
            for i in range([8,5][tier]):
                a=i*tau/([8,5][tier])+j*1.63
                at=V((cos(a)*r*.85,h+rng.uniform(-.056,.012),sin(a)*r*.85))
                p.tube(at,at*.32+UP*(.68*at.y+.18),r*.30,.024,lit(c,rng.uniform(1.,1.5)),[6,4][tier],smooth=False)
    export(kind+'_'+str(tier),[p],(tier*1.25,-6 if kind=='elm' else -7,0))

def limb(p, path, sides, shade, seed):
    # Sweep continuous, tapered rings along the centreline. Irregular radii
    # keep the trunk fluted at ground level and soften toward the branch tips.
    rng=random.Random(seed)
    prev=[]
    tangent=SIDE
    for i,(c,rad) in enumerate(path):
        before=V(path[max(i-1,0)][0])
        after=V(path[min(i+1,len(path)-1)][0])
        direction=(after-before).normalized()
        tangent=direction.cross(tangent).cross(direction).normalized()
        if tangent.length < .02: tangent=direction.cross(FRONT).normalized()
        other=direction.cross(tangent).normalized()
        ring=[]
        for k in range(sides):
            a=tau*k/sides + .09*i
            rv=rad*(1+.10*sin(5*a+.71*seed)+rng.uniform(-.047,.047))
            at=V(c)+(tangent*cos(a)+other*sin(a))*rv
            ring.append(p.point(at,lit(shade,(.90+.11*cos(5*a)+.05*sin(a))*(.65+.35*min(1.,i*.90)))))
        if prev:
            for j in range(sides):
                p.face([prev[j-1],prev[j],ring[j],ring[j-1]],True)
        prev=ring

def leaf_spray(p, start, axis, lateral, size, col, bend, detailed):
    # A curved spray fans away from the branch. UV 0,0 is at the petiole.
    base=V(start)
    dir=axis.normalized()
    across=dir.cross(lateral).cross(dir).normalized()
    normal=across.cross(dir)
    ix=[]
    count=2 if detailed else 1
    for i in range(count+1):
        row=[]
        v=i/count
        for j in range(count+1):
            u=j/count
            pt=base+size*(dir*v + across*((u-.5)*1.14) + UP*(bend*v*v) + normal*((1.-(u*2.-1.)**2)*.10+v*(1.-v)*.20))
            k=p.point(pt,lit(col,.61+v*.57))
            p.uv[k]=(u,v)
            row.append(k)
        ix.append(row)
        if i:
            for j in range(count):
                p.face([ix[i-1][j],ix[i-1][j+1],row[j+1],row[j]],True)

def broadleaf(tier,kind):
    p=Part(kind+'_'+str(tier),'woodland')
    n=[13,7,5][tier]
    bark='92765B'
    core=[((0,-.028,0),.088),((-.003,.025,.006),.063),((-.015,.109,.009),.045),
          ((-.025,.202,.014),.039),((-.014,.29,.002),.033),((.016,.391,-.01),.028),
          ((.055,.486,-.024),.021),((.042,.59,-.046),.014),((.008,.82,.012),.003)]
    if tier==1: core=core[::2]
    if tier==2: core=core[::4]
    limb(p,core,n,bark,123)
    if tier==0:
        for j in range(8):
            a=j*2.39996
            d=V((sin(a),0,cos(a)))
            limb(p,[(V((-.016,.108,.009))+d*.022,.018),(d*.056+UP*.022,.025),
                    (d*(.084+sin(j)*.015)+UP*.007,.014),(d*.148-UP*.012,.005)],5,bark,31+j)
    rng=random.Random(120)
    for i in range(9):
        a=i*2.39996323
        h=.526+i*.041+rng.uniform(-.027,.027)
        d=.269-i*.013+rng.uniform(-.019,.023)
        if i==8:d=.015
        radial=V((cos(a),0,sin(a)))
        lateral=V((-sin(a),0,cos(a)))
        center=radial*d+UP*h
        if tier==2:
            # Retain the cutout silhouette at the skyline without a solid diamond hull.
            for j in range(5):
                phi=a+tau*j/5
                ax=V((cos(phi),[-.23,.86,.12,1.42,.57][j],sin(phi))).normalized()
                lat=V((-sin(phi),.55*sin(j*7.3),cos(phi)))
                leaf_spray(p,center-ax*.138,ax,lat,.382,lit('74AD3C',.74+i*.055),-.036,False)
            continue
        start=V((-.018,.244,.006)) if i<3 else V((.023,.399,-.014))
        elbow=radial*(.134 if i<6 else .079)+UP*(h-.148)+lateral*.037
        tip=center-UP*.024
        joints=[(start,.026 if i<4 else .02),(start.lerp(elbow,.54)-UP*.012,.019),(elbow,.013),
                (elbow.lerp(tip,.73)-lateral*.034,.008),(tip,.004)]
        limb(p,joints if not tier else joints[::2],6 if not tier else 4,lit(bark,.95),i)
        if tier==0:
            for side in [-1,1]:
                fork=elbow+radial*.084+lateral*(side*.090)+UP*.092
                limb(p,[(elbow,.011),(fork-lateral*.028*side,.006),(fork+UP*.033,.003)],4,bark,12+i)
        # Cutout lobes are spread in three axes. No face follows the camera.
        for j in range(8 if not tier else 5):
            rng2=random.Random(i*75+j+32)
            phi=j*2.39996 + i*.93
            ax=V((cos(phi),[.65,-.14,.51,.91,.24,-.28,.04,1.64][j],sin(phi))).normalized()
            lat=V((-sin(phi),rng2.uniform(-.87,.92),cos(phi)))
            length=rng2.uniform(.20,.271)*(.87 if i>=7 else 1.)
            col=lit(['58A03A','599435','639936','759F34','80B344','8DB837','9CC249','A7C749','B5CF44'][i],rng2.uniform(.88,1.19))
            base=center-ax*.056+UP*rng2.uniform(-.054,.032)
            leaf_spray(p,base,ax,lat,length*(1.12 if tier else 1.),col,rng2.uniform(-.25,.045),tier==0)
        leaf_spray(p,center-UP*.115,UP,lateral,.246,'81B944',-.02,False)
    export(kind+'_'+str(tier),[p],(tier*1.25,-6,0))


def build():
    for kind in ('elm','fir'):
        for level in range(3):
            (broadleaf if kind=='elm' else conifer)(level,kind)
    buildings()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'coast.blend'),compress=True)
    (SOURCE/'kit.json').write_text(json.dumps(INVENTORY,indent=2)+'\n')

def buildings():
    pass

if __name__=='__main__':
    build()
