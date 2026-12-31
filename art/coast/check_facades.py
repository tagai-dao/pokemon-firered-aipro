"""Use Blender to check the four elevations and identify window/door registration points.
Blender -b --factory-startup -t 3 -P art/coast/check_facades.py -- path/to/mesh.glb
Outputs to the same folder; does not change the source file.
"""
import bpy
import sys
import math
from pathlib import Path
from mathutils import Vector
from collections import Counter

args=sys.argv[sys.argv.index('--')+1:]
source = Path(args[0])
turn = float(args[1]) if len(args)>1 else 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
model = next(ob for ob in bpy.context.scene.objects if ob.type=='MESH')
bpy.context.view_layer.objects.active=model
model.rotation_mode="XYZ"
model.rotation_euler.z+=math.radians(turn)
bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
V=Vector
verts=[v.co for v in model.data.vertices]
print("BOUNDS", list(model.dimensions))
for height in [.02,.08,.14,.22,.29,.37,.48]:
    band=[v for v in verts if abs(v.z-height)<.018]
    if band:
        print("ELEVATION",height,len(band),*[Counter(round(s,2) for s in k).most_common(4) for k in ([v.x for v in band],[v.y for v in band])])
s=bpy.context.scene
s.world = bpy.data.worlds.new('Daylight')
s.world.color = (.36,.43,.50)
s.render.engine='CYCLES'
s.cycles.samples=2
s.cycles.max_bounces=0
s.cycles.use_denoising=False
s.render.resolution_x=800
s.render.resolution_y=800
s.render.resolution_percentage=100
s.view_settings.view_transform='Standard'
s.render.image_settings.file_format='PNG'
light=bpy.data.lights.new('Sun',type='SUN')
light.energy=2.45
light.angle=.4
light_ob=bpy.data.objects.new('Light',light)
s.collection.objects.link(light_ob)
cam=bpy.data.cameras.new("Elevations")
cam.type='ORTHO'
cam.ortho_scale=1.08
cam.clip_start=.01
co=bpy.data.objects.new('Lens',cam)
s.collection.objects.link(co)
s.camera=co
center=V((0,0,model.dimensions.z*.5))
for name,offset in [('south',(0,-2,0)),('north',(0,2,0)),('west',(-2,0,0)),('east',(2,0,0)),('perspective',(.88,-2.,.52))]:
    if turn and name not in ("south","perspective"):
        continue
    co.location=center+V(offset)
    co.rotation_euler=(center-co.location).to_track_quat('-Z','Y').to_euler()
    light_ob.rotation_euler=(-V(offset)-V((-.55,0.,1.4))).to_track_quat('-Z','Y').to_euler()
    s.render.filepath=str(source.with_suffix(('.aligned.' if turn else '.')+name+'.png'))
    bpy.ops.render.render(write_still=True)
