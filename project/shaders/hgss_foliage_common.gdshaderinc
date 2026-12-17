// Fixed world-facing foliage cards. The art keeps one 32-degree tilt; moving or rotating
// the camera never turns a plant. Wind and interaction still deform its pinned blades.
#include "res://shaders/weather_common.gdshaderinc"
#include "res://shaders/tree_volume.gdshaderinc"

global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform float wind_gust;
global uniform vec3 foliage_mult;  // period dimming (time_of_day.gd): white by day, deep blue at night
global uniform float wind_time;
// Battle cast scale (scripts/combat/cast_scale.gd): the world's cards shrink into their own base
// with the cast, so the space between them reads bigger. 1.0 outside battle.
global uniform float cast_shrink;
// Camera position is used only to fade plants extremely close to the lens, never for orientation.
global uniform vec3 main_cam_pos;

#ifdef MEADOW_MIPS
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
#else
uniform sampler2D albedo_tex : source_color, filter_nearest;
#endif
uniform vec4 tint : source_color = vec4(1.0);
// Optional sprite palette matching. Existing HGSS materials leave this disabled.
uniform bool match_leaf_palette = false;
uniform vec4 leaf_shadow : source_color = vec4(0.24, 0.46, 0.18, 1.0);
uniform vec4 leaf_mid : source_color = vec4(0.32, 0.56, 0.21, 1.0);
uniform vec4 leaf_light : source_color = vec4(0.41, 0.66, 0.26, 1.0);
// UV sub-rect (u0, v0, u1, v1) sampled by the card. A DS card texture carries transparent
// margins, so a card maps just the drawn mass onto its quad instead of floating in them.
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
// Horizontal shear per metre of height at wind (strength + gust) = 1.
uniform float sway = 0.04;
// The grass-kit lab uses real geometry with the same wind/step/encounter interaction.
// Legacy name: true means a fixed tilted card; false keeps a real mesh's model basis.
uniform bool billboard = true;
// The cliff-lip fringe (scripts/world/terrain/grass_lip.gd): free-standing blades in a MultiMesh,
// each in its own model frame with a per-instance tint. It was a separate shader (grass.gdshader)
// with the same wind / push / shake; `blade` keeps its exact maths in this one.
uniform bool blade = false;
uniform float mesh_height = 1.0;
uniform float card_pitch = 0.55850536; // fixed 32 degrees, independent of the camera
// Opt-in for the generated tree lab; other foliage keeps its current lighting.
uniform bool tree_volume_normals = false;
// Only nearby see-through trees need a per-instance slot; opaque foliage can number thousands.
#ifdef TREE_ALPHA_BLEND
instance uniform float tree_card_fade = 0.0;
#else
uniform float tree_card_fade = 0.0;
#endif
// Grass interaction (scripts/tall_grass.gd), used by the tall-grass tuft cards. `pushers`: up to
// 16 walkers (player, party, wilds, NPCs), xz = world position, w = radius (0 = unused);
// cards inside a radius bend away from the walker, more towards the tip. `shake`: a local shudder
// before a grass ambush, xz = centre, w = strength 0..1 (0 = calm). Trees and bushes leave both
// empty, so they pay only the loop's zero check.
uniform vec4 pushers[16];
uniform vec4 shake;
uniform float push_scale = 1.0;
varying vec3 world_pos;
varying vec2 tree_leaf_shift;
// Step flick (scripts/tall_grass.gd): each walker's step in the grass, xy = world xz, z = age in
// seconds, w = strength (0 = unused). Cards within STEP_RADIUS of a fresh step squash down and
// spring back over STEP_SECS (HGSS's signature tile shake). Trees and bushes leave the array
// empty, so the loop's zero check skips them and they are untouched.
uniform vec4 steps[8];
const float STEP_RADIUS = 0.9;
const float STEP_SECS = 0.3;
// Battle grass-hide (scripts/tall_grass.gd, B28): `hide_rect` is the battle arena in world xz
// (x0, z0, x1, z1) and `hide_amount` 0..1 is how far the cards whose base sits inside it have
// collapsed into the ground. Trees and bushes never set it, so it stays 0 and they are untouched.
uniform vec4 hide_rect = vec4(0.0);
uniform float hide_amount = 0.0;
const float SHAKE_RADIUS = 2.2;

void vertex() {
	if (!tree_volume_normals) {
		VERTEX *= cast_shrink;  // trees stay full size
	}
	if (blade) {
		vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		world_pos = wp;
		tree_leaf_shift = vec2(0.0);
		vec2 bwd = normalize(wind_dir);
		// One wave: the phase travels along wind_dir, so a gust crosses the lawn.
		float bph = wind_time * 2.0 + dot(wp.xz, bwd) * 0.6 + wp.x * 0.3;
		float bw = sin(bph) + 0.4 * sin(bph * 2.3);
		float bwet = weather_at(wp).r;
		float bamp = sway * (1.0 - UV.y) * (wind_strength + wind_gust) * (1.0 + 0.9 * bwet);
		VERTEX.xz += bwd * bamp * bw;
		vec2 bpush = vec2(0.0);
		for (int i = 0; i < 8; i++) {
			if (pushers[i].w <= 0.0) {
				continue;
			}
			vec2 d = wp.xz - pushers[i].xz;
			float dist = length(d);
			if (dist < pushers[i].w) {
				float f = 1.0 - dist / pushers[i].w;
				bpush += normalize(d + vec2(1e-4, 1e-4)) * f * f * pushers[i].w * 0.7;
			}
		}
		if (shake.w > 0.0) {
			vec2 d = wp.xz - shake.xz;
			float dist = length(d);
			if (dist < SHAKE_RADIUS) {
				float f = 1.0 - dist / SHAKE_RADIUS;
				bpush += vec2(sin(wind_time * 34.0 + wp.x * 4.0), cos(wind_time * 30.0 + wp.z * 4.0))
						* f * f * shake.w * 0.5;
			}
		}
		// Back into the instance's own frame (a flipped blade's local +x is world -x).
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(bpush, 0.0) * UV.y;
		VERTEX.y *= 1.0 - 0.12 * bwet;
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		float s = length(MODEL_MATRIX[0]);  // uniform instance scale
		// Battle: shrink the cards standing inside the arena down into their base on the ground
		// (hide_amount 0..1; at 1 the card is a point and vanishes).
		if (hide_amount > 0.0) {
			vec2 base = MODEL_MATRIX[3].xz;
			if (base.x > hide_rect.x && base.x < hide_rect.z &&
					base.y > hide_rect.y && base.y < hide_rect.w) {
				VERTEX *= 1.0 - hide_amount;
			}
		}
		vec3 cam_right = vec3(1.0, 0.0, 0.0);
		vec3 cam_up = vec3(0.0, cos(card_pitch), -sin(card_pitch));
		vec3 cam_fwd = vec3(0.0, sin(card_pitch), cos(card_pitch));
		if (!billboard) {
			cam_right = normalize(MODEL_MATRIX[0].xyz);
			cam_fwd = normalize(MODEL_MATRIX[2].xyz);
		}
		// Fixed basis is identical in colour and shadow passes.
		mat4 bb = mat4(vec4(cam_right * s, 0.0), vec4(cam_up * s, 0.0), vec4(cam_fwd * s, 0.0), MODEL_MATRIX[3]);
		if (billboard) {
			MODELVIEW_MATRIX = VIEW_MATRIX * bb;
		}
		world_pos = MODEL_MATRIX[3].xyz;  // per-instance (MultiMesh) world base for the coverage map

		vec2 wd = normalize(wind_dir);
		// The wind is horizontal: project it onto the card's own axes so the shear follows wind_dir.
		vec2 local_dir = vec2(dot(wd, normalize(cam_right.xz)), dot(wd, normalize(cam_fwd.xz)));
		float h = max(VERTEX.y, 0.0) * s;  // height above the pinned base, in metres
		// Per-instance phase from world position; gusts travel across the town (dot(pos, wind_dir)).
		float ph = wind_time * 1.6 + dot(MODEL_MATRIX[3].xz, vec2(0.73, 1.27)) + dot(MODEL_MATRIX[3].xz, wd) * 0.45;
		float w = sin(ph) * 0.75 + 0.25 * sin(ph * 2.3 + 1.0);
		// D77: wet grass sways harder and droops a little in heavy rain.
		float wet_grass = weather_at(MODEL_MATRIX[3].xyz).r;
		float amp = sway * h * (wind_strength + wind_gust) * w * (1.0 + 0.9 * wet_grass);
		// Tree geometry (including every trunk/branch pixel) stays fixed. Animate foliage UVs only.
		tree_leaf_shift = vec2(0.0);
		if (tree_volume_normals) {
			float movement = sway * clamp(wind_strength + wind_gust, 0.0, 2.0) * w;
			tree_leaf_shift = vec2(local_dir.x, -local_dir.y * 0.25) * movement
				/ vec2(max(mesh_height * tree_card_aspect, 0.01), max(mesh_height, 0.01));
		} else {
			VERTEX.x += local_dir.x * amp;
			VERTEX.z += local_dir.y * amp;
		}

		// Push: cards part around the walkers, and shudder around the player before an ambush.
		// Computed in world xz (the same space as the wind), then projected onto the card's axes.
		vec2 push = vec2(0.0);
		for (int i = 0; i < 8; i++) {
			if (pushers[i].w <= 0.0) {
				continue;
			}
			vec2 d = MODEL_MATRIX[3].xz - pushers[i].xz;
			float dist = length(d);
			if (dist < pushers[i].w) {
				float f = 1.0 - dist / pushers[i].w;
				push += normalize(d + vec2(1e-4, 1e-4)) * f * f * pushers[i].w * 0.7;
			}
		}
		if (shake.w > 0.0) {
			vec2 d = MODEL_MATRIX[3].xz - shake.xz;
			float dist = length(d);
			if (dist < SHAKE_RADIUS) {
				float f = 1.0 - dist / SHAKE_RADIUS;
				push += vec2(sin(wind_time * 34.0 + MODEL_MATRIX[3].x * 4.0),
						cos(wind_time * 30.0 + MODEL_MATRIX[3].z * 4.0)) * f * f * shake.w * 0.5;
			}
		}
		float tip = billboard ? (1.0 - UV.y) : clamp(VERTEX.y / max(mesh_height, 0.001), 0.0, 1.0);
		push *= push_scale * tip;  // 0 at the pinned base, full at the tip
		VERTEX.x += dot(push, normalize(cam_right.xz));
		VERTEX.z += dot(push, normalize(cam_fwd.xz));

		// Step flick: squash the card down at a walker's feet, then let it spring back past level.
		float squash = 0.0;
		for (int i = 0; i < 8; i++) {
			if (steps[i].w <= 0.0) {
				continue;
			}
			vec2 d = MODEL_MATRIX[3].xz - steps[i].xy;
			float dist = length(d);
			if (dist < STEP_RADIUS) {
				float e = steps[i].z / STEP_SECS;
				if (e < 1.0) {
					float f = 1.0 - dist / STEP_RADIUS;
					squash += -exp(-4.5 * e) * sin(e * 9.0) * f * f * steps[i].w;
				}
			}
		}
		// Vertical scale about the pinned base (no shear), clamped so a card can never invert.
		VERTEX.y *= (1.0 + clamp(squash * 2.0, -0.75, 0.6)) * (tree_volume_normals ? 1.0 : (1.0 - 0.12 * wet_grass));
	}
}

bool tree_leaf(vec4 c) {
	return c.a > 0.5 && c.g > c.r * 1.08 && c.g > c.b * 1.12;
}

// The roadside atlases have no mipmaps. Sample a rotated grid inside the pixel
// footprint, weighting by coverage so transparent texels don't darken the edges.
vec4 plant_tap(vec2 uv) {
	vec4 t = texture(albedo_tex, clamp(uv, uv_rect.xy, uv_rect.zw));
	return vec4(t.rgb * t.a, t.a);
}

vec4 plant_sample(vec2 uv) {
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec2 texels = vec2(textureSize(albedo_tex, 0));
#ifdef MEADOW_MIPS
	// Cap the footprint so adjacent atlas frames never bleed into small flowers.
	float span = max(length(dx * texels), length(dy * texels));
	float level = clamp(log2(max(span, 1.0)) - 0.35, 0.0, 4.0);
	vec2 pad = min(0.45 * (uv_rect.zw - uv_rect.xy), vec2(exp2(ceil(level))) / texels);
	return textureLod(albedo_tex, clamp(uv, uv_rect.xy + pad, uv_rect.zw - pad), level);
#else
	if (max(length(dx * texels), length(dy * texels)) < 1.4) {
		return texture(albedo_tex, uv);
	}
	vec2 a = 0.375 * dx + 0.125 * dy;
	vec2 b = 0.375 * dy - 0.125 * dx;
	vec4 taps = plant_tap(uv - a) + plant_tap(uv + a) + plant_tap(uv - b) + plant_tap(uv + b);
	return vec4(taps.rgb / max(taps.a, 0.001), taps.a * 0.25);
#endif
}

void fragment() {
	vec2 uv = vec2(mix(uv_rect.x, uv_rect.z, UV.x), mix(uv_rect.y, uv_rect.w, UV.y));
	vec4 c = match_leaf_palette ? plant_sample(uv) : texture(albedo_tex, uv);
	if (blade) {
		float blade_tip = 1.0 - UV.y;
		float blade_root = smoothstep(0.0, 0.40, blade_tip);
		vec3 meadow_root = OUTPUT_IS_SRGB ? vec3(0.14, 0.33, 0.11) : vec3(0.066, 0.228, 0.031);
		vec3 blade_col = c.rgb * COLOR.rgb * 0.88;
		float b_luma = dot(blade_col, vec3(0.299, 0.587, 0.114));
		blade_col = mix(vec3(b_luma), blade_col, 0.86);
		ALBEDO = mix(meadow_root, blade_col, blade_root) * mix(0.80, 1.0, blade_root);
		ALPHA = c.a;
		// Not in the see-through tree twin: any write to the threshold turns scissor on for the
		// whole shader, so a faded tree (alpha 0.35) would be discarded instead of blended.
		#ifndef TREE_ALPHA_BLEND
			ALPHA_SCISSOR_THRESHOLD = 0.5;
		#endif
		ROUGHNESS = 1.0;
		vec4 bw = weather_at(world_pos);
		// Snow on the blade TIPS (height, not the card normal), capped so the blades stay readable.
		weather_surface(ALBEDO, ROUGHNESS, smoothstep(0.2, 0.8, UV.y), bw, 0.5);
	} else {
		if (tree_volume_normals) {
			float weight = mix(0.4, 1.0, clamp((tree_crown_bottom - UV.y) / max(tree_crown_bottom, 0.01), 0.0, 1.0));
			vec2 moved = clamp(UV + tree_leaf_shift * weight, vec2(0.0), vec2(1.0));
			vec4 shifted = texture(albedo_tex, mix(uv_rect.xy, uv_rect.zw, moved));
			// Wood, pale birch bark, fruit and flowers stay pinned. Leaf edges can move into alpha.
			if ((tree_leaf(c) && (tree_leaf(shifted) || shifted.a < 0.5)) ||
				(c.a < 0.5 && tree_leaf(shifted))) { c = shifted; }
		}
		if (tree_volume_normals) {
			// This is a geometric normal map evaluated in the shader, not from albedo luma.
			vec3 n = tree_normal(UV, c.rgb);
			if (tree_leaf(c)) {
				float crown = smoothstep(0.25, 0.95, dot(n, normalize(vec3(-0.45, 0.85, 0.28))));
				c.rgb *= vec3(1.0) + vec3(0.16, 0.085, 0.01) * crown * foliage_mult.r;
			}
			mat3 card_basis = mat3(vec3(1.0, 0.0, 0.0),
				vec3(0.0, cos(card_pitch), -sin(card_pitch)),
				vec3(0.0, sin(card_pitch), cos(card_pitch)));
			NORMAL = normalize(mat3(VIEW_MATRIX) * card_basis * n);
		}
		if (match_leaf_palette) {
			float card_tip = 1.0 - UV.y;
			float root_blend = smoothstep(0.0, 0.34, card_tip);
			float root_ao = mix(0.86, 1.0, root_blend);
			vec3 meadow_root = OUTPUT_IS_SRGB ? vec3(0.14, 0.33, 0.11) : vec3(0.066, 0.228, 0.031);
			float distant = smoothstep(0.055, 0.17, length(fwidth(UV)));
			#ifdef MEADOW_MIPS
				// Also quiet tall clumps that still cover many pixels behind the houses.
				distant = max(distant, smoothstep(18.0, 34.0, distance(world_pos, main_cam_pos)));
			#endif
			if (c.g > c.r * 1.06 && c.g > c.b * 1.12) {
				float source_value = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
				// Compatibility samples in sRGB. Its mid-greens otherwise all hit the lightest swatch.
				float value = OUTPUT_IS_SRGB ? smoothstep(0.14, 0.56, source_value)
					: smoothstep(0.018, 0.26, source_value);
				value = mix(value, 0.44, distant * 0.42);
				vec3 calmed_mid = leaf_mid.rgb * 0.90;
				vec3 calmed_light = leaf_light.rgb * 0.84;
				vec3 leaf_col = value < 0.5 ? mix(leaf_shadow.rgb, calmed_mid, value * 2.0)
					: mix(calmed_mid, calmed_light, (value - 0.5) * 2.0);
				float l_luma = dot(leaf_col, vec3(0.299, 0.587, 0.114));
				leaf_col = mix(vec3(l_luma), leaf_col, 0.88);
				c.rgb = mix(meadow_root, leaf_col, root_blend) * root_ao;
			} else {
				// Preserve pastel pink/yellow/lavender petals while toning down pure-white flowers by ~22% (#DDE3D4).
				float gray = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
				float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
				float whiteness = smoothstep(0.32, 0.70, gray) * (1.0 - smoothstep(0.08, 0.26, sat));
				vec3 petal = clamp(mix(vec3(gray), c.rgb, 1.12) * 0.96, vec3(0.0), vec3(0.86));
				petal = mix(petal, petal * vec3(0.75, 0.79, 0.71), whiteness);
				// Keep tiny pale blooms from turning entire distant hedges white.
				#ifdef MEADOW_MIPS
					petal = mix(petal, leaf_mid.rgb, distant * (0.48 + 0.26 * whiteness));
				#else
					petal = mix(petal, leaf_mid.rgb, distant * (0.18 + 0.23 * whiteness));
				#endif
				c.rgb = petal * mix(0.84, 1.0, smoothstep(0.0, 0.28, card_tip));
			}
		}
		ALBEDO = c.rgb * tint.rgb * foliage_mult;
		ALPHA = c.a * tint.a;
		if (tree_volume_normals) { ALPHA *= 1.0 - tree_card_fade; }
		#ifdef TREE_ALPHA_BLEND
			if (c.a < 0.5) { discard; } // discard texture background before applying see-through alpha
		#else
			ALPHA_SCISSOR_THRESHOLD = 0.5;
		#endif
		// B89: a card the camera is INSIDE (the exploring camera sits low in a tall-grass patch) fills
		// the whole screen with giant blades and hides the trainer. Fade it out as it comes within ~2 m
		// of the camera. The cutout makes it pop, but that close it is mostly off-screen anyway.
		ALPHA *= smoothstep(0.8, 2.6, distance(world_pos, main_cam_pos));
		ROUGHNESS = 1.0;
		vec4 w = weather_at(world_pos);
		// Snow on the tuft's upper blades (card height), not the billboard normal.
		weather_surface(ALBEDO, ROUGHNESS, smoothstep(0.2, 0.8, UV.y), w, 0.5);
		// Wet leaves stay matte: weather_surface's wet gloss (roughness 0.22) on the tree's volume
		// normals made pale specular glows on the canopy in the rain.
		ROUGHNESS = 1.0;
	}
}
