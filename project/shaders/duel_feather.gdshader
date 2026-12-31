shader_type canvas_item;
render_mode unshaded;

// Fade long props into the central seam instead of cutting them off at
// the edge of their own camera. Heads and hands retain their full contrast.
uniform bool east = false;
uniform bool lift_midtones = false;
void fragment(){
	float edge = east ? UV.x : 1. - UV.x;
	float side = smoothstep(0.,.085,edge);
	float foot = 1. - smoothstep(.941,.998,UV.y);
	// Compatibility shades this viewport in sRGB. Match the native studio
	// midtones without lifting black linework, white glints or the VS art.
	if (lift_midtones) {
		vec3 ink = clamp(COLOR.rgb, vec3(0.), vec3(1.));
		COLOR.rgb += vec3(.25, .21, .23) * sqrt(ink) * (vec3(1.) - ink);
	}
	COLOR.a *= side * foot;
}
