shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_draw_never, shadows_disabled;
global uniform float wind_time;
uniform sampler2D banks : source_color, filter_linear_mipmap, repeat_enable;
uniform float night = 0.;
uniform float dusk = 0.;
uniform float cloud_cover = 0.;
uniform vec3 air : source_color = vec3(.66,.87,1.);
uniform vec3 zenith : source_color = vec3(.13,.43,.85);
uniform vec3 to_sun = vec3(.5,.7,.5);
varying vec3 direction;

void vertex() { direction = VERTEX; }

float hash21(vec2 p) {
	vec3 p3=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}

float stars(vec2 uv) {
	vec2 p = uv*vec2(950.,476.);
	float r = hash21(floor(p));
	vec2 c = fract(p)-vec2(.23+.51*fract(r*19.),.33+.4*fract(r*83.));
	float fall = smoothstep(.984,1.,r)*(1.-smoothstep(.021,.235,dot(c,c)));
	return fall*(.68+.32*cos(wind_time*2.6+31.*r));
}
void fragment() {
	vec3 ray = normalize(direction);
	float az = atan(ray.x,-ray.z)/TAU;
	float h = max(ray.y,0.);
	vec2 uv=vec2(3.*az+.031+mod(wind_time*.00102,1.),clamp(.979-h*2.23,.002,.996));
	vec3 color = textureLod(banks,uv,0.).rgb;
	// The red component isolates the white cloud banks from the cobalt sky.
	float wh = smoothstep(.041,.88,color.r);
	float transition = smoothstep(.32,.59,h);
	vec3 day = mix(color, zenith,transition*.85);
	day = mix(day,air,.47*(1.-smoothstep(.025,.215,h)));
	day = mix(day,air,.13);
	float shine = max(0.,dot(ray,to_sun));
	vec3 coral = mix(vec3(.96,.323,.142),vec3(.225,.149,.5),smoothstep(.0,.45,h));
	vec3 sunset = mix(coral,vec3(1.,.668,.39),.86*wh);
	sunset += vec3(.43,.14,.015)*pow(shine,17.);
	day = mix(day,sunset,dusk);
	day+=vec3(1.,.83,.45)*(smoothstep(.99974,.99986,shine)*3.4+.37*pow(shine,56.))*(1.-.88*wh);
	vec3 nightfall=mix(vec3(.025,.067,.163),vec3(.004,.008,.036),smoothstep(.0,.38,h));
	nightfall+=wh*vec3(.018,.026,.041);
	vec3 moon=normalize(vec3(-.39,.235,-1.));
	float glow = max(0.,dot(moon,ray));
	nightfall+=vec3(.47,.61,.92)*(.12*pow(glow,48.)+.18*pow(glow,366.)+1.4*smoothstep(.99965,.99974,glow));
	nightfall+=vec3(.63,.89,1.08)*stars(vec2(az,asin(h)/PI))*smoothstep(.08,.24,h)*(1.-wh);
	vec3 sky = mix(day,nightfall,night);
	float grey = dot(sky,vec3(.24,.69,.07));
	vec3 overcast = mix(air,vec3(.62,.75,.86)*grey,.55);
	sky = mix(sky,overcast,cloud_cover*.82);
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(sky,vec3(0.)),vec3(.57)) : sky;
}
