shader_type spatial;

uniform vec4 tile_color : source_color;
varying vec3 roof_position;
varying float slope;

void vertex() {
	roof_position = VERTEX;
	slope = abs(NORMAL.y);
}

void fragment() {
	vec2 grid = roof_position.xz * vec2(3.1, 4.6);
	float row = floor(grid.x);
	grid.y += mod(row, 2.0) * 0.5;
	vec2 tile = fract(grid);
	float variation = fract(sin(dot(floor(grid), vec2(127.1, 311.7))) * 43758.5453);
	float joints = (1.0 - smoothstep(0.02, 0.11, tile.y)) * 0.17;
	float lip = (1.0 - smoothstep(0.025, 0.24, tile.x)) * 0.22;
	float visibility = 1.0 - smoothstep(0.23, 0.65, length(fwidth(grid)));
	float contrast = (0.06 * variation - joints - lip) * visibility * smoothstep(0.01, 0.35, slope);
	ALBEDO = tile_color.rgb * (1.0 + contrast);
	ROUGHNESS = 0.86;
}
