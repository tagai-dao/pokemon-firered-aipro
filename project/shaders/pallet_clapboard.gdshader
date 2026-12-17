shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The cottage mesh has separately tilted boards. Reassemble their coordinates
// in the wall plane so the shading stays continuous across the laps.
uniform vec3 siding : source_color;
uniform float board_height;
uniform int facade; // 0 front, 1 rear, 2 sides, 3 gable
varying vec2 wall;

void vertex() {
	wall = vec2(facade == 2 ? VERTEX.z : VERTEX.x, VERTEX.y + board_height);
}

float contact(vec2 p, vec2 half_size, float radius) {
	return 1.0 - smoothstep(0.0, radius, length(max(abs(p) - half_size, vec2(0.0))));
}

void fragment() {
	float shade;
	if (facade == 3) {
		float eave = 0.946 - abs(wall.x) * 0.643 - wall.y;
		shade = 0.36 * (1.0 - smoothstep(0.0, 0.065, eave));
		shade += 0.26 * contact(wall - vec2(0.0, 0.737), vec2(0.105, 0.073), 0.048);
	} else {
		shade = 0.42 * smoothstep(0.477, 0.583, wall.y);
		shade += 0.20 * smoothstep(0.423, 0.481, abs(wall.x));
		shade += 0.19 * (1.0 - smoothstep(0.117, 0.182, wall.y));
		if (facade == 0) {
			shade += 0.28 * contact(wall - vec2(-0.18, 0.27), vec2(0.12, 0.17), 0.046);
			shade += 0.29 * contact(wall - vec2(-0.18, 0.476), vec2(0.18, 0.035), 0.082);
			shade += 0.23 * contact(wall - vec2(0.24, 0.355), vec2(0.185, 0.109), 0.041);
			shade += 0.35 * contact(wall - vec2(0.24, 0.193), vec2(0.126, 0.026), 0.047);
		} else {
			shade += 0.27 * contact(vec2(abs(wall.x) - 0.235, wall.y - 0.347),
					vec2(0.181, 0.12), 0.042);
		}
	}
	ALBEDO = siding * (vec3(1.0) - min(shade, 0.60) * vec3(1.0, 0.89, 0.72));
	ROUGHNESS = 0.87;
}
