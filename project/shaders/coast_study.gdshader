shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform vec3 fabric : source_color = vec3(1.);
uniform vec3 guide = vec3(0.);
uniform bool folio = false;
uniform bool floorboards = false;
uniform bool limestone = false;
uniform bool roof = false;
uniform bool incandescent = false;
uniform bool hall = false;
uniform float warmth = .45;
uniform sampler2D pages: source_color, filter_linear_mipmap_anisotropic;
varying vec3 local;
varying vec3 ws;
varying vec3 stain;
varying vec3 n;
float value_noise(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 k = floor(p);
	vec4 h = fract(sin(dot(k,vec2(137.,353.)) + vec4(0.,137.,353.,490.))*2017.537);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void vertex(){
	local = VERTEX;
	n = NORMAL;
	stain = COLOR.rgb;
	ws = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment(){
	// Open only the sliver between the camera and player. All geometry stays
	// intact for the shadow pass, including the beams across the skylight.
	if (!floorboards && PROJECTION_MATRIX[3][3] < .5) {
		vec3 boom = CAMERA_POSITION_WORLD - guide;
		float distance2 = max(.001,dot(boom.xz,boom.xz));
		vec3 offset = ws - guide;
		float t = dot(offset.xz,boom.xz)/distance2;
		vec3 delta = offset-boom*t;
		float radius = .44 + .20*t*t;
		float feet = mix(-1.059,-.14,t);
		float cap = mix(.865,.22,t);
		if (t>.046 && t<1.13 && length(delta.xz)<radius && delta.y > feet && delta.y < cap) discard;
		if (roof && CAMERA_POSITION_WORLD.y > 3.27 && guide.y<2.4 && ws.y > 3.2) discard;
	}
	vec3 ink = stain * fabric;
	float rough = .70;
	float spec = .26;
	if (folio) {
		ink = texture(pages, UV).rgb;
	} else {
		float wood = smoothstep(.008,.115,ink.r-ink.b);
		vec2 uv = abs(n.y)>.707 ? local.zx : vec2(local.x+local.z,local.y);
		float hue = value_noise(uv*vec2(77.,4.0)+.63*sin(uv.y*13.));
		float grain = value_noise(uv*vec2(239.,17.)+.6*sin(uv.y*9.));
		float polish = value_noise(uv*vec2(28.,2.3)+sin(uv.y*5.));
		if (floorboards && limestone){
			ink *= .909 + grain*.137 + hue*.049;
			rough = .54;
		} else {
			ink *= 1. + ((hue-.5)*.218 + (grain-.5)*.165 + (polish-.5)*.126)*wood;
			rough -= wood*.22;
		}
		spec += .071*wood;
		ink *= smoothstep(-.54,.24,local.y)*.16+.84;
	}
	ALBEDO = OUTPUT_IS_SRGB && !folio ? pow(ink,vec3(.5)) : ink;
	ROUGHNESS=rough;
	SPECULAR=spec;
	vec3 target=hall?vec3(abs(local.x)-3.,local.y-2.65,abs(local.z)-3.5):local-vec3(-.35,2.65,-.48);
	if(hall && local.y>3.15)target=vec3(abs(local.x)-2.96,local.y-5.2,local.z+4.79);
	float fill=1./(1.+.227*dot(target,target));
	EMISSION = ALBEDO*(incandescent ? 1.36 : .023)+ALBEDO*vec3(1.,.789,.551)*fill*warmth;
}
