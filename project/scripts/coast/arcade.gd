@tool
extends Node3D
## The 91 shuttered shops are ordinary message signs. Share one material
## and one time-of-day listener, never create new doorways or point lights.
const Props := preload("res://scripts/world/props.gd")
const PAINT := preload("res://shaders/coast_lane.gdshader")
const ROOT := "res://assets/coast/"
var paint: ShaderMaterial
var light: OmniLight3D

static func label_on(parent: Node3D, title: String) -> Label3D:
	var label := Label3D.new()
	label.font_size = 64
	label.outline_size = 0
	label.position = Vector3(0.,2.264,.334)
	label.text = title
	label.modulate = Color("fff1be")
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 24.
	label.visibility_range_end_margin = 2.
	parent.add_child(label)
	var f: Font = label.font if label.font else ThemeDB.fallback_font
	var width := maxf(f.get_string_size(label.tr(title),HORIZONTAL_ALIGNMENT_LEFT,-1,64).x,1.)
	label.pixel_size = minf(1.515 / width,.00285)
	return label

static func accepts(town: String, b: Dictionary) -> bool:
	return town=="saffron_city" and b.has("message") and not b.has("door") and String(b.id).begins_with("shop_")

static func place(pivot: Node3D, size: Vector3, b: Dictionary) -> bool:
	var order := int(String(b.id).get_slice("_",1))
	var style := (order*3+floori(float(order)/11.)*2) % 8
	var path := ROOT+"lane_%d.glb"%style
	if not ResourceLoader.exists(path):
		return false
	var parent := pivot.get_parent().get_parent()
	var control := parent.get_node_or_null("Shutters")
	if not control:
		control = new()
		control.name = "Shutters"
		parent.add_child(control)
		control.paint = ShaderMaterial.new()
		control.paint.shader = PAINT
		control.paint.set_shader_parameter("cloudbook",preload("res://assets/coast/cloudbook.png"))
		control.add_to_group("night_lights")
		var sky := pivot.get_tree().get_first_node_in_group("time_of_day")
		if sky:
			var level: Dictionary = sky.night_mult()
			control.set_period_mult(level.lamps,level.windows)
	var shop := (load(path) as PackedScene).instantiate() as Node3D
	pivot.add_child(shop)
	shop.position = Vector3(0.,.098,size.z*.5)
	shop.scale = Vector3(size.x/3.252, .965+.053*sin(order*3.54), size.z/2.43)
	var meshes := Props.meshes(shop)
	var h := 0.
	for part: MeshInstance3D in meshes:
		part.material_override = control.paint
		h = maxf(h,part.get_aabb().end.y*shop.scale.y)
	var prop := pivot.get_parent()
	var bounds := pivot.global_transform * AABB(Vector3(-size.x*.5,0.,-size.z*.5),Vector3(size.x,h,size.z))
	prop.set_meta("wall_bounds",bounds)
	prop.set_meta("height",h)
	prop.set_meta("geoms",meshes)
	prop.set_meta("coast_label",label_on(shop,String(b.message.title)))
	return true

func set_period_mult(lamps: float, windows: float) -> void:
	paint.set_shader_parameter("windows",clampf(windows,0.,1.))
	paint.set_shader_parameter("lamps",clampf(lamps,0.,1.))
