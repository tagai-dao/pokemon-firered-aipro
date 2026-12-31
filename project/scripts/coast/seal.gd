extends "res://scripts/world/sign_post.gd"
## A field journal entry. Only the normal save mechanism persists the marks.
const CN:=["穿月","听风","观潮"]
const EN:=["Moon gate","Windward","High tide"]
const MARKS:=["cape_gate_imprint","cape_meadow_imprint","cape_bay_imprint"]
const NOTE_CN:=[
	"从圆门回望，能看见故乡的屋脊。往东走，林荫尽头的高坡上还有一枚印。",
	"风从海上来，草叶总比你先知道。沿着土路往下，去八角亭找最后一枚印。",
	"在亭下等一会儿。帆船转身时，白色的航迹会把整片海分开。"
]
const NOTE_EN:=[
	"Look back through the moon gate to see the village roofline. The next seal is uphill, past the trees.",
	"The grass feels the sea breeze before you do. Follow the path down to the pavilion.",
	"Wait by the pavilion. When a sailboat turns, its pale wake divides the bay."
]
var slot:=0
var marker: Label3D
var _pressed:=0.
var _clock:=.0
var _stamp: Node3D
var _chinese:=false


static func progress() -> int:
	var n:=0
	for k in MARKS:
		n+=int(bool(Game.flags.get(k,false)))
	return n


func place(number:int,showpiece:Node3D) -> void:
	slot=number
	_stamp=showpiece
	_chinese=TranslationServer.get_locale().begins_with("zh")
	title=CN[slot]+"印" if _chinese else EN[slot]
	sets_flag=MARKS[slot]
	model=""
	verb="盖章" if _chinese else "Stamp"
	lines=PackedStringArray([NOTE_CN[slot] if _chinese else NOTE_EN[slot]])
	done_lines=lines.duplicate()
	name="Imprint"+str(number)


func _ready() -> void:
	super._ready()
	add_to_group("coast_seals")
	marker=Label3D.new()
	marker.font=UiKit.header_font()
	marker.font_size=42
	marker.pixel_size=.00482
	marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	marker.outline_size=7
	marker.outline_modulate=Color("103c46")
	marker.modulate=Color("fff0ae")
	marker.visibility_range_end=15.
	marker.position=Vector3.UP*1.825
	add_child(marker)
	_refresh()


# Give nearby stations priority over a partner waiting at the trainer's heel.
func focus_reach() -> float:
	return 2.28


func _refresh() -> void:
	marker.text=("✓  " if _done() else "◆  ")+title
	marker.modulate=Color("99ffe6") if _done() else Color("fff2af")


func finish_talk() -> void:
	if _done():return
	Game.flags[sets_flag]=true
	_pressed=.672
	_refresh()
	var sound:=AudioStreamPlayer.new()
	sound.stream=preload("res://assets/coast/sound/stamp.wav")
	sound.bus=&"SFX"
	sound.pitch_scale=1.+slot*.082
	sound.volume_db=-5.
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()
	load("res://scripts/coast/impression.gd").new().present(Game.get_hud(),slot)
	var cue:=""
	if progress()==3:cue="finish"
	elif slot==0 and not bool(Game.flags.get(MARKS[1],false)):cue="gate"
	elif slot==1 and not bool(Game.flags.get(MARKS[2],false)):cue="pavilion"
	if cue!="":
		preload("res://scripts/coast/guide_voice.gd").say(Game.get_hud(),cue,Vector2(640.,565.),.4,0.,true)


func _process(dt:float) -> void:
	_clock+=dt
	if not is_instance_valid(marker): return
	marker.position.y=1.791+.044*sin(_clock*2.288+slot)
	var camera:=get_viewport().get_camera_3d()
	if camera:
		var distance:=camera.global_position.distance_to(marker.global_position)
		marker.visible=distance>1.81
		marker.pixel_size=.00482*smoothstep(1.81,3.56,distance)
	if _pressed>0.:
		_pressed=maxf(_pressed-dt,.0)
		_stamp.scale.y=1.-.137*sin(PI*_pressed/.672)
		marker.scale=Vector3.ONE*(1.+.3*sin(PI*_pressed/.672))
