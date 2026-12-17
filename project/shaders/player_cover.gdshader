shader_type spatial;
render_mode unshaded, depth_test_inverted, depth_draw_never, shadows_disabled, fog_disabled;

void fragment() {
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = vec3(0.96, 0.98, 1.0);
	ALPHA = mix(0.22, 0.48, smoothstep(0.35, 0.78, rim));
}
