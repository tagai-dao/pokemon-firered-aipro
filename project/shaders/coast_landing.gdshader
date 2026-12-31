shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,shadows_disabled,depth_draw_never;
void fragment(){
	vec2 at=UV-.5;
	float r=length(at);
	float trace=smoothstep(.013,0.,abs(r-.415-.041*sin(TIME*8.)));
	float ink=1.-smoothstep(.008,.026,abs(r-.31));
	float central=1.-smoothstep(.01,.054,r);
	ALBEDO=vec3(1.56,1.11,.41);
	ALPHA=.941*max(max(ink,trace),central);
}
