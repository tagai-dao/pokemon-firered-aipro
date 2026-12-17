shader_type spatial;
// WebGL2 / Compatibility-safe procedural tail flame shader for Charizard.
// Replaces the opaque JPEG-mask cel material with a luminous, animated volumetric fire glow.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform float flame_y_min = 0.065;
uniform float flame_y_max = 0.425;
uniform float is_outer = 0.0;
uniform float intensity = 1.0;
uniform bool title_flame = false;

varying float v_h;
varying vec3 v_local;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.62 * vnoise(p);
	v += 0.38 * vnoise(p * 2.13 + vec2(1.7, -2.3));
	return v;
}

void vertex() {
	float span = max(flame_y_max - flame_y_min, 0.001);
	float h = clamp((VERTEX.y - flame_y_min) / span, 0.0, 1.0);
	if (title_flame) {
		h = UV2.x;
	}
	float t = TIME;

	// Scale flame silhouette ~1.25x-1.34x taller from the tail-tip base and fuller radially
	float height_scale = mix(1.25, 1.34, is_outer);
	if (title_flame) {
		VERTEX.y += h * span * (height_scale - 1.0);
	} else {
		VERTEX.y = flame_y_min + (VERTEX.y - flame_y_min) * height_scale;
	}

	vec3 radial = vec3(NORMAL.x, 0.0, NORMAL.z);
	float radial_len = length(radial);
	if (radial_len > 0.001) {
		radial /= radial_len;
	}
	float belly = sin(h * 3.14159) * 0.85 + 0.25 * (1.0 - h);
	float expand = mix(0.016, 0.032, is_outer) * belly;
	VERTEX.xz += radial.xz * expand;

	float sway_amp = mix(0.011, 0.019, is_outer) * h * h;
	VERTEX.x += sin(t * 9.2 + h * 5.4) * sway_amp;
	VERTEX.z += cos(t * 7.6 + h * 4.8) * sway_amp * 0.85;
	// Lively vertical flame breathing
	VERTEX.y += (sin(t * 11.4) * 0.009 + cos(t * 17.2) * 0.005) * h;
	v_h = h;
	v_local = VERTEX;
}

void fragment() {
	float t = TIME;
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));

	// Rising turbulent flame tongues
	float speed = mix(3.4, 4.4, is_outer);
	vec2 flow_uv = vec2(UV.x * 4.5 + v_local.x * 14.0, v_h * 3.2 - t * speed);
	float n = fbm(flow_uv);
	float n2 = vnoise(vec2(UV.x * 8.0 - t * 1.2, v_h * 5.0 - t * (speed * 1.35)));
	float turb = mix(n, n2, 0.35);

	// Soft vertical flame profile: dense bright base, flickering tapered tip
	float base_in = smoothstep(0.0, 0.12, v_h);
	float tip_mask = smoothstep(1.04, 0.20, v_h + (turb - 0.5) * 0.42);
	float edge_soft = pow(clamp(ndv, 0.0, 1.0), mix(0.48, 1.05, is_outer));
	float flicker = 0.93 + 0.08 * sin(t * 13.7 + v_h * 3.0) + 0.05 * cos(t * 21.3);

	float density = base_in * tip_mask * edge_soft * flicker;
	// Keep inner core hot & cohesive, outer shell lush & glowing
	float core_mask = clamp((1.0 - v_h * 1.08) * pow(clamp(ndv, 0.0, 1.0), 0.78) * (1.0 - is_outer * 0.58), 0.0, 1.0);
	float mid_mask = clamp(smoothstep(0.04, 0.68, density + (1.0 - v_h) * 0.32), 0.0, 1.0);

	vec3 c_core = vec3(1.000, 0.973, 0.784);  // #FFF8C8 hot golden-white core
	vec3 c_mid = vec3(1.000, 0.549, 0.102);   // #FF8C1A luminous flame orange
	vec3 c_outer = vec3(0.902, 0.180, 0.063); // #E62E10 deep ember red-orange

	vec3 col = mix(c_outer, c_mid, mid_mask);
	col = mix(col, c_core, smoothstep(0.24, 0.78, core_mask));

	float layer_gain = mix(1.16, 0.76, is_outer);
	float alpha = clamp(density * layer_gain * intensity, 0.0, 1.0);
	float emissive_boost = mix(1.50, 1.22, is_outer);
	ALBEDO = col * alpha * emissive_boost;
	ALPHA = alpha;
	if (title_flame) {
		ALBEDO = col * 1.28;
		ALPHA = clamp(alpha * 1.55, 0.0, mix(1.0, 0.62, is_outer));
	}
}
