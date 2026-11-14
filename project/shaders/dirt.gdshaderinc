// Shared HD-2D dirt look (organic paths, ramps): warm sandy brown, pixel-quantised
// world-space variation and sparse pebbles. Texel = 1/16 m like the props.
float dirt_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float dirt_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(dirt_hash(i), dirt_hash(i + vec2(1.0, 0.0)), u.x),
			mix(dirt_hash(i + vec2(0.0, 1.0)), dirt_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

vec3 dirt_color(vec2 xz) {
	float broad = dirt_noise(xz * 0.33);
	float detail = dirt_noise(xz * 2.2 + 11.0);
	float grain = dirt_noise(xz * 12.0 + 29.0);
	vec3 c = mix(vec3(0.55, 0.36, 0.19), vec3(0.80, 0.63, 0.38), broad * 0.74 + detail * 0.26);
	return c * mix(0.92, 1.08, grain);
}
