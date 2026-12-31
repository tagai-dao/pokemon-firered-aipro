shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, shadows_disabled;
uniform float haze_strength = .34;
uniform vec3 air : source_color = vec3(.58,.82,.95);
uniform float night = 0.;
uniform float dusk = 0.;
uniform float cloud_cover = 0.;
uniform vec3 to_sun = vec3(.4,.7,.47);
varying vec3 norm;
varying vec3 local;

void vertex() {
	norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
	local = VERTEX;
}

float value(vec2 p) {
	vec2 k = floor(p);
	vec2 f = fract(p);
	f=f*f*(3.-2.*f);
	vec4 v=fract(sin(vec4(0.,1.,135.76,136.76)+dot(k,vec2(1.,135.76)))*18338.523);
	return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}
void fragment() {
	vec3 n=normalize(norm);
	float direct = clamp(.52+.51*dot(n,to_sun),0.,1.);
	vec2 coord = local.xz*.61+local.y*vec2(.48,.41);
	float forest = value(coord*.24)*.6 + value(coord*.78)*.26 + value(coord*1.9)*.14;
	float low = 1.-smoothstep(.17,.79,UV.y);
	float valley = 1. - smoothstep(.295,.942,UV.x);
	float veil = 1.-smoothstep(.02,.37,UV.y+.093*(forest-.5));
	float fog = min(.864, haze_strength+.114*low+.118*valley+.085*veil);
	vec3 pasture = COLOR.rgb * (.53+.46*direct + .27*forest);
	pasture += vec3(.044,.048,.005)*smoothstep(.5,.73,forest)*direct;
	pasture = mix(pasture,vec3(.086,.22,.31),cloud_cover*.36);
	vec3 shade = mix(pasture,air*.78,fog);
	shade = mix(shade,vec3(.386,.614,.679),.216*valley+.179*veil);
	shade = mix(shade,vec3(.145,.107,.202)*(.74+.41*direct)+air*.39*fog,dusk);
	vec3 silhouette = vec3(.003,.012,.027)*(.67+direct*.51)+vec3(.018,.043,.09)*fog;
	shade = mix(shade,silhouette,night);
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(shade,vec3(0.)),vec3(.53)) : shade;
}
