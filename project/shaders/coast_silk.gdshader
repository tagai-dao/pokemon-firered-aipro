shader_type spatial;
render_mode cull_disabled, unshaded, blend_add, shadows_disabled, depth_draw_never;
uniform float tick=0.0;
uniform float surge=0.0;
uniform vec4 glow : source_color = vec4(.27,1.,.93,1.);
void vertex(){
	float t = UV.y;
	float w = (.043+.096*surge)*sin((.05+.95*t)*3.14159);
	VERTEX.x += (UV.x-.5)*w*2.5 + .067*t*sin(t*7.8-tick*17.2);
	VERTEX.y += t*t*.21+.073*t*cos(t*9.-tick*14.52)+w*(UV.x-.5);
	VERTEX.z *= .67+.39*surge;
}
void fragment(){
	float d = abs(UV.x-.5)*2.;
	float soft=(1.-smoothstep(.0,.97,d));
	float glint=pow(soft,3.47);
	float pulse=.84+.16*sin(UV.y*21.-tick*36.);
	float fading=(1.-smoothstep(.05,1.,UV.y))*smoothstep(.0,.09,UV.y);
	ALBEDO=mix(glow.rgb,vec3(.83,.97,1.),glint)*1.32;
	ALPHA=clamp(pulse*fading*(soft+.28*glint)*(.26+surge*.69),.0,.97);
}
