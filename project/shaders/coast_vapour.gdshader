shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool ember = false;
uniform float hit_flash = 0.0;
uniform vec3 hit_flash_color : source_color = vec3(1.0);
uniform float crowd_fade = 0.0;
uniform int shiny_dex = 0;
varying vec3 local;
void vertex() {
	local=VERTEX;
}
void fragment() {
	float pulse=sin(TIME*1.82+local.y*6.2+local.z*2.35);
	vec2 uv=UV;
	if(ember){
		uv.y+=TIME*.32+.084*sin(uv.x*3.1+TIME*2.78);
		uv.x+=.114*pulse;
	}
	vec4 tex=texture(albedo_tex, uv);
	float rim=pow(clamp(1.0-dot(normalize(NORMAL),normalize(VIEW)),.0,1.),1.6);
	vec3 dye=tex.rgb;
	if (shiny_dex==92) dye=mix(dye,dye.bgr,.74);
	if (shiny_dex==109) dye=mix(dye,dye.rbg,.6);
	ALBEDO=dye;
	ROUGHNESS=1.;
	SPECULAR=.0;
	EMISSION=mix(dye*(.54+rim*.31),hit_flash_color,hit_flash);
	ALPHA=tex.a*(.28+1.21*rim+.041*pulse)*(1.-crowd_fade);
	if(ember){
		EMISSION=mix(dye*1.08+vec3(.07,.016,.002),hit_flash_color,hit_flash);
		ALPHA=clamp(tex.a*1.61-.14+.09*pulse,0.,1.)*(1.-crowd_fade);
	}
}
