extends "res://scripts/coast/glass_canvas.gd"
## Illustrated route finder for the local demo. It lives outside the streamed
## world so changing district or entering an interior cannot discard the book.
const Tour := preload("res://scripts/coast/itinerary.gd")
const PAPER := Color("f5ecd4")
const PINE := Color("103c3e")
const BRASS := Color("c4914a")
const RED := Color("b84930")
const SEAGLASS := Color("67bca8")
const Trails:=Tour.Trails
const LIST_BUTTON:=100
var _core_cursor:=0
var _trail_cursor:=Tour.FIELD_START
var _window_start:=Tour.FIELD_START
var _travel_guest:RefCounted
var _before_guest:RefCounted
var _permits:={}
var _reordered:=false
var _rental:=0
var _last_rental:=0
const JOURNEY_THEME:="music/tides_of_wind"
var _aboard:=false
var index := 0
var actor := 0
var hour := 0
var here := -1
var _live_actor := -1
var _live_hour := 0
var _hover := -1
var _clock := 0.
var _loading := false
var _fade := 1.
var _photo: Texture2D
var _last: Texture2D
var _loaded := {}
var _stamp := {}
var _atlas:Control
var _font: Font
var _moving := false
var _reveal := 0.
var _was_ready := false
var _clip: AudioStreamPlayer
var _post: AudioStreamPlayer
var _hud: CanvasLayer
var _title:Callable
var _item:=0
var _last_item:=0
var _products:Dictionary={}
const STAMP:=preload("res://scripts/coast/curio_station.gd")
const GALLERY:=preload("res://scripts/coast/curio_view.gd")
const HOUSE:=preload("res://scripts/coast/salon.gd")
var _cover: Dictionary = {}
# The fully opaque page needs no 3D draw. Preserve the user's pacing and
# viewport state, also on teardown during streaming or a window close.
func _paper(active:bool) -> void:
	if active:
		if not _cover.is_empty():return
		_cover = {"fps":Engine.max_fps,"sleep":OS.low_processor_usage_mode_sleep_usec,
			"idle":OS.low_processor_usage_mode,"flat":get_viewport().disable_3d}
		get_viewport().disable_3d = true
		Engine.max_fps=30 if Engine.max_fps<1 else mini(Engine.max_fps,30)
		OS.low_processor_usage_mode=true
		OS.low_processor_usage_mode_sleep_usec=16600
	elif not _cover.is_empty():
		get_viewport().disable_3d=_cover.flat
		Engine.max_fps=_cover.fps
		OS.low_processor_usage_mode_sleep_usec=_cover.sleep
		OS.low_processor_usage_mode=_cover.idle
		_cover.clear()

func _exit_tree() -> void:
	_paper(false)

static func mount(tree: SceneTree, pick: int, avatar: int, period: int, fresh: bool, story:Callable=Callable()) -> void:
	var top := CanvasLayer.new()
	top.name = "CoastPreview"
	top.layer = 106
	tree.root.add_child(top)
	var book = new()
	book.index = pick
	book.actor = avatar
	book.hour = period
	book._title=story
	if not fresh:
		book.here = pick
		book._live_actor = avatar
		book._live_hour = period
		book._stamp[pick] = true
	top.add_child(book)

func _ready() -> void:
	name = "TravelBook"
	focus_mode = FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("travel_book")
	get_viewport().size_changed.connect(fit)
	_font = UiKit.header_font()
	fit()
	_post = AudioStreamPlayer.new()
	_post.bus = "SFX"
	_post.volume_db = -12.
	_post.stream = preload("res://assets/coast/sound/stamp.wav")
	add_child(_post)
	_clip = AudioStreamPlayer.new()
	_clip.bus = "Music"
	_clip.volume_db = -10.
	var workshop_start := "--coast-workshops" in OS.get_cmdline_user_args()
	_clip.stream = preload("res://assets/audio/music/workshop_ledger.ogg") if workshop_start else preload("res://assets/audio/music/garden_tide.ogg")
	add_child(_clip)
	if here < 0:
		_open()
		if workshop_start:
			_select(Tour.ARCADE)
			_item=1
	else:
		visible = false

func _ready_field() -> bool:
	var watch := get_tree().get_first_node_in_group("wrist_launcher")
	return is_instance_valid(watch) and not is_instance_valid(watch.dial) and watch._available(here>=Tour.FIELD_START)

func _open() -> void:
	if here>=0:
		if not _ready_field():return
		index = here
		_item = _last_item
		_rental = _last_rental
		actor = _live_actor
		hour = _live_hour
		var watch := get_tree().get_first_node_in_group("wrist_launcher")
		_hud = watch.get_parent() as CanvasLayer
		Game.get_player().controls_enabled = false
		Game.menu_open = true
		_hud.set_overworld_hud_visible(false)
	else:
		_clip.play()
	visible = true
	_paper(true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_hover = -1
	_clock = 0.
	_reveal = 0.
	_select(index)
	_last = null
	_fade = 1.
	queue_redraw()

# The desktop mixer keeps a playback reference for a few ticks after stop.
# Drain only the preview scene. Game progress and volume preferences are
# unaffected, including when the window closes inside the relay.
func finish_preview() -> void:
	_paper(false)
	_loading = true
	SaveGame.enabled = false
	var tree := get_tree()
	tree.paused = true
	var mixer_end := Time.get_ticks_msec() + 229
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for node in tree.root.find_children("*",kind,true,false):
			node.stop()
	# Sound runs on wall time, even if a fixed-step export is faster.
	while Time.get_ticks_msec() < mixer_end:
		OS.delay_msec(5)
		await tree.process_frame
	# A ticket to a port can start prefetching the next sea route just
	# before quit. Let the outstanding texture requests collect their get().
	const Sprites = preload("res://scripts/pokemon_sprites.gd")
	var cutoff := Time.get_ticks_msec() + 2200
	while Time.get_ticks_msec() < cutoff and (not Sprites._preparing.is_empty() or not Sprites._full_loading.is_empty() or not Sprites._icons_preparing.is_empty()):
		await tree.process_frame

func _close() -> void:
	if _loading:return
	_paper(false)
	if here<0:
		Analytics.quit_game()
		return
	Game.menu_open = false
	if is_instance_valid(_hud):_hud.set_overworld_hud_visible(true)
	var p := Game.get_player()
	if is_instance_valid(p):p.controls_enabled = true
	visible = false
	_hud = null
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _upper()->int:
	return Tour.FIELD_START if index>=Tour.FIELD_START else 0


func _total()->int:
	return Trails.LIST.size() if index>=Tour.FIELD_START else Tour.FIELD_START


func _first()->int:
	if index<Tour.FIELD_START:return 0
	return _window_start


func _move(delta:int)->void:
	_select(_upper()+posmod(index-_upper()+delta,_total()))


func _select(i: int) -> void:
	index=clampi(i,0,Tour.FIELD_START+Trails.LIST.size()-1)
	if index>=Tour.FIELD_START:
		_trail_cursor=index
		_window_start=clampi(_window_start,index-13,index)
	else:_core_cursor=index
	if index!=Tour.ARCADE:_item=0
	_last = _photo
	var path:=Tour.card_path(index)
	if not _loaded.has(index):
		_loaded[index] = load(path) if ResourceLoader.exists(path) else preload("res://assets/coast/cloudbook.png")
	_photo = _loaded[index]
	_fade = 0. if _last and _last!=_photo else 1.
	queue_redraw()

func _has_story() -> bool:
	return here<0 and _title.is_valid()

func _story() -> void:
	if not _has_story() or _loading:return
	_loading=true
	var top:=get_parent()
	var dim:=_clip.create_tween()
	dim.tween_property(_clip,"volume_db",-44.,.28)
	await dim.finished
	_clip.stop()
	_paper(false)
	if _title.call()==OK:
		top.queue_free()
	else:
		_loading=false
		_clip.volume_db=-10.
		_open()
		push_error("Could not open the native game title")

# Preview-only loan. Crew changes are applied before the transition, which
# respawns each field companion from its party slot. No saves are enabled.
func _vehicle(stop:Array)->String:
	if index<Tour.FIELD_START:return ""
	if _rental==1:return "Dragonite"
	if _rental==2:return "Arcanine"
	return "Lapras" if stop[0] in Trails.SEA else ""


func _trade(a:RefCounted,b:RefCounted)->bool:
	var slots:Array=Game.party
	var loc:=slots.find(a)
	if loc==-1:
		slots=Game.state.box
		loc=slots.find(a)
	if loc<0:return false
	slots[loc]=b
	return true


func _check_in()->void:
	if not _travel_guest:return
	if _reordered:
		# A companion already in the preview party was moved to the lead.
		# Restore the two identities even if the player changed their order.
		for slots:Array in [Game.party,Game.state.box]:
			var slot:=slots.find(_travel_guest)
			if slot>=0:
				if _trade(_before_guest,_travel_guest):slots[slot]=_before_guest
				break
	elif not _trade(_travel_guest,_before_guest):
		if Game.party.size()<6:Game.party.append(_before_guest)
		else:Game.state.box.append(_before_guest)
	for key:String in _permits:
		if _permits[key][0]:Game.flags[key]=_permits[key][1]
		else:Game.flags.erase(key)
	_permits.clear()
	_reordered=false
	_travel_guest=null
	_before_guest=null


func _excursion_crew(species:String)->void:
	var person:=Game.get_player()
	if is_instance_valid(person) and person.riding_slot()>=0:person.stow_mount()
	if species.is_empty() and not _travel_guest:return
	if _travel_guest and _travel_guest.species==species and Game.party.find(_travel_guest)==0 and _travel_guest.hp>0:return
	_check_in()
	if not species.is_empty() and not Game.party.is_empty():
		_before_guest=Game.party[0]
		var slot:int=Game.party.find_custom(func(mon):return mon.species==species and mon.hp>0 and not mon.egg)
		if slot>=0:
			_reordered=true
			_travel_guest=Game.party[slot]
			Game.party[slot]=_before_guest
		else:
			_travel_guest=preload("res://scripts/stats/mon.gd").create(species,36)
			_travel_guest.owner="player"
		Game.party[0]=_travel_guest
		if species in ["Lapras","Dragonite"]:
			var key:="volcano_badge" if species=="Dragonite" else "soul_badge"
			_permits[key]=[Game.flags.has(key),Game.flags.get(key)]
			Game.flags[key]=true
	Game.party_changed.emit()


func _take_seat()->void:
	var p:=Game.get_player()
	if not p or not _travel_guest or Game.party.find(_travel_guest)!=0:return
	var origin:=p.global_position
	var row:int=p.row
	if p.mount_up(0):
		p.global_position=origin
		p.row=row
		Transitions.reset_interp(p)
		Game.get_camera_rig().snap()


func _travel() -> void:
	if _loading:return
	_paper(false)
	_loading = true
	_clock = 0.
	_post.play()
	var stop: Array = Tour.stop_at(index)
	var initial := here<0
	var change := not initial and actor!=_live_actor
	if initial:
		var tw := _clip.create_tween()
		tw.tween_property(_clip,"volume_db",-44.,.39)
		tw.tween_callback(_clip.stop)
	await get_tree().create_timer(.245).timeout
	if not is_inside_tree():return
	SaveGame.enabled = false
	Game.menu_open = false
	if is_instance_valid(_hud):_hud.set_overworld_hud_visible(true)
	_hud = null
	Tour.select_avatar(actor)
	if initial:
		_title=Callable()
		TranslationServer.set_locale("zh_CN")
		Debug.no_trainers=true
		Debug.no_encounters=true
		Debug.fps_on=false
		Game._apply_checkpoint(Game.CHECKPOINTS.pallet)
		Tour.prepare_party()
	_excursion_crew(_vehicle(stop))
	Game.biking = false
	await Transitions.go_to(Tour.WORLD,String(stop[4]),true,.20,change)
	SaveGame.enabled = false
	await Tour.stage(index,hour,_item)
	if index>=Tour.FIELD_START and _rental!=0:_take_seat()
	_last_rental=_rental if index>=Tour.FIELD_START else 0
	_last_item=_item
	here = index
	_live_hour = hour
	_live_actor = actor
	_stamp[index] = true
	var p := Game.get_player()
	if is_instance_valid(p):p.controls_enabled = false
	var enter := create_tween()
	enter.tween_property(self,"modulate:a",0.,.29)
	await enter.finished
	_loading = false
	modulate = Color.WHITE
	_close()
	if stop[0]=="race":
		for frame in 500:
			await get_tree().process_frame
			if _ready_field():
				get_tree().get_first_node_in_group("wrist_launcher").play_relay(false)
				break
	print("COAST_VISIT ",stop[0]," ",Tour.AVATARS[actor]," ",Tour.PERIODS[hour][3])

func _ride_music()->void:
	# Only this temporary book owns the layer. Preserve the current area's
	# playback position and leave battle, exhibition and story stacks alone.
	if _loading or (here<Tour.FIELD_START and not _aboard):return
	var hero:=Game.get_player()
	var mounted:bool=here>=Tour.FIELD_START and is_instance_valid(hero) and is_instance_valid(hero.mount) and hero.mount.has_rider_seat()
	if mounted==_aboard:return
	_aboard=mounted
	if mounted:
		Audio.push_music("coast_journey",JOURNEY_THEME,.59)
		if hero.mount.air:
			preload("res://scripts/coast/guide_voice.gd").say(Game.get_hud(),"air",Vector2(640.,546.),.33,44.)
	else:
		Audio.pop_music("coast_journey",.78)

func _process(dt: float) -> void:
	_ride_music()
	if not visible or (_fade>=1. and _reveal>=1. and not _loading):return
	_clock += dt
	_fade = minf(1.,_fade+dt*5.6)
	_reveal = minf(1.,_reveal+dt*3.9)
	if _fade==1.:_last=null
	queue_redraw()

func _atlas_open()->void:
	if _loading or is_instance_valid(_atlas):return
	_atlas=load("res://scripts/coast/atlas_page.gd").new()
	_atlas.open_section(index,here,_stamp,_core_cursor,_trail_cursor)
	_atlas.hour=hour
	_atlas.actor=actor
	_atlas.rental=_rental
	_atlas.dismissed.connect(_atlas_close)
	get_parent().add_child(_atlas)


func _atlas_close(idx:int,next_hour:int,next_actor:int,depart:bool)->void:
	if is_instance_valid(_atlas):
		_core_cursor=_atlas._pages[0]
		_trail_cursor=_atlas._pages[1]
	_atlas=null
	if depart or index!=idx:_item=0
	actor=next_actor
	hour=next_hour
	_hover=-1
	_select(idx)
	if depart:_travel()


func _target(p: Vector2) -> int:
	if Rect2(314,53,122,47).has_point(p):return 44
	if Rect2(199,53,112,47).has_point(p):return 45
	if _has_story() and Rect2(984,48,190,53).has_point(p):return 43
	if index>=Tour.FIELD_START and Rect2(768,48,211,54).has_point(p):return 46
	if index==Tour.ARCADE:
		if Rect2(780,48,181,53).has_point(p):return 42
		if _item and Rect2(491,106,708,390).has_point(p):
			return 50+floori((p.x-491.)/118.)+6*floori((p.y-106.)/130.)
	if Rect2(70,111,375,518).has_point(p):
		return LIST_BUTTON+_first()+clampi(floori((p.y-111.)/37.),0,13)
	if Rect2(484,553,348,51).has_point(p):
		return 20+floori((p.x-484)/87.)
	if Rect2(907,553,292,51).has_point(p):
		return 30+floori((p.x-907)/97.34)
	if Rect2(969,620,229,61).has_point(p):return 40
	if Rect2(1191,25,52,52).has_point(p):return 41
	return -1

func _input(e: InputEvent) -> void:
	if is_instance_valid(_atlas):return
	var key: int = e.keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
	var pad: int = e.button_index if e is InputEventJoypadButton and e.pressed else -1
	var toggle: bool = key==KEY_M or (pad==JOY_BUTTON_BACK and Input.is_joy_button_pressed(e.device,JOY_BUTTON_LEFT_SHOULDER))
	if not visible:
		if not toggle or not _ready_field():return
		get_viewport().set_input_as_handled()
		_open()
		return
	if e.device == InputEvent.DEVICE_ID_EMULATION and (e is InputEventMouse or e is InputEventScreenTouch):return
	if e is InputEventMouseMotion:
		var hit:=_target((e.position-position)/frame_ratio)
		if _hover!=hit:
			_hover=hit
			queue_redraw()
		return
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventScreenTouch or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if _loading:return
	var action := -1
	if key==KEY_G or pad==JOY_BUTTON_RIGHT_STICK:action=44
	elif key==KEY_N or (pad==JOY_BUTTON_BACK and not toggle):action=45
	elif _has_story() and (key==KEY_T or pad==JOY_BUTTON_Y):action=43
	elif index>=Tour.FIELD_START and (key==KEY_X or pad==JOY_BUTTON_X):
		action=46
	elif key==KEY_X or pad==JOY_BUTTON_X:
		if index!=Tour.ARCADE:
			_select(Tour.ARCADE)
		action=42
	elif _item and not toggle and (key in [KEY_ESCAPE,KEY_A] or pad==JOY_BUTTON_B):
		action=42
	elif _item and (key in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN] or pad in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_UP]):
		var stride:=1
		if key==KEY_LEFT or pad==JOY_BUTTON_DPAD_LEFT:stride=-1
		if key==KEY_UP or pad==JOY_BUTTON_DPAD_UP:stride=-6
		if key==KEY_DOWN or pad==JOY_BUTTON_DPAD_DOWN:stride=6
		action=50+posmod(_item-1+stride,18)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:_move(-1)
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:_move(1)
		if e.button_index==MOUSE_BUTTON_LEFT:
			action = _target((e.position-position)/frame_ratio)
			if e.double_click and (action==LIST_BUTTON+index or (action>=50 and action==_item+49)):action=40
	elif e is InputEventScreenTouch and e.pressed:
		action = _target((e.position-position)/frame_ratio)
	elif key in [KEY_DOWN,KEY_J] or pad==JOY_BUTTON_DPAD_DOWN:
		_move(1)
	elif key in [KEY_UP,KEY_K] or pad==JOY_BUTTON_DPAD_UP:
		_move(-1)
	elif key in [KEY_Q,KEY_E] or pad in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		action = 20+posmod(actor+(-1 if key==KEY_Q or pad==JOY_BUTTON_LEFT_SHOULDER else 1),4)
	elif key in [KEY_LEFT,KEY_RIGHT] or pad in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
		action = 30+posmod(hour+(-1 if key==KEY_LEFT or pad==JOY_BUTTON_DPAD_LEFT else 1),3)
	elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_S,KEY_SPACE] or pad==JOY_BUTTON_A:
		action = 40
	elif key==KEY_ESCAPE or (here>=0 and (key==KEY_A or toggle or pad==JOY_BUTTON_B)):
		action = 41
	if action<0:return
	queue_redraw()
	if action>=LIST_BUTTON:
		_item=0
		_select(action-LIST_BUTTON)
	elif action in [20,21,22,23]:actor=action-20
	elif action in [30,31,32]:hour=action-30
	elif action==40:_travel()
	elif action==41:_close()
	elif action==43:_story()
	elif action==44:_atlas_open()
	elif action==45:_select(_core_cursor if index>=Tour.FIELD_START else _trail_cursor)
	elif action==46:_rental=(_rental+1)%3
	elif action==42:
		_item=0 if _item>0 else maxi(_last_item,1)
	elif action>=50 and action<68:_item=action-49

func _text(text: String, pt: Vector2, height: int, tone: Color, limit:=360.,bold:=true) -> void:
	var face := _font if bold else UiKit.body_font()
	var advance := face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x
	var size_px := maxi(10,floori(height*minf(1.,limit/maxf(advance,1.))))
	var base := pt+Vector2.DOWN*(face.get_ascent(size_px)-face.get_descent(size_px))*.5
	draw_string(face,base.round(),text,HORIZONTAL_ALIGNMENT_LEFT,limit,size_px,tone)

func _seal(at: Vector2, r: float) -> void:
	draw_circle(at,r,RED,true,-1.,true)
	orbit(at,r-3.,r-3.,PAPER,1.1)
	draw_arc(at+Vector2.UP*r*.044,r*.523,-PI,0.,30,PAPER,1.5,true)
	for j in 3:
		var a := at+Vector2.DOWN*(r*.185*j)
		var w := r*(.67-j*.11)
		stroke([a-Vector2(w,0),a-Vector2(w*.58,.059*r),a+Vector2(w*.32,.08*r),a+Vector2(w,-.024*r)],PAPER,1.64)

func _border() -> void:
	draw_rect(bounds,Color("0b3034"))
	# Interlinked waves in the book cloth. Use wide strokes for touch-scale legibility.
	for u in 13:
		for v in [0.,711.]:
			var a := Vector2(60.+104.*u,v)
			for w in 3:
				orbit(a,48.+w*10.,40.+4.*w,Color("265054"),1.,0. if v<100. else PI,PI,24)
	pill(Vector2(640,359),Vector2(1215,662),Color("163f3c"),Color("bf9958"),18,true)
	pill(Vector2(640,360),Vector2(1201,648),PAPER,Color("d5ae69"),15)
	draw_rect(Rect2(455,41,4,637),Color("cfbe9988"))
	draw_rect(Rect2(459,40,2,638),Color("fff7e3"))
	for i in 16:
		var centre := Vector2(458,62+39*i)
		draw_circle(centre,2.,Color("826c4f"),true,-1.,true)
		draw_line(centre+Vector2(0,2),centre+Vector2(0,24),Color("b9a780"),1.4,true)
	for i in 26:
		var x := 68.+16.*i
		draw_line(Vector2(x,631.),Vector2(x+4,631.),Color("b3a684"),1.2,true)

func _stations() -> void:
	_seal(Vector2(78,78),19.)
	var wild:=index>=Tour.FIELD_START
	_text("野外手册" if wild else "听澜手册",Vector2(103,77),23,PINE,93.)
	pill(Vector2(255,78),Vector2(106,39),RED if _hover==45 else Color("296058"),BRASS,11,false,1)
	if not Controls.is_touch():keycap(Vector2(226,78),"BK" if Controls.is_pad() else "N",PAPER,14)
	caption("精选" if wild else "野外",Vector2(255 if Controls.is_touch() else 270,78),19,PAPER,53.,false)
	pill(Vector2(374,78),Vector2(111,39),RED if _hover==44 else PINE,BRASS,11,false,1)
	if not Controls.is_touch():keycap(Vector2(343,78),"RS" if Controls.is_pad() else "G",PAPER,14)
	caption("舆图",Vector2(374 if Controls.is_touch() else 392,78),19,PAPER,53.,false)
	draw_line(Vector2(69,108),Vector2(422,108),BRASS,1.)
	draw_line(Vector2(83,131),Vector2(83,610),Color("bdab84"),1.4,true)
	var begin:=_first()
	for line in 14:
		var i:=begin+line
		var stop:=Tour.stop_at(i)
		var at := Vector2(249,129.5+37.*line)
		var chosen := i==index
		if chosen or _hover==LIST_BUTTON+i:
			pill(at,Vector2(367.,35.),PINE if chosen else Color("e3d5b2"),Color.TRANSPARENT,7)
		var ink := PAPER if chosen else PINE
		var gold := GOLD if chosen else Color("947649")
		if _stamp.has(i):
			draw_circle(Vector2(83,at.y),6.12,GOLD if chosen else RED,true,-1.,true)
			stroke([Vector2(79.7,at.y),Vector2(82.4,at.y+2.7),Vector2(86.1,at.y-2.6)],PINE if chosen else MILK,1.46)
		else:
			draw_circle(Vector2(83,at.y),4.66,GOLD if chosen else PAPER,true,-1.,true)
			draw_circle(Vector2(83,at.y),4.66,GOLD if chosen else BRASS,false,1.46,true)
		_text("%02d"%(i-_upper()+1),Vector2(99,at.y+.5),14,gold)
		_text(stop[1],Vector2(137,at.y),17,gold,93.)
		_text(stop[2],Vector2(241,at.y),18,ink,169.)
		if chosen:
			stroke([Vector2(413,at.y-5.),Vector2(418,at.y),Vector2(413,at.y+5.)],GOLD,1.81)
	_text("↑ ↓  选站",Vector2(72,652),15,PINE,108.)
	if wild:
		_text("野外  %02d / %02d"%[index-_upper()+1,_total()],Vector2(179,652),15,PINE,132.)
		draw_line(Vector2(442,117),Vector2(442,621),Color("ddcdaf"),3.,true)
		var y:=117.+504.*float(begin-_upper())/_total()
		draw_line(Vector2(442,y),Vector2(442,y+504.*14./_total()),BRASS,4.,true)
	else:_text("M  重开手册",Vector2(185,652),15,PINE,125.)
	_text("漫游不存档",Vector2(335,652),14,RED,93.)

func _window() -> void:
	var stop: Array = Tour.stop_at(index)
	_text(stop[2] if not _item else "玉虹百工   %02d / 18"%STAMP.progress(),Vector2(490,75),29,PINE,272.)
	if index>=Tour.FIELD_START:
		var name_tag:String={"Dragonite":"快龙 · 飞行","Lapras":"乘龙 · 水行","Arcanine":"风速狗 · 陆行","":"选择坐骑"}[_vehicle(stop)]
		pill(Vector2(870,74),Vector2(191,38),RED if _hover==46 else PINE,BRASS,12)
		if not Controls.is_touch():keycap(Vector2(802,74),"X",PAPER,14)
		caption(name_tag,Vector2(870 if Controls.is_touch() else 885,74),18,PAPER,135.,false)
	if index==Tour.ARCADE:
		pill(Vector2(869,74),Vector2(168,38),PINE if _hover!=42 else RED,BRASS,14)
		caption("X   返回街景" if _item else "X   百工寻印",Vector2(869,74),18,PAPER,146.,false)
	if _has_story():
		pill(Vector2(1079,74),Vector2(172,38),RED if _hover==43 else MILK,BRASS,14)
		caption("T   故事模式",Vector2(1079,74),18,PAPER if _hover==43 else PINE,144.,false)
	else:
		_text(("野 外 漫 游" if index>=Tour.FIELD_START else "沿 海 漫 游")+"     /     %02d · %02d"%[index-_upper()+1,_total()],Vector2(973,77),15,Color("826035"),211.)
	var corner := Vector2(1212,62)
	draw_circle(corner,17.,RED if _hover==41 else Color("dccbad"),true,-1.,true)
	for j in [-1.,1.]:
		var side := Vector2(6.,6.*j)
		draw_line(corner-side,corner+side,MILK if _hover==41 else PINE,2.,true)
	if _item:
		_collection()
		return
	var dst := Rect2(489,106,709,388)
	pill(dst.get_center(),dst.size+Vector2.ONE*10,Color("fffaf1"),Color("d3b577"),5,true)
	if _last and _fade<1.:_print_picture(_last,dst,1.)
	_print_picture(_photo,dst,smoothstep(0.,1.,_fade))
	# Paper corners.
	for x in [-1,1]:
		for y in [-1,1]:
			var q := dst.get_center()+dst.size*.5*Vector2(x,y)
			draw_colored_polygon(PackedVector2Array([q+Vector2(x*2,y*2),q-Vector2(16*x,-y*2),q-Vector2(-x*2,16*y)]),PAPER)
			draw_line(q-Vector2(16*x,-y*2),q-Vector2(-x*2,16*y),BRASS,1.,true)
	var tip:=String(stop[3])
	if index>=Tour.FIELD_START and _rental:
		tip=Tour.Trails.ride_hint(_rental)
	_text(tip,Vector2(491,523),19,PINE,702.,false)

func _print_picture(photo: Texture2D, rect: Rect2, opacity: float) -> void:
	if not photo:return
	var native := photo.get_size()
	var cover := minf(native.x/rect.size.x,native.y/rect.size.y)
	var portion := rect.size*cover
	draw_texture_rect_region(photo,rect,Rect2((native-portion)*.5,portion),Color(1.,1.,1.,opacity))

func _switches() -> void:
	for i in 4:
		var point := Vector2(527.5+87.*i,578.)
		var on := i==actor
		var shade := PINE if on else (Color("ddc49a") if _hover==20+i else Color("e7dcc1"))
		pill(point,Vector2(81.,44.),shade,Color.TRANSPARENT,8)
		draw_circle(point-Vector2(25.,0),4.,Color(["df5333","42a884","e99749","88abc9"][i]),true,-1.,true)
		caption(Tour.NAMES[i],point+Vector2.RIGHT*7.,17,PAPER if on else PINE,53.,false)
	for i in 3:
		var point := Vector2(955.+97.34*i,578.)
		var on := hour==i
		var bg := PINE if on else (Color("ddc49a") if _hover==30+i else Color("e7dcc1"))
		var fg := GOLD if on else PINE
		pill(point,Vector2(92.,44.),bg,Color.TRANSPARENT,8)
		var mark := point-Vector2.RIGHT*25.
		if i==0:
			draw_circle(mark,5.,fg,true,-1.,true)
			for j in 8:
				var r := Vector2.from_angle(j*PI*.25)
				draw_line(mark+r*7.,mark+r*10.4,fg,1.3,true)
		elif i==1:
			draw_arc(mark,7.,PI,TAU,19,fg,2.,true)
			draw_line(mark-Vector2(10,0),mark+Vector2(10,0),fg,1.6)
			draw_line(mark-Vector2(5,-4),mark+Vector2(5,4),fg,1.6)
		else:
			draw_circle(mark,8.,fg,true,-1.,true)
			draw_circle(mark+Vector2(4.,-4.),7.,bg,true,-1.,true)
		caption(Tour.PERIODS[i][0],point+Vector2.RIGHT*11.,17,PAPER if on else PINE,54.,false)
	_text("Q / E  选择训练师",Vector2(490,641),16,PINE,184.)
	_text("方向键  选店" if _item else "← →  选择时段",Vector2(689,641),16,PINE,174.)
	var at := Vector2(1084,644)
	var go:String = "搭乘中" if _loading else ("进入赛道" if index==3 else ("到店门口" if _item else (["出发","起飞","骑行"][_rental] if index>=Tour.FIELD_START else "出发")))
	pill(at,Vector2(227,54),Color("cf5d34") if _hover==40 else RED,Color("913420"),12,true)
	if _loading:
		caption("正在前往"+String(Tour.stop_at(index)[1]),at-Vector2.RIGHT*12.,19,MILK,176.,false)
		orbit(at+Vector2.RIGHT*84.,9.,9.,GOLD,2.6,_clock*5.,PI*1.62,20)
	else:
		keycap(at-Vector2.RIGHT*85.,"S",PAPER,15)
		caption(go,at+Vector2.RIGHT*1.,21,MILK,119.,false)
		var tip := at+Vector2.RIGHT*(85. if _hover==40 else 81.)
		stroke([tip-Vector2(23,0),tip,tip-Vector2(8,7)],PAPER,2.1)

func _draw() -> void:
	_border()
	_stations()
	_window()
	_switches()
	if _reveal<1.:draw_rect(bounds,Color(.025,.12,.14,1.-_reveal))

func _collection()->void:
	for n in range(1,19):
		var chosen:=n==_item
		var earned:bool=Game.flags.get(STAMP.key(n),false)
		var hover:=_hover==49+n
		var mid:=Vector2(550+(n-1)%6*118,171+floori((n-1)/6.)*130)
		var fg:=PAPER if chosen else PINE
		var bg:=PINE if chosen else (Color("fff9df") if hover else Color("fffaf0"))
		pill(mid,Vector2(111,121),bg,RED if hover else (BRASS if chosen else Color("d8c293")),12,chosen,2 if chosen or hover else 1)
		if not _products.has(n):
			_products[n]=load("res://assets/coast/repertoire/item_%02d.webp"%n)
		var where:=mid-Vector2(0.,12.)
		var wh:=Vector2(85.,85.) if chosen else Vector2(79.,79.)
		draw_texture_rect(_products[n],Rect2(where-wh*.5,wh),false)
		caption(GALLERY.OBJECTS[n][0],mid+Vector2(0,39),15,fg,102.,false)
		var flag:=mid+Vector2(39,-43)
		if earned:
			draw_circle(flag,11.,RED,true,-1.,true)
			stroke([flag+Vector2(-5,-1),flag+Vector2(-1,4),flag+Vector2(5,-4)],MILK,2.)
		else:
			caption("%02d"%n,flag,11,GOLD if chosen else BRASS,19.,false)
	var label:=String(HOUSE.NAMES[_item][0])
	var note:="印记已收录，可以再玩。" if Game.flags.get(STAMP.key(_item),false) else "进店到左边的展台按 S，把红印转到正前方。"
	_text(label,Vector2(492,522),21,RED,163.)
	_text(note,Vector2(674,522),18,PINE,521.,false)
