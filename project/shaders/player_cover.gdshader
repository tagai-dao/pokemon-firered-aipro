shader_type spatial;
render_mode unshaded, depth_test_inverted, depth_draw_never, shadows_disabled, fog_disabled;

void fragment() {
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = vec3(0.95, 0.89, 0.64);
	ALPHA = smoothstep(0.40, 0.76, rim) * 0.88;
}
