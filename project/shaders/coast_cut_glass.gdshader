shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform bool ice=false;
varying vec3 p;
void vertex() {
	p=VERTEX-vec3(-.11,1.072,.089);
}
float spot(vec2 at) {
	vec3 q=fract(at.xyx*vec3(.2191,.1837,.2073));
	q+=dot(q,q.yzx+16.73);
	return fract((q.z+q.y)*q.x);
}
void fragment(){
	vec3 n=normalize(NORMAL);
	float rim=pow(1.-clamp(abs(dot(n,VIEW)),0.,1.),2.72);
	vec3 r=reflect(-VIEW,n);
	float canopy=smoothstep(.91,.982,dot(r,normalize(vec3(.557,.359,.271))));
	float spill=smoothstep(.928,.999,dot(r,normalize(vec3(-.765,.455,.033))));
	float sparkle=canopy*.706+spill*.679+rim*.793;
	vec3 gleam=vec3(.95,1.,1.);
	if(ice){
		float edge=clamp(sparkle*.79+.265*abs(r.y)+.16*abs(r.x),0.,1.);
		ALBEDO=mix(vec3(.076,.477,.713),gleam,edge*.803+.054);
		ALPHA=.634+.341*edge;
	}else{
		// Condensation is attached to the actual curved shell, so it stays put
		// as the glass travels from the press to the lacquered stand.
		vec2 map=vec2(atan(p.x,p.z)*.074,p.y)*vec2(79.,76.);
		vec2 cell=floor(map);
		float dice=spot(cell);
		vec2 f=fract(map)-.25-.51*vec2(dice,spot(cell+17.6));
		f.y*=.842;
		float bead=1.-smoothstep(.035+.079*dice,.053+.13*dice,length(f));
		bead*=smoothstep(.153,.67,spot(cell+1.5))*(1.-smoothstep(.116,.155,p.y))*smoothstep(0.,.032,p.y);
		float pin=pow(max(0.,1.-length(f-vec2(.031,-.052))*10.),2.);
		float edge=max(smoothstep(.148,.158,p.y),1.-smoothstep(-.015,.002,p.y));
		float alpha=.029+.377*sparkle+.211*edge+.108*rim+bead*(.179+.701*pin);
		ALBEDO=mix(vec3(.41,.775,.817),gleam,clamp(.338+sparkle+pin-bead*.399,.0,1.));
		ALPHA=clamp(alpha,.0,.836)*(FRONT_FACING?1.:.573);
	}
}
