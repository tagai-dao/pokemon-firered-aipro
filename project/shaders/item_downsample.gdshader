shader_type canvas_item;

// Integrate a two-texel footprint in both directions. The viewport has a
// transparent background, so weight samples by coverage before compositing.
uniform float sample_radius = 0.5;
void fragment() {
	vec2 d = TEXTURE_PIXEL_SIZE * sample_radius;
	vec4 a = texture(TEXTURE, UV - d);
	vec4 b = texture(TEXTURE, UV + vec2(d.x, -d.y));
	vec4 c = texture(TEXTURE, UV + vec2(-d.x, d.y));
	vec4 e = texture(TEXTURE, UV + d);
	float sum = a.a + b.a + c.a + e.a;
	vec3 rgb = a.rgb*a.a + b.rgb*b.a + c.rgb*c.a + e.rgb*e.a;
	COLOR = vec4(rgb / max(sum, 0.0001), sum * 0.25);
}
