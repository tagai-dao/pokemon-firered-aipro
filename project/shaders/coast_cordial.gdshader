shader_type spatial;
render_mode diffuse_burley,cull_disabled,specular_schlick_ggx;
uniform vec4 fruit : source_color = vec4(1.,.527,.03,1.);
uniform vec4 light_flesh : source_color = vec4(1.,.919,.572,1.);
uniform bool is_jet=false;
uniform float pressure=0.;
uniform float level=0.;
uniform float travel=0.;
varying vec3 pos;

vec2 seeds(vec2 cell) {
	vec3 f=fract(cell.xyx*vec3(.138871,.086953,.11717));
	f+=dot(f,f.yzx+17.29);
	return fract((f.xx+f.yz)*f.zy);
}
void vertex(){
	if(is_jet){
		pos=VERTEX;
		float v=.5-VERTEX.y;
		float wave=.896+.119*sin(15.4*v-TIME*33.)+.081*cos(v*23.-TIME*39.);
		VERTEX.xz*=wave;
		VERTEX.xz+=vec2(.0015*sin(TIME*24.-v*6.),.0021*cos(TIME*21.-v*6.))*v;
	}else{
		pos=VERTEX-vec3(-.11,1.072,.089);
		float radius=length(pos.xz);
		float top=smoothstep(.118,.146,pos.y);
		float current=.00179*sin(radius*288.3-TIME*21.)*pressure;
		current+=.016*sin(travel*6.283)*pos.x+.001125*sin(pos.z*69.+TIME*5.323)*travel;
		VERTEX.y+=top*current;
	}
}
void fragment(){
	vec3 body=fruit.rgb;
	vec3 milk=light_flesh.rgb;
	float rim=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.1);
	float height=smoothstep(.003,.147,pos.y);
	float glaze=height*height;
	float sparkle=.0;
	if(is_jet){
		glaze=.48+.34*sin(pos.y*37.+TIME*31.)+.12*sin(pos.y*73.+TIME*58.);
		sparkle=.18;
	}else{
		float radial=length(pos.xz);
		vec2 spread=vec2(atan(pos.z,pos.x)*.073,pos.y);
		if(pos.y>.1448 && radial<.075)spread=pos.xz;
		// Fibres suspended in the fruit, finer effervescence in the top third.
		vec2 p=(spread+vec2(0.,-TIME*(.005+.012*pressure)))*vec2(95.,90.);
		vec2 cell=seeds(floor(p));
		float dist=length(fract(p)-(.25+.5*cell));
		float pulp=(1.-smoothstep(.039,.104,dist))*smoothstep(.36,.82,cell.x);
		body=mix(body,milk,.246*pulp);
		float band=sin(pos.y*40.6+pos.x*17.8+3.14*level+sin(pos.z*93.)*.316);
		body*=.744+.261*height+.116*band;
		glaze*=.822+.073*cos(pos.y*11.-pos.x*15.);
		sparkle=.052*smoothstep(.12,.151,pos.y);
	}
	vec3 skin=mix(body,milk,clamp(.057+.671*glaze+rim*.34,.0,.966));
	ALBEDO=skin;
	ROUGHNESS=.248;
	SPECULAR=.37;
	EMISSION=skin*(.117+.079*glaze)+milk*(.048*rim+sparkle);
}
