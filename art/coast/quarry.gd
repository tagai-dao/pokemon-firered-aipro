extends SceneTree
## Generates periodic paving relief offline. RG encodes a slope, B stone
## brightness and A a warm/cool mineral mix. No scene art is read as input.
const N := 512
const KINDS := ["slabs","flagstone","herringbone","asphalt"]
const METRES := [3.2,4.8,3.2,4.8]

func _initialize()->void:
	var out:=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	for k in KINDS.size():
		var layer:=_bake(k)
		var name:String=KINDS[k]
		var ok:=layer.save_png(out.path_join(name+".png"))
		if ok!=OK:
			quit(2)
			return
		print("QUARRY_READY ",name)
	quit()

func _unit(x:int,y:int,salt:int=0)->float:
	var v:=12741*x+8519*y+65773*salt
	v=(v^(v>>15))*68387
	v=(v^(v>>13))*32779
	return float((v^(v>>16))&65535)/65535.

func _noise(p:Vector2,period:int,s:int)->float:
	var uv:=p*period
	var base:=uv.floor()
	var a:=int(base.x)%period
	var b:=int(base.y)%period
	var x:=(a+1)%period
	var y:=(b+1)%period
	var t:=uv-base
	t=t*t*(Vector2(3.,3.)-2.*t)
	return lerpf(lerpf(_unit(a,b,s),_unit(x,b,s),t.x),lerpf(_unit(a,y,s),_unit(x,y,s),t.x),t.y)-.5

func _course(p:Vector2,fishtail:bool)->Vector3:
	# Two-by-one rectangular pavers fit a four-cell herringbone cycle.
	var a:=Vector2(p.x+p.y,p.y-p.x)*8. if fishtail else p*Vector2(5.,8.)
	if not fishtail and int(floorf(a.y))%2==1:a.x+=.5
	var base:=a.floor()
	var dims:=Vector2.ONE
	if fishtail:
		var cycle:=posmod(int(base.x+base.y),4)
		if cycle<2:
			dims.x=2.
			base.x-=cycle
		else:
			dims.y=2.
			base.y-=cycle-2
	var offset:=(a-base-dims*.5).abs()-dims*.5
	if fishtail:
		offset*=3.2/(8.*sqrt(2.))
		base=Vector2(posmod(int(base.x-base.y),16),posmod(int(base.x+base.y),16))
	else:
		offset*=Vector2(.64,.4)
		base.x=posmod(int(base.x),5)
	var radius:=.019 if fishtail else .028
	var rim:=offset+Vector2.ONE*radius
	var dist:=radius-rim.max(Vector2.ZERO).length()-minf(0.,maxf(rim.x,rim.y))
	return Vector3(dist,_unit(int(base.x),int(base.y),37),_unit(int(base.x),int(base.y),17))

func _field(p:Vector2)->Vector3:
	# Rounded fieldstones. Project onto the actual bisector, so the mortar
	# keeps its width even between two irregularly spaced stones.
	var point:=p*8.
	var cell:=point.floor()
	var first:=10.
	var second:=11.
	var winner:=Vector2.ZERO
	var next:=Vector2.ZERO
	var salt:=Vector2i.ZERO
	for j in range(-1,2):
		for i in range(-1,2):
			var pos:=cell+Vector2(i,j)
			var col:=posmod(int(pos.x),8)
			var row:=posmod(int(pos.y),8)
			pos+=Vector2(.16,.16)+.68*Vector2(_unit(col,row,7),_unit(col,row,19))
			var d:=pos.distance_squared_to(point)
			if d<first:
				second=first
				next=winner
				first=d
				winner=pos
				salt=Vector2i(col,row)
			elif d<second:
				second=d
				next=pos
	var dist:=(second-first)*.3/maxf(.12,next.distance_to(winner))
	return Vector3(dist,_unit(salt.x,salt.y,13),_unit(salt.x,salt.y,31))

func _bake(k:int)->Image:
	var out:=Image.create(N,N,false,Image.FORMAT_RGBA8)
	var relief:=PackedFloat32Array()
	relief.resize(N*N)
	for y in N:
		for x in N:
			var p:=(Vector2(x,y)+Vector2.ONE*.5)/N
			var grain:=_unit(x,y,113)-.5
			var sand:=_noise(p,171,21)
			var grit:=_noise(p,68,5)
			var wash:=_noise(p,18,59)
			var cloud:=_noise(p,6,101)
			var mica:=smoothstep(.36,.51,sand+.22*grain)
			var dent:=smoothstep(.24,.46,-sand*.51-grit*.81-grain*.16)
			var height:=.0009*grain+.0012*sand+.0018*grit+.0026*wash
			var shade:=1.+.085*grain+.133*sand+.045*grit+.091*wash+.081*cloud
			var mineral:=.5+wash*.21+cloud*.42
			if k==3:
				shade+=.32*grain+.115*grit+.192*mica-.216*dent
				height+=.0013*grain+.0011*mica-.0022*dent
			else:
				var tile:=_field(p) if k==1 else _course(p,k==2)
				var d:=tile.x+(grit*.012+sand*.006+grain*.004)*(1.46 if k==1 else .94)
				var edge:=.007 if k!=1 else .009
				var top:=smoothstep(edge*.69,edge+.014,d-dent*.008)
				var face:=smoothstep(edge-.003,edge+.004,d)
				var wear:=1.-smoothstep(edge+.015,edge+.052,d)
				shade+=.155*(tile.y-.5)+.044*mica-.171*dent*(.49+wear)
				shade*=lerpf(.612,.92,face)+.08*top+.053*(face-top)
				mineral+=.35*(tile.z-.5)
				height+=top*(.008+tile.y*.003)-.0009*dent
			relief[y*N+x]=height
			out.set_pixel(x,y,Color(.5,.5,shade*.5,mineral))
	for y in N:
		for x in N:
			var c:=out.get_pixel(x,y)
			var sx:=relief[y*N+posmod(x-1,N)]-relief[y*N+((x+1)%N)]
			var sy:=relief[posmod(y-1,N)*N+x]-relief[((y+1)%N)*N+x]
			var slope:=Vector2(sx,sy)*(.226*float(N)/float(METRES[k]))
			out.set_pixel(x,y,Color(.5+slope.x,.5+slope.y,c.b,c.a))
	return out
