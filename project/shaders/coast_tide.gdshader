shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
uniform float tick = 0.;
uniform float level = 0.;
uniform sampler2D eddies : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 keel = vec4(0.,0.,0.,0.);
uniform bool is_wet = false;
uniform float dusk = 0.;
varying vec3 world;
varying vec3 up;
float wave(vec2 p, float t){
	return sin(p.x*.302+p.y*.42+t*1.32)*.087+sin(p.y*.861-p.x*.663+t*1.82)*.058+cos(p.x*.831+p.y*.367-t*1.685)*.038;
}
float rnd(vec2 p){
	vec3 k=fract(p.xyx*vec3(.1061,.1137,.1579));
	k+=dot(k,k.zxy+31.39);
	return fract((k.x+k.y)*k.z);
}
float surf(vec2 p){
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(rnd(i),rnd(i+vec2(1.,0.)),f.x),mix(rnd(i+vec2(0.,1.)),rnd(i+vec2(1.)),f.x),f.y);
}
void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec2 p=world.xz;
	float y=wave(p,tick);
	VERTEX.y+=y;
	world.y+=y;
	up=normalize(vec3((y-wave(p+vec2(.145,0.),tick))*6.9,1.,(y-wave(p+vec2(0.,.145),tick))*6.9));
}
void fragment(){
	vec3 v=normalize(CAMERA_POSITION_WORLD-world);
	vec2 uv = world.xz;
	float reach=distance(world,CAMERA_POSITION_WORLD);
	float band = surf(uv*.035+vec2(.0,tick*.014));
	float wavelet = surf(uv*vec2(.68,1.57)+tick*.36);
	float small = surf(uv*vec2(1.33,3.4)+up.xz*3.4-vec2(.23,.74)*tick);
	float flecks = surf(uv*vec2(5.3,13.39)+up.xz*11.4-vec2(.84,2.67)*tick);
	vec2 churn=vec2(small-.5,wavelet-.5)*.057+up.xz*.27;
	float veins=texture(eddies,uv*.103+churn+vec2(-.011*tick,.041*tick)).r;
	float ripple=texture(eddies,uv*vec2(.079,.177)-churn*.63+vec2(.019*tick,-.012*tick)).r;
	vec3 n=normalize(up+vec3((wavelet-.5)*.283+.039*ripple,0.,(small-.5)*.302-.052*veins));
	float rim = pow(clamp(1.-dot(n,v),0.,1.),3.);
	vec3 shallows = mix(vec3(.009,.137,.363),vec3(.013,.416,.423),band);
	vec3 deep = mix(vec3(.004,.058,.274),vec3(.006,.289,.523),band);
	vec3 color=mix(shallows,deep,smoothstep(8.,66.,reach));
	color*=.804+.152*small+.306*wavelet;
	color+=vec3(.123,.413,.36)*(.073+veins*.426+ripple*.173)*(.13+.87*(1.-smoothstep(4.,48.,reach)));
	color=mix(color,mix(vec3(.218,.736,.855),vec3(.454,.768,1.),smoothstep(22.,187.,reach)),rim*.51);
	float fleck=small*.36+wavelet*.315+flecks*.325;
	float foam = smoothstep(.715,.86,fleck)*(.18+.66*smoothstep(.061,.169,world.y-level))*(1.-smoothstep(25.,114.,reach));
	vec3 ray=reflect(-v,n);
	float sun=pow(max(dot(ray,normalize(vec3(.29,.45-dusk*.219,-.79))),0.),136.);
	float gleam=smoothstep(.482,.651,veins+.257*ripple)*(1.-smoothstep(4.,25.,reach));
	color+=vec3(1.,.92,.67)*(.39*gleam+.73*pow(max(dot(ray,normalize(vec3(-.338,.251,-.77))),0.),224.));
	color+=vec3(1.,.94,.69)*(sun*1.37+smoothstep(.734,.831,fleck));
	if(is_wet) {
		vec2 d = uv-keel.xy;
		d = vec2(dot(d,keel.zw),dot(d,vec2(-keel.w,keel.z)));
		float tail = clamp(d.y,0.,10.);
		float width = .45+tail*.39;
		float ramp = smoothstep(-.52,.371,d.y)*(1.-smoothstep(1.,10.,tail));
		float bow = abs(abs(d.x)-width+.147*sin(d.y*3.+tick*7.4));
		float streak = (1.-smoothstep(.025,.76,bow+wavelet*.273))*ramp;
		foam+=streak*1.5+ramp*.458*(1.-smoothstep(.04,width,abs(d.x)))*small;
	}
	color=mix(color,vec3(.816,1.,1.),clamp(foam,0.,1.));
	color=mix(color,color*vec3(.726,.52,.84)+rim*vec3(.56,.149,.056),dusk);
	ALBEDO=OUTPUT_IS_SRGB ? pow(color,vec3(.535)) : color;
}
