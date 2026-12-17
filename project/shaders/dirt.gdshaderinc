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
	// Natural Switch-era warm sunlit sandy ochre (#A8845B center, #8C6B47 edges).
	vec3 c = mix(vec3(0.48, 0.35, 0.21), vec3(0.68, 0.53, 0.35), broad * 0.72 + detail * 0.28);
	return c * mix(0.95, 1.05, grain);
}
