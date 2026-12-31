shader_type spatial;
render_mode diffuse_burley, cull_disabled;
#include "res://shaders/weather_common.gdshaderinc"
varying vec3 pigment;
varying vec3 location;
varying float growth;
void vertex(){
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	growth=smoothstep(.1,.84,VERTEX.y);
	float t=TIME*1.97+p.x*1.6+p.z*.714;
	float bend=sin(t)+.42*sin(2.53*t-.67*p.z);
	VERTEX.xz+=vec2(.014,.006)*bend*growth;
	location=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	pigment=COLOR.rgb*(.81+.23*growth);
	vec3 outward=normalize(VERTEX-vec3(0.,.263,.0)+vec3(.001,.0,.0));
	NORMAL=normalize(mix(NORMAL,outward,.44));
}
void fragment(){
	ALBEDO=OUTPUT_IS_SRGB?pow(pigment,vec3(.486)):pigment;
	ROUGHNESS=.691;
	SPECULAR=.19;
	EMISSION=ALBEDO*(.034+.106*growth);
	weather_surface(ALBEDO,ROUGHNESS,growth,weather_at(location),1.);
}
