extends SceneTree
## Recondition the local, per-triangle flat imports. Combine incident face
## normals with corner-angle weights, keep creases / UV splits / skinning,
## and refine each edge once with a cubic Hermite midpoint. Do this offline.
## godot --headless --path project --script ../art/coast/roundover.gd
const OUT := "res://assets/coast/bindings/"
const TARGETS := {132:1.,149:.91,150:.95}
var errors := 0

class Surface:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var joints := PackedInt32Array()
	var weights := PackedFloat32Array()
	var triangles := PackedInt32Array()
	var pool := {}
	var edges := {}
	var largest := .0

	func add(p:Vector3,n:Vector3,u:Vector2,b:PackedInt32Array,w:PackedFloat32Array)->int:
		var k := [p,n.snapped(Vector3.ONE*.0001),u,b,w]
		if pool.has(k):return pool[k]
		var i := points.size()
		points.append(p)
		normals.append(n)
		uv.append(u)
		joints.append_array(b)
		weights.append_array(w)
		pool[k]=i
		return i

	func midpoint(a:int,b:int,fan:Dictionary,strength:float)->int:
		var key:=Vector2i(mini(a,b),maxi(a,b))
		if edges.has(key):return edges[key]
		var p:=points[a]
		var q:=points[b]
		var edge:=q-p
		var point:=(p+q)*.5
		# All UV copies of an edge must share one geometric midpoint.
		# A fan with an open boundary or sharp edge stays on its chord.
		if fan.has(p) and fan[p].has(q):
			var pair:Array=fan[p][q]
			if pair.size()==2 and pair[0].dot(pair[1])>.586:
				var np:Vector3=fan[p].normal
				var nq:Vector3=fan[q].normal
				var bend:=(nq*nq.dot(edge)-np*np.dot(edge))*(strength*.125)
				bend=bend.limit_length(edge.length()*.072)
				point+=bend
				largest=maxf(largest,bend.length())
		var bones:=PackedInt32Array()
		var weights_out:=PackedFloat32Array()
		if not joints.is_empty():
			var skin:={}
			for id in [a,b]:
				for lane in 4:
					var idx:int=4*id+lane
					if weights[idx]>.0:skin[joints[idx]]=skin.get(joints[idx],.0)+.5*weights[idx]
			var ids:=skin.keys()
			ids.sort_custom(func(i,j):return skin[i]>skin[j] if skin[i]!=skin[j] else i<j)
			var total:=.0
			for k in 4:
				bones.append(ids[k] if k<ids.size() else 0)
				var weight:float=skin[ids[k]] if k<ids.size() else .0
				weights_out.append(weight)
				total+=weight
			for k in 4:weights_out[k]/=maxf(total,.000001)
		var n:=(normals[a]+normals[b]).normalized()
		if n.is_zero_approx():n=normals[a]
		var i:=add(point,n,(uv[a]+uv[b])*.5,bones,weights_out)
		edges[key]=i
		return i

	func mesh()->ArrayMesh:
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=points
		a[Mesh.ARRAY_NORMAL]=normals
		a[Mesh.ARRAY_TEX_UV]=uv
		if not joints.is_empty():
			a[Mesh.ARRAY_BONES]=joints
			a[Mesh.ARRAY_WEIGHTS]=weights
		a[Mesh.ARRAY_INDEX]=triangles
		var result:=ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		return result

func fans(arrays:Array)->Dictionary:
	var all:={}
	for a:Array in arrays:
		var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		for t in range(0,indices.size(),3):
			for k in 3:
				var i:=indices[t+k]
				var p:=pos[i]
				var q:=pos[indices[t+(k+1)%3]]
				var r:=pos[indices[t+(k+2)%3]]
				if not all.has(p):all[p]={"faces":[],"normal":Vector3.ZERO}
				var info:Dictionary=all[p]
				var angle:=(q-p).angle_to(r-p)
				info.faces.append([ns[i],angle])
				info.normal+=ns[i]*angle
				for other in [q,r]:
					if not info.has(other):info[other]=[]
					info[other].append(ns[i])
	for info:Dictionary in all.values():info.normal=info.normal.normalized()
	return all

func refine(a:Array,fan:Dictionary,strength:float)->Surface:
	var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var tex:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var joints:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	if a[Mesh.ARRAY_BONES]!=null:
		joints=a[Mesh.ARRAY_BONES]
		weights=a[Mesh.ARRAY_WEIGHTS]
	var out:=Surface.new()
	var lookup:=PackedInt32Array()
	for i in pos.size():
		var n:=Vector3.ZERO
		if fan.has(pos[i]):
			for pair:Array in fan[pos[i]].faces:
				if ns[i].dot(pair[0])>.436:n+=pair[0]*pair[1]
		if n.is_zero_approx():n=ns[i]
		lookup.append(out.add(pos[i],n.normalized(),tex[i],joints.slice(4*i,4*i+4),weights.slice(4*i,4*i+4)))
	for t in range(0,indices.size(),3):
		var x:=lookup[indices[t]]
		var y:=lookup[indices[t+1]]
		var z:=lookup[indices[t+2]]
		var u:=out.midpoint(x,y,fan,strength)
		var v:=out.midpoint(y,z,fan,strength)
		var w:=out.midpoint(z,x,fan,strength)
		out.triangles.append_array(PackedInt32Array([x,u,w,y,v,u,z,w,v,u,v,w]))
	return out

func _initialize()->void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for number:int in TARGETS:
		var scene=load("res://assets/aipro_3d/kanto/%d.glb"%number)
		var actor=scene.instantiate()
		var parts=actor.find_children("*","MeshInstance3D",true,false)
		var arrays:=[]
		for mesh:MeshInstance3D in parts:
			assert(mesh.mesh.get_surface_count()==1 and mesh.mesh.get_blend_shape_count()==0)
			var src:=mesh.mesh.surface_get_arrays(0)
			assert(src[Mesh.ARRAY_COLOR]==null and src[Mesh.ARRAY_TEX_UV2]==null)
			assert(src[Mesh.ARRAY_BONES]==null or src[Mesh.ARRAY_BONES].size()==src[0].size()*4)
			arrays.append(src)
		var fan:=fans(arrays)
		for j in parts.size():
			var out:=refine(arrays[j],fan,TARGETS[number])
			var m:=out.mesh()
			m.set_meta("src_vertices",arrays[j][Mesh.ARRAY_VERTEX].size())
			m.set_meta("src_indices",arrays[j][Mesh.ARRAY_INDEX].size())
			m.set_meta("src_material",parts[j].mesh.surface_get_material(0).resource_name)
			var path:=OUT+"%d_%s.res"%[number,parts[j].name]
			if ResourceSaver.save(m,path,ResourceSaver.FLAG_COMPRESS)!=OK:errors+=1
			var new_box:=m.get_aabb()
			var before:AABB=parts[j].mesh.get_aabb()
			var peak:=out.largest/maxf(before.size.length(),.00001)
			for p in out.points:
				if not p.is_finite():errors+=1
			for n in out.normals:
				if not n.is_normalized():errors+=1
			for i in out.weights.size()/4:
				var sum:=0.
				for k in 4:sum+=out.weights[4*i+k]
				if absf(sum-1.)>.003:errors+=1
			if peak>.025 or out.triangles.size()!=arrays[j][Mesh.ARRAY_INDEX].size()*4:errors+=1
			print(path," verts ",arrays[j][0].size()," -> ",out.points.size()," tris ",out.triangles.size()/3," peak ",peak," bounds ",new_box.size.distance_to(before.size))
		actor.free()
	print("COAST_SURFACES_DONE errors=",errors)
	quit(1 if errors else 0)
