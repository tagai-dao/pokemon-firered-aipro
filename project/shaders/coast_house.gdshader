shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Preserve the UVs across Blender's portal cuts. Masks use facade-space metres,
// so a moving leaf keeps its own glass and the stone reveals stay opaque.
uniform sampler2D ink : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 windows[4];
uniform vec4 lanterns[2];
uniform float lit = 0.0;
uniform float lamps = 0.0;
uniform float normal_amount = 0.55;
uniform bool vaulted = false;
uniform bool screen = false;
uniform bool tower = false;
uniform vec3 tile_tint = vec3(1.);
varying vec3 local;

float region(vec4 r, vec2 p) {
	vec2 d = min(p - r.xz, r.yw - p);
	return smoothstep(0., .035, min(d.x,d.y));
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 paint = texture(ink,UV).rgb;
	vec3 maps = texture(orm,UV).rgb;
	float window = 0.;
	float lantern = 0.;
	if (local.z > -.62) {
		for(int i=0; i<4;i++) {
			window = max(window,region(windows[i],local.xy));
		}
		for(int i=0; i<2;i++) {
			lantern = max(lantern,region(lanterns[i],local.xy));
		}
	}
	if (vaulted && local.y > 3.49) {
		window = max(window,smoothstep(3.49,3.55,local.y));
	}
	// Keep the warm mullions, dark glazing bars, and green foliage separate.
	vec3 test = OUTPUT_IS_SRGB ? pow(paint,vec3(2.2)) : paint;
	float lightness = dot(test,vec3(.25,.65,.1));
	float cool = smoothstep(-.11,.04,(test.b-test.r)/(lightness+.18));
	if(tower && local.y>2.7) {
		float blue_glass = smoothstep(.007,.083,test.b-test.r)*smoothstep(.042,.191,lightness);
		window = max(window,blue_glass);
	}
	window *= cool*smoothstep(.022,.12,lightness);
	lantern *= smoothstep(.12,.47,lightness);
	float grazing = pow(clamp(1.-abs(dot(NORMAL,VIEW)),0.,1.),3.);
	vec3 blue = vec3(.25,.53,.78);
	vec3 interior = vec3(1.,.52,.19);
	float variation = .78+.22*cos(floor(local.x*2.4)*8.2+floor(local.y*1.75));
	vec3 tint = paint*vec3(1.05,1.03,.99);
	float roof = cool*(1.-smoothstep(.135,.43,lightness))*smoothstep(2.32,3.01,local.y)*(1.-window);
	tint *= mix(vec3(1.),tile_tint,roof);
	tint = mix(tint, tint*.76 + blue*(.07 + grazing*.26),window*(1.-lit));
	ALBEDO = tint;
	ROUGHNESS = mix(clamp(maps.g,.57,.94),.18,window);
	METALLIC = clamp(maps.b*.18,0.,.16);
	SPECULAR = mix(.29,.65,window);
	NORMAL_MAP = texture(detail, UV).rgb;
	NORMAL_MAP_DEPTH = mix(normal_amount,.16,window);
	EMISSION = interior * (window*lit*variation*(lightness+.24)*1.03 + lantern*(.14+1.58*lamps));
	EMISSION += paint*(.036 + .04*float(screen));
}
