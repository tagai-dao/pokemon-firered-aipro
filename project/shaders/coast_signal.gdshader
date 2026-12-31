shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// A pair of diffraction rings over the shoal. Godot's water retains its
// depth and refraction. This thin mesh follows only the aimed point.
uniform float lock = 0.0;
uniform float reply = 0.0;
uniform float phase = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ripple = sin(r*34.0 - phase*6.2+sin(p.x*16.0) + sin(p.y*11.0));
	float spread = 0.61 + 0.032*sin(phase*3.5);
	float band = 1.0 - smoothstep(0.012,0.025,abs(r-spread));
	float flash = (1.-smoothstep(.009,.023,abs(r-.7-.21*fract(phase*.59))))*(1.-fract(phase*.59));
	float pool = 1.0-smoothstep(.0,.795,r);
	float shine = (pool * (.39 + .08*ripple) + .52*band + .366*flash) * (1.+.6*reply);
	ALBEDO = mix(vec3(1.,.707,.195),vec3(.153,1.,.71),lock)*1.51;
	ALPHA = clamp(shine,0.,1.);
}
