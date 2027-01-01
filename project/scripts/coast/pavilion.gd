extends "res://scripts/coast/study.gd"
## Shared service rooms. All inventory, event, healing and PC logic remains
## with the existing NPCs and interactive nodes. Never touch a bespoke root.
const ART:=preload("res://scripts/pokemon_sprites.gd")
const ORIGINS:={
	"viridian":["常青","Viridian","28665a"],"pewter":["深灰","Pewter","3d6373"],
	"cerulean":["华蓝","Cerulean","236992"],"vermilion":["枯叶","Vermilion","a55339"],
	"lavender":["紫苑","Lavender","734489"],"celadon":["玉虹","Celadon","327962"],
	"saffron":["金黄","Saffron","935521"],"fuchsia":["浅红","Fuchsia","a94457"],
	"cinnabar":["红莲","Cinnabar","9e3d2e"],"route_10":["十号路","Route 10","387253"],
	"indigo_plateau":["石英","Indigo","3e5286"],"mt_moon":["月见山","Moon","78557e"]}
var district:String
var _scale:=1.
var _clinic:=false
var _healer:Node3D
var _shot:Camera3D
var _main:Camera3D
var _glow:OmniLight3D
var _fill:OmniLight3D
var _mix:=0.
var _time:=0.
var _member_icons:Array[Sprite3D]=[]
var _signals:Array[MeshInstance3D]=[]
var _scan:StandardMaterial3D
var _badge:Label3D
var _pulse:=0.
var _open:=false

static func install(live:Node3D,path:String)->void:
	if live.get_script()!=null or live.name not in [&"PokemonCenter",&"PokeMart"]:
		return
	var town:=path.get_base_dir().get_file()
	if not ORIGINS.has(town) or not live.has_node("Room") or not live.has_node("Props"):
		return
	var care:=live.name==&"PokemonCenter"
	var size:Vector2=live.get_node("Room").size
	var module:=1.25 if town=="pewter" else 1.
	if (size-(Vector2(15,7) if care else Vector2(11,6))*module).length()>.012:
		return
	var key:="rest_pavilion" if care else "shop_pavilion"
	if not ResourceLoader.exists(ASSETS+key+".glb"):return
	live.set_script(load("res://scripts/coast/pavilion.gd"))
	live.set("district",town)
	live.set("_clinic",care)
	live.set("_scale",module)

func _kit()->String:
	return "rest_pavilion" if _clinic else "shop_pavilion"

func _map(x:float,y:float,z:float)->Vector3:
	# In Pewter the author expanded the plan but left the working height
	# of every countertop and switch unchanged.
	return Vector3(x*_scale,y,z*_scale)

func _fitout(_key:String, fit:Node3D)->void:
	fit.scale=Vector3(_scale,1.,_scale)
	for key in (["NPC_Nurse","Props/PC"] if _clinic else ["NPC_Clerk"]):
		var station:=get_node_or_null(NodePath(key))
		if station:station.add_to_group("coast_counter")
	var city:Array=ORIGINS[district]
	var tint:=Color(city[2])
	for part:MeshInstance3D in Props.meshes(fit):
		if String(part.name).begins_with("Brocade"):
			part.material_override.set_shader_parameter("fabric",Color("ae4037").lerp(tint,.244) if _clinic else tint)
	if _clinic:
		_healer=get_node("HealingMachine")
		_letter(_word([city[0]+" · 治疗中心",city[1]+"  /  Care"]),_map(0.,2.81,-1.341),.268)
		_letter("PC",_map(4.05,1.413,-2.583),.162)
		# The screen and roll of six indicators respond to the current party.
		_scan=StandardMaterial3D.new()
		_scan.albedo_color=Color("4da393")
		_scan.emission_enabled=true
		_scan.emission=Color("72efbe")
		_scan.emission_energy_multiplier=.37
		for i in 6:
			var strip:=MeshInstance3D.new()
			var surface:=BoxMesh.new()
			surface.size=Vector3(.151*_scale,.044,.016)
			strip.mesh=surface
			strip.position=_map(-2.184+.271*i,.356,-1.55)
			strip.material_override=_scan
			strip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(strip)
			_signals.append(strip)
			var spr:=Sprite3D.new()
			spr.position=_map(4.05+(i%3-1)*.186,1.281-.14*floorf(i/3.),-2.577)
			spr.pixel_size=.00238
			spr.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			spr.shaded=false
			spr.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(spr)
			_member_icons.append(spr)
		_badge=_letter("",_map(4.05,1.601,-2.573),.091)
		_panel()
		Game.party_changed.connect(_panel)
		_glow=_pool(_map(-1.5,2.331,-1.806),"b6ffef",2.68,.17)
		_fill=_pool(_map(0.,2.548,-1.016),"ffecd4",3.98,.64)
		_item("curio_08",_map(3.986,.527,1.83),.344)
	else:
		_letter(_word([city[0]+" · 友好商店",city[1]+"  /  Mart"]),_map(-3.753,2.75,-1.043),.228)
		_glow=_pool(_map(-3.324,2.44,-.728),"fff3c7",3.04,.61)
		_fill=_pool(_map(2.37,2.724,-.384),"ffedc8",4.157,.676)
	add_to_group("coast_services")

func _pool(at:Vector3,hue:String,r:float,energy:float)->OmniLight3D:
	var spot:=OmniLight3D.new()
	spot.omni_range=r*_scale
	spot.light_size=.387
	spot.light_energy=energy
	spot.light_color=Color(hue)
	spot.shadow_enabled=false
	spot.position=at
	add_child(spot)
	return spot

func _panel()->void:
	if not _clinic or not is_instance_valid(_badge):return
	var count:=mini(Game.party.size(),6)
	_badge.text=_word(["同行   %d / 6"%count,"TEAM   %d / 6"%count])
	for i in 6:
		var active:=i<count
		_member_icons[i].visible=active
		_signals[i].visible=active
		if active:
			var pal=Game.party[i]
			_member_icons[i].texture=ART.icon_fitted(String(pal.species),64,.94,pal.shiny)

func _process(delta:float)->void:
	if not is_instance_valid(_player):
		_player=get_tree().get_first_node_in_group("player") as Node3D
		if not _player:return
	var pt:=to_local(_player.global_position)
	var near:=absf(pt.x)<13. and absf(pt.z)<11.
	_sync_camera(near)
	if not near:
		if _shot:_release_lens()
		_open=false
		return
	if not _open:
		_hour=-1
		_open=true
	super(delta)
	if not _clinic or not is_instance_valid(_healer):return
	_pulse=fmod(_pulse+delta,TAU*10.)
	var working:bool=_healer.playing
	_scan.emission_energy_multiplier=1.36+.94*sin(_pulse*9.) if working else .38+.17*sin(_pulse*2.58)
	_glow.light_energy=.513+.28*sin(_pulse*9.) if working else .133
	if not working and not _shot:return
	if Battle.in_battle or Game.cutscene or Game.menu_open or not is_inside_tree():
		_release_lens()
		return
	_follow_care(delta,working)

func _follow_care(delta:float,working:bool)->void:
	# Borrow the camera only for the actual heal. No copied sequence, healing,
	# timers or dialogue events. If another system claims the camera, yield.
	if not _shot:
		_main=get_viewport().get_camera_3d()
		if not _main:return
		_shot=Camera3D.new()
		_shot.name="CareLens"
		_shot.near=.04
		_shot.far=76.
		_shot.environment=_main.environment
		_shot.keep_aspect=Camera3D.KEEP_HEIGHT
		_shot.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_shot)
		_shot.make_current()
		_mix=0.
		_time=0.
	elif not is_instance_valid(_main) or not _shot.current:
		_release_lens()
		return
	_time+=delta
	_mix=move_toward(_mix,1. if working else 0.,delta*(1.783 if working else 2.98))
	if _mix<=0. and not working:
		_release_lens()
		return
	var e:=smoothstep(0.,1.,_mix)
	var k:=_healer.scale.x
	var drift:=sin(_time*.797-.94)
	var aim:Vector3=_healer.global_position+Vector3(.032,.736,.059)*k
	var lift:=1.124 if k<1.01 else .839
	var from:=aim+Vector3(.376*drift-.111,lift+.043*drift,2.225)*k
	var end:=Transform3D(Basis.looking_at(aim-from,Vector3.UP),from)
	var pos:=_main.global_transform.orthonormalized().interpolate_with(end,e)
	pos.origin.y+=sin(e*PI)*.495
	_shot.global_transform=pos
	_shot.fov=lerpf(_main.fov,35.3,e)
	if e>.72:
		for m in _materials:m.set_shader_parameter("guide",aim-Vector3.UP*24.)

func _release_lens()->void:
	if is_instance_valid(_shot):
		if _shot.current and is_instance_valid(_main) and _main.is_inside_tree():_main.make_current()
		_shot.queue_free()
	_shot=null
	_main=null
	_mix=.0

func _exit_tree()->void:
	_release_lens()
