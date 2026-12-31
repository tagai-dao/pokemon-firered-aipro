"""Blender background batch. Only writes review copies."""
import bpy, math, os, pathlib
base=pathlib.Path(__file__).resolve().parent
src=base.parents[1]/'project/assets/aipro_3d'
out=pathlib.Path(os.environ.get('ANIMATION_BAKE_OUT', base/'out'))
out.mkdir(parents=True, exist_ok=True)
for name,path,tracks in [
 ('Pikachu','lets_go_pikachu',[('Head',2,5,0),('LEar1',0,10,.6),('REar1',0,7,1),('Tail1',2,12,.9)]),
 ('Arcanine','kanto/59',[('Neck',0,4,0),('Head',2,5,.7),('Tail1',2,13,.5),('Tail2',2,9,1)]),
 ('Dragonite','dragonite_flight',[('Wing_L',1,24,0),('Wing_R',1,-24,0)])]:
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.ops.import_scene.gltf(filepath=str(src/(path+'.glb')))
 sc=bpy.context.scene
 sc.render.fps=30
 sc.frame_start=1
 sc.frame_end=61
 rig=next((o for o in sc.objects if o.type=='ARMATURE'),None)
 for key,axis,angle,delay in tracks:
  obj=rig.pose.bones[key] if rig else sc.objects[key]
  obj.rotation_mode='XYZ'
  rest=obj.rotation_euler[axis]
  for i in range(61):
   t=math.tau*i/60*(3 if not rig else 1)-delay
   obj.rotation_euler[axis]=rest+math.radians(angle)*(math.sin(t)+.16*math.sin(2*t))
   obj.keyframe_insert(data_path='rotation_euler',index=axis,frame=i+1)
 sc.frame_set(1)
 bpy.ops.wm.save_as_mainfile(filepath=str(out/(name+'.blend')))
 bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),export_animation_mode='SCENE',export_frame_range=True,export_force_sampling=True)
 print('BAKED',name)
