shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bedding : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 slope;
varying vec2 lane;
float chance(vec2 s) {
	vec3 q=fract(vec3(s.xyx)*vec3(.114,.517,.275));
	q+=dot(q,q.zxy+37.61);
	return fract((q.x+q.y)*q.z);
}
float haze(vec2 u) {
	vec2 a=floor(u),t=fract(u);
	t=t*t*(3.-2.*t);
	return mix(mix(chance(a),chance(a+vec2(1.,0.)),t.x),mix(chance(a+vec2(.0,1.)),chance(a+1.),t.x),t.y);
}
void vertex(){
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	slope=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	lane=UV;
}
void fragment(){
	vec2 uv=p.xz;
	float clumps=haze(uv*.89);
	float patch=haze(uv*.232);
	float speck=haze(uv*6.22);
	vec3 dirt=texture(grain,uv*.172).rgb;
	vec3 cliff=texture(bedding,vec2(p.x*.119+p.z*.082,-p.y*.194)).rgb;
	if(OUTPUT_IS_SRGB){dirt=pow(dirt,vec3(2.2));cliff=pow(cliff,vec3(2.2));}
	vec3 light=mix(vec3(.982,.69,.342),vec3(.641,.404,.202),patch*.73+clumps*.18);
	vec3 soil=mix(dirt,light,.58);
	float rad=lane.x+.32*(speck-.5)+.42*(clumps-.5)+.46*(patch-.48);
	float outer=smoothstep(-.11,.36,rad);
	vec3 sod=mix(vec3(.073,.258,.026),vec3(.441,.682,.057),patch*.61+clumps*.29+speck*.135);
	sod*=.85+.27*speck+.164*clumps;
	sod+=vec3(.081,.068,.015)*smoothstep(.73,.856,clumps*.39+speck*.623);
	soil*=.97+.053*speck-.086*smoothstep(-.82,-.176,rad);
	vec3 color=mix(soil,sod,outer);
	color=mix(color,vec3(.67,.507,.29)*(.719+.46*clumps),smoothstep(102.,119.,p.x)*.783);
	float steep=(1.-smoothstep(.56,.84,slope.y))*(.82+.28*clumps);
	color=mix(color,cliff*vec3(.963,1.05,.88),clamp(steep,0.,1.));
	// The first three metres overlap the existing dirt path on level ground.
	if(p.x<22.05 && (rad>.096 || p.x<11.73+.32*speck)) discard;
	ALBEDO=OUTPUT_IS_SRGB?pow(color,vec3(.506)):color;
	ROUGHNESS=.923;
}
