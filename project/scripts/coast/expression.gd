extends RefCounted
## Only the project's verified atlases. Some actors share material naming with
## props, glasses or even entire heads. Never offset those UVs by guesswork.
const CAST:=[
	"ace_trainer_female","ace_trainer_male","agatha","archer","beauty",
	"bill","bird_keeper","black_belt","blue","bruno",
	"bug_catcher","camper","clerk_female","clerk_male","cook",
	"erika","fisherman","gamer","gentleman","giovanni",
	"green","guard","gym_guide","james","jessie",
	"juggler","koga","lance","lass","lorelei",
	"lt_surge","misty","mother","mr_fuji","muscle",
	"nurse_joy","oak","officer_jenny","picnicker","poke_maniac",
	"president","punk_guy","red","rocker","roughneck",
	"sabrina","sailor","swimmer_female","tamer","team_rocket_grunt_female",
	"team_rocket_grunt_male","trace","warden","youngster","chase",
	"elaine"
]
const Library := preload("res://scripts/coast/face_tiles.gd")
const BonePose := preload("res://scripts/coast/facial_pose.gd")
var _facial: BonePose
var _marks:Array[ShaderMaterial]=[]
var _lids := 0
var _mouths: Array[ShaderMaterial]=[]
var _talk_offset:=Vector2.ZERO
var _eyes:Array[ShaderMaterial]=[]
var _pupils:Array[ShaderMaterial]=[]
var _portraits:Dictionary[ShaderMaterial,StandardMaterial3D]={}
# Full-width eye sheets have no happy column. One side can keep its
# natural gaze while the other closes. Keep the shared atlas immutable.
const WINK := {"89":1, "134":0, "135":1, "136":1}
var _alternate:Dictionary={}
var _subject:=""
var _half:=false
var _beat:=0.
var _reaction:=0.
var _applied:=-1
var _index:=0
var pose:=-1
var _salt:=1


func mount(model:Node3D)->void:
	var actor:=model.scene_file_path.get_file().get_basename()
	if model.scene_file_path.contains("/kanto/"):
		preload("res://scripts/coast/face_marks.gd").attach(model,actor.to_int(),_marks)
		if not _marks.is_empty():
			_half=true
			_identify(actor)
			return
	if actor not in ["lets_go_pikachu","149","150"]:return
	for sk:Skeleton3D in model.find_children("*","Skeleton3D",true,false):
		var mod:=BonePose.new()
		if not mod.prepare(sk,model,actor):
			mod.free()
			continue
		_facial=mod
		_half=true
		_identify(actor)
		sk.add_child(_facial)
		return

func sheet_role(model: Node3D, sheet: String) -> int:
	if not model.scene_file_path.contains("/kanto/"):return 0
	return Library.TILES.get(sheet,0)

func bind(model:Node3D,mat_name:String,material:ShaderMaterial,role:=0)->void:
	var actor:=model.scene_file_path.get_file().get_basename()
	var trainer:=actor.trim_prefix("lets_go_") in CAST
	if actor=="lets_go_partner_eevee" and mat_name.contains("eye"):
		role=1
	if not trainer and role==0:return
	if role==5 or (trainer and mat_name.contains("pupil")):
		_pupils.append(material)
	elif role>=6:
		_mouths.append(material)
		_talk_offset=Vector2(0.,-.25 if role==7 else .25)
		if actor=="35":_talk_offset=Vector2(.75,.0)
		if actor=="40":_talk_offset=Vector2(.5,.0)
	else:
		_eyes.append(material)
		_lids=role
		_half=role>0
	material.set_meta("face_tile",true)
	_identify(actor)

func _identify(actor:String)->void:
	if _subject.is_empty():
		_subject=actor
		_salt=int(get_instance_id()%2951)
		_beat=.86+fposmod(float(_salt)*.337,3.22)


func change(index:int)->void:
	pose=index
	_show(index if index>=0 else 0)


func smile(duration:float)->void:
	_reaction=maxf(_reaction,duration)


func tick(delta:float)->void:
	if _subject.is_empty() or pose>=0:return
	_beat-=delta
	_reaction=maxf(.0,_reaction-delta)
	var next:=0
	if _reaction>0.:
		next=3
	elif _beat<.0:
		# A short easing interval around closed lids for the Pokémon sheets.
		var phase:=-_beat
		if phase>.176:
			_index+=1
			_beat=.199 if (_index+_salt)%9==0 else 2.21+fposmod(float(_index*241+_salt)*.0731,3.252)
		elif _half and (phase<.039 or phase>.119):next=1
		elif phase<.132:next=2
	_show(next)


# Portrait lighting uses continuous materials. Mirror UVs and visibility
# on the local copies so the eyelids and surrounding skin shade together.
func studio(cel:ShaderMaterial, mat:StandardMaterial3D)->void:
	_portraits[cel]=mat
	_sync(cel,mat)

func _sync(cel:ShaderMaterial,mat:StandardMaterial3D)->void:
	if cel in _pupils:
		mat.albedo_color.a=.0 if _applied>=2 else 1.
		return
	if _alternate.has(cel):mat.albedo_texture=cel.get_shader_parameter("albedo_tex")
	var offset=cel.get_shader_parameter("eye_tile")
	if offset is Vector2:mat.uv1_offset=Vector3(offset.x,offset.y,0.)

func _alternate_sheet(mat:ShaderMaterial,active:bool)->void:
	if active and not _alternate.has(mat):
		var base:=mat.get_shader_parameter("albedo_tex") as Texture2D
		if not base:return
		var atlas:=base.get_image()
		if not atlas or atlas.is_empty():return
		if atlas.is_compressed() and atlas.decompress()!=OK:return
		var mip:=atlas.has_mipmaps()
		if mip:atlas.clear_mipmaps()
		var side:=atlas.get_width()>>1
		var row:=atlas.get_height()>>2
		var src:Rect2i
		var dst:Vector2i
		if _subject=="50":
			# The second column has a black gutter. Transfer just the painted
			# inner iris to the neutral cell on this mirrored half-face.
			var border:=side>>2
			src=Rect2i(side+border,row,side-border*2,row)
			dst=Vector2i(border,0)
		else:
			dst=Vector2i(int(WINK[_subject])*side,0 if _lids==3 else row*3)
			src=Rect2i(Vector2i(dst.x,row*(2 if _lids==3 else 1)),Vector2i(side,row))
		atlas.blit_rect(atlas.get_region(src),Rect2i(Vector2i.ZERO,src.size),dst)
		if mip:atlas.generate_mipmaps()
		_alternate[mat]=[base,ImageTexture.create_from_image(atlas)]
	if _alternate.has(mat):
		mat.set_shader_parameter("albedo_tex",_alternate[mat][1 if active else 0])


func _show(index:int)->void:
	if index==_applied:return
	_applied=index
	if is_instance_valid(_facial):_facial.react(index)
	for mat in _marks:mat.set_shader_parameter("mark_pose",index)
	var offset:=Vector2.ZERO
	var step:float = -.25 if _lids in [2,4] else .25
	if index==1:offset.y=step if _half else .0
	elif index==2:offset.y=2.*step
	elif index==3:
		offset=Vector2(.5,step) if _half else Vector2(.0,.5)
		if _lids in [3,4]:offset=Vector2(0.,2.*step)
		if _subject in ["lets_go_mother","lets_go_picnicker","lets_go_jessie","lets_go_rocker","lets_go_tamer","lets_go_juggler","lets_go_hiker","lets_go_swimmer_female"]:
			offset=Vector2(.5,.0)
	# The older 4x2 sheets use columns for poses. Keep their UVs inside
	# the verified tiles, including asymmetric and multi-head forms.
	if index>0:
		match _subject:
			"129":
				# Pinched lids for a blink, softer curved lids for a greeting.
				if index==2:offset=Vector2(.0,.75)
				if index==3:offset=Vector2(.0,.5)
			"11","137","139","144","145":
				if index==3:offset=Vector2(.0,.25)
			"35","40":offset=Vector2(.75 if index==3 else .25,.0)
			"94":
				if index==3:offset=Vector2(.5,.25)
			"99":
				if index>=2:offset=Vector2(.0,-.25 if index==3 else -.5)
			"102":
				if index>=2:offset=Vector2(.0,-.25 if index==3 else -.5)
			"119":offset=Vector2(.25,-.25*index)
			"128":offset=Vector2(.5,-.5) if index==3 else Vector2(.25,.0)
			"146":offset=Vector2(.0,.5) if index==3 else Vector2(.25,.0)
	for material in _eyes:
		if _subject in WINK or _subject=="50":
			_alternate_sheet(material,index==3)
			if index==3:offset=Vector2.ZERO if _alternate.has(material) else Vector2(.0,step)
		var tile:=offset
		if _subject=="102" and index==3:
			# All six faces share separate mouth and lid sheets. Keep their
			# eyes at ease while turning up the corners of their mouths.
			var tex:=material.get_shader_parameter("albedo_tex") as Texture2D
			if tex and tex.resource_path.get_file().get_basename().to_lower() in ["102_image_0","102_image_4"]:
				tile=Vector2(.0,-.5)
		material.set_shader_parameter("eye_tile",tile)
	for material in _pupils:material.set_shader_parameter("eye_cover",index>=2)
	for material in _mouths:material.set_shader_parameter("eye_tile",_talk_offset if index==3 else Vector2.ZERO)
	for cel:ShaderMaterial in _portraits:_sync(cel,_portraits[cel])
