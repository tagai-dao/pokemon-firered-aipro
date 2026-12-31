shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

uniform vec2 size_m;
uniform vec2 gate;
uniform vec4 glow : source_color;
uniform int terrain = 0;

// The shadow of the cutaway reads as a moat, with a narrow reflection
// under the two light posts. Keep this outside the walkable rectangle.
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * .1031);
	p3 += dot(p3,p3.yzx + 33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float noise(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	vec2 i = floor(p);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
// Only the exposed water around the hull. The centre must remain open
// for the stairwells, cellar and original room cutouts.
vec3 wake(vec2 p,float shore) {
	float t=TIME*.352;
	float ebb=noise(p*vec2(.74,2.681)+vec2(t*.3,-t*.67));
	float wind=noise(p*vec2(2.72,9.08)+vec2(-t,.87*ebb));
	float undulation=shore+.161*ebb+.107*wind;
	float swell=cos(undulation*14.125-ebb*2.41-wind*.312-t*3.);
	float foam=1.-smoothstep(.092,.267,abs(sin(.515+undulation*5.8-ebb*3.12-t)));
	float depth=smoothstep(.18,1.41,shore);
	vec3 sea=mix(vec3(.047,.235,.31),vec3(.023,.104,.211),smoothstep(.926,8.341,shore));
	sea+=vec3(.047,.214,.224)*(.436*wind+.187*ebb+.17*swell);
	sea+=vec3(.254,.72,.698)*foam*smoothstep(.469,.725,wind)*(1.-smoothstep(.162,2.537,shore));
	sea+=vec3(.314,.747,.732)*smoothstep(.863,.966,wind);
	sea*=mix(.453,1.,depth);
	return OUTPUT_IS_SRGB?sea:pow(max(sea,vec3(.0)),vec3(2.2));
}

vec3 shelf(vec2 p,vec2 edge) {
	float h = max(edge.x,edge.y);
	float bend=noise(p*vec2(.714,1.45));
	float cut=noise(p*vec2(2.87,3.14)+.59*bend);
	float facet=noise(p*vec2(8.24,15.7)+cut);
	float ledge=fract(h*.894+.227*bend+.13*cut);
	float seam=1.-smoothstep(.021,.065,abs(ledge-.753));
	vec3 base=vec3(.123,.159,.194);
	vec3 glint=vec3(.453,.833,.831);
	if (terrain==6) {
		base=vec3(.105,.284,.418);
	} else if (terrain==7) {
		base=vec3(.212,.084,.053);
		glint=vec3(1.,.319,.06);
	}
	float mineral=smoothstep(.492,.962,cut)*smoothstep(.48,.824,bend);
	vec3 col=base*(.47+.421*cut+.257*facet+.219*bend-.22*ledge)+glint*.518*seam*mineral;
	col*=mix(.36,1.,smoothstep(.006,1.354,h));
	col*=mix(1.,.453,smoothstep(2.1,7.34,h));
	return OUTPUT_IS_SRGB?col:pow(max(col,vec3(.0)),vec3(2.2));
}

void fragment() {
	if (terrain >= 4) {
		vec2 location = (UV-.5)*size_m;
		vec2 edge = abs(location)-(size_m*.5-vec2(20.));
		float distance_m = max(edge.x,edge.y);
		if (distance_m<0.) discard;
		if (terrain==4) {
			ALBEDO = wake(location,distance_m);
		} else {
			vec3 rim=shelf(location,edge);
			// A pool of light on the rock below each gate post.
			float cone=abs(abs(location.x-gate.x)-gate.y-.428);
			float fall=(1.-smoothstep(.047,1.078,cone))*(1.-smoothstep(.31,4.041,distance_m));
			rim+=glow.rgb*fall*step(.01,gate.y)*step(0.,location.y)*.105;
			ALBEDO=rim;
		}
	} else {
	vec2 p = vec2(UV.x-.5,UV.y)*size_m;
	vec2 side = vec2(abs(p.x-gate.x) - gate.y,p.y);
	float roll = noise(p*vec2(2.,4.2));
	float wave = noise(p*vec2(4.88,16.21)+vec2(0.,roll*.94));
	float reflectance = smoothstep(.61,.93,wave);
	vec3 deep = vec3(.009,.028,.033);
	vec3 light = vec3(.048,.14,.138);
	if (terrain == 1) {
		deep = vec3(.014,.029,.057);
		light = vec3(.06,.13,.2);
	} else if (terrain == 2) {
		deep = vec3(.006,.009,.024);
		light = vec3(.026,.063,.088);
	} else if (terrain == 3) {
		deep = vec3(.045,.008,.016);
		light = vec3(.29,.048,.012);
	}
	vec3 col = mix(deep,light,(.38*roll + .27*wave + .25*reflectance));
	float range_x = abs(side.x-.51+.259*(roll-.5));
	float pool = (1.-smoothstep(.03,1.25,range_x)) * (1. - smoothstep(1.1,5.62,p.y));
	float under = smoothstep(.0,.68, max(side.x,p.y-3.01));
	col += glow.rgb * pool * (.028 + .27*reflectance + .033*wave) * step(.01,gate.y);
	float depth = mix(.3,1.,under)*mix(.39,1.,smoothstep(.2,2.,p.y));
	col *= depth;
	float far_edge = min(10.-p.y, size_m.x*.5-abs(p.x));
	ALBEDO = col * smoothstep(.0,4.12,far_edge);
	}
}
