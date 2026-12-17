shader_type spatial;
// Rich Switch-era stylized forest bark with deep vertical grooves, mossy root collar,
// and smooth grounded base AO so every trunk sits solidly in the grass.

uniform vec3 base_color : source_color = vec3(0.36, 0.24, 0.16);
uniform float tree_fade = 0.0;

varying vec3 world_pos;
varying vec3 trunk_origin;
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
	trunk_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](
		0.0,  8.0,  2.0, 10.0,
		12.0, 4.0, 14.0,  6.0,
		3.0, 11.0,  1.0,  9.0,
		15.0, 7.0, 13.0,  5.0
	);
	return (m[idx] + 0.5) / 16.0;
}

void fragment() {
	if (tree_fade > 0.01) {
		if (bayer4(FRAGCOORD.xy) < tree_fade) {
			discard;
		}
	}
	// Per-tree subtle warm/cool bark variation so forest trunks feel natural, never stamped.
	float tree_seed = hash21(trunk_origin.xz * 0.5 + 7.1);
	vec3 tree_tint = mix(vec3(0.92, 0.96, 1.02), vec3(1.08, 1.00, 0.90), tree_seed);

	// Let narrow grooves merge into the broader ridges at distance.
	vec2 bark_uv = vec2((world_pos.x + world_pos.z) * 4.6, world_pos.y * 1.35);
	float detail = 1.0 - smoothstep(0.12, 0.52, length(fwidth(bark_uv)));
	float groove1 = vnoise(bark_uv);
	float groove2 = vnoise(bark_uv * vec2(2.8, 1.8) + 17.3);
	float bark = smoothstep(0.14, 0.88, mix(groove1, groove2, 0.26 * detail));

	// Warm sunlit forest cedar bark palette (linear space) — lifted so trunks never crush to pitch black:
	float base_max = max(max(base_color.r, base_color.g), max(base_color.b, 0.001));
	vec3 species_tint = mix(vec3(1.0), clamp(base_color / base_max, vec3(0.76), vec3(1.12)), 0.20);
	vec3 groove_col = vec3(0.14, 0.09, 0.06) * tree_tint * species_tint;
	vec3 mid_col = vec3(0.24, 0.16, 0.105) * tree_tint * species_tint;
	vec3 ridge_col = vec3(0.32, 0.22, 0.145) * tree_tint * species_tint;

	vec3 col = mix(groove_col, mid_col, smoothstep(0.08, 0.62, bark));
	col = mix(col, ridge_col, smoothstep(0.58, 0.94, bark) * 0.65);
	// Open the warm middle values under dense crowns in Compatibility.
	if (OUTPUT_IS_SRGB) {
		col += vec3(0.063, 0.043, 0.024);
	}

	// Grounded trunk base: world-space height above root origin + local_y fallback.
	float ground_h = max(world_pos.y - trunk_origin.y, 0.0);
	float root_factor = min(smoothstep(0.0, 0.72, ground_h), smoothstep(0.0, 0.16, max(local_y, 0.0)));
	float moss_noise = vnoise(world_pos.xz * 4.2 + vec2(9.2, world_pos.y * 2.5));
	float root_moss = (1.0 - smoothstep(0.04, 0.42, ground_h)) * smoothstep(0.32, 0.74, moss_noise);
	vec3 moss_col = OUTPUT_IS_SRGB ? vec3(0.135, 0.214, 0.085) : vec3(0.052, 0.118, 0.044);
	col = mix(col, moss_col, root_moss * 0.58);

	// Gentle root contact darkening (0.76..1.0) so trunks sit grounded without crushing to black.
	float root_ao = mix(0.76, 1.0, root_factor);
	col *= root_ao;

	// Subtle view-space bark ridge normal relief (WebGL2-safe).
	float gx = vnoise(bark_uv + vec2(0.08, 0.0)) - groove1;
	float gy = vnoise(bark_uv + vec2(0.0, 0.08)) - groove1;
	vec3 world_grad = vec3(-gx * 1.4, -gy * 0.45, -gx * 1.1);
	vec3 view_grad = mat3(VIEW_MATRIX) * world_grad;
	NORMAL = normalize(NORMAL + view_grad * detail);

	ALBEDO = col;
	// Keep the bark ridges readable in the broad crown shadow on Web.
	EMISSION = col * (OUTPUT_IS_SRGB ? 0.105 : 0.028) * root_factor;
	AO = mix(0.76, 1.0, root_factor);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.90;
	SPECULAR = 0.10;
}
