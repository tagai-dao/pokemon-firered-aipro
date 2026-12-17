shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent : source_color = vec4(0.28,0.62,1.0,1.0);
uniform vec2 extent = vec2(320.,292.);

void fragment() {
	vec2 uv = UV;
	vec2 delta = (uv - vec2(0.5, 0.84)) * extent;
	float radius = min(extent.x * 0.37, extent.y * 0.39);
	vec2 plane = delta / (radius * vec2(1.,0.225));
	float r = length(plane);
	float aa = max(fwidth(r),0.001);
	vec3 hue = mix(vec3(0.43,0.69,0.90),accent.rgb,0.50);
	vec3 ink = vec3(0.092,0.145,0.235);
	vec2 glow = (uv-vec2(0.55,0.55))*vec2(1.25,1.);
	vec3 col = ink + hue*(0.12+0.54*exp(-5.*dot(glow,glow)));
	col = mix(col,ink+hue*0.16,smoothstep(0.64,1.,uv.y));
	float rim = 1.-smoothstep(1.-aa,1.+aa,r);
	col += hue*0.15*exp(-5.*abs(r-1.));
	col = mix(col,ink+hue*(0.40+0.16*uv.y),rim);
	col += (vec3(0.55)+hue*0.35)*(1.-smoothstep(0.,aa*1.5,abs(r-1.)));
	col += hue*0.20*(1.-smoothstep(0.,aa,abs(r-0.88)));
	col *= 1.-0.62*exp(-dot(plane*vec2(1.65,2.6),plane*vec2(1.65,2.6)));
	vec2 q = abs((uv-0.5)*extent)-extent*0.5+15.;
	float edge = length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-15.;
	COLOR = vec4(col,1.-smoothstep(-1.5,0.,edge));
}
