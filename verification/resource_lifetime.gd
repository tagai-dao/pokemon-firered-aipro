extends SceneTree
# Compare direct compilation with a background PackedScene load and a
# main-thread GDScript cache. No world activation, music or saves.
const SCENES := ["res://scenes/world/overworld.tscn","res://scenes/world/zones/pallet_town.tscn",
	"res://scenes/world/zones/route_1.tscn","res://scenes/world/zones/windward_cape.tscn",
	"res://scenes/world/zones/pewter_city.tscn","res://scenes/world/zones/saffron_city.tscn",
	"res://scenes/world/zones/celadon_city.tscn"]
var live: Array[Resource]=[]
var code: Dictionary={}

func _initialize() -> void:
	call_deferred("_run")

func prime(path: String, depth:=0) -> void:
	if depth>4: return
	for descriptor in ResourceLoader.get_dependencies(path):
		var f: String = descriptor.split("::")[-1]
		if f.ends_with(".gd") and not code.has(f):
			code[f]=load(f)
		elif f.ends_with(".tscn"):
			prime(f,depth+1)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var start := Time.get_ticks_msec()
	for path in SCENES:
		if not ResourceLoader.exists(path): continue
		var first:=Time.get_ticks_msec()
		if args.has("prime"):prime(path)
		if args.has("live"):code[path]=await load("res://scripts/async_assets.gd").prime_scene_scripts(path)
		var primed:=Time.get_ticks_msec()
		if args.has("direct"):live.append(load(path))
		elif args.has("cpu"):
			var loader := load("res://scripts/async_assets.gd")
			var scene: Resource = await loader.cpu(func(): return load(path))
			live.append(scene)
		elif args.has("script"):
			for descriptor in ResourceLoader.get_dependencies(path):
				var f: String = descriptor.split("::")[-1]
				if f.ends_with(".gd") and not code.has(f):
					ResourceLoader.load_threaded_request(f)
					while ResourceLoader.load_threaded_get_status(f)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
						await process_frame
					code[f]=ResourceLoader.load_threaded_get(f)
			ResourceLoader.load_threaded_request(path)
			while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await process_frame
			live.append(ResourceLoader.load_threaded_get(path))
		else:
			ResourceLoader.load_threaded_request(path)
			while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await process_frame
			live.append(ResourceLoader.load_threaded_get(path))
		print("LOADED ",path," scripts=",code.size()," prime=",primed-first," pack=",Time.get_ticks_msec()-primed)
		if args.has("first"):break
	print("LOAD_DURATION ",Time.get_ticks_msec()-start)
	live.clear()
	code.clear()
	await process_frame
	quit()
