shader_type spatial;
render_mode cull_disabled,diffuse_burley;
#include "res://shaders/weather_common.gdshaderinc"
global uniform float wind_time;
global uniform float wind_strength;
global uniform vec2 wind_dir;
uniform sampler2D texture_map : source_color, filter_linear_mipmap, repeat_enable;
uniform bool fronds=false;
uniform bool lamp=false;
varying vec3 place;
varying vec3 paint;
varying float green;
varying vec3 relative;
// The near-plane cut only affects the main lens. Leave the canopy in the shadow atlas.
varying flat float through_crown;

void vertex(){
	through_crown=fronds && distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz)<.01 ? 1. : 0.;
	paint=COLOR.rgb;
	vec3 base=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	relative=VERTEX;
	green=smoothstep(.01,.12,paint.g-paint.r);
	float t=wind_time+dot(base.xz,vec2(.349,.211));
	float breeze=sin(t)*.105+cos(t*2.61+base.z*1.16)*.042;
	float weight=smoothstep(1.37,3.84,VERTEX.y)+green*.431;
	vec3 tilt=vec3(wind_dir.x,breeze*.921,wind_dir.y);
	if(fronds){
		VERTEX+=inverse(mat3(MODEL_MATRIX))*tilt*breeze*weight*clamp(wind_strength+.442,.428,1.9);
		VERTEX.y+=green*sin(t*3.123+VERTEX.x*1.19)*(.019+.052*weight);
	}
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment(){
	// Blend the closest fronds away before the camera crosses the blade.
	// Screen-space stippling preserves opaque depth and the shape of distant leaves.
	if (through_crown>.5 && relative.y>1.18 && VERTEX.z>-3.5) {
		float visibility=smoothstep(1.41,3.5,-VERTEX.z);
		float sample_value=fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(.06711,.005837))));
		if(sample_value>=visibility) discard;
	}
	vec3 n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
	vec2 map=place.xz*.278+place.y*vec2(.063,.607);
	vec3 dirt=texture(texture_map,map).rgb;
	vec3 dyed=paint;
	float wet=1.-smoothstep(-.509,-.228,place.y+.063*sin(place.x*5.+place.z*1.66));
	float grain=.412+.667*dot(dirt,vec3(.548,1.54,.34));
	if(!fronds){
		dyed*=mix(vec3(.92,.91,.93),vec3(.82,.824,.77)*clamp(grain,.596,1.71),.685);
		dyed+=max(.0,n.y)*vec3(.051,.042,.022);
		dyed=mix(dyed,dyed*vec3(.282,.462,.527),wet);
	}else{
		dyed*=mix(.92,1.155,smoothstep(.09,3.62,relative.y));
		dyed*=1.-.244*(1.-smoothstep(.0,.373,relative.y));
	}
	ALBEDO=dyed;
	ROUGHNESS=mix(.839,.226,wet);
	SPECULAR=.174+wet*.42;
	if(green>.22) {
		if(!FRONT_FACING)NORMAL=-NORMAL;
		BACKLIGHT=ALBEDO*green*.459;
	}
	if(lamp && relative.y>1.926 && relative.y<2.729 && paint.g>.49 && paint.r>.79){
		EMISSION=vec3(3.643,1.481,.376);
	}
	weather_surface(ALBEDO,ROUGHNESS,1.,weather_at(place),1.);
}
