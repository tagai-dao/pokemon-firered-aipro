shader_type canvas_item;

uniform float time_sec = 0.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 sun_center = vec2(0.78, 0.66);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

// Interleaved gradient noise for smooth triangular dithering (zero 8-bit banding)
float ign(vec2 px) {
	return fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
}

vec3 sunset_gradient(float y) {
	vec3 c0 = vec3(0.090, 0.063, 0.185); // Deep twilight indigo
	vec3 c1 = vec3(0.265, 0.125, 0.285); // Twilight plum
	vec3 c2 = vec3(0.625, 0.220, 0.250); // Warm crimson-rose
	vec3 c3 = vec3(0.905, 0.455, 0.240); // Sunset tangerine
	vec3 c4 = vec3(1.000, 0.780, 0.440); // Golden horizon

	vec3 col = mix(c0, c1, smoothstep(0.00, 0.30, y));
	col = mix(col, c2, smoothstep(0.24, 0.58, y));
	col = mix(col, c3, smoothstep(0.52, 0.82, y));
	col = mix(col, c4, smoothstep(0.76, 1.00, y));
	return col;
}

void fragment() {
	vec2 uv = UV;
	float aspect = resolution.x / max(resolution.y, 1.0);

	// 1. Base analytical smooth sunset sky
	vec3 col = sunset_gradient(uv.y);

	// 2. Smooth radial golden sun-glow behind Charizard (aspect-corrected Gaussian, zero rings)
	vec2 delta = (uv - sun_center) * vec2(aspect, 1.0);
	float dist2 = dot(delta, delta);
	float pulse = 1.0 + sin(time_sec * 1.4) * 0.025;
	float outer_glow = exp(-dist2 / (0.34 * pulse));
	float inner_glow = exp(-dist2 / (0.065 * pulse));
	col += vec3(1.0, 0.58, 0.26) * outer_glow * 0.34;
	col += vec3(1.0, 0.84, 0.50) * inner_glow * 0.42;

	// 3. Soft warm horizon atmospheric haze band
	float haze = exp(-pow((uv.y - 0.76) / 0.16, 2.0));
	col = mix(col, vec3(1.0, 0.66, 0.36), haze * 0.18);

	// 4. Drifting wispy sunset clouds (smooth procedural FBM, zero overlapping circles)
	vec2 cloud_uv = vec2(uv.x * 3.4 - time_sec * 0.009, uv.y * 9.5);
	float n = fbm(cloud_uv);
	float n2 = fbm(cloud_uv * 1.85 + vec2(4.2 - time_sec * 0.005, 1.7));
	float cloud_shape = smoothstep(0.46, 0.78, n * 0.68 + n2 * 0.32);
	float band_mask = smoothstep(0.08, 0.26, uv.y) * (1.0 - smoothstep(0.42, 0.62, uv.y));
	float sun_lit = exp(-dist2 / 0.45);
	vec3 cloud_col = mix(vec3(0.86, 0.44, 0.46), vec3(1.0, 0.78, 0.48), sun_lit * 0.75 + uv.y * 0.35);
	col = mix(col, cloud_col, cloud_shape * band_mask * 0.22);

	// 5. Smooth top & corner cinematic vignette (zero stepped bands)
	float top_vig = smoothstep(0.24, 0.0, uv.y);
	col = mix(col, vec3(0.05, 0.03, 0.10), top_vig * 0.32);
	vec2 vig_d = (uv - vec2(0.5)) * vec2(1.15, 1.0);
	float edge_vig = smoothstep(0.45, 0.95, length(vig_d));
	col *= 1.0 - edge_vig * 0.22;

	// 6. Triangular blue-noise/IGN dithering (+/- 0.65 / 255) to eliminate 8-bit banding
	vec2 px = FRAGCOORD.xy;
	float dither = (ign(px) + ign(px + vec2(19.0, 37.0)) - 1.0) * (0.65 / 255.0);
	col = clamp(col + vec3(dither), 0.0, 1.0);

	COLOR = vec4(col, 1.0);
}
