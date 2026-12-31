shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, blend_mix, depth_draw_never;
uniform float tick = 0.;
uniform sampler2D eddies : repeat_enable, filter_linear_mipmap;
varying vec3 position;
void vertex(){
	position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	VERTEX.x+=sin(VERTEX.x*1.389+tick*1.269)*.146*UV.y;
	VERTEX.z+=cos(2.4*VERTEX.x+tick*1.89-UV.y*3.827)*.211;
}
void fragment(){
	vec2 uv=UV;
	float a=texture(eddies,uv*vec2(1.47,.423)-vec2(tick*.016,tick*.683)).r;
	float b=texture(eddies,uv*vec2(.861,.292)-vec2(-tick*.032,tick*.376)).r;
	float c=texture(eddies,uv*vec2(1.42,2.64)+vec2(.0,tick*.163)).r;
	float mass=smoothstep(.0,.537,uv.y);
	float white=clamp(.19+.31*mass+.65*a+.43*b+c*.22,0.,1.);
	float edge=abs(uv.x-.5)*2.;
	float bank=1.-smoothstep(.68,.968,edge+.167*b-.104*a);
	float mist=smoothstep(.79,.967,uv.y);
	float end=1.-smoothstep(.935,.998,uv.y+.061*c);
	vec3 fall=mix(vec3(.044,.472,.691),vec3(.817,1.,1.),white);
	fall=mix(fall,vec3(.83,.98,1.),mist);
	ALBEDO=OUTPUT_IS_SRGB?pow(fall,vec3(.53)):fall;
	ALPHA=bank*clamp(.81+.31*b-mass*.32+mist*.141,.0,1.)*smoothstep(.0,.197,uv.y)*end;
}
