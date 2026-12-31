shader_type spatial;
render_mode blend_mix,cull_disabled,depth_draw_never,specular_disabled,diffuse_lambert;
global uniform float wind_time;
varying vec3 pos;
varying float salt;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	salt=fract(dot(MODEL_MATRIX[3].xz,vec2(.196,-.138)));
}
void fragment(){
	vec2 q=UV-.5;
	float angle=atan(q.y,q.x)+salt*6.283;
	float t=wind_time*1.91+salt*5.;
	float chop=sin(7.*angle+t)*.014+.033*cos(4.*angle-t*.5)+.013*sin(angle*13.-t);
	float r=length(q)+chop;
	float roll=.285+.054*sin(t+2.*angle);
	float fringe=.5+.5*sin(angle*19.+t*.65+3.*sin(6.*angle));
	float foam=(1.-smoothstep(.011,.043+fringe*.027,abs(r-roll)))*(.72+.28*cos(5.*angle-t));
	float crest=(1.-smoothstep(.002,.018,abs(r-roll-.077)))*fringe;
	float shelf=1.-smoothstep(.175,.492,r);
	float alive=1.-smoothstep(39.,89.,distance(CAMERA_POSITION_WORLD,pos));
	ALBEDO=mix(vec3(.021,.507,.552),vec3(.863,.986,.921),min(1.,foam+.82*crest));
	ROUGHNESS=.98;
	EMISSION=ALBEDO*.111;
	ALPHA=(shelf*.433+foam*.582+crest*.348)*(.34+alive*.653);
}
