shader_type canvas_item;
render_mode unshaded;

uniform float sample_scale = 2.0;

void fragment() {
	vec4 center = texture(TEXTURE, UV);
	if (center.a > 0.99) {
		// Restore line contrast after downsampling. Leave the silhouette and
		// translucent effects alone, including the shadow below the model.
		vec2 step_uv = TEXTURE_PIXEL_SIZE * sample_scale;
		vec4 neighbours = 0.25 * (
			texture(TEXTURE, UV + vec2(step_uv.x, 0.0)) +
			texture(TEXTURE, UV - vec2(step_uv.x, 0.0)) +
			texture(TEXTURE, UV + vec2(0.0, step_uv.y)) +
			texture(TEXTURE, UV - vec2(0.0, step_uv.y)));
		float detail = dot(center.rgb - neighbours.rgb, vec3(0.2126, 0.7152, 0.0722));
		float gain = smoothstep(0.975, 1.0, neighbours.a) * smoothstep(0.008, 0.035, abs(detail));
		center.rgb = clamp(center.rgb + gain * clamp(0.65 * detail, -0.065, 0.035), 0.0, 1.0);
	}
	COLOR = center;
}
