shader_type spatial;
// Cloud shadows: a large multiply-blended plane just above the ground with depth testing enabled
// so soft cloud shade glides across terrain without slicing horizontally across tall 3D trees or sky.
render_mode unshaded, fog_disabled, blend_mul, depth_draw_never, cull_disabled;

global uniform vec2 wind_dir;
global uniform float wind_time;

uniform float cloud_scale = 0.020;
uniform float cloud_speed = 1.4;      // metres per second the clouds travel
uniform float coverage = 0.34;
uniform float darken = 0.16;

varying vec3 world_pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wd = normalize(wind_dir);
	vec2 p = world_pos.xz * cloud_scale - wd * (wind_time * cloud_speed * cloud_scale);
	float n = noise(p) * 0.6 + noise(p * 2.3 + 11.0) * 0.3 + noise(p * 5.1 + 3.0) * 0.1;
	// Smooth radial fade to zero before the plane boundary so no hard shadow line ever appears near the horizon.
	float radial = length(UV * 2.0 - vec2(1.0));
	float edge_fade = 1.0 - smoothstep(0.28, 0.85, radial);
	float cloud = smoothstep(0.5 - coverage * 0.5, 0.5 + coverage * 0.5, n) * edge_fade;
	float dapple = smoothstep(0.35, 0.78, noise(world_pos.xz * 0.14 - wd * (wind_time * 0.25))) * edge_fade * 0.04;
	float shade = clamp(darken * cloud + dapple, 0.0, 0.24);
	// Soft cool-sky shadow tint so drifting clouds & dappled shade never look muddy grey.
	ALBEDO = vec3(1.0 - shade, 1.0 - shade * 0.92, 1.0 - shade * 0.78);
}
