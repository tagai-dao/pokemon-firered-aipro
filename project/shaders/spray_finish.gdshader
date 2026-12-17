shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform bool alloy = false;
uniform bool lacquer = false;
uniform vec4 tint : source_color = vec4(1.0);

// The spray shares one white surface. Local coordinates follow the bottle as it turns.
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float y = local_pos.y;
	if (alloy) {
		// Brushed aluminium with an inset, dark nozzle bore.
		float radius = length(local_pos.yz - vec2(0.614, 0.0));
		float ring = smoothstep(0.032, 0.045, radius);
		float tip = smoothstep(0.36, 0.40, local_pos.x) * step(0.49, y);
		ALBEDO = mix(vec3(0.32, 0.46, 0.57), mix(vec3(0.009, 0.016, 0.032), vec3(0.62, 0.76, 0.84), ring), tip);
		// A vertical studio reflector separates the piston from the knurled grip.
		float piston = smoothstep(0.44, 0.46, y) * (1.0 - tip);
		float highlight = 1.0 - smoothstep(0.03, 0.35, abs(NORMAL.x + 0.38));
		EMISSION = vec3(0.16, 0.23, 0.29) * (0.23 + highlight) * (0.45 + piston);
		METALLIC = 0.32;
		ROUGHNESS = mix(0.49, 0.34, tip);
		SPECULAR = 0.28;
	} else if (lacquer) {
		// Broad studio strip reflected in the curved bottle shoulder.
		vec3 ray = reflect(-VIEW, normalize(NORMAL));
		vec2 panel = (ray.xy - vec2(-0.47, 0.54)) / vec2(0.74, 0.17);
		float strip = (1.0 - smoothstep(0.38, 1.18, length(panel)))
			* smoothstep(0.05, 0.40, ray.z);
		float collar = smoothstep(0.192, 0.31, y);
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		ALBEDO = tint.rgb * (1.0 - 0.36 * collar) * mix(0.76, 1.0, smoothstep(-0.66, 0.07, y));
		EMISSION = vec3(0.4, 0.37, 0.34) * strip + vec3(0.05, 0.115, 0.19) * fresnel;
		ROUGHNESS = 0.37;
		SPECULAR = 0.415;
	} else if (y > 0.49) {
		// Injection-moulded shell, darker under the lip and around the hinge.
		float crown = smoothstep(0.51, 0.70, y);
		float hinge = length(local_pos.xy - vec2(0.183, 0.609));
		float recess = 1.0 - smoothstep(0.05, 0.074, hinge);
		float seam = 1.0 - smoothstep(0.003, 0.010, abs(y - 0.566));
		ALBEDO = mix(vec3(0.19, 0.31, 0.43), vec3(0.94, 0.97, 0.99), crown)
			* (1.0 - 0.30 * recess - 0.26 * seam);
		// Cool bounce catches the underside of the pump, leaving the seam dark.
		float lip = 1.0 - smoothstep(0.514, 0.551, y);
		EMISSION = vec3(0.064, 0.118, 0.16) * lip;
		float bead = 1.0 - smoothstep(0.001, 0.008, abs(y - 0.578));
		EMISSION += vec3(0.24, 0.29, 0.32) * bead * (1.0 - recess);
		ROUGHNESS = 0.58;
		SPECULAR = 0.15;
	} else if (y > 0.0) {
		ALBEDO = vec3(0.34, 0.47, 0.60);
		ROUGHNESS = 0.5;
		SPECULAR = 0.22;
	} else if (abs(local_pos.z) > 0.345) {
		// Raised enamel medallion and cross.
		ALBEDO = vec3(0.94, 0.98, 1.0);
		float bevel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		EMISSION = vec3(0.31, 0.39, 0.46) * bevel;
		ROUGHNESS = 0.22;
		SPECULAR = 0.45;
	} else {
		// Matte wrap with a pair of printed mint chevrons flanking the emblem.
		float rule = 1.0 - smoothstep(0.003, 0.009, abs(y + 0.132));
		float shade = smoothstep(0.18, 0.225, length(vec2(local_pos.x, y + 0.243)));
		ALBEDO = mix(vec3(0.73, 0.81, 0.84), vec3(0.075, 0.36, 0.39), rule)
			* mix(0.74, 1.0, shade);
		float fold = abs(local_pos.x) - 0.36 * abs(y + 0.25);
		float stripes = min(abs(fold - 0.242), abs(fold - 0.288));
		float ink = (1.0 - smoothstep(0.008, 0.017, stripes)) * (1.0 - smoothstep(0.076, 0.086, abs(y + 0.25)));
		ALBEDO = mix(ALBEDO, vec3(0.035, 0.44, 0.45), ink);
		// Diffuse paper wrap with a recessed lower seam.
		float lower_edge = 1.0 - smoothstep(0.0, 0.015, abs(y + 0.355));
		ALBEDO *= 1.0 - 0.22 * lower_edge;
		EMISSION = ALBEDO * 0.10;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	}
	// Local occlusion is baked in linear vertex colors and follows the mesh.
	ALBEDO *= mix(1.0, COLOR.r, 0.85);
}
