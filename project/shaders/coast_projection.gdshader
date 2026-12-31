shader_type canvas_item;
render_mode unshaded;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D view_source : hint_screen_texture, repeat_disable, filter_linear;
// On WebGL the field and the menu share the same back buffer. Requesting
// mip levels here can leave the field reading a stale frame after dismissal.
// A 9-tap soft focus reads level zero only and runs just while the menu is up.
vec3 soften(vec2 center, vec2 radius) {
	vec3 value=texture(view_source,center).rgb*.20;
	vec2 x=vec2(radius.x,0.), y=vec2(0.,radius.y);
	value+=(texture(view_source,center+x).rgb+texture(view_source,center-x).rgb
		+texture(view_source,center+y).rgb+texture(view_source,center-y).rgb)*.12;
	value+=(texture(view_source,center+x+y).rgb+texture(view_source,center+x-y).rgb
		+texture(view_source,center-x+y).rgb+texture(view_source,center-x-y).rgb)*.08;
	return value;
}
#else
uniform sampler2D view_source : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#endif

uniform bool pause_panel = false;
uniform vec3 pause_tint : source_color = vec3(0.06, 0.10, 0.18);
uniform float reveal : hint_range(0.0,1.0) = 1.0;

void fragment() {
	vec2 p = SCREEN_UV - .5;
	float d = dot(p,p);
	vec2 q = (UV-.5) * vec2(1.42,1.18);
	float rim = clamp(dot(q,q)*1.45, 0., 1.);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float radius = pause_panel ? 2.3+rim*1.15 : reveal*(2.12+3.5*d);
	vec3 landscape = soften(SCREEN_UV, SCREEN_PIXEL_SIZE*radius);
#else
	float lod = pause_panel ? 2.+rim*.7 : reveal*(1.85+d*1.83);
	vec3 landscape = textureLod(view_source, SCREEN_UV, lod).rgb;
#endif
	if (pause_panel) {
		float a = mix(.26,.46,smoothstep(.05,1.,rim));
		COLOR = vec4(mix(landscape,pause_tint,a),1.);
	} else {
		float edge = smoothstep(.08,.55,d);
		vec3 aqua = mix(vec3(.015,.115,.145),vec3(.025,.245,.275),clamp(1.-abs(p.y)*2.,0.,1.));
		vec3 tint = mix(landscape*vec3(.62,.77,.84),aqua,.26+edge*.34);
		float r = clamp(1.-length(p*vec2(1.62,1.72)),0.,1.);
		tint += vec3(.018,.122,.128)*r*r;
		COLOR = vec4(mix(landscape,tint,reveal),1.);
	}
}
