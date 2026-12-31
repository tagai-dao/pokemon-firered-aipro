shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, fog_disabled;
uniform int mineral = 0;
varying vec3 point;
varying float inside;
void vertex(){
	point = VERTEX;
	vec3 side = (MODEL_MATRIX*vec4(UV2.x,0.,UV2.y,0.)).xyz;
	inside = dot(CAMERA_POSITION_WORLD-(MODEL_MATRIX*vec4(VERTEX,1.)).xyz,side);
}

float random_at(vec2 p) {
	vec3 k=fract(vec3(p.xyx)*vec3(.217,.131,.167));
	k+=dot(k,k.yzx+19.84);
	return fract((k.x+k.y)*k.z);
}
float splits(vec2 p){
	vec2 a=floor(p);
	vec2 k=fract(p);
	float n=random_at(a),m=random_at(a+1.);
	return mix(n,m,min(k.x,k.y))+(random_at(a+step(k.yx,k.xy))-n)*abs(k.x-k.y);
}

void fragment(){
	// On the near side a raised camera can be outside the wall; no part of
	// that side should ever appear between the lens and the party.
	if (inside<=.025) discard;
	vec2 q=vec2(dot(point.xz,abs(UV2.yx)),point.y);
	float shaft=splits(vec2((q.x-.31*q.y)*.131,q.y*.063));
	float wash=splits(q*vec2(.446,.201)+.681*shaft);
	float steppe=splits(q*vec2(1.471,.911)+wash);
	float mica=splits(q*vec2(3.91,5.61)+.68*steppe);
	float haze=(.7+.313*wash+.173*steppe+.144*mica);
	vec3 shade=vec3(.041,.069,.114);
	vec3 daylight=vec3(.153,.291,.381);
	vec3 gem=vec3(.466,.892,.927);
	if (mineral==1){
		shade=vec3(.041,.096,.195);
		daylight=vec3(.138,.482,.713);
		gem=vec3(.607,.958,1.);
	}else if (mineral==2){
		shade=vec3(.094,.041,.064);
		daylight=vec3(.342,.128,.104);
		gem=vec3(.996,.419,.171);
	}
	float wash_height=1.-smoothstep(6.,14.,q.y);
	float beam=smoothstep(.317,.926,shaft)*wash_height;
	float strength=.447+.658*beam+.16*wash;
	if (UV.x>.5) {
		float depth=UV.x<1.5?.639:(UV.x<2.5?.217:.363);
		strength=depth*(.367+.486*UV.y+.381*beam);
	}
	vec3 tint=mix(shade,daylight,clamp(strength*wash_height,0.,1.))*haze;
	float seam=1.-smoothstep(.015,.064,abs(fract(.793*q.y+.427*wash+.11*steppe)-.329));
	float glint=seam*smoothstep(.693,.934,steppe)*smoothstep(.22,.763,mica);
	tint+=gem*(glint*.404+.033*beam);
	tint*=mix(.462,1.,smoothstep(1.631,3.97,q.y));
	ALBEDO=OUTPUT_IS_SRGB?tint:pow(max(tint,vec3(0.)),vec3(2.2));
}
