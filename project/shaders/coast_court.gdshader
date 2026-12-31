shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform bool floorboards=false;
uniform bool flowers=false;
uniform bool silk=false;
uniform bool carp=false;
uniform bool lanterns=false;
uniform float night=0.;
varying vec3 tint;
varying vec3 q;
float n2(vec2 p) {
	vec2 f=fract(p);
	vec2 k=floor(p);
	f=f*f*(3.-2.*f);
	vec4 v=fract(sin(dot(k,vec2(43.1,118.7))+vec4(0.,43.1,118.7,161.8))*38411.5619);
	return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}
void vertex() {
	tint=COLOR.rgb;
	q=VERTEX;
	if(carp) {
		VERTEX.x+=.076*pow(smoothstep(-.04,.434,-q.z),1.36)*sin(TIME*6.513+q.z*7.32+MODEL_MATRIX[3].x*2.16);
	}
	if(flowers) {
		float s=sin(dot(q.xz,vec2(1.16,.691))+TIME*1.611);
		VERTEX.xz+=vec2(.056,.036)*smoothstep(.0,3.122,q.y)*s;
		VERTEX.y+=mix(.013,.031,smoothstep(0.,3.,q.y))*cos(TIME*1.863+q.z+s);
	}
}
void fragment() {
	// The orbit can pass through the near canopy as the camera follows a
	// return. Cut back only the pavilion in the perspective view. Keep the
	// directional shadow pass, the deck, the fish and the playable ball.
	float depth = -VERTEX.z;
	if (!floorboards && !silk && !carp && PROJECTION_MATRIX[3].w < .5 && depth < 3.04) {
		float coverage = smoothstep(2.32, 3.04, depth);
		float grain = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(.06711056, .00583715))));
		if (coverage <= grain) discard;
	}
	vec3 paint=tint;
	float exposure=.021;
	if(floorboards){
		vec2 uv=q.xz*vec2(4.,108.);
		float fibre=n2(uv+sin(q.zx*17.)*1.065);
		float broad=n2(uv*vec2(.512,.341));
		float fringe=smoothstep(1.39,3.18,length(q.xz));
		paint*=.894+.159*fibre+.091*broad-.132*fringe;
		paint*=mix(vec3(.737,.724,.733),vec3(.42,.556,.745),night);
		exposure=.029;
	}else if(silk){
		paint*=1.+.054*sin(287.*q.x)*sin(399.*q.z);
		exposure=.096+.059*night;
	}else if(lanterns){
		exposure=.151+night*1.926;
		paint=mix(paint,vec3(1.,.41,.079),night*.515);
	}else if(flowers){
		paint*=.813+.259*n2(q.zx*12.+q.yy*4.);
		exposure=.157-night*.104;
	}else{
		float patch=n2(q.xz*7.+q.yy*2.5);
		float wash=n2(vec2(32.*q.x+q.y,67.*q.z+q.y));
		paint*=.949+.078*patch+.064*wash;
	}
	ALBEDO=OUTPUT_IS_SRGB?pow(paint,vec3(.524)):paint;
	ROUGHNESS=floorboards?.629:(silk?.364:.79);
	SPECULAR=silk?.447:.208;
	EMISSION=ALBEDO*exposure;
}
