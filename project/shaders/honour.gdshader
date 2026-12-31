shader_type spatial;
render_mode diffuse_burley, cull_disabled;

varying vec3 p;
varying vec3 dye;
varying float lantern;
varying float moon;
varying float sky;
varying float brass;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	vec3 c = COLOR.rgb;
	dye = c;
	lantern = float(c.r>.39 && c.g>.39 && c.b<.012);
	moon = float(c.r>.41 && c.g<.015 && c.b>.41);
	sky = float(c.r+c.g<.012 && c.b>.27);
	brass = float(c.r>.52 && c.g>.16 && c.g<.86 && c.b<.48);
	if (c.r>.79 && c.g>.64 && c.b>.36) lantern = .641;
}
void fragment() {
	float f=clamp(1.-dot(VIEW,NORMAL),0.,1.);
	float h=clamp((p.y+.15)/4.9,0.,1.);
	vec3 c=dye;
	vec3 e=vec3(.0);
	if (sky>.5) {
		c=mix(vec3(.014,.113,.143),vec3(.006,.014,.06),smoothstep(.0,.813,h));
		e=c*.51;
	} else if (moon>.5) {
		c=mix(vec3(.521,.194,.094),vec3(1.,.721,.386),h);
		e=c*.452;
	} else if (lantern>.5) {
		c=vec3(.935,.591,.231);
		e=c*1.53*lantern;
	} else {
		float d=length(p.xz);
		float sweep=.097*brass*pow(max(.0,cos(p.x*1.22-.73*p.z+TIME*.93)),7.);
		float bottom=.31+.74*smoothstep(-.39,.044,p.y);
		c*=bottom;
		e=.094*c+vec3(.96,.64,.187)*(sweep+f*f*.203*brass);
		if(p.y<.02 && p.y>-.012 && d<4.45) {
			c*=.64+.214*smoothstep(.0,.83,d);
		}
	}
	ALBEDO=c;
	EMISSION=e;
	METALLIC=.32*brass;
	ROUGHNESS=.71-.423*brass;
	SPECULAR=.324;
}
