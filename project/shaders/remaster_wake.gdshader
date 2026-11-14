shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying float age;
void vertex() {
	age = INSTANCE_CUSTOM.x;
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 2.0, UV.y);
	float spread = 0.18 + p.y * 0.64;
	float wing = 1.0 - smoothstep(0.026, 0.19, abs(abs(p.x) - spread));
	float breakup = 0.53 + 0.47 * sin(p.y * 34.0 + p.x * 9.0 - TIME * 4.0);
	float ends = smoothstep(0.0, 0.18, p.y) * (1.0 - smoothstep(0.75, 1.0, p.y));
	ALBEDO = vec3(0.75, 0.95, 1.0);
	ALPHA = wing * ends * breakup * (1.0 - age) * 0.78;
}
