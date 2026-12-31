shader_type spatial;
// Switch / Anime-PBR character & Pokemon shader:
// Properly attenuated multi-light cel shading so characters stay vibrant under both
// sunlight and multiple night streetlamps without ever blowing out to white.
render_mode cull_disabled;

uniform bool atlas_edges = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform sampler2D shiny_lut : filter_nearest, repeat_disable;
uniform int shiny_dex = 0;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness_val : hint_range(0.05, 1.0) = 0.65;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float spec_strength : hint_range(0.0, 1.5) = 0.26;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.24;
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.58, 0.82);
uniform vec3 rim_color : source_color = vec3(1.0, 0.91, 0.72);
uniform bool is_eye = false;
uniform vec2 eye_tile = vec2(0.0);
uniform bool eye_cover = false;
uniform float textile = 0.0;
uniform bool flesh = false;
uniform bool lining = false;
uniform int finish_kind = 0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hit_flash_color : source_color = vec3(1.0, 0.96, 0.88);
uniform bool controlled_body = false;
uniform vec4 fighter_sightline = vec4(0.0);
uniform float crowd_fade = 0.0;
varying flat float occlusion;
varying flat vec4 sight_view;

void vertex() {
	UV += eye_tile;
	occlusion = distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) < 0.01 ? crowd_fade : 0.;
	sight_view = vec4(0.0);
	if (fighter_sightline.w > 0.0 && distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) < 0.01) {
		sight_view = vec4((VIEW_MATRIX * vec4(fighter_sightline.xyz, 1.0)).xyz, fighter_sightline.w);
	}
}

// Bind-space coordinates travel with the skinned surface, including during
// flight or a camera orbit. Only the marked regional mesh uses these fields.
uniform int mark_count = 0;
uniform int mark_pose = 0;
uniform vec4 mark_centers[6];
uniform vec4 mark_shapes[6];
uniform vec4 lid_paint : source_color = vec4(1.0);

vec3 face_paint(vec3 c, vec3 point, inout float painted) {
	bool happy = mark_pose == 3;
	float close = mark_pose == 1 ? 0.48 : 1.0;
	for(int i=0; i<6; i++) {
		if (i >= mark_count) break;
		vec4 center = mark_centers[i];
		vec4 size = mark_shapes[i];
		vec3 p = point - center.xyz;
		vec2 tangent = vec2(cos(center.w), -sin(center.w));
		float z = dot(p.xz, vec2(-tangent.y,tangent.x));
		vec2 q = vec2(dot(p.xz,tangent),p.y);
		float cs = cos(size.z), sn = sin(size.z);
		q = vec2(cs*q.x+sn*q.y, -sn*q.x+cs*q.y)/size.xy;
		float radius = length(q);
		float extent = radius;
		if (size.w==0.) {
			vec2 sq=q*q;
			extent=sqrt(sqrt(dot(sq,sq)));
		}
		float edge = 1.-smoothstep(.91,1.12,extent);
		float depth = 1.-smoothstep(.77,1.22,abs(z)/(max(size.x,size.y)+3.));
		float mask = edge * depth;
		if(mask < .001) continue;
		if(size.w==3.) {
			// Faceted cores iris down, then bloom in warm concentric rings.
			float ring = 1.-smoothstep(.065,.15,abs(radius-.62));
			float spark = 1.-smoothstep(.035,.145,min(abs(q.x),abs(q.y)));
			vec3 glow = vec3(.79,.23,.075)*ring+vec3(.94,.71,.36)*spark*(1.-radius);
			c = mix(c,happy ? c+glow : c*(.28+.55*radius),mask*close);
		} else if(size.w==1.) {
			// Compound eyes preserve the facets of the original material.
			float crescent = abs(q.y+.29-.56*q.x*q.x);
			float shine = (1.-smoothstep(.03,.21,crescent))*(1.-smoothstep(.44,.85,abs(q.x)));
			c = mix(c,happy ? c+vec3(.81,.66,.46)*shine : c*(.34+.66*smoothstep(.05,.8,abs(q.y))),mask*close);
		} else if(size.w==2.) {
			float arc = q.y+(happy ? .74 : .16)*q.x*q.x;
			float gap = 1.-smoothstep(.34,.72,length(vec2(q.x*.74,arc*(happy ? .89 : 2.2))));
			vec3 tongue = mix(vec3(.085,.017,.046),vec3(.94,.34,.4),smoothstep(.07,.31,arc));
			c = mix(c,mix(c*.46,tongue,gap),mask*close);
		} else {
			float curve = happy ? .86*q.x*q.x-.27 : .16-.44*q.x*q.x;
			float line = (1.-smoothstep(.055,.115+min(.16,1.05/size.y),abs(q.y-curve))) *
				(1.-smoothstep(.52,.76,abs(q.x)));
			vec3 lid = lid_paint.rgb * (.94+.10*q.y);
			if(happy) lid += vec3(.17,.036,.023)*smoothstep(.06,.7,q.y);
			// Rounded upper and lower lids meet at the lash line.
			float shut = 1.-smoothstep(close*.97,close*1.2,1.-abs(q.y-curve));
			if(mark_pose!=1) shut=1.;
			painted=max(painted,mask*shut);
			vec3 ink = vec3(.064,.038,.074);
			if(size.w==4. && !happy) {
				c=mix(c,c*.69,mask*close);
			} else {
				c=mix(c,mix(lid,ink,line),mask*shut);
			}
		}
	}
	return c;
}

void fragment() {
	// A sewn inner shell may coincide with the outer surface. Its painted
	// back must not win the depth test as the garment bends.
	if (lining && !FRONT_FACING) { discard; }
	// Reveal only the portion of a nearby fighter between the lens and the
	// controlled body. Keep its silhouette and the rest of the mesh opaque.
	if (sight_view.w > 0.0) {
		vec3 target = sight_view.xyz;
		if (VERTEX.z > target.z + 0.04) {
			vec2 delta = VERTEX.xy * (target.z / min(VERTEX.z, -0.01)) - target.xy;
			float cover = 1.0 - smoothstep(0.79, 0.89, length(delta) / sight_view.w);
			float stipple = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.005837))));
			if (stipple < cover) { discard; }
		}
	}
	if (occlusion>0. && fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711,.005837)))) < occlusion) { discard; }
	if (eye_cover) { discard; }
	vec4 tex = use_tex ? texture(albedo_tex, UV) : vec4(1.0);
	// Lapras has black gutters and an unpadded eye island. Keep the eye intact.
	if (atlas_edges && use_tex) {
		vec2 uv = clamp(UV,vec2(0.001),vec2(0.999));
		tex = textureLod(albedo_tex,uv,0.0);
		if (!(uv.y > 0.81 && uv.x < 0.34)) {
			for (int i = 0; i < 4; i++) {
				vec2 dir = i < 2 ? vec2(1,0) : vec2(0,1);
				vec4 tap = textureLod(albedo_tex,clamp(uv+dir*(i%2==0?0.003:-0.003),vec2(0.001),vec2(0.999)),0.0);
				if (length(tap.rgb) > length(tex.rgb)*1.15) { tex = tap; }
			}
		}
	}
	if (tex.a * base_color.a < 0.45) {
		discard;
	}
	vec3 col = tex.rgb * base_color.rgb;
	float painted=0.;
	if (mark_count>0 && mark_pose>0) {
		col=face_paint(col,vec3(UV2,(COLOR.r-.5)*500.),painted);
	}
	// The local lookup stores display RGB at 16x16x16 sample points.
	// Apply the palette before lighting so animated face tiles, flashes
	// and soft highlights also work for shiny companions.
	if (shiny_dex > 0) {
		vec3 rgb = OUTPUT_IS_SRGB ? col : mix(1.055 * pow(max(col,vec3(0.)),vec3(1./2.4)) - .055, 12.92*col, lessThanEqual(col, vec3(.0031308)));
		ivec3 k = ivec3(round(clamp(rgb,vec3(0.),vec3(1.))*15.));
		vec3 mapped = texelFetch(shiny_lut,ivec2(k.r+k.b*16,(shiny_dex-1)*16+k.g),0).rgb;
		mapped = clamp(mapped + rgb - vec3(k)/15., vec3(0.), vec3(1.));
		col = OUTPUT_IS_SRGB ? mapped : mix(pow((mapped+.055)/1.055,vec3(2.4)),mapped/12.92,lessThanEqual(mapped,vec3(.04045)));
	}
	// Balanced vibrancy boost so characters & Pokemon read crisply against HD terrain.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = max(mix(vec3(luma), col, 1.06), vec3(0.0));
	// Soft-shoulder peak albedo rolloff above 0.66 so pale skin, forearms, cream bellies & white hats
	// retain nose/cheek/jaw relief and never blow out to chalky #F5F4E6 white.
	float peak = max(col.r, max(col.g, col.b));
	if (peak > 0.66) {
		float excess = peak - 0.66;
		float compressed = 0.66 + (excess / (1.0 + excess * 2.4)) * 0.42;
		col *= compressed / peak;
	}
	// Subtle downward crevice / ambient occlusion using world-space normal Y so chins,
	// under-arms, and wing joints have natural 3D sculptural depth.
	float world_ny = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float crevice_ao = mix(0.84, 1.0, smoothstep(-0.6, 0.4, world_ny));
	col *= crevice_ao;
	// Subtle anime silhouette contour at grazing angles for crisp 3D readability without crushing dark hair/vests.
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float contour = smoothstep(0.0, 0.20, ndv);
	col *= mix(0.90, 1.0, contour);
	// Resolve the weave only when the lens is close enough. Fade it out
	// before the fine diagonal repeats would shimmer in motion.
	float nap = 0.0;
	if (textile > 0.5) {
		float density = textile > 1.5 ? 219.0 : 168.0;
		vec2 fibre = UV * density;
		float band = 1.0 - smoothstep(0.09, 0.44, length(fwidth(fibre)));
		if (textile < 1.5) {
			vec2 rib = cos((fibre + vec2(fibre.y, -fibre.x) * 0.35) * 6.283185);
			nap = (rib.x * 0.42 + rib.y * 0.32 + rib.x * rib.y * 0.26) * band;
		} else {
			vec2 pore = fract(floor(fibre * 1.65) * vec2(0.1031,0.1030));
			pore += dot(pore, pore.yx + 31.421);
			nap = (fract((pore.x + pore.y) * pore.x) - 0.5) * band;
		}
		col *= (1.0 + nap * 0.095);
	}
	// A trainer eye tile includes a large area of skin. Match it to the
	// neighbouring cheek instead of coating that entire rectangle in glass.
	bool skin_pixel = flesh && (!is_eye || (tex.r-tex.b > .072 && tex.r > .18 && tex.g >= tex.b));
	bool lens_pixel = is_eye && !skin_pixel && painted<.5;
	if (skin_pixel) {
		float wrap = smoothstep(-0.72, 0.5, world_ny);
		col *= mix(vec3(1.041,0.942,0.893), vec3(1.025,0.99,0.951), wrap);
		// Compatibility accumulates the warm key and skylight in sRGB.
		// Preserve colour in pale forearms, cheeks and the hand on a pet.
		if (OUTPUT_IS_SRGB) {
			col *= mix(vec3(1.), vec3(.925,.887,.879), smoothstep(.43,.78,peak));
		}
	}
	// A soft horizon reflected in the clear coat, or a nap that catches
	// skylight at a grazing angle. Normal-based highlights follow the rig.
	vec3 polish = vec3(0.);
	float horizon = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL),0.)).y;
	float edge = (1. - ndv) * (1. - ndv);
	float band = smoothstep(.12, .57, horizon);
	vec3 skylight = vec3(.55, .79, 1.);
	if (lens_pixel) {
		float iris = smoothstep(.021,.12,peak) * (1. - smoothstep(.45,.82,peak));
		polish += skylight * iris * (.014 + band * .056);
	} else if (finish_kind == 1) {
		// Hair. A narrow broken line under a broad lobe. Attenuate the
		// parting detail as soon as its derivatives reach a pixel.
		float strand = UV.x * 465.;
		float parting = cos(strand + .61*sin(strand*.41)) * (1.-smoothstep(.6, 2.35, fwidth(strand)));
		float ribbon = abs(horizon - .63 + .029*parting);
		float wide = (1.-smoothstep(.015,.50,ribbon))*(.46+.54*ndv);
		float line = (1.-smoothstep(.005,.113,ribbon))*(.76+.24*parting);
		polish += (col + vec3(.09,.071,.066))*(wide*.115 + line*.109);
		polish += edge * skylight * .054;
		col *= .94 + parting*.031;
	} else if (finish_kind == 2) {
		float loft = smoothstep(-.36,.84,world_ny);
		polish += (col*.22+skylight*.065)*edge*(.40+.6*loft);
		col *= .95+.074*loft;
	} else if (finish_kind == 3) {
		float stripe = smoothstep(.39,.86,horizon);
		polish += skylight * (.162*edge + .032*stripe);
		col *= .957 + .043*band;
	} else if (finish_kind == 4) {
		float leaf = smoothstep(.0,.18,col.g-col.r);
		polish += vec3(.64,1.,.43)*leaf*edge*.083;
	} else if (finish_kind == 5) {
		float cap = smoothstep(.30,.47,world_ny);
		col *= .917 + .111*cap;
		polish += skylight*cap*.015;
	}
	if (skin_pixel) {
		polish += col*vec3(.059,.031,.04) * (1.-smoothstep(-.55,.35,world_ny));
	} else if (textile > .5) {
		polish += (.09*col+.037*skylight)*edge;
	}
	// Impact picks out the silhouette. Keep eyes, markings and fabric
	// readable in the middle of a close shot, even on critical hits.
	float flash_rim = pow(1. - ndv, 2.1);
	float flash = hit_flash * (is_eye ? .21 : 1.);
	ALBEDO = mix(col, hit_flash_color, flash * (.084 + .24 * flash_rim));
	ROUGHNESS = skin_pixel || painted>.5 ? .78 : roughness_val - nap * 0.069;
	METALLIC = metallic_val;
	SPECULAR = lens_pixel ? 0.85 : 0.26;
	// Soft sky bounce keeps facial planes readable under hats and foliage.
	vec3 bounce = mix(vec3(0.048, 0.034, 0.029), vec3(0.025, 0.045, 0.072), smoothstep(-0.6, 0.65, world_ny));
	vec3 em = lens_pixel ? (col * 0.12) : col * bounce;
	if (skin_pixel) { em += col * vec3(0.088,0.044,0.029) * (0.4 + ndv * 0.6); }
	// Camera fill separates the controlled body from a larger fighter's shadow.
	if (controlled_body && !is_eye) {
		em += col * (0.17 + 0.16 * (1.0 - peak)) + vec3(0.05, 0.20, 0.26) * pow(1.0 - ndv, 3.0);
	}
	em += hit_flash_color * flash * (.105 + flash_rim * .89);
	EMISSION = em + polish * (OUTPUT_IS_SRGB ? .72 : 1.);
}

void light() {
	// Strictly gate every contribution by ATTENUATION so distant/multiple OmniLights
	// never accumulate shadow_tint or rim light into blown-out white silhouettes.
	if (ATTENUATION <= 0.0001) {
		// No light reaches this fragment from this source.
	} else {
		float raw_ndl = dot(NORMAL, LIGHT);
		// Sculpted Switch/Let's Go anime cel shading: soft cel terminator + subtle midtone curvature
		// so noses, cheeks, and Pokemon torsos keep crisp 3D relief instead of flat midtones.
		float cel = smoothstep(-0.08, 0.22, raw_ndl);
		float form_grad = smoothstep(-0.15, 0.88, raw_ndl);
		float hi_band = smoothstep(0.58, 0.82, raw_ndl);
		vec3 cool_shadow = shadow_tint * 0.42;
		vec3 lit_band = vec3(0.67, 0.66, 0.65)
			+ vec3(0.14, 0.14, 0.13) * form_grad
			+ vec3(0.05, 0.05, 0.04) * hi_band;
		vec3 light_term = mix(cool_shadow, lit_band, cel);
		// Warm organic subsurface/skin scatter (#E8B89A in linear space) right along the cel terminator
		// so faces, hands, and Pokemon bodies have soft Switch warmth instead of chalky transitions.
		float sss_band = smoothstep(-0.18, 0.08, raw_ndl) * (1.0 - smoothstep(0.08, 0.36, raw_ndl));
		vec3 warm_sss_linear = vec3(0.807, 0.479, 0.323); // #E8B89A -> linear
		light_term += warm_sss_linear * sss_band * 0.22;

		vec3 next_diff = DIFFUSE_LIGHT + LIGHT_COLOR * light_term * ATTENUATION * (1.0 / PI);
		// Keep the same response in shade and on native HDR targets.
		float knee = OUTPUT_IS_SRGB ? (flesh ? .56 : .65) : .72;
		float diff_peak = max(next_diff.r, max(next_diff.g, next_diff.b));
		if (diff_peak > knee) {
			float d_excess = diff_peak - knee;
			float d_comp = knee + (d_excess / (1.0 + d_excess * 3.0)) * (OUTPUT_IS_SRGB ? .42 : .18);
			next_diff *= d_comp / diff_peak;
		}
		DIFFUSE_LIGHT = min(next_diff, vec3(0.86));

		// Crisp stylized Blinn-Phong specular band (restrained on skin/cloth, glossy on eyes/metal).
		vec3 half_v = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, half_v), 0.0);
		bool optical = is_eye && ROUGHNESS < .48;
		float gloss = optical ? 84.0 : mix(50.0, 10.0, roughness_val);
		float highlight = pow(ndh, gloss);
		float spec = mix(highlight, smoothstep(0.46, 0.82, highlight), optical ? 0.8 : 0.32) * (flesh && !optical ? .08 : spec_strength) * ATTENUATION;
		SPECULAR_LIGHT += LIGHT_COLOR * spec * (optical ? 0.42 : 0.07);

		// Refined, warm grazing Fresnel rim light (tight edge, cleanly capped so Charizard & Red
		// never get a blown-out #FFF6B0 halo).
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = smoothstep(0.22, 0.72, pow(1.0 - ndv, 4.2));
		float rim_mask = fresnel * smoothstep(0.04, 0.52, raw_ndl + 0.10) * ATTENUATION;
		vec3 sun_rim_linear = vec3(1.0, 0.807, 0.480); // #FFE8B8 in linear space
		vec3 sun_rim = mix(rim_color, sun_rim_linear, 0.75);
		float rim_gain = clamp(rim_strength * 0.68, 0.06, 0.28);
		float spec_cap = optical ? 0.32 : 0.21;
		SPECULAR_LIGHT = min(SPECULAR_LIGHT + LIGHT_COLOR * sun_rim * rim_mask * rim_gain, vec3(spec_cap));
	}
}
