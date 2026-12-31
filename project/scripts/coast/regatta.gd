extends RefCounted
## Deterministic time trial. Signed metres across a curved track, fixed-time
## integration and swept checkpoint tests keep actions stable at low frame rates.
const END := 1320.
const SURF := 410.
const SKY := 836.
const EDGE := 4.32
const STEP := 1.0/120.0
const PRICE := 33.
const TRAILS := [
	["Squirtle","Wartortle","Blastoise"],
	["Charmander","Charmeleon","Charizard"],
	["Bulbasaur","Ivysaur","Venusaur"]
]
const HEIGHTS := [[1.04,1.24,1.52],[1.09,1.29,1.76],[.903,1.07,1.446]]
const NAME_ZH := ["花堤","镜海","云津"]
const NAME_EN := ["Blossom Road","Mirror Bay","Cloud Pass"]
const COLOR := [Color("56e9ee"),Color("ff884a"),Color("a5f274")]
const THRESHOLD := [4, 12]
const MEDALS := [38.,43.,50.]
enum Kind { SHARD, ARCH, REEF }
var markers: Array[Dictionary] = []
var events: Array[Dictionary] = []
var splits := PackedFloat32Array()
var stamps := PackedFloat32Array()
var team := 0
var distance := 0.
var across := 0.
var velocity := 0.
var speed := 0.
var time := 0.
var charge := 50.
var stage := 0
var form := 0
var shards := 0
var streak := 0
var best_streak := 0
var collected := 0
var gates := 0
var knocks := 0
var turbo := 0.
var hurt := 0.
var done := false
var _next := 0
var _step_time := 0.
var _last_boost := false
var _wanted_boost := false

static func mid(d: float) -> float:
	return 11.8*sin(.0175*d)+6.04*sin(d*.0272+.771)-4.21

static func heading(d: float) -> float:
	return -atan(11.8*.0175*cos(.0175*d)+6.04*.0272*cos(d*.0272+.771))

static func section(d: float) -> int:
	return 0 if d < SURF else (1 if d < SKY else 2)

static func sea(d: float) -> float:
	return .27 + .105*sin(d*.242)+.063*sin(d*.58)

static func shore(d: float) -> float:
	var fall := smoothstep(268.,SURF,d)
	return lerpf(13.91+3.3*sin(d*.014)+2.31*sin(.032*d), .27,fall)

static func altitude(d: float) -> float:
	var rise := smoothstep(SKY-15.,SKY+126.,d)
	return lerpf(sea(d),39.32+7.35*sin(d*.021)+9.6*sin(d*.009),rise)

static func surface(d: float) -> float:
	if d < SURF:
		return lerpf(shore(d),sea(d),smoothstep(SURF-5.,SURF,d))
	return altitude(d)

static func at(d: float, x:=0., h:=0.) -> Vector3:
	var yaw := heading(d)
	return Vector3(mid(d)+cos(yaw)*x,surface(d)+h,-d-sin(yaw)*x)

static func stamp(seconds: float) -> String:
	var ticks := roundi(seconds*100.)
	return "%02d:%02d.%02d" % [ticks/6000,(ticks/100)%60,ticks%100]


func _init(which := 0) -> void:
	team = clampi(which,0,TRAILS.size()-1)
	# Every segment opens with a centre-line pickup so a new rider can learn
	# the timing. Three marked lines of travel remain reachable at full boost.
	var lanes := [
		[0, 0,-1,-1, 0, 1, 1, 0,-1, 0, 0],
		[0, 1, 1, 0,-1,-1, 0, 1, 1, 0, 0],
		[0,-1, 0, 1, 1, 0,-1,-1, 0, 1, 0, 0]]
	var begins := [27.,438.,870.]
	for i in 3:
		for j in lanes[i].size():
			var d: float = begins[i]+j*(36. if i<2 else 38.)
			var x: float = lanes[i][j]*2.76
			var gate: bool = int(j) in [3,7,10]
			_mark(d,x,Kind.ARCH if gate else Kind.SHARD)
			if j in [2,5,8] and i < 2:
				var block: float = -signf(x)*2.47 if absf(x)>.2 else (-2.46 if i==0 else 2.46)
				_mark(d+7.,block,Kind.REEF)
			if j in [1,5,9]:
				_mark(d+11.,x,Kind.SHARD)
				_mark(d+22.,x,Kind.SHARD)

func _mark(d: float,x: float,kind: int) -> void:
	markers.append({"at":d,"x":x,"kind":kind,"sector":section(d)})

func step(dt: float, turn: float, boost: bool) -> void:
	events.clear()
	if done:
		return
	_wanted_boost = _wanted_boost or (boost and not _last_boost)
	_last_boost = boost
	_step_time += clampf(dt,0.,.333)
	while _step_time+1.e-8>=STEP and not done:
		_step_time -= STEP
		_integrate(clampf(turn,-1.,1.))

func _integrate(turn: float) -> void:
	if _wanted_boost and charge >= PRICE and hurt <= 0. and turbo<.09:
		turbo = 1.69
		charge -= PRICE
		events.append({"key":"surge","time":time})
	_wanted_boost = false
	turbo = maxf(0.,turbo-STEP)
	hurt = maxf(0.,hurt-STEP)
	charge = minf(100., charge + STEP*1.67)
	var cruise: float = [25.2,24.6,29.1][stage] + form*1.81
	if turbo>0.:
		cruise += 15.54
	if hurt>0.:
		cruise = 14.5
	speed = move_toward(speed,cruise,STEP*(56. if time<.7 or turbo>0. else 27.))
	var top_speed := 9.22 + .043*speed
	velocity = lerpf(velocity,top_speed*turn,1.-exp(-13.3*STEP))
	var prev := across
	across += velocity*STEP
	if absf(across)>EDGE:
		across = signf(across)*EDGE
		velocity = 0.
	var before := distance
	distance += speed*STEP
	while _next<markers.size() and markers[_next].at <= distance:
		var item := markers[_next]
		var u := inverse_lerp(before,distance,float(item.at))
		var offset := absf(lerpf(prev,across,u)-float(item.x))
		_pass(item,offset)
		_next += 1
	if section(distance)!=stage:
		stage = section(distance)
		splits.append(time+STEP)
		events.append({"key":"sector","sector":stage})
	if floori(distance/4.)>floori(before/4.):
		stamps.append(time+STEP)
	if distance >= END:
		time += STEP*clampf(inverse_lerp(before,distance,END),0.,1.)
		distance = END
		done = true
		events.append({"key":"finish"})
	else:
		time += STEP

func _pass(marker: Dictionary, offset: float) -> void:
	var key := int(marker.kind)
	if key==Kind.REEF:
		if offset<1.207:
			if turbo>.0:
				events.append({"key":"break","world":marker})
			else:
				hurt = .84
				speed = minf(speed,14.55)
				knocks += 1
				streak = 0
				events.append({"key":"hit","world":marker})
		return
	var ring := key==Kind.ARCH
	if offset > (1.94 if ring else 1.25):
		streak = 0
		events.append({"key":"miss","world":marker})
		return
	var perfect := offset < .46
	streak += 1
	best_streak = maxi(best_streak,streak)
	collected += 1
	shards += 2 if ring else 1
	charge = minf(100.,charge+(12. if ring else 5.5)+(2.5 if perfect else 0.))
	if ring:
		gates += 1
		turbo = minf(2.5,turbo+.77)
	events.append({"key":"ring" if ring else "gem","world":marker,"perfect":perfect})
	if form<2 and shards>=THRESHOLD[form]:
		form += 1
		events.append({"key":"grow","level":form})
