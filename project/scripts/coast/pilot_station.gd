extends "res://scripts/world/sign_post.gd"
## A public signal instrument on the quay. The old tower door remains closed.
var tower:Node3D
var optic:Node3D
var panel:Control
var dial:MeshInstance3D

func install(house:Node3D)->void:
	tower=house
	name="PilotStation"
	model=""
	var cn:=TranslationServer.get_locale().begins_with("zh")
	title="定潮楼引航台" if cn else "Tidewatch"
	verb="引航" if cn else "Signal"
	house.add_child(self)
	global_transform=Transform3D(Basis.IDENTITY,house.global_position+Vector3(1.37,.014,-3.434))
	add_to_group("coast_station")
	var mount:Node3D=(load("res://assets/coast/pilot_station.glb") as PackedScene).instantiate()
	add_child(mount)
	preload("res://scripts/world/props.gd").coat_joinery(mount,house._trim)
	optic=Node3D.new()
	optic.name="Yoke"
	add_child(optic)
	optic.position.y=1.17
	for key in ["Spyglass","Flint","Quartz"]:
		var part:=mount.find_child(key,true,false) as MeshInstance3D
		part.reparent(optic,false)
		if key=="Flint":
			var glass:=StandardMaterial3D.new()
			glass.vertex_color_use_as_albedo=true
			glass.roughness=.106
			glass.metallic=.579
			glass.rim_enabled=true
			glass.rim=.443
			part.material_override=glass
		elif key=="Quartz":
			dial=part
			var signal_lens:=StandardMaterial3D.new()
			signal_lens.albedo_color=Color("87ffe7")
			signal_lens.emission_enabled=true
			signal_lens.emission=Color("affffc")
			signal_lens.emission_energy_multiplier=2.46
			part.material_override=signal_lens
	optic.rotation.x=-.222
	if Settings.is_high():
		var gleam:=OmniLight3D.new()
		gleam.position=Vector3(-.366,1.873,-.687)
		gleam.light_color=Color("ffdea3")
		gleam.light_energy=1.913
		gleam.omni_range=3.212
		gleam.distance_fade_enabled=true
		gleam.distance_fade_begin=10.
		gleam.distance_fade_length=4.
		add_child(gleam)
	var post:=StaticBody3D.new()
	var solid:=CollisionShape3D.new()
	var shape:=CylinderShape3D.new()
	shape.radius=.346
	shape.height=1.456
	solid.shape=shape
	solid.position.y=.717
	post.add_child(solid)
	add_child(post)

func focus_reach()->float:return 2.26
func prompt_anchor()->Vector3:return to_global(Vector3(0.,1.784,0.))

func interact(player:Node3D)->void:
	if is_instance_valid(panel) or not is_instance_valid(tower) or not Game.get_hud() or not player:return
	panel=load("res://scripts/coast/pilot_watch.gd").new()
	panel.station=self
	Game.get_hud().add_child(panel)
	await panel.finished
	panel=null
