shader_type spatial;
render_mode cull_disabled, specular_disabled;

global uniform float wind_time;
global uniform vec2 wind_dir;
global uniform float wind_strength;
global uniform float wind_gust;
global uniform vec3 foliage_mult;
global uniform vec3 main_cam_pos;
global uniform vec3 meadow_center;
global uniform vec3 meadow_friend;

varying vec3 pigment;

vec2 yield_to(vec3 p, vec3 actor, float range) {
	vec3 d = p - actor;
	float w = 1.0 - smoothstep(.07, range, length(d));
	return d.xz * w;
}
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	float h = clamp(VERTEX.y, 0., 1.25);
	float scale_y = length(MODEL_MATRIX[1].xyz);
	float distance_sq = dot(p - main_cam_pos,p - main_cam_pos);
	float thin = 1. - smoothstep(169., 529., distance_sq);
	float keep = mix(thin, 1. - smoothstep(361.,961.,distance_sq),step(.206,scale_y));
	float hue = .5 + .27*sin(p.x*1.25+p.z*.67) + .23*sin(p.z*2.87 + .44*p.x);
	float phase = dot(p.xz, vec2(.91,.57)) - wind_time * 1.6;
	float wave = (.14*sin(phase)+.081*sin(phase*1.77+p.x*.44)) * (wind_strength+.48*wind_gust);
	vec2 bend = wind_dir*wave*scale_y;
	bend += (yield_to(p,meadow_center,.64)+yield_to(p,meadow_friend,.43))*.48;
	VERTEX.xz += (inverse(mat3(MODEL_MATRIX))*vec3(bend.x,0.,bend.y)).xz*h*h;
	VERTEX.y = VERTEX.y * keep - .12 * (1.-keep);
	vec3 variation = mix(vec3(.70,.78,.90),vec3(1.25,1.1,.86),hue);
	vec3 base = COLOR.rgb;
	if (OUTPUT_IS_SRGB) { base = pow(base,vec3(.55)); }
	pigment = base * variation * foliage_mult;
	NORMAL = normalize(vec3(NORMAL.x*.22,1.,NORMAL.z*.22));
}
void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0., 1., 0., 0.)).xyz);
	ALBEDO = pigment;
	ROUGHNESS = .98;
}
