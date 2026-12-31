shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never,shadows_disabled;
uniform float density=1.;
void fragment(){
	float r=length(UV-.5)*2.;
	ALBEDO=vec3(.038,.011,.019);
	ALPHA=(1.-smoothstep(.0,1.,r))*.57*density;
}
