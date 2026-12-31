extends RefCounted
## Frame-accurate output from Godot's final composited window (no rearranged
## elements or motion interpolation). Start the game with --fixed-fps 24.
var folder:String
var index:=0
var last:=-1
var view:Viewport
var failures:=0
var marks:Dictionary={}

func begin(vp:Viewport,base:String)->void:
	folder=base
	view=vp
	RenderingServer.frame_post_draw.connect(_frame)

func mark(label:String)->void:
	marks[label]=index

func _frame()->void:
	if last==Engine.get_process_frames() or index>=2400:return
	last=Engine.get_process_frames()
	var src:=view.get_texture().get_image()
	index+=1
	if src.save_webp(folder.path_join("take-%04d.webp"%index),true,.956)!=OK:
		failures+=1

func finish()->bool:
	RenderingServer.frame_post_draw.disconnect(_frame)
	var log:=FileAccess.open(folder.path_join("cuts.json"),FileAccess.WRITE)
	log.store_string(JSON.stringify({"frames":index,"cues":marks},"\t")+"\n")
	log.close()
	print("RECORDED ",index," ",marks," failures ",failures)
	return failures==0 and index>0 and index<2400
