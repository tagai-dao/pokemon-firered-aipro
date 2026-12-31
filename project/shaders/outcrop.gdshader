shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// The same coordinates span a whole roof, even when the map used 66
// independent black strips. Use the actual triangles as the largest facets.
uniform int kind = 0;
varying vec3 rock;

void vertex() {
	rock = VERTEX;
}

float grain(vec2 p) {
	vec3 k = fract(vec3(p.xyx) * vec3(.1334,.1179,.1513));
	k += dot(k,k.yzx + 31.83);
	return fract((k.x+k.y)*k.z);
}

float vein(vec2 v) {
	vec2 grid = floor(v);
	vec2 p = fract(v);
	float a = grain(grid);
	float b = grain(grid+1.);
	float m = grain(grid+step(p.yx,p.xy));
	return a*(1.-max(p.x,p.y)) + m*abs(p.x-p.y) + b*min(p.x,p.y);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(rock),dFdy(rock)));
	if (n.y<0.) n *= -1.;
	float tilt = clamp(dot(n,normalize(vec3(-.65,.27,-.55))),-.4,.8);
	vec2 q = mat2(vec2(.958,.286),vec2(-.286,.958))*rock.xz;
	float flow = vein(q*vec2(.717,1.25));
	float broken = vein(q*vec2(1.952,3.782)+.553*flow);
	float chip = vein(q*vec2(6.522,10.423)+.42*broken);
	float salt = .272*chip+.514*broken+.214*flow;
	float front = 1.-smoothstep(.03,.791,UV.x);
	float face = .18+.42*tilt+.31*salt+.27*front+.115*(UV.y-.5);
	float line = abs(fract(1.71*q.y+.63*flow+.55*broken+.135*chip)-.516);
	float seam = 1.-smoothstep(.001,.032+min(.12,fwidth(line)),line);
	float quartz = seam*smoothstep(.633,.895,salt);
	float ledge = 1.-smoothstep(.028,.118,UV.x+.041*(broken-.5));
	vec3 low = vec3(.043,.065,.098);
	vec3 high = vec3(.245,.305,.34);
	vec3 mineral = vec3(.447,.736,.72);
	if (kind==1) {
		low = vec3(.033,.097,.181);
		high = vec3(.226,.553,.749);
		mineral = vec3(.615,.972,1.);
	} else if (kind==2) {
		low = vec3(.102,.046,.061);
		high = vec3(.339,.166,.122);
		mineral = vec3(1.,.469,.142);
		quartz += .33*seam*smoothstep(.419,.831,flow);
	}
	vec3 paint = mix(low,high,clamp(face,0.,1.));
	paint *= .87+.16*front+.177*chip-.159*seam;
	paint += mineral*(.616*quartz+ledge*(.037+.137*salt));
	ALBEDO = OUTPUT_IS_SRGB ? paint : pow(max(paint,vec3(.0)),vec3(2.2));
}
