extends "res://scripts/coast/glass_canvas.gd"
## Freeze one instant of play. The same live 3-D scene, skeletons and light
## rig are used in the viewfinder, on the developed print and on the walk back.
signal leave
signal printed(path:String)
const Album:=preload("res://scripts/coast/tide_album.gd")
const Seal:=preload("res://scripts/coast/seal.gd")
const CN_FRAMES:=["原片","旅行手札","听澜","橙花蜜","青柚露","桃花冰","玉虹百工","归港","花影"]
const EN_FRAMES:=["Full bleed","Postcard","Tides","Citrus","Pomelo","Peach","Workshops","Harbour","Blossom"]
const CN_FOCUS:=["合影","训练师","伙伴"]
const EN_FOCUS:=["Pair","Trainer","Partner"]
const BUTTONS:=[
	Vector2(1208,62),Vector2(640,642),Vector2(223,631),Vector2(987,631),
	Vector2(412,631),Vector2(827,631),Vector2(1115,62),Vector2(1022,62),
	Vector2(929,62),Vector2(1163,321),Vector2(1163,399),Vector2(837,62),
	Vector2(744,62)]
var frame:=0
var choices:=[0,1]
var unlocked:=false
var looking:=false
var focus:=0
var show_grid:=false
var clean:=false
var exposing:=false
var album:=""
var last_path:=""
var _rig:Node3D
var _eye:Camera3D
var _hero:Node3D
var _pet:Node3D
var _mounted:=false
var _flying:Node3D
var _heading:=Vector3.BACK
var _height:=1.
var _gaze:Dictionary={}
var _hear:Dictionary={}
var _centers:Array[Vector3]=[]
var _shutter:AudioStreamPlayer
var _hidden:Array[Node]=[]
var _bystanders:Array[Node3D]=[]
var _masked:Array[Node3D]=[]
var _subjects: Array[Vector3]=[]
var _old_lens:CameraAttributes
var _lens:CameraAttributesPractical
var _blur_ok:=false
var _original:={}
var _owned:=false
var _was_paused:=false
var _center:=Vector3.ZERO
var _yaw:=.0
var _rise:=.0
var _distance:=.0
var _vertical:=.0
var _pan:=.0
var _angle:=48.
var _shallow:=false
var _dirty:=true
var _settle:=0.
var _place:=""
var _clock:=""
var _flash:=0.
var _notice:=""
var _life:=.0
var _thumb:ImageTexture
var _pressed:=-1
var _finger:=-1
var _hover:=-1
var _drag:=false
var _slip:=.0
var _fingers:={}
var pose:=0
var _kit:Node
var _closed:=false
var _is_web:=OS.has_feature("web")
var _pad:=false
var _touch:=false
var _portrait:=false

func _ready()->void:
	name="FieldCamera"
	process_mode=Node.PROCESS_MODE_ALWAYS
	add_to_group("field_camera")
	mouse_filter=Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(_resize)
	_resize()
	_rig=Game.get_camera_rig()
	_eye=get_viewport().get_camera_3d()
	_hero=Game.get_player()
	if _eye==null or _rig==null or _hero==null or _rig.camera!=_eye:
		close.call_deferred()
		return
	_was_paused=get_tree().paused
	_owned=true
	# Pausing is for actors and time-of-day. Keep the original ambient mix
	# rolling while the lens is open, preserving all user bus settings.
	for channel in get_tree().root.get_node("Audio").get_children():
		if channel is AudioStreamPlayer and channel.playing:_listen(channel)
	var cape:=get_tree().get_first_node_in_group("coast_cape")
	if cape:
		_listen(cape._surf)
		_listen(cape._leaves)
	_shutter=AudioStreamPlayer.new()
	_shutter.stream=preload("res://assets/coast/sound/shutter.wav")
	_shutter.bus=&"SFX"
	_shutter.volume_db=9.6
	add_child(_shutter)
	get_tree().paused=true
	_original={"body":_rig.transform,"lens":_eye.transform,"fov":_eye.fov,"near":_eye.near,"keep":_eye.keep_aspect,"position":_eye.global_position}
	_old_lens=_eye.attributes
	_lens=_old_lens.duplicate() as CameraAttributesPractical if _old_lens is CameraAttributesPractical else CameraAttributesPractical.new()
	_blur_ok=RenderingServer.get_current_rendering_method()!="gl_compatibility"
	_lens.dof_blur_far_enabled=false
	_lens.dof_blur_near_enabled=false
	_eye.attributes=_lens
	_eye.near=.034
	_eye.keep_aspect=Camera3D.KEEP_HEIGHT
	unlocked=Seal.progress()==3
	frame=2 if unlocked else 0
	if unlocked:choices.append(2)
	for i in 3:
		if Game.flags.get("coast_juice_"+str(i),false):choices.append(i+3)
	if preload("res://scripts/coast/curio_station.gd").progress()>0:
		choices.append(6)
	if Game.flags.get("coast_pilot",false):choices.append(7)
	if Game.flags.get("coast_garden",false):choices.append(8)
	_pad=Controls.is_pad()
	_touch=Controls.is_touch()
	_find_group()
	_kit=_hero.get_node_or_null("FieldKit")
	for banner in get_tree().get_nodes_in_group("coast_seals"):
		_hide(banner.marker)
	var hud:=Game.get_hud()
	if hud:
		_place=LocalLanguage.text(String(hud._loc_zone))
		if is_instance_valid(hud.touch_controls):_hide(hud.touch_controls)
		_hide(hud)
	if _place.is_empty():_place=Game.hero_name()
	_clock=Clock.format(Clock.minutes)
	album=Album.folder(zh)
	_reset()
	if is_instance_valid(_pet):
		preload("res://scripts/coast/guide_voice.gd").say(self,"frame",Vector2(640,498),.37,132.)


func _listen(channel:Node)->void:
	if is_instance_valid(channel):
		_hear[channel]=channel.process_mode
		channel.process_mode=Node.PROCESS_MODE_ALWAYS


func _hide(node:Node) -> void:
	if is_instance_valid(node) and node.visible:
		_hidden.append(node)
		node.hide()


func _resize() -> void:
	fit()
	_portrait=bounds.size.y>bounds.size.x
	_dirty=true


func _find_group() -> void:
	var best:=4.8*4.8
	for buddy in get_tree().get_nodes_in_group("companion"):
		if not buddy.is_visible_in_tree():continue
		var dist:=_hero.global_position.distance_squared_to(buddy.global_position)
		if dist<best:
			_pet=buddy
			best=dist
	var head:=_hero.global_position+Vector3.UP*.934
	if _hero.riding_slot()>=0 and _hero.mount and _hero.mount.uses_model():
		_mounted=true
		_pet=_hero.mount
		_flying=_pet._coast_flight
		_heading=_pet.rider_facing()
		_heading.y=0.
		_heading=_heading.normalized()
		head=_hero._model_visual.global_position+Vector3.UP*1.087
		var skeleton:=_hero._model_visual.find_child("*Skeleton*",true,false) as Skeleton3D
		if skeleton:
			var bone:=skeleton.find_bone("Head")
			if bone!=-1:head=skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)+Vector3.UP*.164
		_height=maxf(head.y-_hero.global_position.y+.167,_pet.look_height())
		if is_instance_valid(_pet._model_visual):
			_height=maxf(_height,_pet._model_visual.display_height)
		elif _pet.air:_height=maxf(_height,2.63)
	_subjects=[head,head]
	if _mounted:
		var base:=_hero.global_position
		var face:=base+Vector3.UP*(_height*.744)+_heading*(_height*.414)
		_subjects[0]=base+Vector3.UP*(_height*(.43 if _pet.water_contact() else .523))+_heading*.087
		_subjects.append(face)
	elif _pet:
		var face:=_pet.global_position+Vector3.UP*clampf(_pet.look_height()*.713,.332,1.774)
		_subjects[0]=head.lerp(face,.426)+Vector3.UP*.111
		_subjects.append(face)
	else:
		focus=1
	_centers.assign(_subjects)
	# Actors are paused throughout a portrait. Only track people and their
	# travelling companions, never the signs, benches or terminals in "npc".
	for actor in get_tree().get_nodes_in_group("npc"):
		if not actor is CharacterBody3D or actor==_hero or actor==_pet:continue
		if actor.is_visible_in_tree() and actor.global_position.distance_squared_to(head)<17.*17.:
			_bystanders.append(actor)
	for actor in [_hero,_pet]:
		if actor and is_instance_valid(actor._model_visual):
			var body:Node3D=actor._model_visual
			_gaze[body]=body.transform


func _clear_shot(eye:Vector3)->void:
	# Two sight lines per subject through the front of an upright capsule.
	# Re-evaluate after a pan so people on the far side stay in the picture.
	# Wind-blown fronds extend beyond the collision-free trunk bounds.
	# Test the actual 3D crown between the lens and the portrait group.
	for tree:MeshInstance3D in get_tree().get_nodes_in_group("coast_palm"):
		if not tree.is_visible_in_tree() and not tree in _masked:continue
		var box:=tree.global_transform*tree.get_aabb()
		var foot:=box.position.y
		var crown:=box
		crown.position.y+=box.size.y*.488
		crown.size.y*=.512
		var blocked:=crown.has_point(eye)
		if not blocked and maxf(eye.y,_center.y)>foot:
			for pos:Vector3 in _subjects:
				if crown.intersects_segment(eye,pos)!=null:
					blocked=true
					break
		if blocked and tree.visible:
			_masked.append(tree)
			tree.hide()
		elif not blocked and tree in _masked:
			_masked.erase(tree)
			tree.show()
	for node in _bystanders:
		if not is_instance_valid(node):continue
		var feet:=node.global_position+Vector3.UP*.225
		var hat:=feet+Vector3.UP*1.231
		if node.has_method("look_height"):
			hat=feet+Vector3.UP*clampf(node.look_height()-.16,.23,2.35)
		var overlap:=false
		for i in range(1,_subjects.size()):
			var head:=_subjects[i]
			var body:=_hero if i==1 else _pet
			var low:=body.global_position.lerp(head,.464)
			for mark:Vector3 in [head,low]:
				var sight:=eye.direction_to(mark)
				if (feet-mark).dot(sight)>.307:continue
				var pair:=Geometry3D.get_closest_points_between_segments(eye,mark,feet,hat)
				if pair[0].distance_squared_to(pair[1])<.52*.52:
					overlap=true
					break
			if overlap:break
		if overlap and node.visible:
			_masked.append(node)
			node.hide()
		elif not overlap and node in _masked:
			node.show()
			_masked.erase(node)


func _restore()->void:
	if not _owned:return
	_owned=false
	if is_instance_valid(_flying):_flying.resume()
	if is_instance_valid(_kit):_kit.portrait(false,true)
	for actor in _gaze:
		if is_instance_valid(actor) and "expression" in actor:actor.expression.change(-1)
	for body in _gaze:
		if is_instance_valid(body):body.transform=_gaze[body]
	for node in _masked:
		if is_instance_valid(node):node.show()
	_masked.clear()
	for node in _hidden:
		if is_instance_valid(node):node.show()
	if is_instance_valid(_eye) and is_instance_valid(_rig):
		_rig.transform=_original.body
		_eye.transform=_original.lens
		_eye.fov=_original.fov
		_eye.near=_original.near
		_eye.keep_aspect=_original.keep
		_eye.attributes=_old_lens
		_eye.reset_physics_interpolation()
		if _rig.is_inside_tree():
			RenderingServer.global_shader_parameter_set("main_cam_pos",_eye.global_position)
			_rig._fade_occluders()
			_rig._fade_buildings(.23)
	get_tree().paused=_was_paused
	for channel in _hear:
		if is_instance_valid(channel):channel.process_mode=_hear[channel]


func _exit_tree()->void:
	_restore()


func close()->void:
	if _closed or exposing:return
	_closed=true
	remove_from_group("field_camera")
	hide()
	_restore()
	leave.emit()
	if get_parent() is CanvasLayer and get_parent().name.begins_with("AlbumOverlay"):
		get_parent().queue_free()
	else:
		queue_free()


func _reset()->void:
	looking=false
	pose=0
	_set_expression()
	_arrange()
	focus=0 if _pet else 1
	_center=_subjects[focus]
	var diff:Vector3=_original.position-_hero.global_position-Vector3.UP*1.176
	_yaw=atan2(diff.x,diff.z)
	_rise=clampf(asin(diff.normalized().y),-.078,.367)
	_distance=clampf(diff.length(),3.81,5.67)
	if _pet:_distance=maxf(_distance,2.7+.824*_pet.global_position.distance_to(_hero.global_position))
	# Narrow piers have balustrades. Start above the centre line of the
	# boardwalk and keep subsequent free orbit/pan fully under player control.
	var optic:=get_tree().get_first_node_in_group("coast_station") as Node3D
	if optic and optic.global_position.distance_to(_hero.global_position)<4.8:
		var axis:float=optic.tower.global_position.x
		_rise=.032
		_yaw=PI-asin(clampf((axis-_center.x)/(_distance*cos(_rise)),-.346,.346))
	if _mounted:
		_yaw=atan2(_heading.x,_heading.z)+1.086
		_rise=.18
		_distance=clampf(_height*1.919,4.225,7.81)
		if _flying:
			_yaw-=.145
			_rise=.289
			_distance=4.718
	_angle=43.
	_vertical=.0
	_pan=0.
	looking=_mounted
	_dirty=true


func _zoom(step:float)->void:
	_angle=clampf(_angle*exp(-step*.086),19.,81.)
	_dirty=true
	queue_redraw()


func _frame_scene()->void:
	_yaw=wrapf(_yaw,-PI,PI)
	_rise=clampf(_rise,-.32,1.305)
	var radial:=Vector3(sin(_yaw),0.,cos(_yaw))
	var right:=Vector3(radial.z,0.,-radial.x)
	var target:=_center+right*_pan+Vector3.UP*_vertical
	var far:=_distance*(1.4 if _portrait else 1.)
	var eye:=target+(radial*cos(_rise)+Vector3.UP*sin(_rise))*far
	var terrain:=Game.ground_y(eye,_hero.global_position.y-1.)
	var cape:=get_tree().get_first_node_in_group("coast_cape")
	if cape and eye.x>=22. and absf(eye.z)<20.:terrain=cape.surface(eye.x,eye.z)
	# A deck or an upper storey may be above the photographer's head.
	if terrain<target.y+.074:eye.y=maxf(eye.y,terrain+.193)
	_rig.rotation.y=_yaw
	_eye.global_position=eye
	_eye.look_at(target,Vector3.UP)
	_eye.fov=_angle
	_eye.reset_physics_interpolation()
	_lens.dof_blur_far_enabled=_blur_ok and _shallow
	_lens.dof_blur_far_distance=eye.distance_to(target)+.786
	_lens.dof_blur_far_transition=3.73
	_lens.dof_blur_amount=.145
	for actor in _gaze:
		if not is_instance_valid(actor):continue
		var offset:Vector3=eye-actor.global_position
		if looking and not _mounted:actor.rotation.y=atan2(offset.x,offset.z)
	if _mounted and is_instance_valid(_kit):_kit.seated_gaze(eye,_subjects[1],looking)
	if is_instance_valid(_flying):_flying.frame(eye,looking)
	RenderingServer.global_shader_parameter_set("main_cam_pos",eye)
	_rig._fade_occluders()
	_clear_shot(eye)
	_rig._fade_buildings(.181)
	_settle=.263
	_dirty=false
	queue_redraw()

func _say(note:String)->void:
	_notice=note
	_life=2.49
	queue_redraw()


func _save_dir()->bool:
	album=Album.ensure(album)
	return not album.is_empty()


func _open_album()->void:
	if _is_web:return
	if _save_dir() and OS.shell_open(album)==OK:return
	_say(album)


func shutter()->void:
	if exposing or _closed:return
	exposing=true
	_flash=0.
	if _dirty:_frame_scene()
	queue_redraw()
	# Wait for both the 3D changes and the clean canvas. No camera controls,
	# assist grid, toast or flash are baked into a photo.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():return
	var picture:=get_viewport().get_texture().get_image()
	if not _is_web:_save_dir()
	last_path=Album.export_png(picture,album)
	var saved:=not last_path.is_empty()
	if saved:
		picture.resize(170,maxi(1,roundi(170.*picture.get_height()/picture.get_width())),Image.INTERPOLATE_LANCZOS)
		_thumb=ImageTexture.create_from_image(picture)
	exposing=false
	_flash=.312
	if saved:
		_shutter.play()
		if _is_web:
			_say("已导出照片" if zh else "Photo exported")
		else:
			_say("已保存至听澜相册 · O 打开" if zh else "Saved to Tide Album · O to open")
		printed.emit(last_path)
	else:
		_say("保存失败，请检查相册目录" if zh else "Could not write the photo")


func _process(dt:float)->void:
	if _closed or not _owned or exposing:return
	var v:=Input.get_vector("pk_left","pk_right","pk_up","pk_down")
	if v.length()>.03:
		_yaw-=v.x*dt*1.748
		_rise-=v.y*dt*.781
		_dirty=true
	var scroll:=Input.get_axis("pk_prev","pk_next")
	if absf(scroll)>.12:_zoom(scroll*dt*9.2)
	if _dirty:_frame_scene()
	elif _settle>0.:
		_settle-=dt
		_rig._fade_buildings(dt)
	if _life>0. or _flash>0.:
		_life=maxf(.0,_life-dt)
		_flash=maxf(.0,_flash-dt)
		queue_redraw()


func _command(index:int)->void:
	if exposing or _closed:return
	match index:
		0:
			close()
			return
		1:
			shutter()
			return
		2:
			frame=choices[(choices.find(frame)+1)%choices.size()]
		3:
			looking=not looking
			_arrange()
		4:
			if _pet:
				focus=(focus+1)%_subjects.size()
				_center=_subjects[focus]
				_pan=.0
				_vertical=.0
			else:
				_say("伙伴在身边时可切换构图" if zh else "Bring a partner to change subjects")
		5:
			if _blur_ok:_shallow=not _shallow
			else:_say("当前渲染模式不支持景深" if zh else "Depth of field unavailable")
		6:clean=not clean
		7:show_grid=not show_grid
		8:_reset()
		9:_zoom(1.72)
		10:_zoom(-1.72)
		11:_open_album()
		12:
			pose=(pose+1)%3
			if not looking:
				looking=true
				_arrange()
			_set_expression()
		_:return
	_dirty=true
	queue_redraw()


func _input(e:InputEvent)->void:
	if _closed or not _owned:return
	get_viewport().set_input_as_handled()
	if exposing:return
	if e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouseMotion:
		_pointer(e)
		return
	if e is InputEventMagnifyGesture:
		_zoom((e.factor-1.)*10.)
		return
	if e is InputEventPanGesture:
		_zoom(-e.delta.y*.217)
		return
	if e is InputEventJoypadButton and e.pressed:
		_pad=true
		if e.button_index==JOY_BUTTON_Y:_command(2)
		elif e.button_index==JOY_BUTTON_X:_command(3)
		elif e.button_index==JOY_BUTTON_RIGHT_STICK:_command(4)
		elif e.button_index==JOY_BUTTON_LEFT_STICK:_command(6)
		elif e.button_index==JOY_BUTTON_BACK:_command(12)
	if e.is_action_pressed("pk_back") or e.is_action_pressed("photo"):
		_command(0)
	elif e.is_action_pressed("pk_ok") or e.is_action_pressed("pk_pause"):
		_command(1)
	elif e is InputEventKey and e.pressed and not e.echo:
		_pad=false
		match e.keycode:
			KEY_ESCAPE:_command(0)
			KEY_KP_ENTER:_command(1)
			KEY_F:_command(2)
			KEY_X:_command(3)
			KEY_SPACE:_command(4)
			KEY_B:_command(5)
			KEY_H:_command(6)
			KEY_G:_command(7)
			KEY_R:_command(8)
			KEY_O:_command(11)
			KEY_V:_command(12)
			KEY_PLUS,KEY_EQUAL:_command(9)
			KEY_MINUS:_command(10)
			KEY_J:_pan=clampf(_pan-.18,-2.,2.)
			KEY_L:_pan=clampf(_pan+.18,-2.,2.)
			KEY_I:_vertical=clampf(_vertical+.14,-.665,2.43)
			KEY_K:_vertical=clampf(_vertical-.14,-.665,2.43)
		_dirty=true
		queue_redraw()


func _hit(at:Vector2)->int:
	if clean:return 6
	for i in BUTTONS.size():
		if i==11 and _is_web:continue
		var r:=Vector2(43,30)
		if i==1:r=Vector2(46,46)
		if i in [2,3]:r=Vector2(99,33)
		if i in [4,5]:r=Vector2(74,33)
		if Rect2(BUTTONS[i]-r,2.*r).has_point(at):return i
	return -1


func _pointer(e:InputEvent)->void:
	var at:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
	var hit:=_hit(at)
	if hit!=_hover:
		_hover=hit
		queue_redraw()
	var touch:=e is InputEventScreenTouch or e is InputEventScreenDrag
	if touch:_touch=true
	var id:int=e.index if touch else -2
	if e is InputEventScreenDrag or e is InputEventMouseMotion:
		if touch and _fingers.has(id):
			var previous:Vector2=_fingers[id]
			_fingers[id]=at
			if _fingers.size()==2:
				var other:Vector2=_fingers.values()[0] if _fingers.keys()[0]!=id else _fingers.values()[1]
				_zoom((at.distance_to(other)-previous.distance_to(other))*.041)
				_slip=99.
				_pressed=-1
				return
		if _finger==id:
			var shift:Vector2=e.relative/frame_ratio
			_slip+=shift.length()
			if _pressed<0 or clean:
				if _drag:
					_pan=clampf(_pan-shift.x*.006,-2.,2.)
					_vertical=clampf(_vertical+shift.y*.006,-.665,2.43)
				else:
					_yaw-=shift.x*.00613
					_rise+=shift.y*.00477
				_dirty=true
		return
	if touch:
		if e.pressed:_fingers[id]=at
		else:_fingers.erase(id)
		if _fingers.size()>1:
			_pressed=-1
			return
	elif e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed:_zoom(e.factor*(1. if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1.))
		return
	elif e.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:return
	if e.pressed:
		_finger=id
		_drag=not touch and (e.button_index==MOUSE_BUTTON_RIGHT or e.shift_pressed)
		_slip=.0
		_pressed=hit
	elif _finger==id:
		_finger=-1
		if _slip<9. and _pressed==hit:_command(hit)
		_pressed=-1

func _draw()->void:
	if not _owned:return
	if frame==1:_postcard()
	if frame==2:_silk()
	if frame>=3 and frame<6:_summer(frame-3)
	if frame==6:_workshops()
	if frame==7:_pilot_card()
	if frame==8:preload("res://scripts/coast/garden_frame.gd").border(self)
	if exposing:return
	if not clean:
		if show_grid:
			for k in [1.,2.]:
				var point:Vector2=bounds.position+bounds.size*k/3.
				draw_line(Vector2(point.x,bounds.position.y),Vector2(point.x,bounds.end.y),Color("fffee479"),1.,true)
				draw_line(Vector2(bounds.position.x,point.y),Vector2(bounds.end.x,point.y),Color("fffee479"),1.,true)
		_controls()
	if _life>0.:
		var box:=Vector2(640,136)
		pill(box,Vector2(396,72),Color("0c323cfa"),GOLD,12,true)
		caption(_notice,box+Vector2(43,0),18,MILK,271.)
		if _thumb:
			var thumb:=_thumb.get_size()
			thumb*=minf(96./thumb.x,56./thumb.y)
			draw_texture_rect(_thumb,Rect2(box+Vector2(-139,0)-.5*thumb,thumb),false)
	if _flash>.001:draw_rect(bounds,Color(1.,.975,.937,_flash*2.36))


func _small_button(index:int,title:String,key:String,on:=false)->void:
	var hot:=index==_hover
	var at:Vector2=BUTTONS[index]
	var width:=78. if index>=6 else (183. if index in [2,3] else 150.)
	pill(at,Vector2(width,43. if index>=6 else 52.),Color("155457e7") if on else Color("082c35d9"),GOLD if hot else Color(JADE,.611 if on else .29),21,hot)
	var label:=title
	if not key.is_empty() and not _touch:label=key+"  "+label
	caption(label,at,18 if index<6 else 16,GOLD if hot else (JADE if on else MILK),width-17.)


func _controls()->void:
	var place:=Vector2(243,62)
	pill(place,Vector2(366,53),Color("082832e6"),Color(JADE,.425),26,true)
	var c:=place+Vector2(-152,0)
	for j in 6:
		var a:=j*TAU/6.
		stroke([c+Vector2.from_angle(a)*15.,c+Vector2.from_angle(a+.64)*7.1,c+Vector2.from_angle(a+1.05)*15.],GOLD,2.)
	caption("拾景" if zh else "Lens",c+Vector2(55,0),21,MILK,66.)
	draw_line(place-Vector2(48,13),place-Vector2(48,-13),Color(JADE,.49),1.2)
	caption(_place,place+Vector2(16,0),18,JADE,116.)
	caption("%d mm"%roundi(13.5/tan(deg_to_rad(_angle*.5))),place+Vector2(126,0),16,MILK,80.)
	var exit_at:Vector2=BUTTONS[0]
	draw_circle(exit_at,24.,Color("082832e6"),true,-1.,true)
	orbit(exit_at,24.,24.,GOLD if _hover==0 else Color(JADE,.5),1.6)
	for side in [-1.,1.]:
		draw_line(exit_at-Vector2(8.,8.*side),exit_at+Vector2(8.,8.*side),MILK,2.3,true)
	for i in [9,10]:
		var spot:Vector2=BUTTONS[i]
		draw_circle(spot,27.,Color("082832c7"),true,-1.,true)
		orbit(spot,27.,27.,GOLD if _hover==i else Color(JADE,.41),1.2)
		draw_line(spot-Vector2(9,0),spot+Vector2(9,0),MILK,2.,true)
		if i==9:draw_line(spot-Vector2(0,9),spot+Vector2(0,9),MILK,2.,true)
	_small_button(2,(CN_FRAMES if zh else EN_FRAMES)[frame],"Y" if _pad else "F",frame!=0)
	_small_button(3,("看镜头" if zh else "Look here"),"X",looking)
	_small_button(4,(CN_FOCUS if zh else EN_FOCUS)[focus],"R3" if _pad else ("空格" if zh else "Space"),focus!=0)
	if _blur_ok:_small_button(5,("景深" if zh else "Blur"),"" if _pad else "B",_shallow)
	_small_button(6,"隐藏" if zh else "Hide","L3" if _pad else "H")
	_small_button(7,"网格" if zh else "Grid","" if _pad else "G",show_grid)
	_small_button(8,"复位" if zh else "Reset","" if _pad else "R")
	if not _is_web:_small_button(11,"相册" if zh else "Album","" if _pad else "O")
	_small_button(12,(["表情","笑眼","挥手"] if zh else ["Pose","Smile","Wave"])[pose],"" if _pad else "V",pose!=0)
	var key:=("A" if _pad else ("S" if not _touch else ""))
	var center:Vector2=BUTTONS[1]
	draw_circle(center,41.,Color("03212e85"),true,-1.,true)
	orbit(center,41.,41.,MILK,2.78)
	draw_circle(center,34.,GOLD if _hover==1 else MILK,true,-1.,true)
	caption(key,center,24,INK,54.,false)
	if _touch:
		orbit(center,21.,21.,INK,1.5)
	var help:="拖动旋转    右键平移    滚轮变焦    S 拍照    A 返回" if zh else "Drag to orbit     Right drag to pan     Scroll to zoom     S Shutter     A Back"
	if _pad:
		help="摇杆旋转    LB / RB 变焦    A 快门    B 返回" if zh else "Stick to orbit    LB / RB to zoom    A Shutter    B Back"
	elif _touch:
		help="单指旋转    双指缩放    点按白色快门拍照" if zh else "Drag to orbit    Pinch to zoom    Tap the shutter"
	pill(Vector2(640,562),Vector2(512 if zh else 607,31),Color("072c38bd"))
	caption(help,Vector2(640,562),15,MILK,492. if zh else 580.)
	if not unlocked:
		var seals:=Seal.progress()
		pill(Vector2(223,584),Vector2(168,27),Color("202e31dd"))
		caption(("听澜印    %d / 3" if zh else "Seals    %d / 3")%seals,Vector2(223,584),14,GOLD,148.)


func _matte(color:Color,w:float,base:float)->void:
	var a:=bounds.position
	var b:=bounds.end
	draw_rect(Rect2(a,Vector2(bounds.size.x,w)),color)
	draw_rect(Rect2(a.x,b.y-base,bounds.size.x,base),color)
	draw_rect(Rect2(a.x,a.y+w,w,b.y-a.y-w-base),color)
	draw_rect(Rect2(b.x-w,a.y+w,w,b.y-a.y-w-base),color)


func _postcard()->void:
	var paper:=Color("faf1da")
	_matte(paper,20.,77.)
	var center:=Vector2(bounds.get_center().x,bounds.end.y-39.)
	var x1:=bounds.position.x+54.
	var x2:=bounds.end.x-58.
	var sky:=Color("2b7171")
	for r in [2.,8.,14.]:
		orbit(Vector2(x1,center.y),r,r,sky,1.5)
	draw_line(Vector2(x1+31,center.y-14),Vector2(x1+31,center.y+14),Color("b08652"),1.4)
	caption(_place,Vector2(x1+142,center.y),25,INK,201.,false)
	caption("沿  途  手  札" if zh else "F I E L D   N O T E S",center,19,sky,279.,false)
	caption(_clock,Vector2(x2-103,center.y),22,INK,110.,false)
	_chop(Vector2(x2,center.y),23.)
	for v in [1.,-1.]:
		draw_line(center+Vector2(v*148.,0),center+Vector2(v*236.,0),Color("be864c"),1.,true)
		jewel(center+Vector2(v*148.,0),3.,sky)


func _chop(at:Vector2,r:float)->void:
	var red:=Color("b53624")
	pill(at,Vector2.ONE*r*2.,red,red,5)
	pill(at,Vector2.ONE*(r*2.-6.),red,Color("ffdb98"),3)
	for i in 4:
		var corner:=Vector2(-1. if i%2==0 else 1.,-1. if i<2 else 1.)
		caption(["山","海","同","行"][i],at+corner*(r*.394),int(r*.701),Color("fff1cb"),r*.774,false)


func _silk()->void:
	var ink:=Color("0b3541")
	var wire:=Color("f6d398")
	_matte(ink,13.,13.)
	var a:=bounds.position
	var b:=bounds.end
	draw_rect(bounds.grow(-6.),Color("b58b59"),false,1.3,true)
	draw_rect(bounds.grow(-13.),wire,false,2.,true)
	for u in [-1.,1.]:
		for v in [-1.,1.]:
			var x:=a.x if u==1. else b.x
			var y:=a.y if v==1. else b.y
			var corner:=Vector2(x,y)
			var signv:=Vector2(u,v)
			var pts:=[]
			for p in [Vector2(94,13),Vector2(75,13),Vector2(75,23),Vector2(49,23),Vector2(49,40),Vector2(28,40),Vector2(28,28),Vector2(40,28),Vector2(40,49),Vector2(23,49),Vector2(23,75),Vector2(13,75),Vector2(13,94)]:
				pts.append(corner+signv*p)
			stroke(pts,Color("0c2b37be"),4.7)
			stroke(pts,wire,1.82)
			jewel(corner+signv*Vector2(73,13),4.,wire,1.51)
	var right:=Vector2(b.x-84,b.y-65)
	_chop(right,26.)
	for n in 5:
		var crest:=right-Vector2(39+33*n,-22)
		for tier in 3:
			var arc:=7.+4.*tier
			orbit(crest,arc,arc,Color("fff2cde0"),1.71,PI,PI,29)
	var title:=a+Vector2(75,144)
	pill(title,Vector2(52,148),Color("0d3a40e6"),wire,22,true)
	orbit(title-Vector2(0,48),9.,9.,wire,1.46)
	jewel(title-Vector2(0,48),4.3,wire)
	caption("听",title-Vector2(0,13),28,MILK,45.)
	caption("澜",title+Vector2(0,23),28,MILK,45.)
	jewel(title+Vector2(0,54),4.,wire,1.61)

# A photo pose moves only the render rig. The follower's physics body, trail,
# action timers and party state are never changed. Try the nearer shoulder first.
func _arrange()->void:
	for actor in _gaze:
		if is_instance_valid(actor):actor.transform=_gaze[actor]
	_subjects.assign(_centers)
	_center=_subjects[focus]
	if _mounted or not looking or not _pet or not is_instance_valid(_pet._model_visual):return
	var pet_model:Node3D=_pet._model_visual
	var home:=_hero.global_position
	var radial:=Vector3(sin(_yaw),0.,cos(_yaw))
	var side:=Vector3(radial.z,0.,-radial.x)
	var along:=side.dot(_pet.global_position-home)
	var gap:=clampf(.919+_pet.look_height()*.269,1.096,1.798)
	if along<0.:side=-side
	for factor in [1.,-1.]:
		var point:Vector3=home+side*gap*factor+radial*.28
		point.y=Game.ground_y(point,home.y-2.)
		if absf(point.y-home.y)>.416:continue
		var up:=Vector3.UP*.634
		var q:=PhysicsRayQueryParameters3D.create(home+up,point+up+side*.21*factor,1,[_pet.get_rid(),_hero.get_rid()])
		if not _hero.get_world_3d().direct_space_state.intersect_ray(q).is_empty():continue
		var shift:=point-_pet.global_position
		pet_model.global_position+=shift
		pet_model.reset_physics_interpolation()
		_subjects[2]+=shift
		_subjects[0]=_subjects[1].lerp(_subjects[2],.45)+Vector3.UP*.103
		_center=_subjects[focus]
		return

func _set_expression()->void:
	if is_instance_valid(_kit):_kit.portrait(pose==2,false,pose==1)
	for actor in _gaze:
		if is_instance_valid(actor) and "expression" in actor:
			var is_player:bool=actor==_hero._model_visual
			var smile:=pose==1 or (pose==2 and not is_player)
			actor.expression.change(3 if smile else 0)

func _summer(slot:int)->void:
	var peel:Color=[Color("f89524"),Color("93be38"),Color("f06958")][slot]
	var fruit:Color=[Color("ffb229"),Color("dbea6c"),Color("ffab81")][slot]
	var paper:=Color("fff1cf")
	var leaf:=Color("225f50")
	var text:String=(CN_FRAMES if zh else EN_FRAMES)[slot+3]
	var left:=bounds.position.x
	var bottom:=bounds.end.y
	_matte(paper,16.,81.)
	# Small scalloped valance echoing the canvas over the press.
	for j in ceili(bounds.size.x/53.):
		var here:=Vector2(left+26.5+53.*j,bounds.position.y-11.)
		var c:=fruit if j%2==0 else paper
		draw_rect(Rect2(here.x-26.5,here.y,53.,22.),c)
		draw_circle(here+Vector2(0,21),26.5,c,true,-1.,true)
	for s in [-1.,1.]:
		var c:=Vector2(bounds.get_center().x+s*(bounds.size.x*.5-62),bottom-66.)
		draw_circle(c,44.,paper,true,-1.,true)
		draw_circle(c,40.,peel,true,-1.,true)
		draw_circle(c,35.,paper,true,-1.,true)
		draw_circle(c,31.,fruit,true,-1.,true)
		for j in 9:
			var dir:=Vector2.from_angle(TAU*j/9.+slot*.349)
			draw_line(c,c+dir*33,paper,2.8,true)
		draw_circle(c,5.,paper,true,-1.,true)
		for side in [-1.,1.]:
			draw_set_transform(c+Vector2(side*19.,-44.),-.576*side,Vector2(1.,.37))
			draw_circle(Vector2.ZERO,19.,leaf,true,-1.,true)
			draw_set_transform(Vector2.ZERO)
	var center:=Vector2(bounds.get_center().x,bottom-40.)
	caption(_place,Vector2(left+206,center.y),23,leaf,174.,false)
	caption(_clock,Vector2(bounds.end.x-209,center.y),24,leaf,173.,false)
	pill(center,Vector2(251.,46.),leaf,peel,23,false,2)
	caption(("风橘小站  ·  " if zh else "Yuzu   /   ")+text,center,20,paper,213.,false)
	for s in [-1.,1.]:
		draw_line(center+Vector2(157*s,0.),center+Vector2(277*s,0.),peel,1.3,true)
		if Game.flags.get("coast_juice_star_"+str(slot),false):
			for k in 3:star(center+Vector2(s*(182+k*34),0),9.,peel)

func _workshops()->void:
	var stamps:=preload("res://scripts/coast/curio_station.gd")
	var count:=stamps.progress()
	var ink:=Color("152f32")
	var edge:=Color("fff0c9")
	var seal:=Color("d0593d") if count<18 else Color("d89c30")
	var leaf:=GOLD if count==18 else Color("fff2c6")
	_matte(leaf,17.,17.)
	_matte(ink,14.,14.)
	for side in [-1,1]:
		var u:float=bounds.get_center().x+float(side)*(bounds.size.x*.5-29)
		for top in [-1,1]:
			var corner:=Vector2(u,bounds.get_center().y+top*(bounds.size.y*.5-29))
			var step:=Vector2(-side,-top)
			for k in 3:
				var start:=corner+step*Vector2(11,11)*k
				var line:=[start+step*Vector2(0,50-9*k),start,start+step*Vector2(50-9*k,0)]
				stroke(line,ink,4.)
				stroke(line,edge,1.81)
	var tag:=bounds.end-Vector2(104,119)
	pill(tag,Vector2(76,146),seal,edge,10,true,2)
	for j in 4:
		caption(["玉","虹","百","工"][j],tag+Vector2(0,j*29-43),27,edge,49.,false)
	var length:=100.+27.*count
	var base:=bounds.position+Vector2(98.,bounds.size.y-77.)
	pill(base+Vector2(length*.5,0.),Vector2(length+30,45),Color("142b2fea"),leaf,22)
	for j in range(count):
		var at:=base+Vector2(19+j*27.,0.)
		orbit(at,9.,9.,leaf,1.5)
		jewel(at,4.,seal,1.51)
	caption("%02d / 18"%count,base+Vector2(length-41.,0),16,leaf,85.,false)

func _pilot_card()->void:
	var tide:=Color("103f50")
	var leaf:=Color("ffda8a")
	var shell:=Color("fff4d8")
	var left:=bounds.position
	var right:=bounds.end
	_matte(shell,19.,85.)
	_matte(tide,15.,81.)
	var centre:=Vector2(bounds.get_center().x,right.y-42.)
	for side in [-1.,1.]:
		var x:float=centre.x+side*(bounds.size.x*.5-28.)
		var cap:=Vector2(x,left.y+29.)
		stroke([cap+Vector2(-86.*side,0.),cap,cap+Vector2(0.,86.)],leaf,2.)
		star(cap+Vector2(-14.*side,14.),8.,shell)
		var n:=floori((bounds.size.x*.5-176.)/46.)
		for i in n:
			var start:=Vector2(x-side*(23.+46.*i),centre.y+14.)
			for j in 2:
				orbit(start+Vector2(0.,j*6.),22.,17.,Color("64aca9"),1.6,PI,PI,24)
		for i in 3:star(centre+Vector2(side*(100.+19.*i),0.),5.4-float(i)*.91,leaf)
	caption("平 安 归 港" if zh else "SAFE HARBOUR",centre,26,shell,183.,false)
	var wax:=Vector2(right.x-107.,right.y-107.)
	draw_circle(wax,51.,Color("bf4e39"),true,-1.,true)
	orbit(wax,47.,47.,shell,2.)
	orbit(wax,41.,41.,leaf,1.)
	for i in 3:
		var hull:=wax+Vector2(0,(i-1)*19)
		draw_line(hull+Vector2(-24.,9.),hull+Vector2(24.,9.),shell,2.,true)
		var s:=(-1. if i==1 else 1.)
		draw_colored_polygon(PackedVector2Array([hull+Vector2(-17.*s,5.),hull+Vector2(11.*s,5.),hull+Vector2(11.*s,-7.)]),leaf)
