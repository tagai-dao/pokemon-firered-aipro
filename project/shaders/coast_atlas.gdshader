shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform bool relief=false;
uniform bool lamps=false;
uniform bool gilded=false;
uniform bool foliage=false;
uniform sampler2D waves : repeat_enable, filter_linear_mipmap;
uniform float night=0.;
uniform float twilight=0.;
uniform float phase=0.;
varying vec3 paint;
varying vec3 pos;
void vertex() {
	paint=COLOR.rgb;
	pos=VERTEX;
	if(relief){
		// The original sea bed remains available to the fragment shader.
		// Use it for colour, a wet edge and animated contours.
		VERTEX.y=max(.0,VERTEX.y);
	}
}
float grain(vec2 xy){
	return fract(52.982*fract(dot(floor(xy),vec2(.06711,.005837))));
}
void fragment(){
	vec3 p=paint;
	float finish=.712;
	float metal=.012;
	float spec=.207;
	vec3 glow=vec3(.0);
	float paper=grain((pos.xz+pos.yy*.371)*267.);
	if(relief){
		vec2 at=pos.xz;
		if(pos.y<=.036) {
			vec3 wave=texture(waves,at*.323+vec2(.071*phase,.018*phase)).rgb;
			vec3 breeze=texture(waves,at.yx*.715+vec2(-.048*phase,.029*phase)).rgb;
			float t=wave.r*.49+breeze.g*.51;
			float shoal=1.-smoothstep(-.146,-.009,pos.y);
			vec3 turquoise=mix(vec3(.047,.605,.594),vec3(.014,.204,.322),shoal);
			turquoise=mix(turquoise,vec3(.034,.123,.231),night*.782);
			float bank=abs(pos.y+.027+t*.027);
			float brine=1.-smoothstep(.0,.023,bank);
			float contour=1.-smoothstep(.005,.018,abs(pos.y+.077+.013*cos(phase*1.73+at.y*13.)+.023*t));
			float glitter=smoothstep(.618,.744,t)*.63;
			vec3 ocean=turquoise*(.73+t*.622)+vec3(.83,1.,.924)*(.415*brine+.22*contour+glitter);
			ocean=mix(ocean,vec3(.936,.725,.367),smoothstep(-.011,.019,pos.y));
			p=mix(ocean,p,smoothstep(.016,.036,pos.y));
			finish=.397;
			glow=ocean*(.22+.25*night);
			NORMAL=mix((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,NORMAL,smoothstep(-.016,.033,pos.y));
		}else{
			float h=pos.y;
			float ink=1.-smoothstep(.004,.08,abs(fract((h+tanh(.011*at.x)*.18)*19.)-.5));
			p*=.919+paper*.119-smoothstep(.19,.271,h)*ink*.081;
		}
	}else if(lamps){
		glow=mix(p,vec3(1.,.413,.071),.383)*(.21+night*2.66+twilight*1.046);
	}else if(gilded){
		finish=.338;
		spec=.36;
		metal=.227;
		glow=p*.12;
	}else if(foliage){
		glow=p*.092;
	}else{
		p*=.948+.096*paper;
	}
	ALBEDO=OUTPUT_IS_SRGB?pow(p,vec3(.512)):p;
	EMISSION=OUTPUT_IS_SRGB?pow(glow,vec3(.728)):glow;
	ROUGHNESS=finish;
	SPECULAR=spec;
	METALLIC=metal;
}
