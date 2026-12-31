extends Node3D
## Fixed offshore silhouettes in visual water only. Distant mountains use
## camera-relative parallax, while these islands stay put as one flies by.
const DYES:=preload("res://shaders/coast_offing.gdshader")
const PLACES:={
	"keep":[[-51.,167.,.973,.891],[122.,93.,-1.821,.774],[173.,169.,1.239,.893],
		[247.,315.,3.497,1.214],[407.,286.,-2.321,.962],[456.,174.,-2.712,.82]],
	"town":[[-58.,61.,1.182,.873],[131.,179.,-.377,1.119],[249.,174.,.083,1.04],
		[68.,301.,2.824,.922],[348.,289.,3.43,1.093],[471.,232.,-2.221,1.21]],
	"pines":[[-73.,126.,2.617,1.427],[117.,43.,1.532,.897],[192.,182.,.382,.784],
		[273.,169.,1.18,1.17],[303.,178.,1.435,.861],[18.,276.,-.84,1.482],
		[139.,301.,.846,1.043],[211.,283.,.844,.773],[307.,313.,1.05,1.486],
		[383.,291.,-.611,.912],[461.,197.,.293,.933]],
	"junk":[[-37.,82.,1.41,.72],[-38.,137.,1.665,.743],[102.,68.,1.091,.796],
		[112.,150.,1.636,.79],[189.,197.,-.462,.714],[232.,190.,.301,.742],
		[281.,198.,-.25,.593],[96.,275.,.177,.756],[56.,267.,-.17,.771],
		[164.,288.,.675,.669],[214.,274.,.354,.946],[279.,280.,-.128,.874],
		[332.,270.,.123,.734],[368.,270.,-.404,.814],[445.,192.,-1.731,.864],
		[446.,233.,1.263,.718]]
}
var colors:Array[ShaderMaterial]=[]

func _ready()->void:
	name="OffshoreIsles"
	add_to_group("coast_offing")
	for i in 2:
		var mat:=ShaderMaterial.new()
		mat.shader=DYES
		mat.set_shader_parameter("rigged",i==1)
		colors.append(mat)
	for model:String in PLACES:
		var path:="res://assets/coast/outer_"+model+".glb"
		if not ResourceLoader.exists(path):continue
		var source:=(load(path) as PackedScene).instantiate() as Node3D
		var root_mesh:=source as MeshInstance3D
		if not root_mesh:root_mesh=source.find_child("*",true,false) as MeshInstance3D
		if root_mesh:
			for pos in PLACES[model]:
				var image:=MeshInstance3D.new()
				image.name=model.capitalize()
				image.mesh=root_mesh.mesh
				image.material_override=colors[int(model=="junk")]
				image.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				image.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
				image.extra_cull_margin=5. if model=="junk" else .3
				image.visibility_range_end=164.
				add_child(image)
				image.global_position=Vector3(pos[0],-.523,pos[1])
				image.rotation.y=float(pos[2])
				image.scale=Vector3.ONE*float(pos[3])
		source.free()
	var horizon:=get_tree().get_first_node_in_group("coast_vista")
	if horizon:
		for mat in colors:horizon.register_distant(mat)
		tree_exiting.connect(func():
			if is_instance_valid(horizon):
				for mat in colors:horizon.unregister_distant(mat),CONNECT_ONE_SHOT)
