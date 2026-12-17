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
uniform float spec_strength : hint_range(0.0, 1.5) = 0.26;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.24;
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.58, 0.82);
uniform vec3 rim_color : source_color = vec3(1.0, 0.91, 0.72);
uniform bool is_eye = false;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hit_flash_color : source_color = vec3(1.0, 0.96, 0.88);
uniform bool controlled_body = false;
uniform vec4 fighter_sightline = vec4(0.0);
varying flat vec4 sight_view;

void vertex() {
	sight_view = vec4(0.0);
	if (fighter_sightline.w > 0.0 && distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) < 0.01) {
		sight_view = vec4((VIEW_MATRIX * vec4(fighter_sightline.xyz, 1.0)).xyz, fighter_sightline.w);
	}
}

void fragment() {
	// Reveal only the portion of a nearby fighter between the lens and the
	// controlled body. Keep its silhouette and the rest of the mesh opaque.
	if (sight_view.w > 0.0) {
		vec3 target = sight_view.xyz;
		if (VERTEX.z > target.z + 0.04) {
			vec2 delta = VERTEX.xy * (target.z / min(VERTEX.z, -0.01)) - target.xy;
			float cover = 1.0 - smoothstep(0.79, 0.89, length(delta) / sight_view.w);
			float stipple = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.005837))));
			if (stipple < cover) { discard; }
		}
	}
	vec4 tex = use_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (tex.a * base_color.a < 0.45) {
		discard;
	}
	vec3 col = tex.rgb * base_color.rgb;
	// Balanced vibrancy boost so characters & Pokemon read crisply against HD terrain.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = max(mix(vec3(luma), col, 1.06), vec3(0.0));
	// Soft-shoulder peak albedo rolloff above 0.66 so pale skin, forearms, cream bellies & white hats
	// retain nose/cheek/jaw relief and never blow out to chalky #F5F4E6 white.
	float peak = max(col.r, max(col.g, col.b));
	if (peak > 0.66) {
		float excess = peak - 0.66;
		float compressed = 0.66 + (excess / (1.0 + excess * 2.4)) * 0.42;
		col *= compressed / peak;
	}
	// Subtle downward crevice / ambient occlusion using world-space normal Y so chins,
	// under-arms, and wing joints have natural 3D sculptural depth.
	float world_ny = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float crevice_ao = mix(0.84, 1.0, smoothstep(-0.6, 0.4, world_ny));
	col *= crevice_ao;
	// Subtle anime silhouette contour at grazing angles for crisp 3D readability without crushing dark hair/vests.
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float contour = smoothstep(0.0, 0.20, ndv);
	col *= mix(0.90, 1.0, contour);
	ALBEDO = mix(col, hit_flash_color, hit_flash * 0.72);
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	SPECULAR = is_eye ? 0.85 : 0.26;
	// Soft sky bounce keeps facial planes readable under hats and foliage.
	vec3 bounce = mix(vec3(0.048, 0.034, 0.029), vec3(0.025, 0.045, 0.072), smoothstep(-0.6, 0.65, world_ny));
	vec3 em = is_eye ? (col * 0.12) : col * bounce;
	// Camera fill separates the controlled body from a larger fighter's shadow.
	if (controlled_body && !is_eye) {
		em += col * (0.17 + 0.16 * (1.0 - peak)) + vec3(0.05, 0.20, 0.26) * pow(1.0 - ndv, 3.0);
	}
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
		// Sculpted Switch/Let's Go anime cel shading: soft cel terminator + subtle midtone curvature
		// so noses, cheeks, and Pokemon torsos keep crisp 3D relief instead of flat midtones.
		float cel = smoothstep(-0.08, 0.22, raw_ndl);
		float form_grad = smoothstep(-0.15, 0.88, raw_ndl);
		float hi_band = smoothstep(0.58, 0.82, raw_ndl);
		vec3 cool_shadow = shadow_tint * 0.42;
		vec3 lit_band = vec3(0.67, 0.66, 0.65)
			+ vec3(0.14, 0.14, 0.13) * form_grad
			+ vec3(0.05, 0.05, 0.04) * hi_band;
		vec3 light_term = mix(cool_shadow, lit_band, cel);
		// Warm organic subsurface/skin scatter (#E8B89A in linear space) right along the cel terminator
		// so faces, hands, and Pokemon bodies have soft Switch warmth instead of chalky transitions.
		float sss_band = smoothstep(-0.18, 0.08, raw_ndl) * (1.0 - smoothstep(0.08, 0.36, raw_ndl));
		vec3 warm_sss_linear = vec3(0.807, 0.479, 0.323); // #E8B89A -> linear
		light_term += warm_sss_linear * sss_band * 0.22;

		vec3 next_diff = DIFFUSE_LIGHT + LIGHT_COLOR * light_term * ATTENUATION * (1.0 / PI);
		// Soft-shoulder diffuse luminance rolloff above 0.72 so stacked lights never clip skin to white.
		float diff_peak = max(next_diff.r, max(next_diff.g, next_diff.b));
		if (diff_peak > 0.72) {
			float d_excess = diff_peak - 0.72;
			float d_comp = 0.72 + (d_excess / (1.0 + d_excess * 3.0)) * 0.18;
			next_diff *= d_comp / diff_peak;
		}
		DIFFUSE_LIGHT = min(next_diff, vec3(0.86));

		// Crisp stylized Blinn-Phong specular band (restrained on skin/cloth, glossy on eyes/metal).
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, half_v), 0.0);
		float gloss = is_eye ? 84.0 : mix(50.0, 10.0, roughness_val);
		float highlight = pow(ndh, gloss);
		float spec = mix(highlight, smoothstep(0.46, 0.82, highlight), is_eye ? 0.8 : 0.32) * spec_strength * ATTENUATION;
		SPECULAR_LIGHT += LIGHT_COLOR * spec * (is_eye ? 0.42 : 0.07);

		// Refined, warm grazing Fresnel rim light (tight edge, cleanly capped so Charizard & Red
		// never get a blown-out #FFF6B0 halo).
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = smoothstep(0.22, 0.72, pow(1.0 - ndv, 4.2));
		float rim_mask = fresnel * smoothstep(0.04, 0.52, raw_ndl + 0.10) * ATTENUATION;
		vec3 sun_rim_linear = vec3(1.0, 0.807, 0.480); // #FFE8B8 in linear space
		vec3 sun_rim = mix(rim_color, sun_rim_linear, 0.75);
		float rim_gain = clamp(rim_strength * 0.68, 0.06, 0.28);
		float spec_cap = is_eye ? 0.45 : 0.24;
		SPECULAR_LIGHT = min(SPECULAR_LIGHT + LIGHT_COLOR * sun_rim * rim_mask * rim_gain, vec3(spec_cap));
	}
}
