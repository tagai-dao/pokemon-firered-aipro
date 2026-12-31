shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 accent : source_color;
uniform float pattern;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	float feather = max(abs(local_pos.x)-2.2, -local_pos.z-1.2);
	if(feather < 0.0) discard;
	float band = smoothstep(0.0, 1.45, feather);
	float mark = smoothstep(0.77, 0.95, cos((feather+0.35*local_pos.y)*(3.0+pattern)));
	ALBEDO = mix(accent.rgb,vec3(0.95,0.99,1.0),mark*0.8);
	ALPHA = band*(0.49+mark*0.3);
}
