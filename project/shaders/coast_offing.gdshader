shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,shadows_disabled;
global uniform float wind_time;
uniform float dusk=0.;
uniform float night=0.;
uniform float cloud_cover=0.;
uniform vec3 to_sun=vec3(.4,.7,.47);
uniform vec3 air : source_color=vec3(.58,.82,.95);
uniform bool rigged=false;
varying vec3 n;
varying float elevation;
varying float distance_m;
void vertex(){
	vec3 anchor=MODEL_MATRIX[3].xyz;
	float time=wind_time*.96+anchor.x*.117+anchor.z*1.917;
	if (rigged) {
		float roll=sin(time*1.066)*.034+.014*cos(time*2.375);
		float c=cos(roll);
		float s=sin(roll);
		VERTEX.yz=mat2(vec2(c,s),vec2(-s,c))*VERTEX.yz;
		VERTEX.y+=.099*sin(time*1.49);
		VERTEX.x+=4.486*sin(time*.074);
	}
	n=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
	elevation=VERTEX.y;
	distance_m=distance(CAMERA_POSITION_WORLD.xz,anchor.xz);
}
void fragment(){
	float sun=clamp(.48+.52*dot(normalize(n),to_sun),0.,1.);
	float haze=.071+.351*smoothstep(47.,171.,distance_m);
	vec3 wash=mix(vec3(.166,.436,.489),air,.186);
	vec3 shade=mix(COLOR.rgb*(.676+.508*sun),wash,haze);
	shade=mix(shade,vec3(.148,.105,.196)+COLOR.rgb*.463+vec3(.174,.084,.027)*sun,dusk);
	shade=mix(shade,vec3(.005,.015,.039)+(.056+.166*sun)*COLOR.rgb+vec3(.01,.026,.043)*haze,night);
	shade=mix(shade,vec3(.117,.152,.176)*(.95-.764*night),cloud_cover*.361);
	if (COLOR.r>.915 && COLOR.g>.368 && COLOR.b<.23) {
		shade+=vec3(1.87,.638,.135)*(.063+.763*night+.53*dusk)*(1.-.465*haze);
	}
	if(!rigged)shade+=vec3(.108,.173,.165)*(1.-smoothstep(-.02,.246,elevation))*(1.-night*.873);
	ALBEDO=shade;
}
