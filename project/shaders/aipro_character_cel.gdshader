shader_type spatial;
// Switch / Anime-PBR character & Pokemon shader:
// Replaces flat muddy WebGL2 StandardMaterial3D with vibrant stylized shadow tinting,
// soft subsurface wrap, crisp anime specular highlight, and sky-tinted Fresnel rim light.
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.65;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float spec_strength : hint_range(0.0, 1.5) = 0.35;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.34;
uniform vec3 shadow_tint : source_color = vec3(0.56, 0.54, 0.72);
uniform vec3 rim_color : source_color = vec3(0.84, 0.92, 1.0);
uniform bool is_eye = false;

void fragment() {
	vec4 tex = use_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (tex.a * base_color.a < 0.45) {
		discard;
	}
	vec3 col = tex.rgb * base_color.rgb;
	// Slight vibrancy boost so characters & Pokemon pop cleanly against terrain.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, 1.10);
	// Subtle dark silhouette contour for crisp anime-3D readability.
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float contour = smoothstep(0.0, 0.24, ndv);
	col *= mix(0.82, 1.0, contour);
	ALBEDO = col;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	SPECULAR = is_eye ? 0.85 : 0.42;
	if (is_eye) {
		// Glossy anime eye catchlight sheen.
		EMISSION = col * 0.14;
	}
}

void light() {
	float raw_ndl = dot(NORMAL, LIGHT);
	// Soft stylized cel-wrap transition instead of harsh muddy Lambert cutoff.
	float lit = smoothstep(-0.18, 0.32, raw_ndl) * ATTENUATION;
	// Vibrant coloured shadow tint so shaded faces stay luminous, never muddy grey.
	vec3 light_term = mix(shadow_tint * 0.42, vec3(1.06, 1.03, 0.99), lit);
	DIFFUSE_LIGHT += LIGHT_COLOR * light_term * (1.0 / PI);

	// Crisp stylized Blinn-Phong specular band (sharper on eyes & metal).
	vec3 half_v = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, half_v), 0.0);
	float gloss = is_eye ? 64.0 : mix(28.0, 8.0, roughness_val);
	float spec = smoothstep(0.45, 0.75, pow(ndh, gloss)) * spec_strength * ATTENUATION;
	SPECULAR_LIGHT += LIGHT_COLOR * spec * (is_eye ? 0.55 : 0.22);

	// Sky-lit Fresnel rim highlight on lit/upper silhouette edges.
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.0) * smoothstep(-0.2, 0.6, raw_ndl + 0.35) * rim_strength;
	SPECULAR_LIGHT += LIGHT_COLOR * rim_color * rim * 0.28;
}
