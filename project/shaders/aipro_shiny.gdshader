shader_type spatial;
render_mode cull_disabled;
uniform sampler2D body : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 base : source_color = vec4(1.0);
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform int dex;

void fragment() {
	vec4 color = texture(body, UV) * base;
	vec3 encoded = OUTPUT_IS_SRGB ? color.rgb : mix(1.055 * pow(max(color.rgb, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, 12.92 * color.rgb, lessThanEqual(color.rgb, vec3(0.0031308)));
	ivec3 k = ivec3(round(clamp(encoded, vec3(0.0), vec3(1.0)) * 15.0));
	vec3 mapped = texelFetch(palette, ivec2(k.r + k.b * 16, (dex - 1) * 16 + k.g), 0).rgb;
	mapped = clamp(mapped + encoded - vec3(k) / 15.0, vec3(0.0), vec3(1.0));
	ALBEDO = OUTPUT_IS_SRGB ? mapped : mix(pow((mapped + 0.055) / 1.055, vec3(2.4)), mapped / 12.92, lessThanEqual(mapped, vec3(0.04045)));
	ALPHA = color.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.85;
}
