shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D ledge : source_color, repeat_enable, filter_linear_mipmap;
uniform float tick = 0.0;
varying vec3 world;
varying vec3 facing;
varying float level;

void vertex(){
	level=VERTEX.y;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	facing=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

vec3 slab(vec3 pt,vec3 blend){
	vec3 x=texture(ledge,pt.zy*vec2(.104,.126)).rgb;
	vec3 z=texture(ledge,pt.xy*vec2(.115,.126)).rgb;
	vec3 y=texture(ledge,pt.xz*.095).rgb;
	return x*blend.x + y*blend.y + z*blend.z;
}
void fragment(){
	vec3 weight=pow(abs(facing),vec3(4.));
	weight/=max(dot(weight,vec3(1.)),.001);
	vec3 point=vec3(world.x,-world.y,world.z);
	point.y+=sin(point.z*.42+point.x*.313)*.57+cos(point.x*.236+point.z*.127)*.86;
	vec3 stone=slab(point,weight);
	// Use a second, oblique projection to break up a regular pattern on cliffs.
	vec3 patches=texture(ledge,vec2(point.x*.029+point.z*.034,point.y*.04+point.x*.013-point.z*.012)).rgb;
	if(OUTPUT_IS_SRGB){
		stone=pow(stone,vec3(2.2));
		patches=pow(patches,vec3(2.2));
	}
	vec3 c=stone*mix(vec3(.77,.88,1.04),vec3(1.41,1.29,1.04),smoothstep(.053,.42,patches.g));
	float line=sin(world.x*.41-world.z*.217)*.029+.023*cos(world.z*.56+world.x*.091);
	float m=level+line+(stone.r-.245)*.375+.093*max(.0,facing.y);
	float cap=smoothstep(.891,.97,m);
	float grass=smoothstep(.951,1.062,m);
	vec3 moss=mix(vec3(.135,.282,.045),vec3(.49,.705,.126),grass);
	moss*=clamp(.432+.87*patches.g+.995*stone.g,.49,1.32);
	c=mix(c,moss,cap);
	float wet=1.-smoothstep(.18,1.41,world.y+sin(point.x+point.z)*.2);
	c=mix(c,c*vec3(.32,.76,.835),wet);
	float foam=1.-smoothstep(-.046,.297,world.y-.091*sin(tick*3.67+point.z*2.86+point.x));
	c=mix(c,vec3(.62,.92,.939),foam);
	ALBEDO=OUTPUT_IS_SRGB?pow(c,vec3(.494)):c;
	ROUGHNESS=.92-wet*.63;
}
