extends RefCounted
## One album and collision policy for the field and garden cameras.

static func folder(zh:bool)->String:
	if OS.has_feature("web"):return ""
	var base:=OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if base.is_empty():base=OS.get_user_data_dir()
	return base.path_join("听澜相册" if zh else "Tide Album")


static func ensure(path:String)->String:
	if OS.has_feature("web"):return ""
	if not path.is_empty() and DirAccess.make_dir_recursive_absolute(path)==OK:return path
	var local:=OS.get_user_data_dir().path_join("Tide Album")
	return local if DirAccess.make_dir_recursive_absolute(local)==OK else ""


static func export_png(shot:Image,album:String,prefix:="Tide")->String:
	if not shot or shot.is_empty():return ""
	var name:=prefix+"-"+Time.get_datetime_string_from_system().replace(":","-")
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(shot.save_png_to_buffer(),name+".png","image/png")
		return name+".png"
	if album.is_empty():return ""
	var dest:=album.path_join(name+".png")
	var n:=1
	while FileAccess.file_exists(dest):
		dest=album.path_join("%s-%02d.png"%[name,n])
		n+=1
	return dest if shot.save_png(dest)==OK else ""
