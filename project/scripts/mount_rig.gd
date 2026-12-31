extends Node3D







const PokemonSprites: = preload("res://scripts/pokemon_sprites.gd")
const SpriteLook: = preload("res://scripts/sprite_look.gd")
const DATA: = "res://data/mounts.json"
const Water: = preload("res://scripts/world/water.gd")
const DexData: = preload("res://scripts/dex.gd")
const MODEL_RIDE_SCALE := 1.18
# Back height and fore/aft position in units of fitted model height.
const SADDLES := {
	"Arcanine": Vector2(0.625, 0.175), "Rapidash": Vector2(0.67, -0.14),
	"Tauros": Vector2(0.64, 0.025), "Ponyta": Vector2(0.64, 0.0),
	"Ninetales": Vector2(0.66, 0.75), "Persian": Vector2(0.88, 0.25),
	"Rhyhorn": Vector2(0.91, 0.0), "Charizard": Vector2(0.67, 0.31)
}
const Wake := preload("res://scripts/world/mount_wake.gd")
var _wake: MultiMeshInstance3D
var gear: Node3D
# Positive X is the rider's left. These match the grip and stirrup centres
# in the three source saddles in art/coast/saddles.py.
const TACK_POINTS := {
	"sky": [Vector3(.148,1.579,.129),Vector3(.459,1.156,-.281)],
	"sea": [Vector3(.181,1.798,.118),Vector3(.521,1.489,-.183)],
	"land":[Vector3(.205,1.459,.582),Vector3(.326,.734,.368)]
}
var grip: Vector3
var rest: Vector3


static var _data: = {}



static func data() -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = parsed if parsed is Dictionary else {}
	return _data



static func can_ride(sp: String) -> bool:
	var d: = data()
	return d.has(sp) and d[sp] is Dictionary and d[sp].get("seat") != null\
	and FileAccess.file_exists("res://assets/pokemon/" + PokemonSprites.slug(sp) + "/pmd/anims.json")


var species: = ""

var shiny: = false
var speed: = 0.0

var weight: = 40.0


var air: = false

var mode: = "land"

var surfing: = false
var _px: = 0.05
var _foreground: Sprite3D
var _cuts: Array = []

var _foreground_frames: = {}
var _sprite: Sprite3D

var sprite: Sprite3D:
	get:
		return _sprite
var _idle: = {}
var _walk: = {}
var _air: = {}
var _look: = {}
var _anim: = {}
var _t: = 0.0
var _row: = 0
var _moving: = false
var _seat: Array = []
var _front: Array = []

var _bob: Array = []
var _row_bob: = [false, false, false, false, false, false, false, false]
var _seat_now: = Vector3.ZERO
var _model_visual: Node3D
var _model_height_ratio := MODEL_RIDE_SCALE
var _flex_meshes: Array[MeshInstance3D] = []
var _flight_bank := 0.0
var _dragon: Node3D
var _flight_seat: Node3D
var _coast_flight:Node3D
var _wings: Array[Node3D] = []
var _heading := 0.0



func setup(sp: String, shiny_look: = false) -> bool:
	var parsed: = data()
	if not can_ride(sp):
		return false
	var d: Dictionary = parsed[sp]
	if d.get("seat") == null:
		return false
	species = sp
	shiny = shiny_look
	speed = float(d.get("speed", 0.0))
	air = bool(d.get("air", false))
	mode = String(d.get("mode", "land"))
	weight = float(DexData.species(sp).get("weight_kg", 40.0))
	_seat = d["seat"]
	_front = d["front"]
	_cuts = d.get("foreground", [])
	_foreground_frames = d.get("foreground_frames", {})
	var look: = PokemonSprites.spec(sp, shiny)
	_look = look
	var pmd: Dictionary = look.get("pmd", {})
	_idle = pmd.get("Idle", {})
	_walk = pmd.get("Walk", _idle)


	_air = pmd.get("Fly", pmd.get("Hover", {}))
	_anim = _air if air and not _air.is_empty() else _walk
	_px = float(look.get("pixel_size", 0.05))
	_sprite = Sprite3D.new()
	_sprite.name = "MountBody"
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.pixel_size = _px
	_sprite.hframes = int(_anim.get("frames", 1))
	_sprite.vframes = int(_anim.get("dirs", 8))
	_sprite.texture = PokemonSprites.animation_texture(_anim)
	add_child(_sprite)
	SpriteLook.setup(_sprite)
	_foreground = _sprite.duplicate() as Sprite3D
	_foreground.name = "MountForeground"
	_foreground.hframes = 1
	_foreground.vframes = 1
	_foreground.region_enabled = true
	_foreground.position.z = 0.12
	_foreground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_foreground)
	_build_bob()
	return true


func _ready() -> void:
	if mode != "land":
		_wake = Wake.new()
		_wake.name = "SurfWake"
		add_child(_wake)
	if species == "Dragonite" and air:
		var detailed:=preload("res://scripts/coast/sky_rider.gd").new()
		add_child(detailed)
		if detailed.fit(shiny):
			_coast_flight=detailed
			_dragon=detailed
			_flight_seat=detailed.seat
			_tack(detailed, "sky")
			_sprite.hide()
			_foreground.hide()
			return
		detailed.free()
		var asset := load("res://assets/aipro_3d/dragonite_flight.glb") as PackedScene
		if asset:
			_dragon = asset.instantiate() as Node3D
			add_child(_dragon)
			_flight_seat = _dragon.find_child("RiderSeat", true, false)
			for name_hint in ["Wing_L", "Wing_R"]:
				var pivot := _dragon.find_child(name_hint, true, false) as Node3D
				if pivot != null:
					_wings.append(pivot)
			for part in _dragon.find_children("*","MeshInstance3D",true,false):
				if part.get_blend_shape_count() == 2:
					_flex_meshes.append(part)
			_sprite.hide()
			_foreground.hide()
			return
	if _sprite != null:
		var visual := preload("res://scripts/aipro_model_visual.gd")
		var height := visual.pokemon_height(species, look_height()) * MODEL_RIDE_SCALE
		if species == "Arcanine":
			height = minf(height, 1.84)
		_model_height_ratio = height / maxf(0.1, look_height())
		_model_visual = visual.attach(_sprite, species, height)
		if is_instance_valid(_model_visual) and species == "Lapras":
			_tack(_model_visual, "sea")
		if is_instance_valid(_model_visual) and species == "Arcanine":
			_tack(_model_visual._motion, "land")


func _tack(frame: Node3D, fit: String) -> void:
	# The three sets were fitted in metres to the posed, scaled models.
	var path := "res://assets/coast/saddle_%s.glb" % fit
	if not ResourceLoader.exists(path):
		return
	var pad := (load(path) as PackedScene).instantiate() as Node3D
	pad.name = "TravellingPad"
	gear = pad
	grip = TACK_POINTS[fit][0]
	rest = TACK_POINTS[fit][1]
	frame.add_child(pad)
	pad.scale = Vector3.ONE / frame.global_basis.get_scale().abs()
	var fabric := StandardMaterial3D.new()
	fabric.vertex_color_use_as_albedo = true
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.roughness = .68
	fabric.metallic_specular = .29
	if pad is MeshInstance3D:
		pad.material_override = fabric
	for part in pad.find_children("*", "MeshInstance3D", true, false):
		part.material_override = fabric

	var lantern := preload("res://scripts/coast/waylight.gd").new()
	pad.add_child(lantern)
	lantern.reading_lamp(Vector3(0.,grip.y,grip.z))


func _build_bob() -> void :
	var frames: = int(_anim.get("frames", 1))
	_bob = []
	_row_bob = [false, false, false, false, false, false, false, false]
	var best: = -1
	var best_range: = 0.0
	for i in 8:
		var lo: = 9999.0
		var hi: = -9999.0
		for f in frames:
			var y: = _anchor(_anim, i, f).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
		if hi - lo > 0.5:
			_row_bob[i] = true
		if hi - lo > best_range:
			best_range = hi - lo
			best = i
	for f in frames:
		var v: = 0.0
		if best >= 0:
			var base: = 9999.0
			for g in frames:
				base = minf(base, _anchor(_anim, best, g).y)
			v = _anchor(_anim, best, f).y - base
		_bob.append(v)


func _anchor(a: Dictionary, row: int, f: int) -> Vector2:
	var rows: Array = a.get("anchor", [])
	if rows.is_empty():
		return Vector2(float(a.get("w", 32)) / 2.0, float(a.get("h", 32)))
	var pts: Array = rows[clampi(row, 0, rows.size() - 1)]
	var p: Array = pts[clampi(f, 0, pts.size() - 1)]
	return Vector2(float(p[0]), float(p[1]))


func _frame_at(a: Dictionary, t: float) -> int:
	var durs: Array = a.get("durations", [1.0])
	var total: = 0.0
	for d in durs:
		total += float(d)
	if total <= 0.0:
		return 0
	var x: = fposmod(t, total)
	var acc: = 0.0
	for i in durs.size():
		acc += float(durs[i])
		if x < acc:
			return i
	return durs.size() - 1



func tick(delta: float, dir: Vector3, moving: bool) -> void :
	if species == "" or _sprite == null:
		return
	if is_instance_valid(_wake):
		_wake.sample(global_position, dir, surfing and moving and not air, maxf(0.9, look_height() * _model_height_ratio), delta, surfing and not air)
	var want: Dictionary = _walk if moving and not surfing else _idle
	if air and not _air.is_empty():
		want = _air
	if want.get("texture") != _anim.get("texture"):
		_anim = want
		_sprite.texture = PokemonSprites.animation_texture(_anim)
		_sprite.hframes = int(_anim.get("frames", 1))
		_sprite.vframes = int(_anim.get("dirs", 8))
		_build_bob()
	if (moving or air) and not surfing:
		_t += delta
	else:
		_t = 0.0
	_moving = moving
	if _dragon:
		if delta == 0.0 and dir.length_squared() > .001:
			_heading = atan2(dir.x, dir.z)
		if Vector2(dir.x, dir.z).length_squared() > .001:
			_heading = lerp_angle(_heading, atan2(dir.x, dir.z), 1.0 - exp(-7.0 * delta))
		var turn := angle_difference(_dragon.rotation.y, _heading) / maxf(delta, 0.001)
		_flight_bank = lerpf(_flight_bank, clampf(-turn * 0.11, -0.34, 0.34), 1.0-exp(-5.5*delta))
		var beat := _t * 6.4 + 0.22 * sin(_t * 6.4)
		var glide := smoothstep(0.2, 0.85, sin(_t * 1.17 - 1.5))
		_dragon.rotation = Vector3(0.042 * cos(beat - 0.4) * (1.0-glide), _heading, _flight_bank + 0.026 * sin(_t * 1.8))
		_dragon.position.y = 0.115 * sin(beat - 0.92) * (1.0-glide) + 0.048 * sin(_t * 2.34)
		if _coast_flight:_coast_flight.fly(_t,beat,glide,_flight_bank)
		for part in _flex_meshes:
			var tail := part.name == "Tail"
			var angle := _t * 2.7 if tail else beat
			var amp := 1.0 if tail else 1.0 - 0.88 * glide
			part.set_blend_shape_value(0,cos(angle)*amp)
			part.set_blend_shape_value(1,sin(angle)*amp)
		for i in _wings.size():
			var side := 1.0 if i == 0 else -1.0
			_wings[i].rotation.z = side * lerpf(0.64 * sin(beat), 0.13, glide)
			_wings[i].rotation.x = 0.13 * cos(beat - 0.24) * (1.0-glide)
	var d2: = Vector2(dir.x, dir.z)
	if d2.length() > 0.1:
		_row = posmod(int(round(atan2(d2.x, d2.y) / (PI / 4.0))), 8) % int(_anim.get("dirs", 8))
	var f: = _frame_at(_anim, _t)
	var w: = int(_anim.get("w", 32))
	var h: = int(_anim.get("h", 32))
	_sprite.frame = _row * int(_anim.get("frames", 1)) + f
	var a: = _anchor(_anim, _row, f)
	_sprite.offset = Vector2(w / 2.0 - a.x, a.y - h / 2.0)
	if surfing:


		_sprite.offset.y -= sink() / _px

	if not _dragon:
		_update_foreground(a, w, h, f)
	if is_instance_valid(_model_visual):
		_model_visual.set_enabled(true)
		_model_visual.position.y = -sink()
		_model_visual.pose(dir, &"Fly" if air or surfing else (&"Run" if moving else &"Idle"), delta)
		if species == "Arcanine":
			_gallop(delta, moving)
		_foreground.visible = false

	var off: Array = _seat[_row]


	var base_a: = _anchor(_anim, _row, 0)
	var bob: = 0.0
	if air and not _air.is_empty():

		bob = a.y - _anchor(_air, _row, 0).y
	elif moving and not surfing:
		bob = (a.y - base_a.y) if _row_bob[_row] else float(_bob[clampi(f, 0, _bob.size() - 1)])
	var z: = 0.06 if bool(_front[_row]) else -0.06
	_seat_now = Vector3(float(off[0]) * _px, (float(off[1]) + bob) * _px, z)



func sink() -> float:


	return Water.SWIM_SINK * float(_look.get("visible_m", 1.0)) if surfing else 0.0



func seat() -> Vector3:
	if is_instance_valid(_model_visual) and SADDLES.has(species):
		var back: Vector2 = SADDLES[species]
		# Follow the same moving frame as the body. The Ride clip's hips are
		# 0.64 m above the avatar origin, and the thigh rests 6 cm below that.
		var motion: Node3D = _model_visual._motion
		var saddle := to_local(motion.to_global(Vector3(0, back.x, back.y)))
		return saddle + Vector3.UP * (sink() - 0.55)
	return _seat_now


func uses_model() -> bool:
	return is_instance_valid(_dragon) or is_instance_valid(_model_visual)


func has_rider_seat() -> bool:
	return is_instance_valid(_flight_seat) or (species in ["Lapras", "Arcanine"] and is_instance_valid(_model_visual))


func rider_facing() -> Vector3:
	var visual: Node3D = _dragon if is_instance_valid(_dragon) else _model_visual
	return visual.global_basis.z.normalized()


func rider_anchor() -> Vector3:
	if is_instance_valid(_flight_seat):
		return to_local(_flight_seat.global_position)
	if species == "Arcanine":
		var back: Vector2 = SADDLES[species]
		return to_local(_model_visual._motion.to_global(Vector3(0, back.x, back.y)))
	var yaw: float = _model_visual.rotation.y
	return Vector3(0, _model_visual.display_height * .60 + .199 - sink(), -.20).rotated(Vector3.UP, yaw)


func model_seat_lift() -> float:
	if SADDLES.has(species):
		return 0.0
	return _seat_now.y * (_model_height_ratio - 1.0)



func facing_row() -> int:
	return _row



func look_height() -> float:
	return float(_look.get("visible_m", 1.0))


func water_contact() -> bool:
	return surfing and not air





func _update_foreground(anchor: Vector2, w: int, h: int, frame_index: int) -> void :
	_foreground.visible = not _cuts.is_empty() and _cuts[_row] != null
	if not _foreground.visible:
		return
	var cut: = clampi(int(round(anchor.y - float(_cuts[_row]))), 0, h - 1)
	var region: = Rect2(0, cut, w, h - cut)

	var rows: Array = _foreground_frames.get(String(_anim.texture.resource_path.get_file()), [])
	if not rows.is_empty() and rows[_row] != null:
		var r: Array = rows[_row][frame_index]
		region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	_foreground.texture = _sprite.texture
	_foreground.region_rect = Rect2(Vector2(frame_index * w, _row * h) + region.position, region.size)
	var center: = region.get_center()
	_foreground.offset = _sprite.offset + Vector2(center.x - w / 2.0, h / 2.0 - center.y)
	_foreground.modulate = _sprite.modulate

# World-speed matched support with knee pole in the sagittal plane.
var _last_paw_origin := Vector3.INF
var _gallop_weight := 0.0
var _gallop_phase := 0.0
var _limbs := []

func _gallop(dt: float, moving: bool) -> void:
	var rig = _model_visual._motion
	var sk: Skeleton3D = rig._skeleton
	if not sk: return
	if _limbs.is_empty():
		for side in ["L","R"]:
			for fore in [true,false]:
				var ids := PackedInt32Array()
				for label in (["Arm","ForeArm","Hand"] if fore else ["Thigh","Leg","Foot"]):
					ids.append(sk.find_bone(side + label))
				if -1 in ids: return
				_limbs.append([ids,fore,(0.0 if fore else 0.49)+(0.17 if side=="R" else 0.0)])
	_gallop_weight = move_toward(_gallop_weight,1.0 if moving else 0.0,dt*6.0)
	var travel := speed * dt
	if _last_paw_origin.is_finite():
		travel = minf(travel*1.25, (global_position-_last_paw_origin).slide(Vector3.UP).length())
	_last_paw_origin = global_position
	if _gallop_weight <= 0.0:
		for chain in _limbs:
			var wrist: int = chain[0][2]
			sk.set_bone_pose_rotation(wrist, sk.get_bone_rest(wrist).basis.get_rotation_quaternion())
		return
	var cycle := 3.28
	_gallop_phase = fposmod(_gallop_phase + travel / cycle,1.0)
	rig.position.y = lerpf(rig.position.y, -0.087 + 0.020*cos(4.0*PI*(_gallop_phase-0.34)), _gallop_weight)
	rig.rotation.x = lerpf(rig.rotation.x, 0.030*cos(TAU*(_gallop_phase+0.08)), _gallop_weight)
	# The suspension comes from the spine. Keep support lengths constant so
	# a planted paw holds its spot throughout the compression of the stride.
	rig.scale = rig.scale.lerp(Vector3.ONE, _gallop_weight)
	var f: Transform3D = _model_visual.global_transform.orthonormalized().affine_inverse() * sk.global_transform
	var inv := f.affine_inverse()
	var undo_roll: Basis = inv.basis.orthonormalized() * rig.basis.orthonormalized().inverse() * f.basis.orthonormalized()
	for chain in _limbs:
		var ids: PackedInt32Array = chain[0]
		var fore: bool = chain[1]
		var phase := fposmod(_gallop_phase + float(chain[2])+0.5,1.0)-0.5
		var u := clampf((fposmod(phase,1.0)-0.083)/0.834,0.0,1.0)
		var swing := sin(PI*u)
		var z := -cycle * (fposmod(phase,1.0)-smoothstep(0.065,0.935,u))
		var foot := f * sk.get_bone_global_rest(ids[2])
		var hip := f * sk.get_bone_global_pose(ids[0])
		# Distance from each wrist to its lowest weighted sole vertex.
		# The bind pose has a slightly longer left hind foot.
		var sole := .1242 if fore else (.3004 if float(chain[2]) < .5 else .311)
		var target := Vector3(foot.origin.x,sole+0.24*swing*swing,(0.92 if fore else 0.10)+z)
		var a := sk.get_bone_rest(ids[1]).origin.length()
		var b := sk.get_bone_rest(ids[2]).origin.length()
		var origin := inv*hip.origin
		var axis := inv*target-origin
		var length := clampf(axis.length(),absf(a-b)+0.001,a+b-0.001)
		axis=axis.normalized()
		var pole := (inv.basis*Vector3(0,0,-1 if fore else 1)).slide(axis).normalized()
		var along := (a*a-b*b+length*length)/(2.0*length)
		var elbow := origin + axis*along + pole*sqrt(maxf(0.0,a*a-along*along))
		for k in 2:
			var j := ids[k]
			var pose := sk.get_bone_global_pose(j)
			var parent := sk.get_bone_global_pose(sk.get_bone_parent(j)).basis.orthonormalized()
			var aim := (elbow if k==0 else origin+axis*length)-pose.origin
			var limb := pose.basis*sk.get_bone_rest(ids[k+1]).origin
			var correction := Quaternion((parent.inverse()*limb).normalized(),(parent.inverse()*aim).normalized())
			var base := sk.get_bone_pose_rotation(j)
			sk.set_bone_pose_rotation(j,base.slerp(correction*base,_gallop_weight).normalized())
		var foot_parent := sk.get_bone_global_pose(ids[1]).basis.orthonormalized()
		var level := (foot_parent.inverse()*undo_roll*sk.get_bone_global_rest(ids[2]).basis.orthonormalized()).get_rotation_quaternion()
		sk.set_bone_pose_rotation(ids[2],sk.get_bone_pose_rotation(ids[2]).slerp(level,_gallop_weight).normalized())
