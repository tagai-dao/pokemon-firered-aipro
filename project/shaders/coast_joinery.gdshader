shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Each piece has linear vertex pigments from the joinery kit. Fine anisotropic
// grain follows the long axis of the timber on vertical and horizontal elements.
varying vec3 point;
varying vec3 painted;
varying float lamella;
uniform float lamps = 0.0;
float noise(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 k = floor(p);
	vec4 n = dot(k,vec2(137.,353.)) + vec4(0.,137.,353.,490.);
	vec4 h = fract(sin(n)*2017.537);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void vertex() {
	point = VERTEX;
	painted = COLOR.rgb;
	lamella = step(.8,abs(NORMAL.y));
}
void fragment() {
	vec3 shade = painted;
	float wood = smoothstep(.015,.14,shade.r - shade.b);
	vec2 uv = mix(vec2(point.x+point.z*.74,point.y),point.xz,lamella);
	float grain = noise(uv*vec2(90.,6.)+sin(uv.y*9.));
	float grain2 = noise(uv.yx*vec2(64.,6.));
	shade *= .954 + .105*grain + (.29*grain2-.145)*wood;
	ALBEDO = OUTPUT_IS_SRGB ? pow(shade,vec3(.5)) : shade;
	ROUGHNESS = .79 - wood*.16;
	SPECULAR = .29;
	float shade_lamp = smoothstep(.82,.96,painted.r)*smoothstep(.53,.68,painted.g)*step(.35,painted.b);
	EMISSION = ALBEDO*.028 + vec3(1.,.48,.12)*shade_lamp*lamps;
}
