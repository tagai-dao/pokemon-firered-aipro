shader_type spatial;
render_mode cull_disabled, specular_disabled;

global uniform float wind_time;
global uniform float wind_strength;
global uniform vec2 wind_dir;
uniform sampler2D bark : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cluster : source_color, filter_linear_mipmap, repeat_disable;
uniform bool cutouts;
uniform float blossom : hint_range(0.,1.) = 0.;

varying vec3 paint;
varying vec3 rest;
varying float foliage;
varying float projection;

void vertex() {
	vec3 pivot = MODEL_MATRIX[3].xyz;
	rest = mat3(MODEL_MATRIX) * VERTEX;
	float roll = fract(sin(dot(pivot.xz, vec2(17.541, 9.728))) * 339.948);
	foliage = step(COLOR.r * 1.03, COLOR.g);
	float crown = smoothstep(0.25, 0.95, VERTEX.y);
	vec3 tone = mix(vec3(.60,.84,1.05), vec3(1.25,1.03,.68), roll);
	paint = COLOR.rgb * mix(vec3(1.0), tone, foliage);
	float t = wind_time * 1.3 + dot(pivot.xz, vec2(.38,.29));
	float wave = .009 * sin(t) + .0048 * cos(2.4*t + dot(rest.xz,vec2(.73,1.4)));
	vec2 wind = (inverse(mat3(MODEL_MATRIX)) * vec3(wind_dir.x, 0., wind_dir.y)).xz;
	VERTEX.xz += (wind * length(MODEL_MATRIX[1].xyz)) * wave * crown * min(1.6, .26 + wind_strength);
	VERTEX.xz += (roll - .5) * crown * vec2(.056,-.048);
	VERTEX.y += .014 * sin(rest.x + 2.4 * rest.z + roll*6.28) * crown;
	vec3 wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	projection = smoothstep(.22,.85, abs(wn.x));
	vec3 radial = normalize(VERTEX-vec3(0.,.46,0.) + vec3(0.,.13,.0001));
	NORMAL = normalize(mix(NORMAL, radial, foliage * .87));
}

void fragment() {
	if (foliage > .5) {
		vec3 tint = paint;
		if (cutouts) {
			vec4 spray = texture(cluster, UV);
			if (spray.a < .43) { discard; }
			vec3 mixing = OUTPUT_IS_SRGB ? vec3(.26,.36,.22) : vec3(.12,.26,.048);
			tint = mix(paint, mixing, .37) * spray.rgb * (OUTPUT_IS_SRGB ? 1.65 : 3.28);
			tint += spray.ggg * vec3(.026,.041,.026);
		}
		if (blossom > 0.){
			float soft = smoothstep(.082,.68,tint.g);
			vec3 petal = mix(vec3(.74,.147,.239),vec3(1.08,.824,.776),soft);
			tint = mix(tint,OUTPUT_IS_SRGB ? pow(petal,vec3(.55)) : petal,blossom);
		}
		ALBEDO = tint;
		NORMAL = normalize(NORMAL);
	} else {
		vec3 wood = mix(texture(bark, rest.xy*.84).rgb,texture(bark, rest.zy*.84).rgb,projection);
		ALBEDO = wood * (OUTPUT_IS_SRGB ? vec3(.94,.83,.73) : vec3(.84,.68,.55)) * clamp(.89+paint.r*.7,.8,1.23);
	}
	ROUGHNESS = .94;
}
