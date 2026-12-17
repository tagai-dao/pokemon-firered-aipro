shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D source_tex : source_color, filter_nearest, repeat_disable;
uniform int frame = 0;
uniform float phase = 0.0;
uniform float span = 1.0;
varying vec2 surface_uv;

void vertex() {
	// Explicit world-plane mapping: the top of the sheet points along local -Z.
	surface_uv = VERTEX.xz / span + vec2(0.5);
}

void fragment() {
	// Thin, broken meniscus around the submerged body, offset from its trail.
	vec2 p = 2.0 * (surface_uv - vec2(0.5, frame < 0 ? 0.5 : 0.35));
	float t = TIME * 2.2 + phase;
	float curl = sin(p.x * 10.0 + t) * sin(p.y * 8.0 - t * 0.7);
	float d = length(p) + 0.04 * curl;
	float rim = 1.0 - smoothstep(0.012, 0.085, abs(d - 0.49 - 0.04 * sin(t)));
	float arc = 1.0 - smoothstep(0.0, 0.055, abs(d - 0.70 - 0.07 * sin(t - 1.1)));
	float contact = (rim * 0.68 + arc * 0.39) * smoothstep(-0.58, 0.36, curl);
	contact *= smoothstep(0.0, 0.06, surface_uv.y);
	vec4 trail = vec4(0.0);
	if (frame >= 0) {
		vec2 cell = vec2(float(frame % 3), float(frame / 3));
		trail = texture(source_tex, (cell + surface_uv) / vec2(3.0, 2.0));
	}
	ALBEDO = mix(vec3(0.70, 0.95, 1.0), trail.rgb, trail.a);
	ALPHA = max(trail.a * 0.85, contact);
}
