shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform float lamps = 0.;
uniform float windows = 0.;
uniform vec3 tile_tint = vec3(1.);
varying vec3 pos;
varying vec3 dye;
varying float row;
varying vec3 eye;
varying vec3 facing;
uniform sampler2D cloudbook : source_color, filter_linear_mipmap, repeat_enable;

void vertex() {
	pos = VERTEX;
	facing = NORMAL;
	eye = inverse(MODELVIEW_MATRIX)[3].xyz;
	dye = COLOR.rgb;
	row = dot(MODEL_MATRIX[3].xz,vec2(2.178,3.21));
}

void fragment() {
	// The cool glass, warm wood and paper lamp pigments live on one surface.
	float glass = smoothstep(.098,.145,dye.b-dye.r) * smoothstep(.072,.126,dye.g-dye.r);
	float timber = smoothstep(.018,.094,dye.r-dye.b);
	float paper = smoothstep(.81,.95,dye.r)*smoothstep(.62,.709,dye.g)*step(.347,dye.b);
	float stipple = sin(pos.x*162.+pos.z*61.+sin(pos.y*3.6)+row)*sin(pos.x*31.+pos.y*8.);
	float bay = floor(pos.x*1.46+.5) * .374 + floor(pos.y*.514) * 5.36;
	float light = .48+.51*smoothstep(-.75,.64,cos(row+bay*2.97));
	float slate = (1.-glass)*smoothstep(.008,.033,dye.b-dye.r)*(1.-smoothstep(.096,.184,dye.g));
	vec3 base = dye*(.985+.052*stipple*timber)*mix(vec3(1.),tile_tint,.815*slate);
	float fresnel = pow(1.-abs(clamp(dot(NORMAL,VIEW),-1.,1.)),3.);
	float warmth = 0.;
	if(glass > .001) {
		// Anchor the back wall behind the pane. Shelves slide across the
		// reveal as the camera walks by and the outer layer reflects the sky.
		vec3 ray = normalize(pos-eye);
		vec3 facade = normalize(vec3(facing.x,.0001,facing.z));
		vec3 right = vec3(facade.z,0.,-facade.x);
		vec2 local = vec2(dot(pos,right),pos.y);
		vec2 depth = vec2(dot(ray,right),ray.y)/(.47+abs(dot(ray,facade)));
		vec2 far_wall = local + depth*1.11;
		vec2 ledge = local + depth*.48;
		float ceiling = smoothstep(.18,.84,cos(far_wall.y*3.42+.1));
		float screen = smoothstep(.72,.79,cos(far_wall.x*5.23+row));
		float book = smoothstep(.07,.12,fract(ledge.x*9.12)) * smoothstep(.48,.50,fract(ledge.y*2.78));
		book *= smoothstep(.31,.323,cos(ledge.x*3.07+row));
		float shadow = mix(1.,.36,screen*.83+ceiling*.43);
		vec3 back = mix(vec3(.17,.225,.176),vec3(.57,.31,.155),.35+.285*cos(row+floor(ledge.x*9.12)));
		back *= shadow*(.65+.43*book);
		warmth = mix(.321,.76,light)*shadow*(.94-.46*book);
		vec3 bounced = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		vec2 uv = vec2(atan(bounced.x,-bounced.z)*3./TAU+.031,clamp(.968-bounced.y*1.54,.025,.99));
		vec3 sky = textureLod(cloudbook,uv,2.2).rgb;
		float line = smoothstep(-.12,.19,bounced.y);
		vec3 opposed = mix(vec3(.188,.255,.292),vec3(.097,.164,.208),smoothstep(.73,.81,cos(bounced.x*28.+bounced.y)));
		vec3 reflection = mix(opposed, sky, line);
		base = mix(base,mix(back,dye,.25)+reflection*(1.-windows*.85)*(.65+.24*fresnel),glass);
	}
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(max(base,vec3(.0))) : base;
	ROUGHNESS = mix(.746,.213,glass);
	SPECULAR = mix(.29,.64,glass);
	EMISSION = base*.031+vec3(1.,.49,.136)*(glass*warmth*windows*.823+lamps*paper*1.39);
}
