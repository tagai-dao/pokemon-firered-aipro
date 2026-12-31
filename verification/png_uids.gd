extends SceneTree
## Verify that both names for each identical image still resolve independently.
func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var output:=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	var records:=[]
	var seen:={}
	var failures:=0
	var names:=PackedStringArray()
	for meal in ["broth","curry","feast","gratin","porridge","stew","tisane","vegetables"]:
		names.append(meal)
		names.append("icons/"+meal)
	for item in ["bitter_herbs","honey","milk","rice","salt","spices"]:
		names.append("ingredients/"+item)
	for item in names:
		var dimensions:=Vector2i.ZERO
		for base in ["assets/ui/cooking/","assets/sprites/picnic/"]:
			var path:String="res://"+base+item+".png"
			var uid:=ResourceLoader.get_resource_uid(path)
			var valid:=uid>=0 and ResourceUID.has_id(uid)
			var key:=ResourceUID.id_to_text(uid) if valid else ""
			var resolved:=ResourceUID.get_id_path(uid) if valid else ""
			var texture:=ResourceLoader.load(path) as Texture2D
			var alternate:=ResourceLoader.load(key) as Texture2D if valid else null
			var size:=Vector2i(texture.get_size()) if texture else Vector2i.ZERO
			if dimensions==Vector2i.ZERO:dimensions=size
			var ok:=resolved==path and not seen.has(uid) and texture!=null and alternate==texture and size==dimensions and size.x>0 and size.y>0
			if not ok:
				failures+=1
				print("PNG_UNRESOLVED ",path," ",key," ",resolved," ",size)
			seen[uid]=true
			records.append({"path":path,"uid":key,"resolved":resolved,"width":size.x,"height":size.y,"ok":ok})
	var file:=FileAccess.open(output.path_join("png.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(records))
	file.close()
	print("PNG_CHECK ",records.size()," failures=",failures)
	quit(0 if failures==0 and seen.size()==44 else 1)
