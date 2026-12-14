shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_uv_maps = false;
uniform bool use_emissive_map = false;
uniform float emissive_strength : hint_range(0.0, 6.0) = 1.8;
uniform float uv_scale = 1.65;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.35;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_scale : hint_range(0.2, 1.6) = 1.0;
uniform vec3 rim_color : source_color = vec3(0.45, 0.36, 0.32);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.28;

// Baked vertex-color weathering (R = raytraced AO, G = curvature/ridge, B = height grime)
uniform float vertex_ao_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cavity_color : source_color = vec3(0.055, 0.042, 0.030);
uniform vec3 grime_color : source_color = vec3(0.075, 0.062, 0.048);
uniform float ridge_highlight : hint_range(0.0, 0.5) = 0.0;
uniform float mottle_strength : hint_range(0.0, 1.0) = 0.0;

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float telegraph_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 telegraph_color : source_color = vec3(1.0, 0.35, 0.08);

// Death VFX modes: 0 = alive, 1 = burn to ash, 2 = melt, 3 = arcane shatter
uniform int death_mode = 0;
uniform float death_progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 enemy_origin = vec3(0.0);
uniform vec3 death_tint : source_color = vec3(1.0, 0.42, 0.06);

varying vec3 v_local_pos;
varying vec3 v_local_norm;
varying vec3 v_world_pos;
varying vec4 v_vert_col;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 3; i++) {
		v += a * noise3(p);
		p = p * 2.07 + vec3(17.1, 31.7, 11.3);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = normalize(NORMAL);
	v_vert_col = COLOR;
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	if (death_mode == 1 && death_progress > 0.001) {
		// Subtle searing heat-tremble while immolating
		float trem = sin(TIME * 34.0 + world_p.y * 14.0) * 0.007 * (1.0 - death_progress);
		VERTEX += NORMAL * trem;
		world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	} else if (death_mode == 2 && death_progress > 0.001) {
		// Coherent world-space melt down onto enemy_origin.y + radial puddle ooze
		float h = max(0.0, world_p.y - enemy_origin.y);
		float melt_t = clamp(death_progress / 0.84, 0.0, 1.0);
		float drip = 0.80 + 0.40 * sin(world_p.x * 5.2 + world_p.z * 4.7 + TIME * 4.2);
		float drop = clamp(melt_t * melt_t * drip, 0.0, 1.0);
		vec2 radial = world_p.xz - enemy_origin.xz;
		float rlen = length(radial);
		vec2 rdir = (rlen > 0.001) ? (radial / rlen) : vec2(1.0, 0.0);
		world_p.xz += rdir * drop * (0.20 + h * 0.42);
		float ripple = 0.018 * sin(world_p.x * 8.0 + world_p.z * 7.0 + TIME * 6.5) * (1.0 - melt_t * 0.6);
		world_p.y = mix(world_p.y, enemy_origin.y + 0.032 + ripple, drop);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world_p, 1.0)).xyz;
	} else if (death_mode == 3 && death_progress > 0.001) {
		// Pressurized arcane fracture swell before shattering
		VERTEX += NORMAL * (death_progress * 0.026);
		world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}

	v_world_pos = world_p;
}

vec4 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	vec4 x_s = texture(tex, p.zy * uv_scale);
	vec4 y_s = texture(tex, p.xz * uv_scale);
	vec4 z_s = texture(tex, p.xy * uv_scale);
	return x_s * w.x + y_s * w.y + z_s * w.z;
}

void fragment() {
	vec3 alb;
	vec3 nrm;
	float rgh;
	float ao;
	if (use_uv_maps) {
		alb = texture(albedo_tex, UV).rgb * tint.rgb;
		nrm = texture(normal_tex, UV).rgb;
		rgh = clamp(texture(roughness_tex, UV).r * roughness_scale, 0.08, 0.98);
		ao = texture(ao_tex, UV).r;
	} else {
		vec3 w = pow(abs(v_local_norm), vec3(4.0));
		w /= max(w.x + w.y + w.z, 0.0001);
		alb = tri_sample(albedo_tex, v_local_pos, w).rgb * tint.rgb;
		nrm = tri_sample(normal_tex, v_local_pos, w).rgb;
		rgh = clamp(tri_sample(roughness_tex, v_local_pos, w).r * roughness_scale, 0.08, 0.98);
		ao = tri_sample(ao_tex, v_local_pos, w).r;
	}

	// Subtle Fresnel rim so enemy silhouettes read clearly in torchlit halls
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.2);

	vec3 final_alb = alb * mix(0.68, 1.08, ao);
	float final_met = metallic_val;
	float final_rgh = rgh;
	float final_ao = ao;
	float rim_mask = 1.0;

	if (mottle_strength > 0.001) {
		float mot = fbm3(v_local_pos * 7.2);
		vec3 stain_tint = mix(vec3(0.62, 0.54, 0.42), vec3(1.06, 1.02, 0.94), smoothstep(0.25, 0.78, mot));
		final_alb *= mix(vec3(1.0), stain_tint, mottle_strength);
	}

	if (vertex_ao_strength > 0.001) {
		float bake_ao = mix(1.0, clamp(v_vert_col.r, 0.02, 1.0), vertex_ao_strength);
		float bake_curv = v_vert_col.g;
		float bake_grime = clamp(v_vert_col.b, 0.0, 1.0) * vertex_ao_strength;

		// Crush & stain deep anatomical cavities (eye sockets, teeth gaps, ribcage interior)
		float cav = pow(1.0 - bake_ao, 1.35);
		final_alb = mix(final_alb, cavity_color, cav * 0.82);
		final_alb *= mix(0.26, 1.04, bake_ao);

		// Worn dry ridges catch subtle specular while crevices stay matte
		float ridge = smoothstep(0.54, 0.90, bake_curv) * vertex_ao_strength;
		final_alb *= (1.0 + ridge * ridge_highlight * 0.42);
		final_rgh = clamp(final_rgh - ridge * ridge_highlight * 0.34 + cav * 0.24, 0.12, 0.98);

		// Grave-soil grime creeping up shins & lower tattered hems
		final_alb = mix(final_alb, grime_color, bake_grime * 0.60);
		final_rgh = mix(final_rgh, 0.95, bake_grime * 0.55);

		final_ao = min(ao, bake_ao);
		rim_mask = smoothstep(0.22, 0.80, bake_ao);
	}

	vec3 em = rim_color * fresnel * rim_strength * rim_mask;
	if (use_emissive_map) {
		em += texture(emissive_tex, UV).rgb * emissive_strength;
	}
	em += vec3(1.0, 0.25, 0.14) * hit_flash * 2.2;
	em += telegraph_color * fresnel * telegraph_glow * 1.45;

	if (death_mode == 1 && death_progress > 0.001) {
		// Burn to Ash: procedural 3D noise dissolve with molten ember front + charred ash rim
		float n = fbm3(v_world_pos * 2.65);
		float h_bias = clamp((v_world_pos.y - enemy_origin.y) * 0.13, 0.0, 0.24);
		float burn_val = n * 0.78 + h_bias;
		float thresh = death_progress * 1.14;
		if (burn_val < thresh) {
			discard;
		}
		float edge = burn_val - thresh;
		float char_mask = 1.0 - smoothstep(0.04, 0.26, edge);
		final_alb = mix(final_alb, vec3(0.03, 0.025, 0.025), char_mask * 0.92);
		final_rgh = mix(final_rgh, 0.96, char_mask);
		if (edge < 0.15) {
			float hot = 1.0 - smoothstep(0.0, 0.15, edge);
			vec3 fire_col = mix(vec3(0.95, 0.14, 0.02), vec3(1.0, 0.58, 0.06), smoothstep(0.0, 0.65, hot));
			fire_col = mix(fire_col, vec3(1.0, 0.96, 0.72), smoothstep(0.72, 1.0, hot));
			em += fire_col * (hot * 6.8);
		}
	} else if (death_mode == 2 && death_progress > 0.001) {
		// Corrosive / Molten Melt: glossy slag transformation + bubbling glowing veins
		float m = clamp(death_progress, 0.0, 1.0);
		float bub = fbm3(v_world_pos * 4.4 + vec3(0.0, TIME * 1.6, 0.0));
		if (death_progress > 0.76) {
			float fade_t = (death_progress - 0.76) / 0.24;
			if (bub < fade_t * 1.08) {
				discard;
			}
		}
		final_alb = mix(final_alb, death_tint * 0.22, m * 0.88);
		final_rgh = mix(final_rgh, 0.10, m);
		final_met = mix(final_met, 0.22, m);
		float vein = smoothstep(0.42, 0.72, bub);
		em += death_tint * (vein * 3.6 + fresnel * 1.4) * m;
	} else if (death_mode == 3 && death_progress > 0.001) {
		// Arcane Shatter: glowing cyan-violet fracture veins ramping to detonation
		float c = abs(fbm3(v_world_pos * 5.0) - 0.5);
		float crack = 1.0 - smoothstep(0.0, 0.045 + death_progress * 0.095, c);
		vec3 arc_col = mix(vec3(0.38, 0.86, 1.0), vec3(0.78, 0.34, 1.0), 0.45);
		final_alb = mix(final_alb, vec3(0.18, 0.22, 0.34), death_progress * 0.65);
		final_rgh = mix(final_rgh, 0.18, death_progress);
		em += arc_col * (crack * 6.2 + fresnel * 2.6 + death_progress * 1.2) * death_progress;
	}

	ALBEDO = final_alb;
	METALLIC = final_met;
	ROUGHNESS = final_rgh;
	AO = final_ao;
	AO_LIGHT_AFFECT = 0.85;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	EMISSION = em;
}
