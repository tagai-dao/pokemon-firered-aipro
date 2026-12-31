shader_type spatial;
// Organic dirt paths (HD-2D terrain): a per-level mask (PathMask) says where the road is; the
// dirt thins out through a blade-shaped noise threshold so grass seems to grow over its edge.
render_mode diffuse_lambert;
#include "res://shaders/dirt.gdshaderinc"
#include "res://shaders/weather_common.gdshaderinc"

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 mask_origin;   // world (x, z) of the mask's first pixel corner
uniform vec2 mask_size;     // metres covered (x, z)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = false;
uniform float tex_scale = 0.5;
uniform vec3 path_tint : source_color = vec3(1.0, 1.0, 1.0);
// 0 = keep the dirt colour, 1 = use path_tint outright (Pewter's grey stone streets).
uniform float path_mix = 0.0;
uniform float biome_strength = 0.0;
uniform vec2 biome_z = vec2(-350.0, -383.0);
uniform float edge_depth = 0.0;
uniform float edge_warp = 0.0;
uniform vec4 garden_bounds = vec4(0.0);
uniform bool baked_contour = false;
uniform int end_count = 0;
uniform vec4 path_ends[8]; // centre xz, outward direction xz
uniform vec2 path_end_sizes[8]; // half width, fade length
uniform int join_count = 0;
uniform vec4 path_joins[8]; // world xz origin and size

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float road_mask(vec2 p) {
	if (baked_contour) {
		return texture(mask_tex, (p - mask_origin) / mask_size).r;
	}
	vec2 warp = vec2(dirt_noise(p * 1.15), dirt_noise(p * 1.15 + 31.0)) - vec2(0.5);
	warp += (vec2(dirt_noise(p * 3.8 + 7.0), dirt_noise(p * 3.8 + 17.0)) - vec2(0.5)) * 0.4;
	float result = texture(mask_tex, (p + warp * edge_warp - mask_origin) / mask_size).r;
	for (int i = 0; i < 8; i++) {
		if (i >= join_count) { break; }
		vec4 r = path_joins[i];
		if (p.y >= r.y && p.y <= r.y + r.w) {
			float side = abs(p.x - r.x - r.z * 0.5);
			result = max(result, 1.0 - smoothstep(r.z * 0.5 - 0.05, r.z * 0.5 + 0.05, side));
		}
	}
	return result;
}

void fragment() {
	float m = road_mask(world_pos.xz);
	float end_fade = 1.0;
	for (int i = 0; i < 8; i++) {
		if (i >= end_count) { break; }
		vec2 delta = world_pos.xz - path_ends[i].xy;
		vec2 direction = path_ends[i].zw;
		float across = abs(dot(delta, vec2(-direction.y, direction.x)));
		if (across < path_end_sizes[i].x + 0.55) {
			float remaining = -dot(delta, direction);
			end_fade = min(end_fade, smoothstep(-0.1, path_end_sizes[i].y, remaining));
		}
	}
	// Smooth organic dither fade into the lawn without chunky pixel blocks.
	if (dirt_noise(world_pos.xz * 18.0 + 47.0) > end_fade) { discard; }
	// Fine organic grass-over-edge transition with widened noisy feather.
	float blade = dirt_noise(world_pos.xz * vec2(11.0, 7.5));
	float edge_cut = 0.38 + blade * 0.22;
	if (m < edge_cut) {
		discard;
	}
	vec3 c = mix(dirt_color(world_pos.xz), path_tint, path_mix);
	vec2 p_uv = world_pos.xz * tex_scale;
	float tex_h = 0.5;
	float gx = 0.0;
	float gz = 0.0;
	if (use_tex) {
		vec2 p_uv_rot = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * (p_uv * 0.67 + vec2(0.29, 0.61));
		float anti = smoothstep(0.25, 0.75, dirt_noise(world_pos.xz * 0.16 + 11.7));
		vec3 t_main = texture(albedo_tex, p_uv).rgb;
		vec3 t_alt = texture(albedo_tex, p_uv_rot).rgb;
		vec3 tex_c = mix(t_main, t_alt, anti * 0.32);
		// Preserve crisp gravel/earth micro-detail without doubling orange chroma.
		float tex_luma = dot(tex_c, vec3(0.299, 0.587, 0.114));
		vec3 tex_bal = mix(vec3(tex_luma), tex_c, 0.42);
		vec3 soil = mix(tex_bal, tex_c, .48) * (OUTPUT_IS_SRGB ? vec3(.81,.91,.98) : vec3(.64,.78,.96));
		c = mix(soil * (.77 + .45*c.r), c * (.76 + .49 * tex_bal), path_mix);
		vec2 step_uv = vec2(0.0022, 0.0);
		tex_h = dot(t_main, vec3(0.299, 0.587, 0.114));
		gx = dot(texture(albedo_tex, p_uv + step_uv.xy).rgb, vec3(0.299, 0.587, 0.114)) - tex_h;
		gz = dot(texture(albedo_tex, p_uv + step_uv.yx).rgb, vec3(0.299, 0.587, 0.114)) - tex_h;
	}
	if (biome_strength > 0.0) {
		float biome = smoothstep(0.0, 1.0, clamp((biome_z.x - world_pos.z) / max(biome_z.x - biome_z.y, 0.01), 0.0, 1.0)) * biome_strength;
		c = mix(c, vec3(dot(c, vec3(0.299, 0.587, 0.114))) * vec3(1.08, 1.04, 0.96), biome * 0.8);
	}
	// Soft grassy-earth transition along the path border so grass blends organically into sunlit sandy ochre.
	float border_blend = 1.0 - smoothstep(edge_cut, edge_cut + 0.34, m);
	vec3 grass_edge = vec3(0.145, 0.355, 0.056);
	float garden = 0.0;
	if (garden_bounds.z > garden_bounds.x) {
		vec2 edge = min(world_pos.xz - garden_bounds.xy, garden_bounds.zw - world_pos.xz);
		garden = smoothstep(0.0, 5.5, min(edge.x, edge.y));
		c *= 1.0 + .05 * garden;
		grass_edge += vec3(0.048, 0.105, 0.016) * garden;
	}
	vec3 path_lit = c * mix(0.84, 1.12, smoothstep(0.32, 0.85, m));
	ALBEDO = mix(path_lit, grass_edge, border_blend * 0.44 * (1.0 - path_mix));
	if (edge_depth > 0.0) {
		float connected = 0.0;
		for (int i = 0; i < 8; i++) {
			if (i >= join_count) { break; }
			vec4 r = path_joins[i];
			if (world_pos.z > r.y - 0.3 && world_pos.z < r.y + r.w + 0.3 &&
				abs(world_pos.x - r.x - r.z * 0.5) < r.z * 0.5 - 0.08) {
				connected = 1.0;
			}
		}
		// A recessed inner rim: gentle ambient shadow under the grass, then a soft recovery inward.
		float inner = min(min(road_mask(world_pos.xz + vec2(0.24, 0.0)), road_mask(world_pos.xz - vec2(0.24, 0.0))),
			min(road_mask(world_pos.xz + vec2(0.0, 0.24)), road_mask(world_pos.xz - vec2(0.0, 0.24))));
		float recess = (1.0 - smoothstep(0.25, 0.96, inner)) * smoothstep(0.3, 0.8, m);
		float rim = end_fade * (1.0 - connected);
		float verge = garden * rim * (1.0 - path_mix);
		if (verge > 0.0 && inner < 0.99) {
			// Pallet Town's baked contour is only four texels per metre. Combine
			// both samples so the grass can reach past the first solid road texel.
			float verge_depth = mix(m, inner, 0.56);
			float density = smoothstep(0.24, 0.76, dirt_noise(world_pos.xz * 0.83 + 9.3));
			float clump = dirt_noise(world_pos.xz * 3.2 + 71.5);
			float reach = 0.24 + 0.22 * density + 0.15 * clump + (blade - 0.5) * 0.26;
			float tip = verge_depth - reach;
			float grass = 1.0 - smoothstep(-0.09, 0.13, tip);
			vec3 leaves = grass_edge * (0.68 + 0.34 * clump) + vec3(0.062, 0.085, 0.018) * blade;
			// Intermediate worn turf under the blades, fading into bare sand.
			float fringe = (1.0 - smoothstep(0.0, 0.32, tip)) * (1.0 - smoothstep(0.80, 0.99, inner));
			ALBEDO = mix(ALBEDO, leaves, verge * fringe * 0.45);
			// Fade the soil shadow inward from each tuft, following its outline.
			float shade = 1.0 - smoothstep(0.0, 0.26, tip);
			ALBEDO = mix(ALBEDO * (1.0 - shade * verge * 0.12), leaves, grass * verge);
		}
		ALBEDO *= 1.0 - recess * edge_depth * 0.22 * rim * (1.0 - verge);
		float lip = (1.0 - smoothstep(0.36, 0.72, m)) * 0.10;
		ALBEDO += vec3(0.11, 0.24, 0.05) * lip;
	}
	// Crisp PBR normal relief driven by the 1024x1024 pebble/gravel texture gradient.
	NORMAL = normalize(NORMAL + vec3(-gx * 2.8, 0.0, -gz * 2.8));
	ROUGHNESS = clamp(0.86 - (tex_h - 0.5) * 0.28, 0.68, 0.94);
	vec4 w = weather_at(world_pos);
	weather_surface(ALBEDO, ROUGHNESS, 1.0, w, 1.0);
	SPECULAR = mix(0.16, 0.38, w.r);
	// D77 puddles on paths/dirt: darker than the wet path, a subtle capped sky fresnel (never
	// near white at the 32 deg camera) and ripple rings. The high specular picks up the sun by day
	// and lamps/windows at night.
	float pud = weather_puddle(world_pos.xz, w.r);
	if (pud > 0.0) {
		ALBEDO *= 1.0 - 0.6 * pud;
		ROUGHNESS = mix(ROUGHNESS, 0.06, pud);
		SPECULAR = mix(SPECULAR, 0.9, pud);
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.22, 0.32), pud * min(0.4, 0.10 + 0.30 * fres));
		float rip = weather_ripple(world_pos.xz, TIME) * pud;
		ALBEDO += vec3(0.30, 0.38, 0.50) * rip * 0.5;
		SPECULAR = max(SPECULAR, rip);
	}
}
