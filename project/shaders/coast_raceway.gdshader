shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D trail: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 road;
varying vec3 world;
void vertex() {
	road=UV;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
float random_key(vec2 p) {
	vec3 k=fract(p.xyx*vec3(.163,.146,.112));
	k+=dot(k,k.yzx+31.177);
	return fract((k.x+k.z)*k.y);
}
float mottled(vec2 p){
	vec2 cell=floor(p);
	vec2 t=fract(p);
	t=t*t*(3.-2.*t);
	return mix(mix(random_key(cell),random_key(cell+vec2(1.,0.)),t.x),mix(random_key(cell+vec2(0.,1.)),random_key(cell+vec2(1.)),t.x),t.y);
}
void fragment(){
	float d=abs(road.x);
	vec2 pt=world.xz;
	float specks=mottled(pt*3.88);
	float patches=mottled(pt*.408);
	float banks=mottled(pt*.098);
	float boundary=d+.322*(specks-.5)+.633*(patches-.5);
	float grass=smoothstep(4.37,4.96,boundary);
	vec3 ground=texture(trail,pt*.126).rgb;
	vec3 clay=mix(vec3(.44,.259,.153),vec3(.88,.635,.34),patches*.38+banks*.46+.11);
	clay=mix(clay,ground,OUTPUT_IS_SRGB?.16:.42);
	clay*=1.-.092*(1.-smoothstep(.05,.573,abs(d-2.27)));
	float crossing=smoothstep(.0,.17,road.y-339.)*(1.-smoothstep(396.,396.31,road.y));
	float gap=1.-smoothstep(.0,.079+fwidth(road.y),fract(road.y*2.6));
	vec3 board=mix(vec3(.485,.263,.086),vec3(.718,.449,.223),random_key(vec2(floor(road.y*2.6),2.)));
	board*=.86+.26*mottled(vec2(pt.x,pt.y*26.));
	clay=mix(clay,mix(board,vec3(.133,.087,.059),gap*.768),crossing);
	float center=smoothstep(.71,.88,specks)*smoothstep(.13,.57,patches);
	vec3 meadow=mix(vec3(.076,.303,.041),vec3(.51,.779,.123),patches*.35+banks*.65);
	meadow*=.89+.24*specks;
	meadow+=vec3(.06,.161,.021)*smoothstep(4.41,6.23,d);
	meadow=mix(meadow,vec3(.979,.749,.252),center*.73);
	vec3 color=mix(clay,meadow,grass);
	color=mix(vec3(.342,.354,.301)*(.52+patches*.48),color,smoothstep(.019,.242,road.y < 400. ? world.y*.35:abs(road.x)*.06));
	ALBEDO=OUTPUT_IS_SRGB?pow(color,vec3(.53)):color;
	ROUGHNESS=.88;
}
