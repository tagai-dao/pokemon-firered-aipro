shader_type spatial;
// Interior room surfaces (floor, walls, skirting) in the HD-2D language: the texture is tiled
// in world space (nearest), pixel-quantised, with a little large-scale tint noise so big flat
// planes don't look dead, and the same 3-band soft diffuse the props use. Replaces the plain
// StandardMaterial3D in scripts/room.gd.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tiles_per_meter = 0.5;
uniform int finish = 0;
// 1 ceramic, 2 timber, 3 stone, 4 painted wall, 5 metal, 6 recessed cave wall.
uniform float noise_amount = 0.05;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(world_normal);
	vec3 c = vec3(1.0);
	if (finish == 1 || finish == 2 || finish == 3 || finish == 5) {
		vec2 tile_size = finish == 2 ? vec2(3.7, 0.82) : (finish == 3 ? vec2(0.94, 0.94) : vec2(1.35));
		vec2 grid = world_pos.xz * tile_size;
		if (finish == 2) {
			grid.y += mod(floor(grid.x), 3.0) * 0.31;
		}
		vec2 tile = fract(grid);
		vec2 edge = min(tile, 1.0 - tile);
		float seam = smoothstep(0.012, 0.032, min(edge.x, edge.y));
		float variation = hash(vec3(floor(grid), 7.0));
		vec3 light = vec3(0.88, 0.91, 0.87);
		vec3 dark = vec3(0.71, 0.79, 0.80);
		if (finish == 2) {
			light = vec3(0.68, 0.43, 0.23);
			dark = vec3(0.49, 0.28, 0.15);
		} else if (finish == 3) {
			light = vec3(0.53, 0.53, 0.47);
			dark = vec3(0.36, 0.40, 0.38);
		} else if (finish == 5) {
			light = vec3(0.68, 0.73, 0.76);
			dark = vec3(0.46, 0.51, 0.56);
		}
		c = mix(dark * 0.70, mix(dark, light, variation), seam);
	} else if (finish == 4) {
		c = vec3(0.88, 0.92, 0.91);
	} else if (use_tex) {
		if (an.y > max(an.x, an.z)) {
			c = texture(albedo_tex, world_pos.xz * tiles_per_meter).rgb;
		} else if (an.x > an.z) {
			c = texture(albedo_tex, world_pos.zy * tiles_per_meter).rgb;
		} else {
			c = texture(albedo_tex, world_pos.xy * tiles_per_meter).rgb;
		}
	}
	c *= tint.rgb;
	if (finish == 6) {
		c *= mix(0.43, 1.0, smoothstep(0.0, 0.52, UV.y));
		// Indirect sky bounce keeps the recess readable above the lamp cut-off.
		EMISSION = c * 0.37 + vec3(0.008, 0.013, 0.022);
	}
	ALBEDO = c;
	ROUGHNESS = finish == 1 || finish == 5 ? 0.61 : 0.91;
}
// No custom light(): Godot only applies a light's projector (cookie) through the built-in
// lighting path, and the room surfaces must receive the window cookie. The 3-band toon look
// stays on the props (shaders/prop_stylize.gdshader).
