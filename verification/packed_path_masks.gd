extends SceneTree

# Run against an exported PCK to cover the texture remap used by Web builds.
func _initialize() -> void:
	var masks = load("res://scripts/world/terrain/path_mask.gd")
	for zone in ["pallet_town", "route_1"]:
		var path: String = masks.mask_file(zone, 0)
		var image: Image = masks.decode(path)
		if image == null or image.is_empty():
			printerr("Missing dirt path mask: ", path)
			quit(1)
			return
	print("Decoded Pallet Town and Route 1 dirt masks.")
	quit()
