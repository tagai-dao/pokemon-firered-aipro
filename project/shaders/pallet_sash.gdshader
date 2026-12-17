shader_type spatial;
render_mode diffuse_lambert;

uniform vec2 pane_size;
uniform bool side_wall;
varying vec2 pane;

void vertex() {
	// Side windows share a surface in house space. Other panes have individual origins.
	vec2 p = side_wall ? vec2(VERTEX.z - sign(VERTEX.z) * 0.23, VERTEX.y - 0.362) : VERTEX.xy;
	pane = p / pane_size + vec2(0.5);
}

void fragment() {
	vec2 edge = min(pane, vec2(1.0) - pane);
	float rim = smoothstep(0.0, 0.095, min(edge.x, edge.y));
	float sky = smoothstep(0.08, 0.92, pane.y);
	float reflection = 1.0 - smoothstep(0.03, 0.19, abs(pane.x - 0.51 * pane.y - 0.08));
	vec3 glass = mix(vec3(0.19, 0.35, 0.46), vec3(0.36, 0.56, 0.66), sky);
	glass += vec3(0.057, 0.069, 0.077) * reflection;
	ALBEDO = glass * mix(0.68, 1.0, rim) * (1.0 - 0.25 * smoothstep(0.79, 1.0, pane.y));
	ROUGHNESS = 0.29;
	SPECULAR = 0.46;
}
