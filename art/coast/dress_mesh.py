"""Convert textured Tripo meshes to self-contained studio props without changing UVs."""
from pathlib import Path
import bpy
import sys
import math

BASE=Path(__file__).resolve().parent
DEST=BASE.parents[1]/'project/assets/coast'
def finish(file,tag,dim,yaw):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.import_scene.gltf(filepath=file)
    body=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    bpy.context.view_layer.objects.active=body
    body.name=tag
    body.rotation_mode='XYZ'
    body.rotation_euler.z+=math.radians(yaw)
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    mat=body.data.materials[0]
    mat.name=tag+'_Material'
    for node in mat.node_tree.nodes:
        if node.type!='TEX_IMAGE': continue
        tex=node.image
        role='Colour' if tex.colorspace_settings.name=='sRGB' else ('Detail' if any(t.to_node.type=='NORMAL_MAP' for socket in node.outputs for t in socket.links) else 'Surface')
        tex.name=role
        limit=dim if role=='Colour' else (dim//2 if role=='Detail' else 512)
        if max(tex.size)>limit:tex.scale(limit,limit)
        tex.filepath_raw='//'+tex.name+'.jpg'
        tex.pack()
    print('COAST',tag,len(body.data.polygons),list(body.dimensions))
    bpy.ops.export_scene.gltf(filepath=str(DEST/(tag+'.glb')),export_format='GLB',export_image_format='JPEG',export_jpeg_quality=94,export_animations=False,use_selection=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BASE/(tag+'.blend')),compress=True)
if __name__=='__main__':
    file,tag,size,angle=sys.argv[sys.argv.index('--')+1:]
    finish(file,tag,int(size),float(angle))
