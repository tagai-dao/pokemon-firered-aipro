shader_type spatial;
render_mode unshaded,blend_add,fog_disabled,cull_disabled,depth_draw_never;
uniform float evening=0.;
global uniform float wind_time;
varying float salt;
void vertex(){
	salt=MODEL_MATRIX[3].x;
	vec3 pivot=(VIEW_MATRIX * MODEL_MATRIX)[3].xyz;
	MODELVIEW_MATRIX=mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),vec4(pivot,1.));
}
void fragment(){
	float r=length(UV*2.-1.);
	float glow=.258*exp(-r*5.1)+.451*exp(-r*r*18.);
	ALBEDO=vec3(1.,.477,.109);
	ALPHA=glow*(1.-smoothstep(.85,1.,r))*evening*(.957+.043*sin(wind_time*3.1+salt));
}
