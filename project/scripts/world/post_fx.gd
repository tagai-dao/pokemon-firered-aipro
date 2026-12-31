extends CanvasLayer







@export_range(0.0, 1.0) var vignette: = 0.09
@export_range(0.0, 1.0) var vignette_softness: = 0.68
@export_range(0.0, 0.1) var grain: = 0.004
@export var shadow_tint: = Color(0.46, 0.58, 0.78)
@export var highlight_tint: = Color(1.0, 0.97, 0.92)
@export_range(0.0, 1.0) var toning: = 0.08

const SHADER: = "\nshader_type canvas_item;\nuniform sampler2D screen : hint_screen_texture, filter_linear;\nuniform float vignette;\nuniform float softness;\nuniform float grain;\nuniform vec3 shadow_tint;\nuniform vec3 highlight_tint;\nuniform float toning;\nuniform vec4 room_curve = vec4(0.0);\n\nfloat hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }\n\nvoid fragment() {\n\tvec3 c = texture(screen, SCREEN_UV).rgb;\n\tfloat l = dot(c, vec3(0.299, 0.587, 0.114));\n\tvec3 toned = mix(c * shadow_tint * 1.45, c * highlight_tint, smoothstep(0.08, 0.78, l));\n\tc = mix(c, toned, toning);\n\tif (room_curve.y > 0.0) {\n\t\tvec3 value = clamp(c,0.,1.);\n\t\tvec3 mid = value + room_curve.z * value * (1.-value);\n\t\tvec3 result = room_curve.x*vec3(.944,.991,1.066)+(room_curve.y-room_curve.x)*mid;\n\t\tc = mix(vec3(dot(result,vec3(.213,.715,.072))),result,room_curve.w);\n\t}\n\tvec3 over = max(c - vec3(0.90), vec3(0.0));\n\tc = c - over * 0.28;\n\tvec2 d = (SCREEN_UV - 0.5) * vec2(1.0, 0.8);\n\tfloat v = smoothstep(0.78, 0.78 - softness, length(d) * 1.32);\n\tc *= mix(1.0 - vignette, 1.0, v);\n\tc += (hash(SCREEN_UV * 1000.0 + TIME) - 0.5) * grain;\n\tCOLOR = vec4(clamp(c, vec3(0.0), vec3(1.0)), 1.0);\n}\n"
























var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void :
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	SpikeLog.mark("shader_new:post_fx")
	var sh: Shader = preload("res://scripts/perf/shader_cache.gd").of(SHADER)
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect.material = _mat
	add_child(_rect)


func _process(_d: float) -> void :
	_mat.set_shader_parameter("vignette", vignette)
	_mat.set_shader_parameter("softness", vignette_softness)
	_mat.set_shader_parameter("grain", grain)
	_mat.set_shader_parameter("shadow_tint", Vector3(shadow_tint.r, shadow_tint.g, shadow_tint.b))
	_mat.set_shader_parameter("highlight_tint", Vector3(highlight_tint.r, highlight_tint.g, highlight_tint.b))
	_mat.set_shader_parameter("toning", toning)

func set_room_curve(value:Vector4)->void:
	if _mat:_mat.set_shader_parameter("room_curve",value)
