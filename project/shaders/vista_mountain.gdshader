shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Soft atmospheric mountain ridge shader: fades lower base into horizon mist so there is never a hard seam.

uniform float haze_strength : hint_range(0.0, 1.0) = 0.48;
uniform vec3 haze_color : source_color = vec3(0.58, 0.72, 0.86);

varying float v_height_t;

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
}

void fragment() {
	// Blend lower slopes smoothly into atmospheric haze; peaks keep crisp alpine colour.
	float mist = (1.0 - smoothstep(0.05, 0.72, v_height_t)) * haze_strength;
	ALBEDO = mix(COLOR.rgb, haze_color, mist);
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
}
