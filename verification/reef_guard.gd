extends SceneTree
## Exercise sight lines with the real ray query. In particular, ignoring
## a tall navigation rail must never hide a solid wall further behind it.
const GUARD:="res://scripts/coast/lens_guard.gd"
var failed:=0
var world:Node3D
var subject:CharacterBody3D

func _initialize()->void:call_deferred("_run")

func slab(at:Vector3,top:float,tag:=false)->StaticBody3D:
	var block:=StaticBody3D.new()
	block.position=at
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.8,6.,1.8)
	var collider:=CollisionShape3D.new()
	collider.shape=shape
	block.add_child(collider)
	world.add_child(block)
	if tag:block.set_meta("reef_top",top)
	return block

func _need(ok:bool,label:String)->void:
	print("REEF ",label," ",ok)
	if ok:return
	failed+=1
	push_error(label)

func _run()->void:
	world=Node3D.new()
	root.add_child(world)
	subject=CharacterBody3D.new()
	world.add_child(subject)
	var shape:=CollisionShape3D.new()
	shape.shape=SphereShape3D.new()
	subject.add_child(shape)
	subject.collision_mask=5
	var first:=slab(Vector3(0.,3.,2.6),1.,true)
	var second:=slab(Vector3(0.,3.,4.2),2.1,true)
	var back:=slab(Vector3(0.,3.,7.5),3.)
	await physics_frame
	await physics_frame
	var query=load(GUARD).new()
	query.aim(world,subject,.0,5.,3.8,.04)
	var space:=world.get_world_3d().direct_space_state
	var upper:=Vector3.UP*3.8
	var front:float=query._cast(space,upper,Vector3.BACK,5.)
	var behind:float=query._cast(space,upper,Vector3.BACK,10.)
	var low:float=query._cast(space,Vector3.UP*.64,Vector3.BACK,10.)
	var middle:float=query._cast(space,Vector3.UP*1.81,Vector3.BACK,10.)
	var down:float=query._cast(space,upper,Vector3(0.,-.58,.8146).normalized(),7.)
	_need(is_equal_approx(front,5.),"high pass")
	_need(behind>6.1 and behind<6.5,"separate wall behind rails")
	_need(low>1.2 and low<1.6,"near reef")
	_need(middle>2.8 and middle<3.2,"second reef")
	_need(down<5.,"diving ray")
	_need(query._query.exclude.size()==1 and query._query.exclude[0]==subject.get_rid(),"no persistent exclusions")
	var movement:=PhysicsRayQueryParameters3D.create(upper,upper+Vector3.BACK*8.,5,[subject.get_rid()])
	var hit:=space.intersect_ray(movement)
	_need(not hit.is_empty() and hit.collider==first,"navigation rail unchanged")
	_need(first.collision_layer==1 and second.collision_layer==1 and back.collision_layer==1 and subject.collision_mask==5,"original layers")
	print("REEF_CHECK failures=",failed)
	world.queue_free()
	await process_frame
	quit(failed)
