shader_type spatial;

uniform vec3 glaze : source_color;
uniform float course;
uniform float slope_sign;
varying vec2 grid;

void vertex() {
	// Main roof rows are already bevelled and overlapped in the source mesh.
	// The small porch has a separate pitch with three courses across its depth.
	if (slope_sign == 0.0) {
		grid = vec2(VERTEX.x * 15.0, (VERTEX.z + 0.11) * 13.64);
	} else {
		grid = vec2(VERTEX.z * 13.0, course + 0.5 + VERTEX.x * slope_sign * 9.98);
	}
}

void fragment() {
	vec2 cell = vec2(grid.x + 0.5 * mod(floor(grid.y), 2.0), grid.y);
	vec2 uv = fract(cell);
	vec2 id = floor(cell);
	float variation = fract(52.982 * fract(dot(id, vec2(0.06711, 0.00584))));
	float visibility = 1.0 - smoothstep(0.25, 0.80, length(fwidth(grid)));
	float seam = 1.0 - smoothstep(0.01, 0.10, min(uv.x, 1.0 - uv.x));
	float lap = 1.0 - smoothstep(0.0, 0.26, uv.y);
	float roll = smoothstep(0.02, 0.17, uv.x) * (1.0 - smoothstep(0.17, 0.62, uv.x));
	float edge = smoothstep(0.88, 0.98, uv.y);
	float relief = 0.13 * (variation - 0.5) - 0.28 * seam - 0.30 * lap + 0.12 * roll + 0.08 * edge;
	ALBEDO = glaze * (1.0 + visibility * relief);
	ROUGHNESS = 0.74 - 0.08 * visibility * roll;
	SPECULAR = 0.23;
}
