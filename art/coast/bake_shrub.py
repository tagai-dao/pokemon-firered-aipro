"""Reproject the Tripo colour map onto a smaller continuous hydrangea mesh.
Usage: Blender -b -t 3 -P art/coast/bake_shrub.py -- source.glb reduced.glb
"""
from pathlib import Path
import bpy
import bmesh
import math
import sys

BASE=Path(__file__).resolve().parent
DEST=BASE.parents[1]/'project/assets/coast'
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=1
scene.cycles.max_bounces=0
scene.cycles.use_denoising=False

def select_one(ob):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active=ob
    ob.select_set(True)

def fetch(path):
    bpy.ops.import_scene.gltf(filepath=path)
    ob=next(o for o in bpy.context.selected_objects if o.type=='MESH')
    select_one(ob)
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    return ob

source=fetch(sys.argv[-2])
source.name='SourceBloom'
target=fetch(sys.argv[-1])
target.name='Hydrangea'
mesh=target.data
bm=bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00002)
bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.00001)
bm.to_mesh(mesh)
bm.free()
for layer in list(mesh.uv_layers):
    mesh.uv_layers.remove(layer)
mesh.uv_layers.new(name='Chroma')
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(67),island_margin=.0027,area_weight=.28,correct_aspect=True,scale_to_bounds=True)
bpy.ops.object.mode_set(mode='OBJECT')
mesh.update()
baked=bpy.data.images.new('Cotyledon',width=1024,height=1024,alpha=False)
mat=bpy.data.materials.new('Reprojected')
mat.use_nodes=True
tree=mat.node_tree
receiver=tree.nodes.new('ShaderNodeTexImage')
receiver.image=baked
receiver.location=(-370,40)
tree.nodes.active=receiver
mesh.materials.clear()
mesh.materials.append(mat)
source.select_set(True)
print('COAST bake',len(mesh.polygons),flush=True)
bpy.ops.object.bake(type='DIFFUSE',pass_filter={'COLOR'},use_selected_to_active=True,
    max_ray_distance=.033,cage_extrusion=.011,margin=4,margin_type='EXTEND')
bsdf=tree.nodes.get('Principled BSDF')
tree.links.new(receiver.outputs[0],bsdf.inputs['Base Color'])
bsdf.inputs['Roughness'].default_value=.8
baked.pack()
select_one(target)
bpy.ops.export_scene.gltf(filepath=str(DEST/'ajisai.glb'),export_format='GLB',export_image_format='JPEG',export_jpeg_quality=95,export_animations=False,use_selection=True)
source.hide_render=True
source.hide_set(True)
bpy.ops.wm.save_as_mainfile(filepath=str(BASE/'ajisai.blend'),compress=True)
print('COAST OK',len(mesh.vertices),len(mesh.polygons))
