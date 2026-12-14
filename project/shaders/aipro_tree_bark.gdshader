shader_type spatial;
// Textured stylized tree bark with vertical fibrous grooves, root moss, and grounded base AO.

uniform vec3 base_color : source_color = vec3(0.36, 0.24, 0.16);

varying vec3 world_pos;
varying float local_y;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	local_y = VERTEX.y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Vertical bark striations stretched along Y.
	vec2 bark_uv = vec2((world_pos.x + world_pos.z) * 5.5, world_pos.y * 1.45);
	float groove1 = vnoise(bark_uv);
	float groove2 = vnoise(bark_uv * vec2(2.6, 1.9) + 17.3);
	float bark = groove1 * 0.62 + groove2 * 0.38;

	vec3 col = base_color * mix(0.72, 1.18, bark);
	// Subtle moss creep near the base of the trunk + grounded root AO.
	float root_moss = smoothstep(0.28, 0.02, local_y) * smoothstep(0.35, 0.72, vnoise(world_pos.xz * 4.5 + 9.2));
	col = mix(col, vec3(0.18, 0.34, 0.14), root_moss * 0.55);
	float root_ao = mix(0.58, 1.0, smoothstep(0.0, 0.22, local_y));
	col *= root_ao;

	// Crisp horizontal bark ridge normal relief.
	float gx = vnoise(bark_uv + vec2(0.08, 0.0)) - groove1;
	float gy = vnoise(bark_uv + vec2(0.0, 0.08)) - groove1;
	NORMAL = normalize(NORMAL + vec3(-gx * 1.8, -gy * 0.6, -gx * 1.2));

	ALBEDO = col;
	ROUGHNESS = 0.90;
	SPECULAR = 0.12;
}
