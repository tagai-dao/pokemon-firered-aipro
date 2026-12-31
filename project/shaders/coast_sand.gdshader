shader_type spatial;
render_mode cull_disabled,diffuse_burley;
#include "res://shaders/weather_common.gdshaderinc"

uniform vec4 region;
uniform float dry_height=0.;
uniform float softness=0.;
uniform vec4 feather=vec4(0.);
varying vec3 place;

float shells(vec2 p) {
	p=fract(p*vec2(131.1117,510.673));
	p+=dot(p,p+73.5101);
	return fract(p.x*p.y);
}
float grit(vec2 p){
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	vec2 id=floor(p);
	return mix(mix(shells(id),shells(id+vec2(1,0)),f.x),
		mix(shells(id+vec2(0,1)),shells(id+vec2(1)),f.x),f.y);
}
void vertex(){place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 p=place.xz;
	vec2 dist=abs(p-region.xy)-region.zw;
	float wind=grit(p*.931);
	float field=grit(p*2.784+wind);
	if(softness>.0){
		vec2 edge=region.zw-abs(p-region.xy);
		vec2 sides=vec2(p.x>region.x?feather.y:feather.x,p.y>region.y?feather.w:feather.z);
		vec2 pad=mix(vec2(93.),edge,sides);
		if(min(pad.x,pad.y)<softness*(.06+.697*wind+.201*field))discard;
	}
	float shore=smoothstep(-.543,.339,max(dist.x,dist.y)+.49*wind-.21);
	float wet=1.-smoothstep(-.372,-.019,place.y-dry_height+.054*(field-.5));
	float close=1.-smoothstep(3.58,13.95,length(VERTEX));
	float ripple=dot(p,vec2(12.5,21.649))+2.161*wind+.883*field+sin(.44*p.x);
	float a=.5+.5*cos(ripple);
	float dust=grit(p*61.)-.5;
	float dots=smoothstep(.832,.932,grit(p*vec2(17.,22.)));
	vec3 sand=mix(vec3(.701,.433,.206),vec3(1.,.846,.586),clamp(.232+.582*wind+.245*field,.0,1.));
	sand*=1.+.122*dust*close-(.226*dots+.058*(a-.3))*close;
	sand=mix(sand,sand*vec3(.743,.673,.615),shore*.683);
	sand=mix(sand,sand*vec3(.484,.57,.718),wet);
	float foam=smoothstep(.0,.071,place.y-dry_height+.553+.043*wind)*(
		1.-smoothstep(.0,.076,abs(place.y-dry_height+.412+.033*sin(TIME*2.+p.x)+.079*field)));
	sand=mix(sand,vec3(.826,.96,.918),foam*(.629+.264*wind));
	ALBEDO=sand;
	NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(.028*sin(ripple),0.,.046*sin(ripple)+dust*.081)*close);
	ROUGHNESS=mix(.93,.227,wet);
	SPECULAR=mix(.092,.38,wet);
	weather_surface(ALBEDO,ROUGHNESS,1.,weather_at(place),1.);
}
