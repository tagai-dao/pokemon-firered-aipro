shader_type spatial;
// Broad leaf clusters with a separate colour range for the Web compatibility renderer.
// Both oak and pine lobes are closed. Skip their hidden back faces.
render_mode cull_back;
uniform sampler2D leaf_relief_tex : filter_linear_mipmap, repeat_enable;

uniform vec3 base_color : source_color = vec3(0.20, 0.46, 0.24);
uniform float sway_strength : hint_range(0.0, 0.25) = 0.045;
uniform float tree_fade = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 tree_variation;
varying float canopy_height;

vec3 hash33(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p.zxy, p.yxz + 19.19);
	return fract(vec3(p.x * p.y, p.y * p.z, p.z * p.x));
}

// Fast 2x2x2 3D Voronoi leaf-cluster evaluator (8 taps, WebGL2-safe):
// Returns vec2(min_dist, cell_id) and outputs the outward leaf-puff normal vector.
vec2 voronoi3_leaf(vec3 p, out vec3 puff_dir) {
	vec3 base = floor(p - 0.5);
	vec3 local = p - base;
	float min_d2 = 10.0;
	float best_id = 0.5;
	vec3 best_vec = vec3(0.0, 1.0, 0.0);
	for (int x = 0; x <= 1; x++) {
		for (int y = 0; y <= 1; y++) {
			for (int z = 0; z <= 1; z++) {
				vec3 cell = vec3(float(x), float(y), float(z));
				vec3 seed = base + cell;
				vec3 rnd = hash33(seed);
				vec3 site = cell + 0.22 + rnd * 0.56;
				vec3 diff = local - site;
				float d2 = dot(diff, diff);
				if (d2 < min_d2) {
					min_d2 = d2;
					best_id = rnd.x;
					best_vec = diff;
				}
			}
		}
	}
	float dist = sqrt(min_d2);
	puff_dir = best_vec / max(dist, 0.001);
	return vec2(dist, best_id);
}

void vertex() {
	vec3 tree_origin = MODEL_MATRIX[3].xyz;
	// Sample once per vertex from the trunk location. Two neighbouring trees
	// can share a 2 m grid cell, particularly on the town boundary.
	tree_variation = hash33(tree_origin * 0.137 + vec3(2.7, 0.91, 4.6));
	// Gentle organic breeze sway increasing with height up the canopy.
	float h_weight = clamp(VERTEX.y * 0.85, 0.0, 1.2);
	float phase = TIME * 1.45 + tree_origin.x * 0.37 + tree_origin.z * 0.29 + VERTEX.x * 1.8;
	vec3 displaced = VERTEX;
	// Vary the crown above the branch forks, keeping the trunk joint fixed.
	float crown = smoothstep(0.44, 0.98, VERTEX.y);
	canopy_height = crown;
	// Shape the outer lobes in rest space. Coincident UV seams move together.
	vec2 lobe = sin(VERTEX.xz * 8.6 + VERTEX.y * vec2(5.1, -6.7) + tree_variation.yz * 6.283);
	displaced.xz += VERTEX.xz * (lobe.yx * 0.13 + (tree_variation.xy - 0.5) * 0.19) * crown;
	displaced.y += 0.046 * (lobe.x + lobe.y) * crown;
	displaced.xz += (tree_variation.xy - 0.5) * (0.107 * crown);
	displaced.y += (tree_variation.z - 0.5) * (0.119 * crown);
	displaced.x += sin(phase) * sway_strength * h_weight;
	displaced.z += cos(phase * 0.82 + 1.1) * sway_strength * 0.72 * h_weight;
	// Keep the clusters pinned to their leaves as the branches move.
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = displaced;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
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
	// Fade detail when an individual tuft projects to only a few pixels.
	float footprint = max(length(dFdx(world_pos)), length(dFdy(world_pos)));
	float detail = 1.0 - smoothstep(0.045, 0.145, footprint);
	if (tree_fade > 0.01) {
		if (bayer4(FRAGCOORD.xy) < tree_fade) {
			discard;
		}
	}

	// Per-tree deterministic botanical hue & value variation so forests never look stamped.
	vec3 warm_shift = vec3(1.22, 1.045, 0.88);
	vec3 cool_shift = vec3(0.84, 0.98, 1.32);
	vec3 tree_tint = mix(cool_shift, warm_shift, tree_variation.x);
	float tree_bright = mix(0.96, 1.11, tree_variation.y);

	// Preserve subtle 3-tier lobe hierarchy from tree GLB (LeafDeep / LeafMid / LeafSun).
	float base_luma = dot(base_color, vec3(0.299, 0.587, 0.114));
	float lobe_tier = OUTPUT_IS_SRGB ? smoothstep(0.49, 0.74, base_luma)
		: smoothstep(0.23, 0.50, base_luma);

	// Smooth hemispherical vertical gradient (0 = underside, 1 = sunlit crown top).
	vec3 wn = normalize(world_normal);
	float up_factor = clamp(wn.y * 0.5 + 0.5, 0.0, 1.0);
	float crown_ao = smoothstep(0.06, 0.86, up_factor);

	// Rotate the cluster pattern off the world axes. Flatten individual leaf
	// groups vertically and keep their small-scale highlights on the tops.
	vec3 wp = vec3(dot(world_pos.xz, vec2(0.8, 0.6)), world_pos.y,
		dot(world_pos.xz, vec2(-0.6, 0.8)));
	vec3 macro_dir;
	float cluster_scale = mix(0.90, 1.18, tree_variation.z);
	vec2 macro_cell = voronoi3_leaf(wp * vec3(1.55, 2.05, 1.55) * cluster_scale + vec3(1.7, 4.3, 2.9), macro_dir);
	vec3 fine_dir;
	vec2 fine_cell = voronoi3_leaf(wp * vec3(3.45, 5.15, 3.45) + vec3(11.3, 6.7, 19.1), fine_dir);
	float macro_puff = 1.0 - smoothstep(0.12, 0.86, macro_cell.x);
	float fine_puff = 1.0 - smoothstep(0.28, 0.71, fine_cell.x);
	// Keep the closed mesh silhouette intact. Grazing-angle cutouts detached
	// dark fragments along overlapping lobes when viewed against the sky.
	float leaf_relief = mix(macro_puff, fine_puff, detail * 0.40);
	float clump_sun = smoothstep(0.28, 0.82, macro_cell.y) * smoothstep(0.22, 0.85, macro_puff);
	// Catch the upper lip of a cluster, leaving cooler half-tones below it.
	float leaf_tip = fine_puff * smoothstep(0.06, 0.62, fine_dir.y)
		* (0.36 + 0.64 * fine_cell.y) * smoothstep(0.26, 0.80, up_factor) * detail;
	float leaf_shade = smoothstep(0.20, 0.76, -fine_dir.y) * fine_puff * detail;

	// Warm tips, sage mids and cool shadows. Web works in sRGB, so give
	// shaded foliage enough red and blue to retain its hue under the sky.
	vec3 jade_col = OUTPUT_IS_SRGB ? vec3(0.145, 0.287, 0.205) : vec3(0.065, 0.255, 0.172);
	vec3 emerald_col = OUTPUT_IS_SRGB ? vec3(0.167, 0.364, 0.168) : vec3(0.084, 0.358, 0.119);
	vec3 chartreuse_col = OUTPUT_IS_SRGB ? vec3(0.385, 0.510, 0.166) : vec3(0.339, 0.567, 0.109);
	float vertical_mix = crown_ao * 0.72 + leaf_relief * 0.28;
	vec3 col = mix(jade_col, emerald_col, smoothstep(0.08, 0.65, vertical_mix));
	float exposure = canopy_height * 0.65 + lobe_tier * 0.35;
	float upper_weight = smoothstep(0.32, 0.95, up_factor)
		* (0.37 + 0.33 * clump_sun + 0.30 * exposure);
	col = mix(col, chartreuse_col, upper_weight);
	col *= 1.0 - 0.12 * leaf_shade;
	col += vec3(0.096, 0.067, 0.017) * leaf_tip;
	col *= tree_tint * tree_bright * mix(0.90, 1.05, leaf_relief) * mix(0.93, 1.04, exposure);

	// Rotate the shading normal back to world axes. Fade relief on distant trees.
	vec3 puff = mix(macro_dir, fine_dir, 0.32 * detail);
	vec3 world_puff = vec3(dot(puff.xz, vec2(0.8, -0.6)), puff.y, dot(puff.xz, vec2(0.6, 0.8)));
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * world_puff * mix(0.065, 0.215, detail));

	// Stable object-rest coordinates, including sloped patches on the crown.
	vec3 uvw = world_pos * vec3(0.54, -0.54, 0.54) + tree_variation;
	vec3 weights = wn * wn;
	weights *= weights;
	weights /= max(dot(weights, vec3(1.0)), 0.001);
	vec3 samples = vec3(texture(leaf_relief_tex, uvw.zy).r,
		texture(leaf_relief_tex, uvw.xz).r, texture(leaf_relief_tex, uvw.xy).r);
	float blades = dot(samples, weights) - 0.59;
	col *= 1.0 + blades * detail * (0.34 + 0.30 * up_factor);
	ALBEDO = col;
	float underside_mask = 1.0 - smoothstep(0.08, 0.72, up_factor);
	EMISSION = vec3(0.031, 0.091, 0.072) * (0.28 + 0.72 * underside_mask) * mix(0.90, 1.06, leaf_relief);
	AO = mix(0.82, 1.0, crown_ao * 0.65 + leaf_relief * 0.35);
	AO_LIGHT_AFFECT = 0.16;
	ROUGHNESS = 0.90;
	SPECULAR = 0.06;
}

void light() {
	if (ATTENUATION > 0.0001) {
		// Hemisphere-bent normal lifts downward/side-facing leaf puffs toward sky-lit emerald/jade.
		vec3 view_up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		vec3 bent_n = normalize(mix(NORMAL, view_up, 0.28));
		float raw_ndl = dot(bent_n, LIGHT);
		float lit = smoothstep(-0.26, 0.58, raw_ndl);

		// Clean cool forest-jade / sky-blue shadow fill -> warm sunlit golden foliage.
		float sky_hemi = clamp(world_normal.y * 0.5 + 0.5, 0.0, 1.0);
		vec3 cool_jade_fill = mix(vec3(0.28, 0.48, 0.46), vec3(0.38, 0.56, 0.54), sky_hemi);
		vec3 shade = mix(cool_jade_fill, vec3(1.00, 0.98, 0.86), lit);
		DIFFUSE_LIGHT += LIGHT_COLOR * shade * ATTENUATION * (1.0 / PI);

		// Soft warm sunlit rim & subsurface translucency glow on top-lit leaf crowns.
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
		float top_mask = smoothstep(0.25, 0.85, sky_hemi);
		float sun_wrap = smoothstep(-0.20, 0.75, raw_ndl + 0.32);
		float back_dot = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 2.4);
		float rim_sss = (fresnel * sun_wrap * top_mask * 0.44 + back_dot * 0.26) * ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR * vec3(0.92, 0.88, 0.32) * rim_sss * 0.22;
	}
}
