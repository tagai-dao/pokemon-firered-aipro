shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 p = local_position.xz / 0.365;
	float r = length(p);
	float ripple = sin(13.0 * p.x + 1.8 * TIME) * sin(9.0 * p.y - TIME);
	float wave = sin(27.0 * r + ripple - TIME * 3.5);
	float crest = smoothstep(0.50, 1.0, wave) * (0.45 + 0.35 * ripple);
	vec3 pool = mix(vec3(0.025, 0.25, 0.39), vec3(0.09, 0.58, 0.59), smoothstep(0.15, 0.8, r));
	pool *= 1.0 - 0.42 * smoothstep(0.80, 0.99, r);
	float sheen = smoothstep(0.40, 0.90, -p.y + ripple * 0.26);
	ALBEDO = mix(pool, vec3(0.69, 0.94, 0.96), crest + sheen * 0.24 + 0.52 * (1.0 - smoothstep(0.05, 0.23, r)));
	ROUGHNESS = 0.3;
}
