shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/weather_common.gdshaderinc"
global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform float wind_gust;
global uniform float wind_time;
global uniform vec3 main_cam_pos;

uniform float sway = 0.07;
uniform float push_scale = 1.6;
uniform vec4 pushers[16];
uniform vec4 steps[8];
uniform bool steps_live = false;
uniform float fade_end = 0.0;
uniform vec4 shake;
uniform vec4 hide_rect;
uniform float hide_amount;
varying vec3 world_pos;

const float SHAKE_RADIUS = 2.2;
const float STEP_RADIUS = 0.9;
const float STEP_SECS = 0.3;

void vertex() {
	if (distance(MODEL_MATRIX[3].xyz, main_cam_pos) < 1.0) {
		VERTEX *= 0.0;
	}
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
	world_pos = MODEL_MATRIX[3].xyz;
	vec2 wd = normalize(wind_dir + vec2(0.0001, 0.0));
	vec2 right = normalize(MODEL_MATRIX[0].xz);
	vec2 forward = normalize(MODEL_MATRIX[2].xz);
	vec2 local_dir = vec2(dot(wd, right), dot(wd, forward));
	float h = max(VERTEX.y, 0.0) * s;  // height above the pinned base, in metres
	// Per-instance phase from world position; gusts travel across the town (dot(pos, wind_dir)).
	float ph = wind_time * 1.6 + dot(MODEL_MATRIX[3].xz, vec2(0.73, 1.27)) + dot(MODEL_MATRIX[3].xz, wd) * 0.45;
	float w = sin(ph) * 0.75 + 0.25 * sin(ph * 2.3 + 1.0);
	// D77: wet grass sways harder and droops a little in heavy rain.
	float wet_grass = weather_at(MODEL_MATRIX[3].xyz).r;
	float amp = sway * h * (wind_strength + wind_gust) * w * (1.0 + 0.9 * wet_grass);
	VERTEX.x += local_dir.x * amp;
	VERTEX.z += local_dir.y * amp;

	// Each pusher is (world x, low companion clearance, world z, radius).
	// Deflect progressively from the root. Ease through zero under the foot
	// so blades never flip directions when a walker crosses their centre.
	vec2 push = vec2(0.0);
	float tuck = 0.0;
	for (int i = 0; i < 16; i++) {
		if (pushers[i].w <= 0.0) break;
		vec2 d = world_pos.xz - pushers[i].xz;
		float dist = length(d);
		if (dist < pushers[i].w) {
			float f = 1.0 - smoothstep(.055, pushers[i].w, dist);
			push += d / max(dist, .145) * f * f * .40;
			float low = pushers[i].y;
			tuck = max(tuck, f * (.28 + .48 * low));
		}
	}
	// Bound deflection when trainers and several companions overlap.
	push *= min(1., .435 / max(length(push), .001));
	float tip = 1.0 - UV.y;
	push *= mix(.68, 1., tip);
	VERTEX.y *= 1.0 - tuck;
	if (shake.w > 0.0) {
		vec2 d = MODEL_MATRIX[3].xz - shake.xz;
		float dist = length(d);
		if (dist < SHAKE_RADIUS) {
			float f = 1.0 - dist / SHAKE_RADIUS;
			push += vec2(sin(wind_time * 34.0 + MODEL_MATRIX[3].x * 4.0),
					cos(wind_time * 30.0 + MODEL_MATRIX[3].z * 4.0)) * f * f * shake.w * 0.5;
		}
	}
	push *= push_scale * tip / max(.01, s);  // base pinned, world-space bend
	VERTEX.x += dot(push, right);
	VERTEX.z += dot(push, forward);

	// Step flick: squash the card down at a walker's feet, then let it spring back past level.
	float squash = 0.0;
	for (int i = 0; i < 8; i++) {
		if (!steps_live) break;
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
	VERTEX.y *= (1.0 + clamp(squash * 2.0, -0.75, 0.6)) * (1.0 - 0.12 * wet_grass);
	if (fade_end > 0.0) {
		float range_m = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
		VERTEX *= 1.0 - smoothstep(fade_end - 10.0, fade_end, range_m);
	}
}

void fragment() {
	float tip = 1.0 - UV.y;
	float tone = 0.5 + 0.5 * sin(dot(world_pos.xz, vec2(2.17, 1.63)));
	float root_blend = smoothstep(0.0, 0.40, tip);
	float root_ao = mix(0.78, 1.0, root_blend);
	// Match the roots of the roadside cards. Lift the sun-facing edge of
	// taller encounter grass enough to distinguish it from the lawn.
	vec3 meadow_root = OUTPUT_IS_SRGB ? vec3(0.14, 0.33, 0.11) : vec3(0.066, 0.228, 0.031);
	vec3 blade_mid = mix(vec3(0.095, 0.280, 0.042), vec3(0.120, 0.330, 0.050), tone);
	vec3 blade_tip = mix(vec3(0.128, 0.365, 0.050), vec3(0.148, 0.402, 0.058), tone);
	if (OUTPUT_IS_SRGB) {
		blade_mid = mix(vec3(0.160, 0.352, 0.116), vec3(0.196, 0.395, 0.136), tone);
		blade_tip = mix(vec3(0.260, 0.459, 0.126), vec3(0.318, 0.502, 0.143), tone);
	}
	vec3 blade_col = mix(blade_mid, blade_tip, smoothstep(0.28, 1.0, tip));
	ALBEDO = mix(meadow_root, blade_col, root_blend);
	ALBEDO *= mix(0.90, 1.08, UV.x) * root_ao;
	// Gentle sunlit subsurface translucency on the upper blade tips.
	BACKLIGHT = vec3(0.11, 0.19, 0.07) * smoothstep(0.35, 1.0, tip);
	ROUGHNESS = mix(0.94, 0.78, tip);
	SPECULAR = mix(0.06, 0.15, tip);
	vec4 w = weather_at(world_pos);
	weather_surface(ALBEDO, ROUGHNESS, tip, w, 0.5);
}
