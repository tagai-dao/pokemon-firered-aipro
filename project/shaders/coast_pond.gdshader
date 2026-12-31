shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled,blend_mix;
uniform sampler2D waves : repeat_enable, filter_linear_mipmap;
uniform float night=0.;
uniform float dusk=0.;
varying vec3 at;
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	VERTEX.y+=.008*cos(at.x*5.+TIME*1.52)+.006*sin(at.z*3.74-TIME*.92);
}
void fragment(){
	vec2 p=at.xz;
	vec3 ripple=texture(waves,p*.084+vec2(TIME*.011,0.)).rgb;
	vec3 breeze=texture(waves,p.yx*.071-vec2(TIME*.008,TIME*.0043)).rgb;
	float reflection=pow(1.-clamp(abs(dot(VIEW,NORMAL)),.0,1.),2.6);
	float distance_to_rim=length(p);
	float near_bank=exp(-9.*abs(distance_to_rim-3.08));
	float small=.4*ripple.r+.6*breeze.g;
	float shine=smoothstep(.589,.742,small)*.644;
	vec3 bottom=mix(vec3(.038,.357,.361),vec3(.029,.116,.176),night);
	vec3 sky=mix(vec3(.388,.837,.955),vec3(.048,.212,.352),night);
	sky=mix(sky,vec3(.826,.431,.262),dusk*.657);
	vec3 fleck=mix(vec3(.83,.94,.876),vec3(.489,.756,.984),night);
	vec3 sea=mix(bottom,sky,min(1.,reflection*.821+small*.439))*(.43+small);
	sea+=fleck*shine*(.4+reflection*.538)+vec3(.126,.699,.653)*near_bank*.431;
	// Short warm trails across the surface below the arcade and bridge.
	float glow=exp(-.71*abs(p.x-5.25))*(.44+.46*cos((p.y+1.16)*2.735+small*1.441));
	glow+=exp(-1.362*abs(p.y+3.29)-1.729*abs(abs(p.x)-1.373));
	sea+=vec3(.95,.384,.037)*glow*small*night*1.517;
	ALBEDO=OUTPUT_IS_SRGB?pow(sea,vec3(.49)):sea;
	ALPHA=mix(.518+.393*reflection,.998,smoothstep(4.723,5.674,distance_to_rim));
}
