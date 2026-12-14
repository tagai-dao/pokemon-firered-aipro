shader_type spatial;
// Subtle Switch/Anime Fresnel silhouette rim highlight for 3D characters & Pokemon.
render_mode blend_add, depth_draw_never, unshaded, cull_back;

uniform vec3 rim_color : source_color = vec3(0.72, 0.86, 1.0);
uniform float rim_power : hint_range(1.5, 6.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 0.6) = 0.24;

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, rim_power);
	// Slightly stronger on upper-facing silhouettes for natural sky bounce.
	float up_bias = clamp(NORMAL.y * 0.35 + 0.75, 0.35, 1.15);
	ALBEDO = rim_color * fresnel * rim_strength * up_bias;
}
