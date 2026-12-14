shader_type spatial;
// Next-gen Switch / Zelda stylized 3D tree canopy shader:
// Replaces smooth plastic sphere lobes with painterly leaf-cluster micro-detail,
// per-tree organic hue variation, wind sway, leaf-cluster normal relief, and backlit SSS.
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.24, 0.56, 0.28);
uniform float sway_strength : hint_range(0.0, 0.25) = 0.045;

varying vec3 world_pos;
varying vec3 local_pos;
varying vec3 tree_origin;
varying vec3 obj_normal;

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

// Painterly multi-scale leaf cluster stipple in triplanar-like 3D coordinates.
float leaf_pattern(vec3 p) {
	float a = vnoise(p.xz * 4.2 + p.y * 2.1);
	float b = vnoise(p.xy * 9.5 - p.z * 4.8 + 13.7);
	float c = vnoise(p.zy * 18.0 + p.x * 7.5 + 31.4);
	return a * 0.45 + b * 0.35 + c * 0.20;
}

void vertex() {
	local_pos = VERTEX;
	obj_normal = normalize(NORMAL);
	tree_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Gentle organic breeze sway increasing with height up the canopy.
	float h_weight = clamp(VERTEX.y * 0.85, 0.0, 1.2);
	float phase = TIME * 1.45 + tree_origin.x * 0.37 + tree_origin.z * 0.29 + VERTEX.x * 1.8;
	vec3 displaced = VERTEX;
	displaced.x += sin(phase) * sway_strength * h_weight;
	displaced.z += cos(phase * 0.82 + 1.1) * sway_strength * 0.72 * h_weight;
	VERTEX = displaced;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Per-tree deterministic hue & brightness variation so forests never look stamped.
	float tree_seed = hash21(floor(tree_origin.xz * 0.5));
	vec3 warm_shift = vec3(1.09, 1.04, 0.86);
	vec3 cool_shift = vec3(0.86, 1.03, 0.98);
	vec3 tree_tint = mix(cool_shift, warm_shift, tree_seed);
	float tree_bright = mix(0.90, 1.10, hash21(floor(tree_origin.xz * 0.5) + 19.3));

	// Crisp multi-scale leaf cluster texture & dappled light pockets.
	float leaf = leaf_pattern(world_pos * 1.15);
	float cluster_hi = smoothstep(0.42, 0.76, leaf);
	float cluster_pocket = smoothstep(0.18, 0.44, leaf);

	// Soft vertical canopy gradient (richer deeper inner-bottom shadow, sunlit top crown).
	float crown_up = clamp(obj_normal.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 deep_col = base_color * vec3(0.54, 0.68, 0.62);
	vec3 mid_col = base_color * tree_tint * tree_bright;
	vec3 tip_col = base_color * tree_tint * vec3(1.26, 1.24, 0.88);

	vec3 col = mix(deep_col, mid_col, mix(0.25, 1.0, crown_up * 0.65 + cluster_pocket * 0.35));
	col = mix(col, tip_col, cluster_hi * (0.28 + 0.45 * crown_up));

	// Leaf-cluster normal breakup so smooth spheres read as fluffy multi-leaf crowns.
	float eps = 0.09;
	float gx = leaf_pattern((world_pos + vec3(eps, 0.0, 0.0)) * 1.15) - leaf;
	float gy = leaf_pattern((world_pos + vec3(0.0, eps, 0.0)) * 1.15) - leaf;
	float gz = leaf_pattern((world_pos + vec3(0.0, 0.0, eps)) * 1.15) - leaf;
	NORMAL = normalize(NORMAL + vec3(-gx, -gy, -gz) * 1.65);

	ALBEDO = col;
	ROUGHNESS = clamp(0.82 - cluster_hi * 0.14, 0.64, 0.92);
	SPECULAR = 0.22;
}

void light() {
	if (ATTENUATION > 0.0001) {
		float raw_ndl = dot(NORMAL, LIGHT);
		// Soft wrapped stylized foliage lighting so canopies stay lush and readable.
		float lit = smoothstep(-0.28, 0.55, raw_ndl);
		vec3 shade = mix(vec3(0.32, 0.44, 0.54), vec3(1.04, 1.01, 0.94), lit);
		DIFFUSE_LIGHT += LIGHT_COLOR * shade * ATTENUATION * (1.0 / PI);

		// Subsurface sunlight translucency through thin outer foliage leaves.
		float back_dot = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 3.0);
		float sss = back_dot * smoothstep(-0.3, 0.7, -raw_ndl + 0.4) * ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR * vec3(0.55, 0.85, 0.28) * sss * 0.32;
	}
}
