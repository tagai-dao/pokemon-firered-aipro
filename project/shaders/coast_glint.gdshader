shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A cone, with its narrow end on the revolving spindle. Fresnel roll-off
// around the axis keeps its outline soft in both renderers.
uniform float strength=0.;
varying float reach;
void vertex(){
	reach=clamp(.5-VERTEX.y/38.,0.,1.);
}
void fragment(){
	float facing=abs(dot(normalize(NORMAL),normalize(VIEW)));
	float centre=pow(facing,3.4);
	float beam=.8*centre+.2*smoothstep(.02,.92,facing);
	float flux=(.026+.355*pow(1.-reach,3.1))*smoothstep(0.,.03,reach)*(1.-smoothstep(.32,.96,reach));
	ALBEDO=mix(vec3(1.,.68,.266),vec3(.715,.831,1.),smoothstep(.06,.69,reach));
	ALPHA=beam*flux*strength;
}
