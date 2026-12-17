import bpy,os
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath('project/assets/aipro_3d/lets_go_picnicker.glb'))
o=next(o for o in bpy.context.scene.objects if 'shoes' in o.name and o.type=='MESH')
rig=bpy.data.objects['Armature']
data={}
for a in bpy.data.actions:
 rig.animation_data.action=a
 rig.animation_data.action_slot=a.slots[0]
 rows=[]
 for f in range(int(a.frame_range[0]),int(a.frame_range[1])+1):
  bpy.context.scene.frame_set(f)
  e=o.evaluated_get(bpy.context.evaluated_depsgraph_get())
  rows.append([list(e.matrix_world @ e.data.vertices[i].co) for i in (37,184,494,641)])
 data[a.name]=rows
import pathlib,json,math
for name,rows in data.items():
 print(name,[max(math.dist(p[i],p[i+1]) for p in rows) for i in (0,2)])
 assert max(math.dist(p[i],p[i+1]) for p in rows for i in (0,2)) < 1e-5
assert {'Idle','Ride','Run','Walk'} <= data.keys()
print('PASS picnicker shoes', sum(map(len,data.values())))
