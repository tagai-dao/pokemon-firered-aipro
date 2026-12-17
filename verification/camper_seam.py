import bpy,os
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath('project/assets/aipro_3d/lets_go_camper.glb'))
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
  rows.append([list(e.matrix_world @ e.data.vertices[i].co) for i in (494,643)])
 data[a.name]=rows
 print(a.name,len(rows),max(sum((x-y)**2 for x,y in zip(*p))**.5 for p in rows))
assert {'Idle','Run','Walk','Ride'} <= data.keys()
from math import dist
for name,rows in data.items():
 assert max(dist(*pair) for pair in rows)<1e-5, name
print("PASS camper right shoe",sum(map(len,data.values())),"frames")
