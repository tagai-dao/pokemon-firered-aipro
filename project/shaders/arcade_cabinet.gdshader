shader_type spatial;
render_mode diffuse_lambert;

// Vertex alpha stores the lamp strength. The entire cabinet stays opaque.
void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * COLOR.a;
	ROUGHNESS = 0.43 - 0.21 * COLOR.a;
	SPECULAR = 0.42;
}
