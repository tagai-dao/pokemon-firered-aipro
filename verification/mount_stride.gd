# godot --headless --fixed-fps 30 --path project --script ../verification/mount_stride.gd
extends SceneTree

var body := CharacterBody3D.new()
var mount
var frame := 0
var slips := []
var lowest := 1.0

func _initialize():
	call_deferred("start")

func start():
	mount = load("res://scripts/mount_rig.gd").new()
	root.add_child(body)
	mount.setup("Arcanine")
	body.add_child(mount)

func _process(dt):
	if not mount or not mount.is_inside_tree(): return false
	body.position = Vector3.RIGHT * (frame / 30.0) * 8.5
	mount.tick(dt, Vector3.RIGHT, true)
	frame += 1
	if frame > 12:
		var rig = mount._model_visual._motion
		soles(rig, rig._skeleton)
	if frame == 150:
		slips.sort()
		var ok = slips.size() >= 60 and slips.back() < 0.006 and slips[slips.size()/2] < 0.003 and lowest > -0.003
		print("Support pairs ", slips.size(), " peak ", slips.max(), " lowest ", lowest, " passed ", ok)
		quit(0 if ok else 1)
	return false

var ids=[]
var verts=[]
var prev=[]
func soles(rig,sk):
	var mesh=rig.find_child("Arcanine",true,false)
	if ids.is_empty():
		for i in mesh.skin.get_bind_count():
			var idx=mesh.skin.get_bind_bone(i)
			ids.append(idx if idx>=0 else sk.find_bone(mesh.skin.get_bind_name(i)))
		for surface in mesh.mesh.get_surface_count():
			var a=mesh.mesh.surface_get_arrays(surface)
			var st=int(a[10].size()/a[0].size())
			for i in a[0].size():
				var w=[]
				var isfoot=false
				for j in st:
					var k=i*st+j
					if a[11][k]>.00001:
						var index=a[10][k]
						var name=sk.get_bone_name(ids[index])
						if "Hand" in name or "Foot" in name or "Toe" in name:isfoot=true
						w.append([index,a[11][k]])
				if isfoot:verts.append([a[0][i],w])
	var poses=[]
	for i in ids.size():poses.append(sk.global_transform*sk.get_bone_global_pose(ids[i])*mesh.skin.get_bind_pose(i))
	var pts=[]
	var low=1.0
	var slide=1.0
	var support=1.0
	for v in verts:
		var pt=Vector3.ZERO
		for w in v[1]:pt+=(poses[w[0]]*v[0])*w[1]
		low=min(low,pt.y)
		if prev.size()>0:
			var old=prev[pts.size()]
			if max(pt.y,old.y)<support:
				support=max(pt.y,old.y)
				slide=abs(pt.x-old.x)
		pts.append(pt)
	prev=pts
	lowest = min(lowest, low)
	if support < 0.01: slips.append(slide)
