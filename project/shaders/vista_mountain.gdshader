shader_type spatial;
render_mode cull_disabled, unshaded;
// Soft atmospheric Switch-era alpine ridge shader: crisp cerulean depth with smooth sky-blue horizon mist.

uniform float haze_strength : hint_range(0.0, 1.0) = 0.54;
uniform vec3 haze_color : source_color = vec3(0.663, 0.831, 0.961);

varying float v_height_t;
varying vec3 v_world_normal;

void vertex() {
	v_height_t = clamp(UV.y, 0.0, 1.0);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Subtle alpine ridge shading so distant peaks keep sculptural cerulean form without blowing out.
	vec3 sun_dir = normalize(vec3(0.56, 0.48, 0.67));
	float facet = clamp(dot(normalize(v_world_normal), sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	vec3 ridge_col = COLOR.rgb * mix(0.54, 1.12, facet * facet);
	float mist = (1.0 - smoothstep(0.06, 0.78, v_height_t)) * haze_strength;
	ALBEDO = mix(ridge_col, haze_color, mist);
}
