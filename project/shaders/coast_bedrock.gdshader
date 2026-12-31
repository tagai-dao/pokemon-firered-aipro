shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;
#include "res://shaders/weather_common.gdshaderinc"

// Cliff faces and their free-standing caps share rock scale, grain and weather.
uniform sampler2D strata : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool volcano=false;
uniform bool freestanding=false;
uniform bool ledge=false;
uniform vec3 mineral : source_color=vec3(.78,.70,.61);
varying vec3 location;
varying vec3 facing;
varying float above;
varying vec3 paint;

void vertex(){
	location=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	facing=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	paint=COLOR.rgb;
	above=freestanding?clamp(VERTEX.y,0.,1.):(ledge?1.:COLOR.r);
}

void fragment(){
	vec3 n=normalize(facing);
	vec3 normal_weight=abs(n);
	normal_weight*=normal_weight;
	normal_weight*=normal_weight;
	normal_weight/=max(.0001,dot(normal_weight,vec3(1.)));
	vec3 p=location;
	p.y+=.19*sin(p.x*1.01+p.z*.83)+.391*sin(p.x*.32-p.z*.26);
	p.x+=.24*cos(.63*p.z+p.y*1.37);
	p.z+=.17*sin(1.12*p.x+.63*p.y);
	float size=freestanding?.339:.151;
	// Alternating bedding planes follow the district, including around corners.
	vec3 v=p*size;
	vec3 face=texture(strata,v.zy*vec2(1.,-1.15)).rgb*normal_weight.x
		+texture(strata,v.xz).rgb*normal_weight.y
		+texture(strata,v.xy*vec2(1.,-1.15)).rgb*normal_weight.z;
	vec3 detail=texture(strata,vec2((p.x-p.z)*.352,p.y*.653+.078*(p.x+p.z))).rgb;
	vec3 pigment=mix(mineral,paint,float(freestanding));
	float brightness=clamp(.215+1.919*face.r+.514*detail.r,.285,1.29);
	vec3 stone=pigment*(vec3(brightness)+.32*(face-vec3(face.r)));
	float shelter=.635+.365*smoothstep(.015,.54,above);
	stone*=shelter*(.928+.13*n.y);
	float damp=1.-smoothstep(.32,.796,location.y+detail.g*.34);
	stone*=mix(vec3(1.),vec3(.688,.822,.786),damp);
	float colonised=face.g*1.23-face.r;
	float moss=smoothstep(.043,.127,colonised + .039*detail.g + n.y*.042);
	stone=mix(stone,vec3(.096,.203,.058)*(.565+detail.g*2.15),moss*(volcano?.23:.65));
	ALBEDO=OUTPUT_IS_SRGB?pow(max(vec3(.0),stone),vec3(.5)):stone;
	ROUGHNESS=.938-damp*.207;
	vec4 forecast=weather_at(location);
	weather_surface(ALBEDO,ROUGHNESS,smoothstep(.50,.91,n.y),forecast,1.);
}
