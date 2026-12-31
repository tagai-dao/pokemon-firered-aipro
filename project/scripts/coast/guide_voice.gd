extends "res://scripts/coast/glass_canvas.gd"
## Short, optional Mandarin field tips. Only narration uses the Guide bus. A
## muted tip has the same caption, timing and progress as a voiced one.
const LINES := {
	"hello": "走吧，今天想去哪儿？",
	"dial": "左右切换伙伴，点一下，跟它打个招呼。",
	"play": "听！它在回应你呢。",
	"rest": "嘘，让它先睡一会儿吧。",
	"cape": "看到那扇圆门了吗？穿过去，就能听见海了。",
	"gate": "第一枚印章到手啦！我们上山去。",
	"hill": "看，山坡上有个盖章的小木台。",
	"pavilion": "顺着花树往下走，海边有座八角亭。",
	"finish": "三枚印章，齐了！快试试新相框吧。",
	"frame": "靠近一点，一起拍张照吧。",
	"race": "穿过光环，收集水晶，就能进化啦！",
	"air": "起飞啦！",
	"record": "好快！是新的纪录！",
	"bar": "海风里有一股橘子香，来杯果汁吗？",
	"squeeze": "等指针滑到亮的地方，按下去！",
	"serve": "做好啦！这杯，送给你。",
	"beacon": "灯亮了，远处的船该回港了。",
	"dawn": "早啊！准备好出发了吗？"
}
const ROOT := "res://assets/coast/sound/zh/"
static var _last := {}
static var _volume:=.88
var key:String
var at:Vector2
var _elapsed:=.0
var _end:=.0
var _talk:AudioStreamPlayer
var _played:=false
var _hud:=false
var _parent:Node
var _has_camera:=false

static func enabled()->bool:
	return Audio.get_volume("Guide")>.005

static func toggle(parent:Node)->void:
	if enabled():
		_volume=Audio.get_volume("Guide")
		Audio.set_volume("Guide",0.)
	else:
		Audio.set_volume("Guide",_volume)
		say(parent,"hello",Vector2(640.,592.),.073,0.,true)


static func say(host:Node,cue:String,center:=Vector2(640.,573.),delay:=.12,cooldown:=51.,interrupt:=false)->bool:
	if not TranslationServer.get_locale().begins_with("zh") or not is_instance_valid(host) or not host.is_inside_tree():
		return false
	if not LINES.has(cue):return false
	var now:=Time.get_ticks_msec()*.001
	if cooldown>0. and _last.has(cue) and now-float(_last[cue])<cooldown:return false
	for active in host.get_tree().get_nodes_in_group("guide_caption"):
		if active.is_queued_for_deletion() or not active.is_inside_tree():continue
		if not interrupt and active.get_parent()==host:return false
		active.dismiss()
	var tip=new()
	tip.key=cue
	tip.at=center
	tip._elapsed=-delay
	host.add_child(tip)
	return true


func _ready()->void:
	_parent=get_parent()
	_hud=_parent is CanvasLayer
	_has_camera=_parent.is_in_group("field_camera")
	add_to_group("guide_caption")
	process_mode=Node.PROCESS_MODE_ALWAYS
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	z_index=112
	modulate.a=.0
	_talk=AudioStreamPlayer.new()
	_talk.stream=load(ROOT+key+".ogg")
	_talk.bus=&"Guide"
	_talk.volume_db=-1.5
	add_child(_talk)
	_end=maxf(1.617,_talk.stream.get_length()+.176)
	fit()
	if _parent is Control:
		position=Vector2.ZERO
		scale=Vector2.ONE
	else:
		get_viewport().size_changed.connect(fit)


func dismiss()->void:
	if is_queued_for_deletion():return
	_talk.stop()
	hide()
	queue_free()


func _process(dt:float)->void:
	_elapsed+=dt
	if _hud and (Battle.in_battle or Game.menu_open or Game.cutscene or _parent.is_dialog_open() or not _parent.visible):
		dismiss()
		return
	if _has_camera:visible=not (_parent.clean or _parent.exposing)
	if _elapsed<.0:return
	if not _played:
		_played=true
		_last[key]=Time.get_ticks_msec()*.001
		# Always play through the user's bus. This keeps subtitle timing
		# identical even if the volume is changed in mid-sentence.
		_talk.play()
	if _elapsed>=_end:
		dismiss()
		return
	modulate.a=smoothstep(.0,.108,_elapsed)*(1.-smoothstep(_end-.146,_end,_elapsed))
	queue_redraw()


func _draw()->void:
	var words:String=LINES[key]
	var extent:=Vector2(clampf(UiKit.header_font().get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x+84.,186.,562.),44.)
	pill(at,extent,Color("082e38e6"),Color("96e0d491"),21,true)
	caption(words,at+Vector2(16,0),20,MILK,extent.x-65.)
	for j in 5:
		var h:=1.5 if not enabled() else 1.618+(.5+.5*cos(j*2.4+_elapsed*20.1))*(9.-absf(j-2.)*2.63)
		var q:=at+Vector2(21.+4.7*j-extent.x*.5,0.)
		draw_line(q-Vector2.UP*h,q+Vector2.UP*h,JADE if enabled() else MILK,2.64,true)
