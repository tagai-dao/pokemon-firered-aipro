shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 sandstone : source_color = vec3(0.70, 0.56, 0.36);

void fragment() {
	// Only the stone atlas uses this material. Its unused texels are opaque black.
	vec3 stone = texture(stone_tex, UV).rgb;
	float coverage = smoothstep(0.40, 1.04, stone.r / sandstone.r);
	ALBEDO = mix(sandstone, stone, coverage) * vec3(0.91, 0.94, 0.97);
	ROUGHNESS = 0.95;
}
