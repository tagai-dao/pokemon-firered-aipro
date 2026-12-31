shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// In the Blender source the four reserved vertex swatches identify glaze,
// lacquer, lamp paper and leaves. All other colours are hand painted.
uniform vec4 lacquer : source_color;
uniform vec4 tile : source_color;
uniform vec4 paper : source_color;
uniform vec4 leaves : source_color;
uniform int mineral = 0;

varying vec3 local_position;
varying vec3 dye;
varying float lit_paper;
varying float polish;

void vertex() {
	local_position = VERTEX;
	vec3 c = COLOR.rgb;
	lit_paper = 0.;
	polish = 0.;
	if (c.r > .76 && c.b > .76 && c.g < .02) {
		c = lacquer.rgb;
		polish = .428;
	} else if (c.b > .72 && c.r + c.g < .006) {
		c = tile.rgb;
		polish = .632;
	} else if (c.r > .69 && c.g > .69 && c.b < .01) {
		c = paper.rgb;
		lit_paper = 1.;
	} else if (c.g > .76 && c.b > .76 && c.r < .01) {
		c = mineral == 3 ? vec3(1.,.231,.048) : vec3(.214,.841,1.);
		lit_paper = .693;
	} else if (c.g > .006 && c.r + c.b < .006) {
		c = leaves.rgb * (c.g * 1.63 + .22);
	}
	if (mineral > 0 && lit_paper < .01) {
		float tone = .86+.18*fract(sin(float(INSTANCE_ID)*19.032)*314.);
		if (mineral == 2) {
			c = c * vec3(.534,1.336,1.826);
			polish = .62;
			lit_paper = .115;
		} else if (mineral == 3) {
			c *= vec3(1.14,.63,.535);
		}
		c *= tone;
	}
	dye = c;
}

void fragment() {
	float rim = 1. - max(0.,dot(normalize(NORMAL), VIEW));
	float foot = smoothstep(-.53,.49,local_position.y);
	vec3 col = dye * mix(.68,1.04,foot);
	ALBEDO = col;
	ROUGHNESS = .84 - polish * .65;
	SPECULAR = .216 + .36 * polish;
	EMISSION = col * (.056 + lit_paper * 1.41 + polish * rim * rim * .15);
}
