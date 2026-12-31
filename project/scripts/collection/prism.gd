extends Node3D
## Faceted collector insignia in the normalized model frame.
## One surface per instance, with geometry and enamel unique to the card.
const LEGACY_TOKENS := [
 "83068325889215238524477670766760961004433947140915879698370316175162321251580",
 "97145969300606569159253824086481391738311597668990687571564889317993582625664",
 "102215953072623909458359492794784963514519739591749453450294260054679850673425",
 "75469098360480165347779714559009350456256309307481336422664095179559284489643",
 "58878058431577993535771826183801206150264003639905570335036239618533348054716",
 "41214176136853988069655979795219960206415931644695607899338583102663417842624",
 "98618683450392182991214953725626921936650729124366417891983463207208691652976",
 "75448080580765887779387714171382537979442108673865022418760979167635695425755",
 "27817212555527770361503298019194266838206791715300651318517741940296094525410",
 "91977082697214151695227027457125609240521496723113337334297039407383285376955",
 "14239081528883152824262457925510087965963093475827028687277777197728686373896",
 "114156124222614092978983070740544869903815978934816489467826512760076820548575",
 "108507224036259245448217727416972877699649020736524975988706004932213840985489",
 "75126025577217143199406270018083958946769222631612093557014301660618691985470",
 "62326182141364919470359190167406334405874582809537517917207065797478085815478",
 "51736796226918634475306309030170638317593731902968947955129977056980154704835",
 "80606519394389340347535456844178757914249479511109652928032345849947742640001",
 "86646969267870499441219729993247338930568504973442202955453485138006011242510",
 "47448126942962947145968385773494852613454301779441032542506814147931424899856",
 "99357016486845636346084285396865530931330391991559146790449319148208376032611",
 "101850842879460865594102485035096511012687642386331647647842006078628220922945",
 "83710274435837179321657119367045261994374612060452561956197589308109613747912",
 "22780391239648640992291856012027610362765137746516325124666630263643252755363",
 "49364570455202070263394596791769832569093874039123175492296410181355716062447",
 "115393342363013183020188289887976462542748773519129709890119751808165487991568",
 "102518339043617137568980609827159588348299028185857577659442574548741120279819",
 "48055925401133761514155071506283285309019631743563095972929628144351404655510",
 "24148106777618243809388308342515127372600609507961423813662651306193378480837"
]
const COLORS := ["ff536b","24dbbc","9672ff","ff9433","4daaff","ef62ca","b9e847","66dfff"]

func build(token: String, species: String) -> void:
	var seed_bytes := token.sha256_buffer()
	var palettes := {"Charizard":"ff6427","Blastoise":"38bfff","Venusaur":"4fe892","Eevee":"ffc269","Gengar":"b184ff","Snorlax":"48dad2","Dragonite":"ffb643","Mewtwo":"db91ff","Psyduck":"ffe456"}
	var enamel := Color(palettes.get(species,"76ceff"))
	var themes := {"Bulbasaur":"53e796","Charmander":"ff743a","Squirtle":"45d7ff","Vulpix":"ff9562","Lapras":"73edff","Dragonite":"ffbb52","Jolteon":"ffdf48","Flareon":"ff5b37"}
	var custom := not palettes.has(species) or species == "Dragonite"
	if custom:
		var base := Color(themes.get(species,"76ceff"))
		var hue := base.h if themes.has(species) else species.sha256_buffer()[0]/255.0
		enamel = Color.from_hsv(fposmod(hue+(seed_bytes[29]-128)/1850.0,1.0),0.72,1.0)
	var signature := token not in LEGACY_TOKENS
	if signature:
		enamel = Color(COLORS[seed_bytes[31]%8]).lerp(enamel,0.18)
	var gold := Color("#ffcb70")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var radius := 0.68 + 0.030*seed_bytes[0]/255.0
	if species == "Lapras": radius += 0.044
	if species == "Charizard":
		radius -= 0.092
	var rim := Color("#253659")
	for i in 64:
		var a := TAU*i/64.0
		var b := TAU*(i+1)/64.0
		for j in 3:
			var r := radius + 0.017*j
			var points := [Vector3(sin(a)*r,0.012,cos(a)*r),Vector3(sin(b)*r,0.012,cos(b)*r),Vector3(sin(b)*(r+0.017),0.012,cos(b)*(r+0.017)),Vector3(sin(a)*(r+0.017),0.012,cos(a)*(r+0.017))]
			st.set_color(rim if j==1 else (gold if j==0 else enamel))
			for k in [0,1,2,0,2,3]:
				st.add_vertex(points[k])
	if signature:
		var teeth := 4+seed_bytes[30]%8
		for j in teeth:
			var axis := Vector3.BACK.rotated(Vector3.UP,TAU*j/teeth)
			var tip := axis*(radius+0.078+seed_bytes[j]/5200.0)
			_shard(st,axis*(radius+0.008)+Vector3.UP*0.02,tip+Vector3.UP*0.043,0.024,enamel if j%2 else gold)
	for i in 12:
		var a := i*TAU/12.0
		var at := Vector3(sin(a)*(radius+0.025),0.036,cos(a)*(radius+0.025))
		var c := Color.from_hsv(fposmod(enamel.h + (seed_bytes[1+i]-128)/900.0,1.0),0.67,1.0)
		var h := 0.014 + seed_bytes[i+13]/12000.0
		_crystal(st,at,0.033,h,c,gold)
	for side in [-1,1]:
		if themes.has(species):
			var origin := Vector3(side*radius,0.04,0)
			if species == "Lapras":
				origin = Vector3(side*0.095,0.04,0.76).rotated(Vector3.UP,-0.445)
			var height := 0.18+seed_bytes[28]/4000.0
			var count := 3
			if species == "Vulpix": count = 6
			if species == "Squirtle" or species == "Lapras":
				for j in 4:
					var pos := origin+Vector3(side*(j-1)*0.052,0.038+0.042*sin(j*1.65),0)
					if species == "Lapras": pos.y *= 0.57
					_crystal(st,pos,0.044-j*0.005,0.067-j*0.009,enamel.lightened(0.14*j),gold)
			elif species == "Jolteon":
				for j in 2:
					var pos := origin+Vector3(side*j*0.056,0,0)
					_shard(st,pos,pos+Vector3(side*0.065,height*0.56,0),0.033,gold)
					_shard(st,pos+Vector3(side*0.014,height*0.44,0),pos+Vector3(side*0.086,height,0),0.032,enamel)
			else:
				for j in count:
					var t := float(j)/(count-1)
					var tip := Vector3(side*(t-0.37)*0.20,height*(1.0-0.38*abs(t*2-1)),0)
					if species == "Dragonite": tip = Vector3(side*(0.04+t*0.10),height*(0.55+t*0.52),0)
					if species in ["Charmander","Flareon"]: tip.x += side*0.048
					_shard(st,origin+Vector3(0,0,j*0.006),origin+tip,0.032 if count==3 else 0.019,enamel.lerp(gold,t*0.65))
				_crystal(st,origin,0.053,height*0.48,enamel.lightened(0.4),gold)
			continue
		for i in (3+seed_bytes[28]%2 if custom else 3):
			var at := Vector3(side*(radius+0.045*i),0.061+i*0.034,0.0)
			if species == "Charizard" and side == -1:
				at = at.rotated(Vector3.UP,0.86)
			if custom:
				at.y += 0.027
				_crystal(st,at,0.055-i*0.006,0.085+seed_bytes[25+i]/2400.0,enamel,gold)
			else:
				_crystal(st,at,0.04-i*0.006,0.07+seed_bytes[25+i]/6400.0,enamel,gold)
	var shape := MeshInstance3D.new()
	shape.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shape.material_override = mat
	add_child(shape)

func _crystal(st: SurfaceTool, at: Vector3, r: float, h: float, tint: Color, trim: Color) -> void:
	for j in 6:
		var a := j*TAU/6.0
		var b := (j+1)*TAU/6.0
		var u := at+Vector3(cos(a)*r,0,sin(a)*r)
		var v := at+Vector3(cos(b)*r,0,sin(b)*r)
		for face in [1,-1]:
			var c := tint if face==1 else trim
			st.set_color(c.lightened(0.48) if j==1 else c.darkened(0.09*(j%4)))
			st.add_vertex(u)
			st.add_vertex(v)
			st.add_vertex(at+Vector3.UP*(h if face==1 else -0.032))

func _shard(st: SurfaceTool, start: Vector3, tip: Vector3, width: float, tint: Color) -> void:
	var center := start.lerp(tip,0.42)
	var edge := (tip-start).normalized().cross(Vector3.BACK)*width
	var corners := [start,center+edge,tip,center-edge]
	for side in [-1,1]:
		for i in 4:
			st.set_color(tint.lightened(0.35) if i==1 else tint.darkened(0.1*i))
			st.add_vertex(corners[i])
			st.add_vertex(corners[(i+1)%4])
			st.add_vertex(center+Vector3.BACK*width*side)
