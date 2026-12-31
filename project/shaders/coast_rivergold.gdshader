shader_type spatial;
// The lamp's reflected ray intersects the water at a different distance
// for every camera height. Small waves break up the projected reflection.
render_mode unshaded, blend_add, fog_disabled, cull_disabled, depth_draw_never;
global uniform float wind_time;
uniform float evening = 0.;
varying vec3 world;
varying vec3 anchor;
varying float height;
varying float offset;
void vertex(){
	anchor=MODEL_MATRIX[3].xyz;
	height=length(MODEL_MATRIX[1].xyz);
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	offset=dot(anchor.xz,vec2(.39,.57));
}
void fragment(){
	vec2 aim=CAMERA_POSITION_WORLD.xz-anchor.xz;
	vec2 ray=aim/max(.01,length(aim));
	float altitude=max(CAMERA_POSITION_WORLD.y-anchor.y,.12);
	vec2 diff=world.xz-anchor.xz;
	float radial=length(diff);
	float longitudinal=dot(diff,ray);
	float lateral=dot(diff,vec2(-ray.y,ray.x));
	float center=length(aim)*height/(height+altitude);
	float time=wind_time+offset;
	float bands=longitudinal*14.1+time*2.24+.622*sin(lateral*4.7+time);
	float crossing=sin(3.4*world.z-1.41*world.x+time*1.74);
	float facet=sin(bands+.921*crossing+.367*sin(bands*1.97-.65*wind_time));
	float wave=1.-smoothstep(.18,.974,abs(facet));
	float phase=sin(time*1.78+longitudinal*4.2);
	float spread=.312+min(.764,longitudinal*.113)+.112*phase;
	float fan=1.-smoothstep(.03,max(.16,spread),abs(lateral+.241*crossing+.126*phase));
	float streak=smoothstep(.9,1.84,longitudinal)*(1.-smoothstep(2.,19.,radial));
	streak*=.41+.74*(1.-smoothstep(.3,min(10.9,2.78+.52*center),abs(longitudinal-center)));
	float path=fan*streak*(.055+wave*(.39+.22*crossing));
	float pool=(1.-smoothstep(.26,3.49,radial))*(.13+.062*phase);
	float mask=1.-smoothstep(16.7,19.1,radial);
	ALBEDO=mix(vec3(.947,.364,.056),vec3(1.,.751,.326),wave*.77);
	ALPHA=clamp((path+pool)*mask*evening,0.,.8);
}
