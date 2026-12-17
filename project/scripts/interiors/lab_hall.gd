extends Node3D
## Single batched corridor finish. Door clearances and collision belong to the room.
const Finish := preload("res://scripts/world/viridian_facades.gd")

func _ready() -> void:
	var f := Finish.new()
	for key in ["SouthA", "SouthB", "SouthC", "SouthD"]:
		var wall = get_node(key)
		var w: float = wall.size.x
		var p: Vector3 = wall.position + Vector3(0, 0, 0.51)
		f._piece(f.TEAL, p+Vector3.UP*0.30, Vector3(w,0.60,0.04))
		f._piece(f.GOLD, p+Vector3(0,0.615,0.01), Vector3(w,0.045,0.055))
		f._piece(f.SLATE, p+Vector3.UP*1.86, Vector3(w,0.09,0.09))
		f._piece(f.SLATE, p+Vector3.UP*0.055, Vector3(w,0.11,0.09))
		for i in range(1,int(w)):
			f._piece(f.IVORY, p+Vector3(i-w/2,1.23,0), Vector3(0.023,1.16,0.04))
		# Recessed service channel under the top trim.
		f._piece(f.GLASS, p + Vector3.UP * 1.755, Vector3(w, 0.09, 0.055))
		for i in int(w):
			f._piece(f.TEAL, p + Vector3(i - w/2 + 0.5, 0.32, 0.03), Vector3(0.92, 0.36, 0.04))
			f._piece(f.SLATE, p + Vector3(i - w/2 + 0.5, 0.48, 0.06), Vector3(0.2, 0.032, 0.035))
	# Six server racks share the hall mesh. Vent strips sit just proud of the pale trays.
	for key in ["WallServer9", "WallServer13", "WallServer25", "WallServer29", "WallServer41", "WallServer45"]:
		var rack: Vector3 = get_node(key).position
		for side in [-1.0, 1.0]:
			f._piece(f.SKY, rack + Vector3(side * 0.348, 0.91, 0.445), Vector3(0.042, 1.79, 0.046))
		f._piece(f.SLATE, rack + Vector3(0, 1.812, 0), Vector3(0.79, 0.055, 0.90))
		f._piece(f.GOLD, rack + Vector3(0, 1.718, 0.45), Vector3(0.44, 0.032, 0.025))
		for row in 6:
			var tray := rack + Vector3(-0.074, 1.8125 * (0.15 + row * 0.135), 0.466)
			for offset in [-0.024, 0.024]:
				f._piece(f.SLATE, tray + Vector3.UP * offset, Vector3(0.39, 0.026, 0.024))
	for idx in 3:
		var p := Vector3((idx-1)*16, 1.94, 1)
		f._piece(f.SLATE,p,Vector3(1.2,0.18,1.14))
		f._piece(Color("43c0ab"),p+Vector3(0,0,0.58),Vector3(0.68,0.052,0.03))
		for side in [-1.0,1.0]:
			f._piece(f.SLATE,p+Vector3(0.54*side,-1.01,0.55),Vector3(0.08,1.86,0.11))
		# Count bars distinguish the three research bays without text.
		var plate := p+Vector3(-0.96,-0.63,0.56)
		f._piece(f.SLATE,plate,Vector3(0.54,0.34,0.06))
		for j in idx+1:
			f._piece(f.GOLD,plate+Vector3((j-idx*0.5)*0.12,0,0.04),Vector3(0.07,0.19,0.02))
	# High clerestory and continuous ceiling rail visible behind the partitions.
	for y in [3.1,4.65]:
		f._piece(f.TEAL,Vector3(0,y,-7.43),Vector3(47,0.12,0.16))
	for i in range(-11,12):
		f._piece(f.SKY,Vector3(i*2,3.87,-7.47),Vector3(1.92,1.42,0.08))
		f._piece(f.GLASS,Vector3(i*2,4.33,-7.42),Vector3(1.92,0.46,0.04))
	# Continue the rear and side walls above the shell for low dialogue angles.
	f._piece(f.GLASS,Vector3(0,7.4,-7.46),Vector3(47.2,3.6,0.1))
	for side in [-1.0,1.0]:
		f._piece(f.GLASS,Vector3(23.46*side,7.4,0),Vector3(0.1,3.6,15))
	f._finish(self, [], "HallFinish")
