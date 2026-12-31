shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float night=0.;
varying vec3 dye;
void vertex(){
	vec4 seed=INSTANCE_CUSTOM;
	float t=TIME+seed.g*47.;
	float tilt=t*mix(1.2,3.1,seed.b);
	float c=cos(tilt);
	float s=sin(tilt);
	VERTEX.yz=mat2(vec2(c,-s),vec2(s,c))*VERTEX.yz;
	vec3 swing=vec3(.65*cos(t*.66)+.34*sin(t*1.339),0.,.38*sin(t*.752));
	float rise=fract(seed.r-t*mix(.056,.102,seed.b));
	vec3 walk=vec3(.21*cos(t*1.224),.31*sin(t*1.612)+.289+seed.r*1.45,.263*sin(t*.987));
	vec3 offset=swing+mix(vec3(0.,rise*6.-.59,0.),walk,night);
	float distance_to_eye=length((MODELVIEW_MATRIX*vec4(offset,1.)).xyz);
	VERTEX=offset+VERTEX*smoothstep(.613,1.733,distance_to_eye)*mix(1.,.774,night);
	dye=mix(mix(vec3(.928,.22,.21),vec3(1.44,.854,.69),seed.a),
		vec3(1.56,1.27,.32)*(.934+.549*cos(t*1.83)),night);
}
void fragment(){
	ALBEDO=OUTPUT_IS_SRGB?pow(dye,vec3(.535)):dye;
}
