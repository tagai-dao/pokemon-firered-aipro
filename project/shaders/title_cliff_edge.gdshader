shader_type canvas_item;
// Dissolve the lower edge into the distant hills without dimming the sky.
void fragment() {
	float foot = smoothstep(0.53, 0.87, UV.y);
	float edge = smoothstep(0.0, 0.24, UV.x);
	COLOR.a *= mix(1.0, edge, foot);
	COLOR.a *= 1.0 - smoothstep(0.76, 1.0, UV.y);
}
