shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://shaders/weather_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 0.625;
uniform vec2 centre;
uniform float radius;
uniform vec3 border : source_color = vec3(0.81, 0.65, 0.46);
uniform vec3 clay : source_color = vec3(0.84, 0.54, 0.36);
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 offset = p - centre;
	float r = length(offset);
	float inset = radius - r;
	float aa = clamp(0.45 * length(fwidth(p)), 0.003, 0.035);
	if (inset < 0.0) { discard; }

	// Retain the authored 4 x 8 running bond, but sample inside the faces.
	// Reconstruct the joints in metres so their width stays stable in motion.
	vec2 count = vec2(4.0, 8.0);
	vec2 grid = p * tex_scale * count;
	float stagger = 0.5 * mod(floor(grid.y), 2.0);
	grid.x += stagger;
	vec2 id = floor(grid);
	vec2 face = (id + 0.5 - vec2(stagger, 0.0)) / count;
	vec3 c = mix(textureLod(albedo_tex, face, 1.0).rgb, clay, 0.33);
	c *= 0.92 + 0.16 * weather_hash(id);
	vec2 cell_size = 1.0 / (count * tex_scale);
	vec2 local = (fract(grid) - 0.5) * cell_size;
	vec2 edge = 0.5 * cell_size - abs(local);
	vec2 bevel = sign(local) * (1.0 - smoothstep(vec2(0.002), vec2(0.023 + aa), edge));
	float gap = 0.014 - length(max(vec2(0.014) - edge, vec2(0.0)));
	float joint = 1.0 - smoothstep(0.006 - aa, 0.006 + aa, gap);

	// A flush soldier course follows the curved walk and meets each garden rim.
	vec2 radial = offset / max(r, 0.001);
	float course = 1.0 - smoothstep(0.17 - aa, 0.17 + aa, inset);
	if (course > 0.0) {
		float block = atan(radial.y, radial.x) * (64.0 / TAU);
		float along = (fract(block) - 0.5) * (radius * TAU / 64.0);
		vec2 d = vec2(radius * TAU / 128.0 - abs(along), 0.085 - abs(inset - 0.085));
		vec2 slope = 1.0 - smoothstep(vec2(0.002), vec2(0.022 + aa), d);
		vec2 normal_xz = vec2(-radial.y, radial.x) * sign(along) * slope.x
			+ radial * sign(0.085 - inset) * slope.y;
		bevel = mix(bevel, normal_xz, course);
		joint = mix(joint, 1.0 - smoothstep(0.007 - aa, 0.007 + aa, min(d.x, d.y)), course);
		c = mix(c, border * (0.95 + 0.10 * weather_hash(vec2(floor(block), 3.0))), course);
	}
	c *= 0.94 + 0.12 * weather_noise(p * 2.4);
	c *= 1.0 - 0.24 * joint;
	c *= mix(0.79, 1.0, smoothstep(0.0, 0.14, inset));
	c *= mix(0.69, 1.0, smoothstep(0.68, 1.10, r));
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(bevel.x, 0.0, bevel.y) * 0.23);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	vec4 w = weather_at(world_pos);
	weather_surface(ALBEDO, ROUGHNESS, 1.0, w, 1.0);
	SPECULAR = 0.2 * w.r;
	float pud = weather_puddle(p, w.r);
	if (pud > 0.0) {
		ALBEDO *= 1.0 - 0.6 * pud;
		ROUGHNESS = mix(ROUGHNESS, 0.06, pud);
		SPECULAR = mix(SPECULAR, 0.9, pud);
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.22, 0.32), pud * min(0.4, 0.10 + 0.30 * fres));
		float rip = weather_ripple(p, TIME) * pud;
		ALBEDO += vec3(0.30, 0.38, 0.50) * rip * 0.5;
		SPECULAR = max(SPECULAR, rip);
	}
}
