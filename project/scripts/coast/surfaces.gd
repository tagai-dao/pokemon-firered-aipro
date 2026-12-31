extends RefCounted
## Treatment for non-facial surfaces. Only changes the material of the
## actor already loaded. The original base colour, UV atlas and variant
## palette are still used for every pixel.
enum Finish { MATTE, HAIR, DOWN, SLICK, BARK, MINERAL }
const DOWN := [16,17,18,19,20,21,22,25,26,35,36,37,38,39,40,48,52,53,56,57,
	58,59,63,64,65,77,78,83,84,85,86,87,96,97,104,105,108,113,115,125,128,
	133,135,136,143,144,145,146,151]
const SLICK := [7,8,9,60,61,62,72,73,79,80,90,91,98,99,116,117,118,119,120,
	121,129,130,131,132,134,138,139,147,148]
const FOLIAGE := [1,2,3,43,44,45,46,47,69,70,71,102,103,114]
const MINERAL := [27,28,74,75,76,81,82,95,111,112,137,140,141,142]

static func profile(model:Node3D)->int:
	var key:=model.scene_file_path.get_file().get_basename()
	if key in ["lets_go_pikachu","lets_go_partner_eevee","lets_go_collector_pikachu","lets_go_collector_articuno"]:return Finish.DOWN
	if not key.is_valid_int():return Finish.MATTE
	var code:=int(key)
	if code in DOWN:return Finish.DOWN
	if code in SLICK:return Finish.SLICK
	if code in FOLIAGE:return Finish.BARK
	if code in MINERAL:return Finish.MINERAL
	return Finish.MATTE

static func finish(cel:ShaderMaterial,group:int,face:bool,part:String)->void:
	if face or group==Finish.MATTE or part.contains("mouth") or part.contains("tongue") or part.contains("outline"):return
	cel.set_shader_parameter("finish_kind",group)
	match group:
		Finish.DOWN:
			cel.set_shader_parameter("rim_strength",.246)
			cel.set_shader_parameter("spec_strength",.1)
			cel.set_shader_parameter("roughness_val",.85)
		Finish.SLICK:
			cel.set_shader_parameter("spec_strength",.36)
			cel.set_shader_parameter("roughness_val",.32)
		Finish.BARK:
			cel.set_shader_parameter("spec_strength",.19)
			cel.set_shader_parameter("roughness_val",.59)
		Finish.MINERAL:
			cel.set_shader_parameter("spec_strength",.30)
			cel.set_shader_parameter("roughness_val",.49)
