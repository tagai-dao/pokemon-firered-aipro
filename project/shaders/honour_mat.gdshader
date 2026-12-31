shader_type canvas_item;
render_mode unshaded;
uniform float lineup;
void fragment() {
	vec2 p=UV;
	float x = smoothstep(.395,.893,p.x+.031*(p.y-.5));
	float lower = smoothstep(.601,1.,p.y);
	float corner = smoothstep(.314,.78,length(p-.5));
	float edge = 1.-smoothstep(.012,.301,p.y);
	float base = lower*.872+edge*mix(.421,.908,lineup)+corner*.302;
	float alpha = max(x*.806*(1.-lineup),base);
	COLOR = vec4(mix(vec3(.021,.083,.102),vec3(.029,.055,.135),p.y),min(.953,alpha));
}
