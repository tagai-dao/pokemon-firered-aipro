shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

global uniform float wind_time;
global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform float wind_gust;
global uniform vec3 foliage_mult;
uniform sampler2D petals : source_color, filter_linear_mipmap_anisotropic;
varying vec3 cast;
varying vec3 tone;
void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	float height = smoothstep(.04,.73,VERTEX.y);
	vec3 local_wind = inverse(mat3(MODEL_MATRIX)) * vec3(wind_dir.x,0.,wind_dir.y);
	float phase = dot(anchor.xz,vec2(.83,.46)) - wind_time * 1.44;
	VERTEX += local_wind*(.009*sin(phase)+.006*cos(1.7*phase))*(wind_strength+.38*wind_gust)*height;
	vec3 radial = normalize(VERTEX-vec3(.0,.1,.0));
	NORMAL = normalize(mix(NORMAL,radial,.67));
	float seed = .5+.5*sin(anchor.x*28.64+anchor.z*7.13);
	tone = mix(vec3(.74,1.13,1.), vec3(1.29,.84,1.13),seed);
	cast = mix(vec3(.68,.83,.72),vec3(1.18,1.14,1.),seed*.56+height*.44)*foliage_mult;
}
void fragment() {
	vec3 raw = texture(petals,UV).rgb;
	float bud = smoothstep(.04,.24,raw.b-raw.r*.4-raw.g*.35);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = raw*mix(cast,tone,bud);
	EMISSION = ALBEDO*(.048+.065*bud);
	ROUGHNESS = .86;
}
