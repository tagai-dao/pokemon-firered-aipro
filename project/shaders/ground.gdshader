shader_type spatial;
// Pixel-art ground for the HD-2D overworld — the world's ground plane, a zone's own lawn and the
// round terrace rims (one shader; terrain_rim_blend.gdshader was a copy of this plus the rim
// looks). The tiling texture is sampled in world
// space (nearest), then tinted by two layers of soft noise so large fields don't
// look flat (lighter meadows, darker damp patches).
render_mode diffuse_lambert;
#include "res://shaders/weather_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tiles_per_meter = 0.5;
uniform vec3 tint_a : source_color = vec3(0.95, 1.00, 0.88);
uniform vec3 tint_b : source_color = vec3(0.76, 0.90, 0.72);
uniform vec3 tint_c : source_color = vec3(1.00, 0.98, 0.76);
uniform float noise_scale = 0.045;
uniform float patch_strength = 0.0;
uniform vec4 garden_bounds = vec4(0.0);
// Per-zone look: 0 = the green meadow, 1 = grey rock/stone ground (Pewter).
uniform float desaturate = 0.0;
uniform float biome_strength = 0.0;
uniform vec2 biome_z = vec2(-350.0, -383.0);
// The world axis biome_z runs along: (0, 1) = z (Route 2/3, north-south), (1, 0) = x (Route 4).
uniform vec2 biome_axis = vec2(0.0, 1.0);
// Round terrace rims (scripts/world/terrain/round_rim.gd) draw with this same shader: their mesh
// carries the bank in vertex COLOR (r = height up the bank, g = rim edge, 1 - a = "this is bank"),
// and the two looks below. A plain ground mesh has no colours (white), so none of it applies.
uniform float rock_cover = 0.0;
uniform bool fractured_rock = false;
// PF10: water holes are cut out of the ground MESH (scripts/world/ground_holes.gd) — no per-pixel
// hole test and no discard here, so this stays a plain opaque shader with early-Z.

varying vec3 world_pos;
varying float bank_mask;
varying float bank_height;
varying float rim_edge;
varying vec3 world_normal;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

vec2 rock_cell(vec2 p) {
	vec2 base=floor(p);vec2 local=fract(p);
	float first=10.0;float second=10.0;float tone=.5;
	for(int x=-1;x<=1;x++) {
		for(int y=-1;y<=1;y++) {
			vec2 offset=vec2(float(x),float(y));vec2 seed=base+offset;
			vec2 site=offset+vec2(hash(seed+17.0),hash(seed+41.0))*.7+vec2(.15);
			float d=length(site-local);
			if(d<first){second=first;first=d;tone=hash(seed+73.0);}
			else if(d<second){second=d;}
		}
	}
	return vec2(tone,smoothstep(.025,.075,second-first));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bank_mask = 1.0 - COLOR.a;
	bank_height = COLOR.r;
	rim_edge = COLOR.g;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 uv = world_pos.xz * tiles_per_meter * 0.72;
	// Dual-scale rotated anti-tiling on crisp 1024x1024 grass texture (zero pixel blocks, zero blur).
	vec2 uv_rot = mat2(vec2(0.8746, 0.4848), vec2(-0.4848, 0.8746)) * (uv * 0.63 + vec2(0.37, 0.71));
	float anti_tile = smoothstep(0.25, 0.75, noise(world_pos.xz * 0.14 + 5.3));
	vec3 c_main = texture(albedo_tex, uv).rgb;
	vec3 c_alt = texture(albedo_tex, uv_rot).rgb;
	vec3 c = mix(c_main, c_alt, anti_tile * 0.35);
	float tex_luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(tex_luma), desaturate);
	float n1 = noise(world_pos.xz * noise_scale);
	float n2 = noise(world_pos.xz * noise_scale * 3.7 + 17.0);
	float macro_wave = noise(world_pos.xz * 0.085 + vec2(3.1, 7.4)) * 0.62
		+ noise(world_pos.xz * 0.19 + vec2(14.6, 2.8)) * 0.38;

	// Procedural dappled sunlight mottling: gentle large-scale warm sunlit glades
	// vs cool emerald-teal canopy leaf-shadow patches (alive like Switch Route 1 / Pallet Town).
	vec2 dapple_drift = vec2(TIME * 0.022, TIME * 0.014);
	float dapple_broad = noise(world_pos.xz * 0.105 + vec2(4.2, 11.8) + dapple_drift);
	float dapple_med = noise(world_pos.xz * 0.24 + vec2(19.3, 6.1) - dapple_drift * 0.7);
	float dapple_field = dapple_broad * 0.64 + dapple_med * 0.36;
	float sun_dapple = smoothstep(0.52, 0.80, dapple_field);
	float shade_dapple = 1.0 - smoothstep(0.24, 0.48, dapple_field);

	// Crisp multi-scale painterly grass-tuft & clover micro-grain so lawn never reads as flat green.
	float tuft_med = noise(world_pos.xz * 2.6 + vec2(7.3, 13.1));
	float tuft_fine = noise(world_pos.xz * 8.4 + vec2(tuft_med * 1.3, -tuft_med * 1.1));
	float blade_grain = mix(tuft_med, tuft_fine, 0.55);

	vec3 tint = mix(tint_b, tint_a, smoothstep(0.28, 0.72, n1));
	tint = mix(tint, tint_c, smoothstep(0.56, 0.84, n2) * 0.50);
	// Switch-era painterly meadow palette (linear space):
	// Cool canopy-dappled emerald shadow -> lush sunlit meadow -> warm golden-chartreuse glade.
	vec3 grass_col = c * tint;
	float meadow_weight = clamp(1.0 - desaturate, 0.0, 1.0);
	vec3 meadow_cool_shade = vec3(0.062, 0.238, 0.082);
	vec3 meadow_mid = vec3(0.118, 0.365, 0.054);
	vec3 meadow_sun = vec3(0.188, 0.478, 0.066);
	vec3 meadow_dapple = vec3(0.268, 0.575, 0.084);
	float trough_to_sun = smoothstep(0.22, 0.78, macro_wave * 0.65 + n1 * 0.35);
	vec3 meadow_target = mix(meadow_mid * 0.88, meadow_mid, smoothstep(0.0, 0.45, trough_to_sun));
	meadow_target = mix(meadow_target, meadow_sun, smoothstep(0.42, 0.96, trough_to_sun));
	// Blend cool leaf-shadow pockets and warm sunlit dapple pools across the turf.
	meadow_target = mix(meadow_target, meadow_cool_shade, shade_dapple * 0.48);
	meadow_target = mix(meadow_target, meadow_dapple, sun_dapple * 0.52);
	// Subtle procedural grass-blade contrast combined with 1024x1024 texture luminance.
	float detail_var = clamp(0.84 + tex_luma * 0.78 + (blade_grain - 0.5) * 0.30, 0.78, 1.24);
	vec3 lifted_meadow = mix(grass_col * 1.42, meadow_target * detail_var, 0.80);
	grass_col = mix(grass_col, lifted_meadow, meadow_weight);
	float g_luma = dot(grass_col, vec3(0.299, 0.587, 0.114));
	grass_col = mix(vec3(g_luma), grass_col, 0.97);
	// Let the lawn return to the shared route colour before the zone seam.
	if (garden_bounds.z > garden_bounds.x) {
		vec2 edge = min(world_pos.xz - garden_bounds.xy, garden_bounds.zw - world_pos.xz);
		float garden = smoothstep(0.0, 5.5, min(edge.x, edge.y));
		vec3 spring = OUTPUT_IS_SRGB ? vec3(0.164, 0.115, 0.072) : vec3(0.088, 0.098, 0.034);
		grass_col += spring * .28 * garden * detail_var * (0.88 + 0.26 * sun_dapple - 0.38 * shade_dapple);
		// Soften the lawn without flattening the broad shadows or tinting roads.
		float lawn_value = dot(grass_col, vec3(0.299, 0.587, 0.114));
		grass_col = mix(grass_col, lawn_value * vec3(1.04, 1.0, 0.89), garden * meadow_weight * 0.06);
	}
	ALBEDO = grass_col * mix(vec3(1.), vec3(.88,.74,.62), meadow_weight);
	if (biome_strength > 0.0) {
		float biome = clamp((biome_z.x - dot(world_pos.xz, biome_axis)) / max(biome_z.x - biome_z.y, 0.01), 0.0, 1.0);
		biome = smoothstep(0.0, 1.0, biome) * biome_strength;
		vec3 dry = mix(c, vec3(dot(c, vec3(0.299, 0.587, 0.114))), 0.55) * vec3(1.16, 1.02, 0.76);
		ALBEDO = mix(c, dry, biome) * tint;
		float gravel = smoothstep(0.52, 0.72, noise(world_pos.xz * 0.24 + 42.0)) * biome * 0.7;
		float pebble = noise(world_pos.xz * 14.0 + 3.7);
		// Warm sunlit sandy-ochre soil (~#B89B6A sRGB -> linear) with pebble micro-detail.
		vec3 sandy_soil = mix(vec3(0.40, 0.27, 0.12), vec3(0.52, 0.36, 0.16), noise(world_pos.xz * 2.8));
		sandy_soil *= mix(0.90, 1.12, pebble);
		ALBEDO = mix(ALBEDO, sandy_soil, gravel);
	}
	if (patch_strength > 0.0) {
		float patches = noise(world_pos.xz * 0.28 + 91.0);
		ALBEDO *= 1.0 + (patches - 0.5) * patch_strength;
	}
	// Turf continues onto the rounded shoulder and rises from the foot in irregular patches.
	// At both mesh joints this is EXACTLY the same world-projected grass as the flat lawn.
	if (bank_mask > 0.001) {
		vec2 p_bank = world_pos.xz;
		float breakup = noise(p_bank * 4.2 + 31.0) - 0.5;
		float fine = noise(p_bank * 11.5 + 7.0) - 0.5;
		float edge = bank_height + breakup * 0.20 + fine * 0.09;
		float green = max(smoothstep(0.58, 0.94, edge), 1.0 - smoothstep(0.03, 0.36, edge));
		green = max(green, smoothstep(0.98, 1.0, bank_height));
		green = max(green, 1.0 - smoothstep(0.0, 0.025, bank_height));
		// Warm, sunnier sandy-ochre dirt (~#B89B6A sRGB -> linear) with procedural pebble/sand grain.
		float earth_noise = noise(vec2(p_bank.x * 2.5 + p_bank.y * 0.6, world_pos.y * 2.8) + 8.0);
		float pebble_grain = noise(p_bank * 15.0 + vec2(4.1, 9.2));
		float fine_grit = noise(p_bank * 30.0 + vec2(17.3, 2.5));
		vec3 ochre_shade = vec3(0.36, 0.24, 0.11);
		vec3 ochre_sun = vec3(0.52, 0.36, 0.16);
		vec3 earth = mix(ochre_shade, ochre_sun, earth_noise);
		earth *= mix(0.88, 1.12, pebble_grain * 0.65 + fine_grit * 0.35);
		// Carry soft dappled sunlight & cool canopy-shadow mottling across dirt edges too.
		earth = mix(earth, earth * vec3(0.76, 0.84, 0.90), shade_dapple * 0.32);
		earth = mix(earth, earth * vec3(1.10, 1.06, 0.96), sun_dapple * 0.28);
		ALBEDO = mix(earth, ALBEDO, green);
	}
	if (rock_cover > 0.0 && !fractured_rock) {
		vec2 p_rock = world_pos.xz;
		float grain = noise(p_rock*.85+5.0);
		vec2 cell=rock_cell(p_rock*.55);
		vec3 limestone = mix(vec3(.62,.57,.48),vec3(.79,.73,.62),cell.x);
		limestone *= mix(.78,1.0,cell.y)*(.96+.06*grain);
		float moss=smoothstep(.54,.77,noise(p_rock*.33+81.0))*(1.0-cell.y)*.7;
		limestone=mix(limestone,vec3(.31,.39,.17),moss);
		float cover = smoothstep(.04,.7,world_pos.y)*rock_cover;
		ALBEDO = mix(ALBEDO,limestone,cover);
	}
	if (fractured_rock) {
		vec2 p_fr = world_pos.xz;
		float side=1.0-smoothstep(.35,.85,abs(world_normal.y));
		vec2 stone_uv=mix(p_fr,vec2(p_fr.x+p_fr.y*.61,world_pos.y*2.8),side);
		vec2 warp=vec2(noise(stone_uv*.47+13.0),noise(stone_uv*.63+49.0))-.5;
		vec2 warped=stone_uv+warp*1.6;
		float grain=noise(warped*7.0+7.0);
		float patches=noise(warped*.8+27.0);
		float layers=noise(warped*2.2+11.0);
		vec3 stone=mix(vec3(.48,.42,.33),vec3(.83,.76,.63),patches*.45+layers*.35+grain*.2);
		// Sparse interrupted fractures, rather than a closed network of paving joints.
		float seam=1.0-smoothstep(.012,.04,abs(noise(warped*.65+31.0)-.50));
		seam*=smoothstep(.42,.68,noise(warped*1.8+51.0));
		stone*=1.0-seam*.22;
		float edge_patches=smoothstep(.32,.64,noise(p_fr*.85+19.0));
		float green=rim_edge*edge_patches*(1.0-side);
		green=max(green,seam*smoothstep(.55,.75,noise(p_fr*.8+71.0))*.65);
		vec3 moss=mix(vec3(.24,.35,.08),vec3(.46,.56,.16),grain);
		ALBEDO=mix(stone,moss,green);
	}
	// Crisp PBR micro-normal derived from the 1024x1024 grass blade luminance gradient + procedural turf relief.
	vec2 tex_step = vec2(0.0025, 0.0);
	float h_c = dot(c_main, vec3(0.299, 0.587, 0.114));
	float h_x = dot(texture(albedo_tex, uv + tex_step.xy).rgb, vec3(0.299, 0.587, 0.114)) - h_c;
	float h_z = dot(texture(albedo_tex, uv + tex_step.yx).rgb, vec3(0.299, 0.587, 0.114)) - h_c;
	float pg_x = noise(world_pos.xz * 7.5 + vec2(0.08, 0.0)) - noise(world_pos.xz * 7.5 - vec2(0.08, 0.0));
	float pg_z = noise(world_pos.xz * 7.5 + vec2(0.0, 0.08)) - noise(world_pos.xz * 7.5 - vec2(0.0, 0.08));
	NORMAL = normalize(NORMAL + vec3(-(h_x * 2.1 + pg_x * 0.28), 0.0, -(h_z * 2.1 + pg_z * 0.28)));
	ROUGHNESS = clamp(0.89 - (h_c - 0.35) * 0.18, 0.79, 0.95);
	vec4 w = weather_at(world_pos);
	weather_surface(ALBEDO, ROUGHNESS, 1.0, w, 1.0);
	SPECULAR = mix(0.12, 0.35, w.r);
	// D77: the lawn gets only a faint darker wet patch — no mirror. Puddles belong on paths/dirt
	// (path_organic), not on grass terrain.
	float pud = weather_puddle(world_pos.xz, w.r);
	ALBEDO *= 1.0 - 0.18 * pud;
}
