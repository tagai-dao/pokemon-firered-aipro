shader_type spatial;
// Switch / Anime-PBR character & Pokemon shader:
// Properly attenuated multi-light cel shading so characters stay vibrant under both
// sunlight and multiple night streetlamps without ever blowing out to white.
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.65;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float spec_strength : hint_range(0.0, 1.5) = 0.30;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.28;
uniform vec3 shadow_tint : source_color = vec3(0.58, 0.56, 0.74);
uniform vec3 rim_color : source_color = vec3(0.84, 0.92, 1.0);
uniform bool is_eye = false;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hit_flash_color : source_color = vec3(1.0, 0.96, 0.88);

void fragment() {
	vec4 tex = use_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (tex.a * base_color.a < 0.45) {
		discard;
	}
	vec3 col = tex.rgb * base_color.rgb;
	// Balanced vibrancy boost so characters & Pokemon read crisply against HD terrain.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, 1.08);
	// Subtle anime silhouette contour at grazing angles for crisp 3D readability.
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float contour = smoothstep(0.0, 0.22, ndv);
	col *= mix(0.84, 1.0, contour);
	ALBEDO = mix(col, hit_flash_color, hit_flash * 0.72);
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	SPECULAR = is_eye ? 0.85 : 0.32;
	vec3 em = is_eye ? (col * 0.12) : vec3(0.0);
	em += hit_flash_color * hit_flash * 1.45;
	EMISSION = em;
}

void light() {
	// Strictly gate every contribution by ATTENUATION so distant/multiple OmniLights
	// never accumulate shadow_tint or rim light into blown-out white silhouettes.
	if (ATTENUATION <= 0.0001) {
		// No light reaches this fragment from this source.
	} else {
		float raw_ndl = dot(NORMAL, LIGHT);
		float cel = smoothstep(-0.14, 0.28, raw_ndl);
		// Colored stylized shadow wrap on the terminator of lit surfaces only.
		vec3 light_term = mix(shadow_tint * 0.26, vec3(1.0, 0.99, 0.97), cel);
		DIFFUSE_LIGHT += LIGHT_COLOR * light_term * ATTENUATION * (1.0 / PI);

		// Crisp stylized Blinn-Phong specular band (restrained on skin/cloth, glossy on eyes/metal).
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, half_v), 0.0);
		float gloss = is_eye ? 64.0 : mix(26.0, 8.0, roughness_val);
		float spec = smoothstep(0.48, 0.78, pow(ndh, gloss)) * spec_strength * ATTENUATION;
		SPECULAR_LIGHT += LIGHT_COLOR * spec * (is_eye ? 0.50 : 0.16);

		// Attenuated Fresnel rim highlight on lit silhouette edges.
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = pow(1.0 - ndv, 3.4) * smoothstep(-0.15, 0.65, raw_ndl + 0.20) * rim_strength * ATTENUATION;
		SPECULAR_LIGHT += LIGHT_COLOR * rim_color * rim * 0.22;
	}
}
