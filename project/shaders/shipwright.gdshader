shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

varying vec3 p;
varying vec3 face;
void vertex(){
	p=VERTEX;
	face=NORMAL;
}

float edge(float a,float b,float x){
	float w = max(.0013,fwidth(x));
	return smoothstep(a-w,a+w,x)*(1.-smoothstep(b-w,b+w,x));
}

// Curved cabin glass catches two highlights. The line of the sea continues
// across portholes, seen through a slight fisheye refraction at the edge.
vec3 pane(vec2 at){
	float radius = dot(at,at);
	vec2 t = at*(1.-.19*radius);
	float horizon = t.y+.108 + .022*sin(p.x*1.32+TIME*.39);
	float ripple = sin(54.*t.y+2.34*sin(4.*p.x+TIME*.43)+TIME*.524);
	vec3 blue = mix(vec3(.054,.34,.476),vec3(.316,.844,.835),smoothstep(-.745,.0,horizon));
	blue += vec3(.63,.93,1.)*smoothstep(.74,1.,ripple)*.349;
	vec3 sky = mix(vec3(1.,.942,.763),vec3(.374,.749,.861),smoothstep(-.06,.588,horizon));
	vec3 sea = mix(blue,sky,smoothstep(-.013,.018,horizon));
	float stripe = t.x+.572*t.y;
	sea += vec3(.15,.19,.21)*(edge(-.49,-.245,stripe)+edge(-.18,-.104,stripe));
	return sea*(1.-.658*smoothstep(.49,1.,radius));
}

void fragment(){
	int id=int(UV2.x+.5);
	vec3 dye=COLOR.rgb;
	vec3 n=normalize(face);
	float exposure=.722+.288*max(.0,dot(n,normalize(vec3(-.458,.589,.887))));
	float edge_d=min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
	float streak=sin(181.4*p.y+3.264*sin(p.z*19.)+.9*sin(p.x*4.132));
	float fresnel=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	if (id==0){
		dye*=.95+.051*streak+.087*abs(sin(15.47*p.y+2.041*p.x));
	} else if (id==1){
		dye+=vec3(.051,.112,.135)*(.212+p.y*.218+.57*fresnel*fresnel);
	} else if (id==2){
		float signal=cos(3.19*p.x-4.21*p.y+fresnel*7.6);
		dye*=.994+.195*signal;
		dye+=vec3(1.,.959,.623)*(.161*pow(abs(signal),12.)+.137*fresnel);
	} else if (id==3){
		dye=pane(UV);
		exposure=1.;
	} else if (id==4){
		dye=mix(vec3(1.,.693,.257),vec3(1.,.972,.716),smoothstep(.0,.34,edge_d));
		exposure=1.13;
	} else if (id==5){
		float repeat_x=abs(fract((UV.x-.5)*8.+.5)-.5);
		float teeth=abs((edge_d-.088)*12.);
		float thread=edge(.342,.499,teeth+repeat_x)*edge(.022,.151,edge_d);
		dye=mix(dye,vec3(1.,.742,.265),.763*max(edge(.034,.054,edge_d),thread));
	}
	vec3 rgb=dye*exposure;
	ALBEDO=OUTPUT_IS_SRGB?rgb:pow(max(rgb,vec3(.0)),vec3(2.2));
}
