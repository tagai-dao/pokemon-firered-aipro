shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform sampler2D swells : repeat_enable, filter_linear_mipmap;
uniform float dark=0.;
varying vec3 spot;
void vertex(){
	spot=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float undulation=.051*sin(spot.z*.652-TIME*.965)+.032*cos(.586*spot.x+.603*spot.z+TIME*.62);
	VERTEX.y+=undulation;
	spot.y+=undulation;
}
void fragment(){
	vec2 p=spot.xz;
	vec3 ray=normalize(CAMERA_POSITION_WORLD-spot);
	float gap=length(CAMERA_POSITION_WORLD-spot);
	vec3 grains=texture(swells,p*vec2(.021,.036)+TIME*vec2(.003,-.011)).rgb;
	vec3 shiver=texture(swells,p*vec2(.032,.052)-TIME*vec2(.003,.016)).rgb;
	float current=(grains.r+shiver.g)*.5;
	vec3 c=mix(vec3(.039,.347,.583),vec3(.014,.118,.265),dark);
	c*=.89+current*.43+(.15+spot.y)*.11;
	float fleck=smoothstep(.635,.83,current);
	c+=vec3(.442,.834,.962)*(.07+fleck*.35)*(1.-.37*dark);
	c=mix(c,mix(vec3(.283,.614,.855),vec3(.019,.068,.137),dark),smoothstep(6.,96.,gap)*.84);
	ALBEDO=OUTPUT_IS_SRGB?pow(c,vec3(.515)):c;
}
