shader_type spatial;
// The old tiles set the palette. Close-up relief is packed by art/coast/quarry.gd.
// Both branches receive the same world-space rain, puddles and ripples.
render_mode diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/weather_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
// Texture repeats per metre: 1 / (tile px * 0.05), the DS pixel density (1 texel = 5 cm).
uniform float tex_scale = 1.25;
uniform sampler2D stone_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float stone_scale = 0.;
uniform float round_radius = 0.0;
uniform vec4 shape_rect = vec4(0.0);
// Optional per-zone `look.paving_tint`: a luminance-preserving recolour (the tile keeps its own
// value contrast, the tint supplies the chroma), lifted a touch so the darker tiles still land in
// the zone's grey value band. Pewter's grey stone city uses it.
uniform vec3 paving_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform bool use_paving_tint = false;
// Per-zone surface tuning; identity defaults preserve every existing city/route.
uniform float paving_contrast : hint_range(0.0, 2.0) = 1.0;
uniform float paving_brightness : hint_range(0.0, 2.0) = 1.0;
const float TINT_GAIN = 1.12;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (round_radius > 0.0) {
		vec2 half_size = shape_rect.zw * 0.5;
		vec2 q = abs(world_pos.xz - shape_rect.xy - half_size) - half_size + round_radius;
		float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - round_radius;
		if (d > 0.0) { discard; }
	}
	vec3 c;
	if (stone_scale > 0.0) {
		c = textureLod(albedo_tex, vec2(0.5), 9.0).rgb;
	} else {
		c = texture(albedo_tex, world_pos.xz * tex_scale).rgb;
	}
	c = max(vec3(0.0), (vec3(0.5) + (c - vec3(0.5)) * paving_contrast) * paving_brightness);
	if (use_paving_tint) {
		float lum = max(dot(c, vec3(0.299, 0.587, 0.114)), 0.001);
		float tlum = max(dot(paving_tint, vec3(0.299, 0.587, 0.114)), 0.001);
		c = paving_tint * (lum / tlum) * TINT_GAIN;
	}
	vec4 w = weather_at(world_pos);
	ROUGHNESS = 1.0;
	if (stone_scale > 0.0) {
		vec2 uv = world_pos.xz * stone_scale;
		vec4 detail = texture(stone_map, uv);
		vec2 drift_uv = vec2(uv.x - 0.7*uv.y, 0.7*uv.x + uv.y) * 0.176;
		float field = texture(stone_map, drift_uv).a - 0.5;
		float warmth = detail.a - 0.5 + field * 0.61;
		// Soften chips at a grazing angle, without blurring the nearby joins.
		float clarity = 1.0 - 0.38 * smoothstep(5.0, 17.0, length(VERTEX));
		vec2 slope = (detail.rg-vec2(0.5)) * 1.42 * clarity;
		// Horizontal planes are oriented by world XZ, irrespective of UV seams.
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(slope.x,0.,slope.y));
		c *= (1.0 + (detail.b * 2.0 - 1.0) * 0.82 * clarity + field * 0.09) * (vec3(1.) + warmth * vec3(.125,.031,-.1));
		ROUGHNESS = clamp(1.03-detail.b*.31+warmth*.12,.72,.98);
	}
	ALBEDO = c;
	weather_surface(ALBEDO, ROUGHNESS, 1.0, w, 1.0);
	SPECULAR = 0.2 * w.r;
	// D77 puddles on paving, same block as path_organic.gdshader.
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
