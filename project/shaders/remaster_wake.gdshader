shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying float age;
varying vec2 surface;
varying float contact;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x), u.y);
}


void vertex() {
	age = INSTANCE_CUSTOM.x;
	contact = INSTANCE_CUSTOM.y;
	surface = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float drift = vnoise(surface * 2.2 + vec2(TIME * 0.41, -TIME * 0.32));
	float bubbles = vnoise(surface * 9.5 - vec2(TIME * 0.56, TIME * 0.23));
	float noise_offset = (drift - 0.5) * 0.21 + (bubbles - 0.5) * 0.06;
	float distance_to_edge = abs(uv.x) - 0.62 + uv.y * 0.072 + noise_offset;
	float envelope = 1.0 - smoothstep(0.18, 1.0, abs(uv.y));
	if (contact > 0.5) {
		distance_to_edge = length(uv) - 0.68 - 0.043 * sin(TIME * 3.5) + noise_offset;
		envelope = 0.66;
	}
	float froth = 1.0 - smoothstep(0.02, 0.14, abs(distance_to_edge));
	float wash = 1.0 - smoothstep(0.08, 0.32, abs(distance_to_edge));
	ALBEDO = mix(vec3(0.23, 0.73, 0.86), vec3(0.92, 1.0, 1.0), froth);
	ALPHA = envelope * (wash * 0.24 + froth * 0.61) * (0.45 + bubbles * 0.55) * (1.0 - age);
}
