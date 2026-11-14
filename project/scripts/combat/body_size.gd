extends RefCounted











const PokemonSprites: = preload("res://scripts/pokemon_sprites.gd")



const REF_SUM: = 0.4


const R_MIN: = 0.2
const R_MAX: = 1.1

const IMPACT_BACK_MIN: = 0.3



static func radius(species: String) -> float:
	return clampf(PokemonSprites.footprint_m(species) * 0.5, R_MIN, R_MAX)



static func contact(a_radius: float, b_radius: float, base: = 1.2) -> float:
	return base + maxf(a_radius + b_radius - REF_SUM, 0.0)




static func impact_back(radius_to_target: float, look_height: float) -> float:
	return maxf(IMPACT_BACK_MIN, minf(0.5 * look_height, radius_to_target))
