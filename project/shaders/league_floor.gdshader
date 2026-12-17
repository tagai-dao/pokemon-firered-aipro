shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D field : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 sample_field = texture(field, UV);
	if (sample_field.a < 0.5) {
		discard;
	}
	// Preserve the authored relief and the outer gilded lip. Keep the playing
	// surface cooler than the gold masonry, even under the warm key light.
	vec3 paint = sample_field.rgb;
	vec3 encoded = OUTPUT_IS_SRGB ? paint : pow(max(paint, vec3(0.0)), vec3(1.0 / 2.2));
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float grain = dot(encoded, vec3(0.26, 0.65, 0.09)) - 0.63;
	vec3 slate = mix(vec3(0.34, 0.48, 0.64), vec3(0.16, 0.22, 0.39), smoothstep(0.12, 0.98, r));
	slate += grain * 0.88;
	// The laurel has a stronger yellow channel than the clay underneath.
	float leaf = smoothstep(0.26, 0.39, encoded.g - encoded.b) * (1.0 - smoothstep(0.62, 0.73, r));
	slate = mix(slate, vec3(0.68, 0.74, 0.83) + grain, 0.38 * leaf);
	float edge = max(fwidth(r), 0.0002);
	float inlay = 1.0 - smoothstep(0.001, 0.001 + edge, abs(r - 0.93));
	slate = mix(slate, vec3(0.97, 0.79, 0.48), inlay * 0.84);
	vec3 graded = mix(slate, encoded, smoothstep(0.941, 0.963, r));
	ALBEDO = OUTPUT_IS_SRGB ? graded : pow(max(graded, vec3(0.0)), vec3(2.2));
	ROUGHNESS = 0.9;
}
