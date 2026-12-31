shader_type spatial;
render_mode diffuse_burley, cull_disabled;

// World-projected faces keep their grain when the game rotates or stretches
// a modular cliff. Three bands separate the glacier, shale and basalt.
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform int vein = 0;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float random_at(vec2 p0) {
	vec3 q = fract(vec3(p0.xyx) * vec3(.1031,.1030,.0973));
	q += dot(q,q.yzx+31.783);
	return fract((q.x+q.y)*q.z);
}

// Split a lattice diagonally to leave coherent crystalline facets.
float facet(vec2 at) {
	vec2 i=floor(at), f=fract(at);
	float a=random_at(i),b=random_at(i+vec2(1,0)),c=random_at(i+vec2(0,1)),d=random_at(i+1.);
	return mix(a,b,f.x) + (d-b)*f.y + max(f.y-f.x,0.)*(b+c-a-d);
}
void fragment() {
	vec3 w=pow(abs(normalize(n)),vec3(5.));
	w/=max(.001,dot(w,vec3(1.)));
	vec3 stone=texture(rock,p.zy*.357).rgb*w.x+texture(rock,p.xz*.328).rgb*w.y+texture(rock,p.xy*.357).rgb*w.z;
	vec2 plane=vec2((p.z*w.x+p.x*(w.z+w.y)),(p.y*(w.x+w.z)+p.z*w.y));
	float band=facet(plane*vec2(.876,1.386));
	float cut=facet(plane*vec2(3.04,2.19)+.446*band);
	float flake=facet(plane*vec2(4.171,7.142)+vec2(.07,band));
	float rim=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),3.);
	float cap=clamp(n.y,.0,1.);
	float grain=clamp(dot(stone,vec3(.66,.835,.65)),.03,1.);
	float shelf=smoothstep(.16,.76,p.y);
	float streak=abs(fract(plane.y*1.632+.345*band+.243*cut+.1*flake)-.55);
	float seam=1.-smoothstep(.004,.031+min(.08,fwidth(p.y)),streak);
	float variation=.373*band+.41*cut+.217*flake;
	if (vein==1) {
		vec3 blue=vec3(.022,.164,.341);
		vec3 mint=vec3(.383,.792,.878);
		float edge=smoothstep(.59,.925,cut);
		float ice=.141*shelf+variation*.694+cap*.151;
		vec3 col=mix(blue,mint,smoothstep(.17,1.,ice));
		float cracks=seam*smoothstep(.245,.61,flake);
		vec3 highlight=vec3(.51,.889,1.)*(cracks*.331+edge*.067+cap*.133);
		col*=.89+.175*grain;
		ALBEDO=col+highlight*.34;
		EMISSION=col*.192+highlight*.33+vec3(.079,.118,.156)*rim;
		ROUGHNESS=.35+.217*flake;
		SPECULAR=.327;
	} else {
		float crystal=seam*smoothstep(.629,.86,cut);
		float rough=smoothstep(.345,.605,variation);
		vec3 slate=mix(vec3(.113,.137,.182),vec3(.303,.373,.401),rough);
		if (vein==2) slate=mix(vec3(.091,.058,.06),vec3(.339,.18,.136),rough);
		vec3 col=mix(slate,stone*.93,.47)*(.675+.248*shelf+.237*cut+.147*cap);
		col*=1.-.148*seam;
		ALBEDO=col;
		ROUGHNESS=.827-.134*cut;
		SPECULAR=.139;
		EMISSION=col*.093+vec3(.176,.183,.204)*crystal;
		if (vein==2) EMISSION+=vec3(.847,.194,.029)*crystal;
	}
}
