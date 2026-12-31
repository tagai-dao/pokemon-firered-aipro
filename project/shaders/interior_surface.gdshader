shader_type spatial;
// Interior room surfaces (floor, walls, skirting) in the HD-2D language: the texture is tiled
// in world space (nearest), pixel-quantised, with a little large-scale tint noise so big flat
// planes don't look dead, and the same 3-band soft diffuse the props use. Replaces the plain
// StandardMaterial3D in scripts/room.gd.
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tiles_per_meter = 0.5;
uniform int finish = 0;
// 1 ceramic, 2 timber, 3 stone, 4 painted wall, 5 metal, 6 recessed cave wall.
uniform float noise_amount = 0.05;
// xz centre + half extents of the room. Only the two main surface
// materials receive these, leaving puzzle markings and trim untouched.
uniform vec4 hall = vec4(0.);
uniform vec2 gate;
uniform vec4 wash : source_color;
uniform vec4 glow : source_color;
uniform int masonry = 0;
uniform bool is_floor = false;
uniform bool ice_sheet = false;
uniform bool runner = false;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec3 p) {
	p = fract(p * .1031);
	p += dot(p, p.zyx+31.32);
	return fract((p.x+p.y)*p.z);
}
float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 t = smoothstep(0.,1.,fract(p));
	return mix(mix(hash(vec3(i,1)),hash(vec3(i+vec2(1,0),1)),t.x),
			mix(hash(vec3(i+vec2(0,1),1)),hash(vec3(i+1.,1)),t.x), t.y);
}
float inlay(float v,float span,float aa) {
	return 1.-smoothstep(max(.0,span-aa),span+aa,abs(v));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(world_normal);
	vec3 c = vec3(1.0);
	vec2 p = world_pos.xz - hall.xy;
	float aa = clamp(length(fwidth(world_pos.xz))*.45,.0025,.11);
	float polish = 0.;
	if (finish == 1 || finish == 2 || finish == 3 || finish == 5) {
		vec2 tile_size = finish == 2 ? vec2(3.7, 0.82) : (finish == 3 ? vec2(0.94, 0.94) : vec2(1.35));
		vec2 grid = world_pos.xz * tile_size;
		if (finish == 2) {
			grid.y += mod(floor(grid.x), 3.0) * 0.31;
		}
		vec2 tile = fract(grid);
		vec2 edge = min(tile, 1.0 - tile);
		float inset = min(edge.x,edge.y);
		float seam = smoothstep(max(0.,.012-aa),.012+aa, inset);
		float bevel = 1.-smoothstep(.018,.043+aa,inset);
		float facing = edge.y<edge.x ? sign(.5-tile.y) : sign(.5-tile.x);
		polish = bevel * (facing * .062 + .013);
		float variation = hash(vec3(floor(grid), 7.0));
		vec3 light = vec3(0.88, 0.91, 0.87);
		vec3 dark = vec3(0.71, 0.79, 0.80);
		if (finish == 2) {
			light = vec3(0.68, 0.43, 0.23);
			dark = vec3(0.49, 0.28, 0.15);
		} else if (finish == 3) {
			light = vec3(0.53, 0.53, 0.47);
			dark = vec3(0.36, 0.40, 0.38);
		} else if (finish == 5) {
			light = vec3(0.68, 0.73, 0.76);
			dark = vec3(0.46, 0.51, 0.56);
		}
		c = mix(dark * 0.692, mix(dark, light, .2 + .66*variation), seam);
		if (finish == 2) {
			float streak = grain(p * vec2(9.8,.85));
			float pores = grain(vec2(p.x*42.+2.3*streak,p.y*2.3));
			c *= (.836 + .195 * streak + .113 * pores);
		} else if (finish == 3 || finish == 1) {
			float sediment = grain(p * 3.09);
			float fleck = grain(p * 22.32);
			c *= (.88 + .157 * sediment + .092 * fleck);
		}
		c *= 1.+polish;
	} else if (finish == 4) {
		c = vec3(0.88, 0.92, 0.91);
	} else if (use_tex) {
		if (an.y > max(an.x, an.z)) {
			c = texture(albedo_tex, world_pos.xz * tiles_per_meter).rgb;
		} else if (an.x > an.z) {
			c = texture(albedo_tex, world_pos.zy * tiles_per_meter).rgb;
		} else {
			c = texture(albedo_tex, world_pos.xy * tiles_per_meter).rgb;
		}
	}
	c *= tint.rgb;
	EMISSION = vec3(0.);
	if (masonry > 0) {
		vec2 d = hall.zw-abs(p);
		float border = min(d.x,d.y);
		vec2 opening = vec2(abs(p.x-gate.x)-gate.y,hall.w-p.y);
		float door = (1.-smoothstep(-.07,.28,opening.x)) * step(.01,gate.y) * step(.0,p.y);
		if (is_floor && an.y>.5) {
			// A border broken at the doorway, carried around all four walls.
			float mask = (1.-door) * smoothstep(-.05,.0,border);
			float occ = mix(.71,1.,smoothstep(-.02,1.01,border));
			c *= mix(1.,occ,mask);
			if (masonry != 2) {
				float band = inlay(border-.435,.172,aa);
				float lines = inlay(abs(border-.435)-.154,.016,aa);
				float along = (d.x<d.y) ? p.y : p.x;
				float diamond = abs(fract(along/.817+.5)-.5)*.817 + abs(border-.435);
				float mark = inlay(diamond-.093,.016,aa);
				vec3 stone = mix(c*.64,wash.rgb,.32);
				c = mix(c,stone,band*mask);
				c = mix(c,mix(vec3(.68,.42,.193),glow.rgb,.14),(.72*lines+mark*band)*mask);
				float fade = 1.-smoothstep(1.22,4.,border);
				c *= mix(vec3(1.),wash.rgb*1.6+.78,.25*fade);
			} else {
				float vein = grain(p*vec2(.71,1.62));
				float lichen = grain(p*vec2(4.1,6.3)+vec2(.4,vein));
				// Sedimentary bands break up the two-metre source tiles.
				float cut = grain(p*vec2(1.34,3.84)+vec2(vein,.31*lichen));
				float tone = smoothstep(.434,.57,cut);
				float slate = smoothstep(.31,.8,vein+.27*lichen);
				c = mix(c, c*vec3(.93,1.11,1.16), .43*slate);
				c *= .65 + .23*vein + .17*lichen + .172*tone + .071*slate;
				c += vec3(.034,.039,.043) * smoothstep(.765,.879,cut) * smoothstep(.59,.842,lichen);
				if (ice_sheet) {
					// Cold, translucent seams below the existing ice texture.
					vec2 facet = mat2(vec2(.866,.5),vec2(-.5,.866))*p;
					float split = abs(fract(facet.x*.47 + .069*cut + .357*vein)-.5);
					float seam = 1.-smoothstep(.002,.012+aa*.483,split);
					float run = seam*smoothstep(.437,.83,lichen);
					c *= vec3(.938,.977,.994) + .048*tone;
					c += vec3(.139,.189,.182)*run;
					// The compatibility framebuffer clips bright albedo before
					// post-processing. Tame the ice, preserving the trainer lights.
					if (OUTPUT_IS_SRGB) c *= vec3(.526,.581,.611);
				}
			}
			float pool = length(vec2((opening.x-.56)*.86,opening.y+.23));
			float bounce = 1.-smoothstep(.25,2.83,pool);
			EMISSION = glow.rgb * bounce * bounce * step(.01,gate.y) * (masonry==2 ? .049 : .116);
		} else if (!is_floor && an.y < .52) {
			float foot = smoothstep(.0,.57,UV.y);
			c *= .78 + .22 * foot;
			if (masonry != 2) {
				c = mix(c,wash.rgb,.05);
			}
		}
	}
	if (runner) {
		vec2 q = abs(UV-.5);
		float rail = inlay(q.x-.461,.008,.006);
		float end = inlay(q.y-.394,.018,.012)*step(.455,q.x);
		float trim = inlay(UV.y-.114,.016,.01)*step(q.x,.461);
		float grain_v = sin((UV.x*1.6+UV.y)*106.)*.024;
		c = mix(tint.rgb*(1.+grain_v),vec3(.8,.48,.183),max(rail,max(trim,end)));
		EMISSION = c*.056;
	}
	if (finish == 6) {
		c *= mix(0.43, 1.0, smoothstep(0.0, 0.52, UV.y));
		// Indirect sky bounce keeps the recess readable above the lamp cut-off.
		EMISSION = c * 0.37 + vec3(0.008, 0.013, 0.022);
	}
	ALBEDO = c;
	ROUGHNESS = finish == 1 || finish == 5 ? 0.61 : 0.91;
}
// No custom light(): Godot only applies a light's projector (cookie) through the built-in
// lighting path, and the room surfaces must receive the window cookie. The 3-band toon look
// stays on the props (shaders/prop_stylize.gdshader).
