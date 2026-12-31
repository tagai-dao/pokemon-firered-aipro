shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float globe_bottom = 0.87;
uniform float globe_top = 1000000.0;
uniform bool timber = false;
uniform bool glass_only = false;
// Viridian's lamp has cream glass panes in a dark green frame: key on the green channel, not the min.
uniform bool cream_glass = false;
uniform float lamp_energy = 0.0;
varying float local_height;

void vertex() {
	local_height = VERTEX.y;
}

void fragment() {
	ALBEDO = timber ? COLOR.rgb : texture(albedo_tex, UV).rgb * albedo_color.rgb;
	ROUGHNESS = 0.85;
	// Only the glass at the top glows: the pole shares the same texture atlas.
	float glass = step(globe_bottom, local_height) * step(local_height, globe_top);
	if (glass_only) {
		glass *= cream_glass ? smoothstep(0.45, 0.7, ALBEDO.g) : smoothstep(0.45, 0.72, min(ALBEDO.r, min(ALBEDO.g, ALBEDO.b)));
	}
	// Opal glass has a cool underside and warm crown even with the light off.
	if (!glass_only && glass > 0.0) {
		float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL,0.0)).y * 0.5 + 0.5, 0.0, 1.0);
		float glint = pow(max(0.0, dot(NORMAL,normalize(vec3(-0.4,0.55,0.73)))),18.0);
		ALBEDO = mix(vec3(0.28,0.38,0.45), vec3(0.74,0.68,0.54), up);
		ALBEDO += glint * 0.16;
	}
	EMISSION = vec3(1.0, 0.86, 0.65) * glass * lamp_energy * 1.6;
}
