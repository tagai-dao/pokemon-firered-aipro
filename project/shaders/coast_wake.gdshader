shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float speed=0.;
uniform float clock_step=0.;
void fragment() {
	float u=UV.x;
	float v=abs(UV.y-.5)*2.;
	float side=sin((u-.12)*3.23)*.39+.516;
	float foam=sin(u*52.+clock_step*2.21+sin(v*39.))*sin(u*23.-clock_step*1.2+sin(v*22.));
	float edge=side+.034*foam;
	float wet=(1.-smoothstep(.0,.175+speed*.082,abs(v-edge)))*(1.-smoothstep(.95,1.,u));
	float flecks=1.-smoothstep(.025,.171,abs(u-.163));
	float power=wet*(.32+.56*speed)+flecks*(1.-smoothstep(.42,.714,v))*speed;
	ALBEDO=mix(vec3(.393,.882,.895),vec3(1.,.987,.814),.57+foam*.38);
	ALPHA=clamp(power*smoothstep(-.54,.23,foam)*smoothstep(.0,.123,u),0.,.851);
}
