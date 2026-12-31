extends RefCounted
## Tone curves measured against the same cameras on the desktop renderer.
## The 8-bit Compatibility path has no volumetric fill, SSAO or HDR glow.
## Lift, white point, midtone correction and saturation. This pass runs on
## the existing scene grab beneath the HUD. No additional screen copies.
const PROFILES := {
	"pewter_gym_env": Vector4(.087,.854,.063,.969),
	"cerulean_gym_env": Vector4(.071,.836,-.234,.913),
	"vermilion_gym_env": Vector4(.049,.905,.304,.962),
	"celadon_gym_env": Vector4(.092,.865,-.077,.887),
	"viridian_gym_env": Vector4(.075,.921,.597,.969),
	"blaine_gym_env": Vector4(.037,.913,-.06,.953),
	"seafoam_env": Vector4(.092,.903,.23,.874),
	"cave_env": Vector4(.056,.932,.072,.926),
	"rock_tunnel_lit_env": Vector4(.052,.966,.114,.927),
	"volcano_env": Vector4(.043,.925,-.072,.963),
	"silph_co_env": Vector4(.092,.87,.477,.934),
	"rocket_hideout_env": Vector4(.083,.846,-.265,.945),
	"lavender_tower_env": Vector4(.064,.917,.217,.941),
	"league_arena_env": Vector4(.058,.84,-.211,.947),
	"colosseum_env": Vector4(.103,.893,.09,.938),
}

static func for_room(room:Node,path:String)->Vector4:
	var title:=str(room.name) if is_instance_valid(room) else ""
	if title.begins_with("SSAnne") and title!="SSAnneDeck":
		return Vector4(.034,.886,.166,.928)
	if title.begins_with("VictoryRoad"):
		return Vector4(.11,.926,.323,.932)
	if title in ["SaffronGym","FuchsiaGym","SaffronDojo"]:
		return Vector4(.085,.858,.176,.94)
	if title=="PowerPlant":
		return Vector4(.048,.877,-.138,.932)
	return PROFILES.get(path.get_file().get_basename(),Vector4.ZERO)
