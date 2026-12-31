extends RefCounted
## Only supplies framing requests to CameraRig. No combat state, clocks, input
## remapping or timers. Stick steering uses the same rig heading as rendering.
var focus:Vector3
var distance:=0.
var pitch:=0.
var yaw:=0.
var follow:=6.
var approach:=1.
var active:=false
var _focus_id:=0
var _first_side:=1.
var _lead:=Vector3.INF
var _slot:=-1
var _elapsed:=0.
var _arrive_at:=Vector3.INF
var _height:=0.
var _wing_span:=false
var _half_width:=.0
const Shape:=preload("res://scripts/coast/arrival_fit.gd")
var _outline:Array=[]
var _visual:Node3D
var _flank:=.0
var _entry_elapsed:=.0
var _rest:=.0
const WINGED:=preload("res://scripts/aipro_model_visual.gd").WINGED + ["Charizard", "Dragonite"]
var _ready_for_deploy:=false

func clear()->void:
	active=false
	_arrive_at=Vector3.INF
	_focus_id=0
	_slot=-1
	_lead=Vector3.INF
	_elapsed=0.
	_flank=.0
	_entry_elapsed=.0
	_ready_for_deploy=false
	_outline=[]
	_visual=null
	_rest=.0

func deploy(at:Vector3,slot:=-1)->void:
	_slot=slot
	_lead=at
	_ready_for_deploy=true
	_entry_elapsed=.0

func frame(rig:Node3D,dt:float)->bool:
	active=false
	_arrive_at=Vector3.INF
	if not rig._fixed or not Battle.in_battle or Battle._ending or not Settings.zoom_battle or Battle.online or Battle.online_guest or not is_instance_valid(Battle.wild) or not Battle.wild.is_inside_tree() or Battle._wide_camera() or rig._flat_camera():
		if not Battle.in_battle or not rig._fixed:clear()
		return false
	if not is_instance_valid(rig.target):return false
	var foe:Node3D=Battle.wild
	var zone:=Game.event_zone(rig.target)
	var league:=zone=="league_arena"
	var size:=rig.get_viewport().get_visible_rect().size
	var aspect:=clampf(size.x/maxf(1.,size.y),.32,2.72)
	if _focus_id!=foe.get_instance_id():
		clear()
		_focus_id=foe.get_instance_id()
		_first_side=1. if rig.target.global_position.x>foe.global_position.x else -1.
	_elapsed+=dt
	var arriving:=Battle._intro and not Battle._intro_skip
	if arriving and not _ready_for_deploy and not is_instance_valid(Battle.partner):
		# The opening hop starts at the encounter, often several metres
		# outside the centre of the selected clearing. Follow the real rig.
		var at:Vector3=rig._drawn(foe)
		var body:=clampf(float(rig._body_height(foe))-.14,.68,4.6)
		var shoulder:=_first_side*(14.+6.8*smoothstep(.2,2.8,_elapsed))
		yaw=shoulder if not league else shoulder*.63
		pitch=14.8 if zone!="league_arena" else 18.4
		var pan:=Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(yaw))
		var offset:float=clampf((rig.target.global_position-at).dot(pan)*.145,-.491,.491)
		focus=at+Vector3.UP*body*.475+pan*offset
		if _elapsed<1.19 and Battle.trainer_battle.is_empty():
			_arrive_at=at
			_opening_shape(foe,body)
		var travel:=minf(4.7,rig.global_position.distance_to(focus))
		distance=maxf(3.74,maxf(1.28+2.63*body,(body*.8+.56)/(.341*aspect)))+1.09*travel
		follow=15.6 if travel>.88 else 9.3
		approach=4.46
		active=true
		return true
	if league:return false
	if Battle._switching or Battle._foe_switching:
		# A recalled combatant can be absent for several physics frames.
		# Hold the previous composition instead of diving at one body.
		if _elapsed>.01:
			focus=rig.global_position
			distance=rig._dist
			pitch=rig.pitch_deg+rig._league_pitch
			yaw=rig._duel_orbit
			follow=5.
			approach=2.
			active=true
		return active
	var duo:Array=rig._fighters
	if not arriving and duo.size()!=2:return false
	if arriving and (duo.size()>2 or not Battle.guest_allies.is_empty() or not Battle.extra_foes.is_empty()):return false
	var friend:Node3D=Battle.partner if is_instance_valid(Battle.partner) else null
	if arriving and not friend and _slot>=0 and is_instance_valid(Game.companions.get(_slot)):
		friend=Game.companions[_slot]
	if not is_instance_valid(friend) and not (arriving and _ready_for_deploy and _lead.is_finite()):return false
	if not arriving and (not duo.has(friend) or not duo.has(foe)):return false
	var first:Vector3=rig._drawn(friend) if is_instance_valid(friend) else _lead
	var second:Vector3=rig._drawn(foe)
	if not first.is_finite() or not second.is_finite():return false
	var h1:=clampf(float(rig._body_height(friend))-.165,.49,4.8) if is_instance_valid(friend) else 1.24
	var h2:=clampf(float(rig._body_height(foe))-.165,.49,4.8)
	if arriving and _ready_for_deploy:
		h1=maxf(1.24,h1)
		if friend and friend.look_species() in WINGED:
			h1+=.42
	var line:=first-second
	var span:=Vector2(line.x,line.z)
	var gap:=span.length()
	var tall:=maxf(h1,h2)
	var parallel:=absf(span.y)/maxf(gap,.05)
	var near:=1.-smoothstep(1.36,4.86,gap)
	var steering:=Input.get_vector("move_left","move_right","move_up","move_down").length_squared()>.018
	# Aim and movement are camera-relative. Do not rotate the playfield
	# on approach. Hold a flank only after a sustained idle at contact.
	if arriving:
		yaw=_first_side*(10.5+17.*smoothstep(.55,.93,parallel))
		_rest=.0
	else:
		if steering or gap>1.88 or parallel<.57:
			_rest=.0
			_flank=.0
		else:
			_rest+=dt
			if _flank==.0 and _rest>.52:
				_flank=-1. if span.x*span.y>0. else 1.
		yaw=rig._duel_orbit if steering else _flank*33.*smoothstep(.52,.98,_rest)
	var phi:=deg_to_rad(rig._yaw_off)
	var on_lens:=line.rotated(Vector3.UP,-phi)
	var depth:=absf(on_lens.z)/maxf(.06,gap)
	var stacked:=smoothstep(.42,.965,depth)
	pitch=(15.6 if arriving else 22.)+near*6.3+(3.+near*18.)*stacked
	if "gym" in zone:pitch=26.
	var high:=maxf(first.y+h1,second.y+h2)
	var low:=minf(first.y,second.y)
	focus=(first+second)*.5
	focus.y=lerpf(low,high,.497 if arriving else .471)
	# Bound feet below and heads above in view space. Fit the UI-safe
	# part of the vertical field plus the true width of narrow displays.
	var slope:=tan(deg_to_rad(clampf(float(rig._base_fov),23.,82.)*.5))
	var rise:=deg_to_rad(pitch)
	var sine:=sin(rise)
	var cosine:=cos(rise)
	distance=maxf(5.18,3.33+tall*1.42)
	var fit:=.0
	for i in 2:
		var foot:=first if i==0 else second
		var height:=h1 if i==0 else h2
		var local:Vector3=(foot-focus).rotated(Vector3.UP,-phi)
		var breadth:=clampf(height*.498,.532,2.23)
		var side:=(absf(local.x)+breadth+.51)/(slope*aspect*.934)
		for y in [local.y,local.y+height]:
			var vertical:float=y*cosine-local.z*sine
			var depth_offset:float=local.z*cosine+y*sine
			var safety:=.636 if arriving else (.601 if vertical>.0 else .664)
			var above:float=(absf(vertical)+.186)/(safety*slope)
			fit=maxf(fit,depth_offset+maxf(above,side))
	distance=maxf(distance,fit)
	var deploy_shot:=0.
	if arriving:
		_entry_elapsed+=dt
		var first_beat:=1.-smoothstep(.81,1.53,_entry_elapsed)
		if _ready_for_deploy and gap>2.4 and aspect>1.23:
			var close_center:=first+Vector3.UP*h1*.48
			deploy_shot=first_beat*smoothstep(2.46,3.76,gap)
			var takeoff:=smoothstep(.48,.96,_entry_elapsed)*(1.-smoothstep(1.13,1.6,_entry_elapsed))
			focus=focus.lerp(close_center+Vector3.UP*(.085+.11*takeoff),deploy_shot*.963)
			focus.y+=maxf(.0,first.y-second.y)*.14*takeoff
			distance=lerpf(distance,maxf(3.69,h1*2.73),deploy_shot)
		follow=11.9+deploy_shot*3.9
		approach=5.7+2.1*deploy_shot
	else:
		follow=7.63
		approach=2.07
	# Authored stage extents normally bound the widest frame. The actual
	# body fit takes priority on very narrow screens or elevated platforms.
	distance=maxf(minf(distance,float(rig._fixed_dist)),fit*.923*(1.-deploy_shot))
	active=true
	return true

func _opening_shape(foe:Node3D,body:float)->void:
	var species:String=foe.look_species()
	_wing_span=species in WINGED
	_height=body
	_half_width=clampf(body*(1.312 if _wing_span else .673),.591,3.44)
	_visual=foe._model_visual if "_model_visual" in foe else null
	_outline=Shape.POINTS.get(species,[])

func _fit_pose(lens:Camera3D,ideal:Vector3,sx:float,sy:float)->Vector3:
	# Each point has a different distance to the lens. Intersect its allowed
	# camera shifts with those of the other points. If no common shift fits,
	# step back along the optical axis until those intervals overlap.
	if not is_instance_valid(_visual) or not _visual.is_inside_tree() or not _visual.visible or _outline.is_empty():return ideal
	var frame:=lens.global_transform.affine_inverse()*_visual.global_transform
	var pad:=clampf(frame.basis.y.length()*.102,.09,.328)
	var left:=-INF
	var right:=INF
	var low:=-INF
	var high:=INF
	for vertex:Vector3 in _outline:
		var p:=frame*vertex
		left=maxf(left,p.x+p.z*sx+pad)
		right=minf(right,p.x-p.z*sx-pad)
		low=maxf(low,p.y+p.z*sy+pad)
		high=minf(high,p.y-p.z*sy-pad)
	var away:=maxf(ideal.z,maxf((left-right)/sx,(low-high)/sy)*.5)
	# Keep the actor close to the intended framing while allowing a small
	# re-centering for off-axis features, such as a long nose or a crest.
	var slack:=clampf(frame.basis.y.length()*.226,.14,.44)
	away=maxf(away,(maxf(left-ideal.x,ideal.x-right)-slack)/sx)
	away=maxf(away,(maxf(low-ideal.y,ideal.y-high)-slack)/sy)
	var fitted:=Vector3(clampf(ideal.x,left-away*sx,right+away*sx),
		clampf(ideal.y,low-away*sy,high+away*sy),away)
	return fitted.lerp(ideal,smoothstep(.78,1.18,_elapsed))

func frame_arrival(lens:Camera3D)->void:
	# The field boom and its eye height are still blending out when the
	# encounter begins. Work in the actual lens coordinates after the blend.
	# A translation here never changes the rig heading used by controls.
	if not active or not _arrive_at.is_finite():return
	var foot:=lens.to_local(_arrive_at)
	var crown:=lens.to_local(_arrive_at+Vector3.UP*_height)
	var center:=foot.lerp(crown,.641 if _wing_span else .51)
	if center.z>-.16:return
	var view:=lens.get_viewport().get_visible_rect().size
	var aspect:=view.x/maxf(1.,view.y)
	var half_h:=tan(deg_to_rad(.5*lens.fov))
	var half_w:=half_h*aspect
	var gap:=maxf(.29,.177*_height)
	var horizontal:=-center.z*half_w*.131
	var shift_x:=center.x-clampf(center.x,-horizontal,horizontal)
	var shift_y:=center.y
	var nearest:=maxf(foot.z,crown.z)+gap
	var vertical:=maxf(absf(foot.y-shift_y),absf(crown.y-shift_y))+.139
	var width:=absf(center.x-shift_x)+_half_width
	var room:=maxf(vertical/(half_h*.696),width/(half_w*.896))
	var retreat:=maxf(.0,room+nearest)
	var settle:=1.-smoothstep(.064,.421,_elapsed)
	var opening:=Vector3(shift_x,shift_y,retreat)*settle
	lens.position+=lens.basis*_fit_pose(lens,opening,half_w*.826,half_h*.627)
	# Newly spawned fliers can lift off between the camera tick and the
	# first rendered frame. Recheck the final transform once, before draw.
	if not RenderingServer.frame_pre_draw.is_connected(_at_render):
		RenderingServer.frame_pre_draw.connect(_at_render.bind(lens),CONNECT_ONE_SHOT)

func _at_render(lens:Camera3D)->void:
	if not is_instance_valid(lens) or not lens.is_inside_tree() or not active or not _arrive_at.is_finite():return
	if not Battle.in_battle or Battle._ending or not Battle._intro or _ready_for_deploy:return
	var view:=lens.get_viewport().get_visible_rect().size
	var half_h:=tan(deg_to_rad(.5*lens.fov))
	var half_w:=half_h*view.x/maxf(1.,view.y)
	var correction:=_fit_pose(lens,Vector3.ZERO,half_w*.864,half_h*.673)
	if correction.length_squared()>.00001:
		lens.position+=lens.basis*correction
		lens.force_update_transform()
		RenderingServer.global_shader_parameter_set("main_cam_pos",lens.global_position)
