shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float albedo_boost = 1.48;
uniform float uv_scale = 0.28;
uniform float normal_strength = 1.15;
uniform float metallic_val = 0.0;
uniform float roughness_scale = 1.0;
uniform float ao_strength = 0.85;
uniform float floor_grime_height = 1.35;
uniform float floor_grime_strength = 0.32;
uniform float weathering_strength = 0.0;
uniform float streak_strength = 0.0;
uniform vec4 patina_color : source_color = vec4(0.34, 0.21, 0.13, 1.0);
uniform float ceiling_soot_strength = 0.0;
uniform float damp_sheen_strength = 0.0;
uniform bool use_emissive = false;
uniform float emissive_energy = 2.6;
uniform float emissive_pulse_speed = 2.2;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float _hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float _vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = _hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = _hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = _hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = _hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = _hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = _hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = _hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = _hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float _fbm3(vec3 p) {
	return _vnoise3(p) * 0.65 + _vnoise3(p * 2.13 + vec3(17.1, 31.7, 9.4)) * 0.35;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec4 triplanar_sample(sampler2D tex, vec3 p, vec3 w) {
	vec4 cx = texture(tex, p.zy * uv_scale);
	vec4 cy = texture(tex, p.xz * uv_scale);
	vec4 cz = texture(tex, p.xy * uv_scale);
	return cx * w.x + cy * w.y + cz * w.z;
}

vec3 unpack_normal(vec3 n) {
	return normalize(vec3((n.xy * 2.0 - 1.0) * normal_strength, n.z * 2.0 - 1.0));
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	vec3 w = pow(abs(wn), vec3(6.0));
	w /= max(w.x + w.y + w.z, 0.0001);

	vec3 alb = triplanar_sample(albedo_tex, v_world_pos, w).rgb * albedo_tint.rgb * albedo_boost;
	float rough = triplanar_sample(roughness_tex, v_world_pos, w).r * roughness_scale;
	float ao = mix(1.0, triplanar_sample(ao_tex, v_world_pos, w).r, ao_strength * 0.72);
	float metal = metallic_val;

	// World-space macro weathering, mineral staining, rust patina & vertical runoff streaks
	float wall_mask = 1.0 - abs(wn.y);
	float floor_m = clamp(wn.y, 0.0, 1.0);
	if (weathering_strength > 0.001) {
		float macro_n = _fbm3(v_world_pos * 0.22);
		float detail_n = _vnoise3(v_world_pos * 1.15 + vec3(4.2, 8.7, 2.9));
		// Strong damp / aged mineral mottling that breaks up repeating tile uniformity
		float mottle = (macro_n - 0.5) * 0.60 + (detail_n - 0.5) * 0.24;
		alb *= clamp(1.0 + mottle * weathering_strength, 0.35, 1.32);
		rough += (0.5 - macro_n) * 0.32 * weathering_strength;

		// Deep rust / moss / dirt patina blotches
		float pat_mask = smoothstep(0.46, 0.80, macro_n * 0.68 + detail_n * 0.42) * weathering_strength;
		alb = mix(alb, alb * patina_color.rgb * 1.15, pat_mask * 0.78);
		alb *= (1.0 - pat_mask * 0.22);
		rough = mix(rough, clamp(rough + 0.22, 0.25, 0.98), pat_mask * 0.78);
		metal = mix(metal, metal * 0.28, pat_mask * 0.80);

		// Heavy floor dirt, ground-in ash & mud accumulation
		if (floor_m > 0.25) {
			float dirt_n = _fbm3(v_world_pos * 0.48 + vec3(13.4, 2.1, 7.9));
			float dirt_fine = _vnoise3(v_world_pos * 2.1 + vec3(5.3, 1.7, 11.2));
			float dirt_mask = smoothstep(0.40, 0.76, dirt_n * 0.70 + dirt_fine * 0.38) * floor_m * weathering_strength;
			vec3 mud_col = patina_color.rgb * 0.55;
			alb = mix(alb, mud_col, dirt_mask * 0.52);
			alb *= (1.0 - dirt_mask * 0.26);
			rough = mix(rough, 0.95, dirt_mask * 0.65);
		}

		// Heavy vertical seepage, mildew & rust runoff streaks on walls
		if (streak_strength > 0.001 && wall_mask > 0.05) {
			vec3 sp = vec3(v_world_pos.x * 1.25, v_world_pos.y * 0.16, v_world_pos.z * 1.25);
			float st = _fbm3(sp);
			float st_fine = _vnoise3(vec3(v_world_pos.x * 3.2, v_world_pos.y * 0.28, v_world_pos.z * 3.2));
			float streak_mask = smoothstep(0.46, 0.80, st * 0.66 + st_fine * 0.44) * wall_mask * streak_strength;
			alb = mix(alb, alb * patina_color.rgb * 0.88, streak_mask * 0.78);
			alb *= (1.0 - streak_mask * 0.44);
			rough = mix(rough, clamp(rough + 0.16, 0.25, 0.98), streak_mask * 0.68);
		}
	}

	// Organic height-based damp grime / caked filth near lower walls
	float grime_noise = (weathering_strength > 0.001) ? (0.64 + 0.72 * _vnoise3(v_world_pos * 0.60)) : 1.0;
	float grime = (1.0 - smoothstep(0.0, floor_grime_height * grime_noise, max(v_world_pos.y, 0.0))) * wall_mask;
	alb *= mix(1.0, 1.0 - floor_grime_strength, grime);
	rough = mix(rough, rough * 0.74, grime * 0.62);

	// Torch-smoke ceiling & upper-wall soot darkening (crypts)
	if (ceiling_soot_strength > 0.001) {
		float soot_n = _fbm3(v_world_pos * 0.34 + vec3(9.1, 3.4, 14.2));
		float ceil_mask = clamp(-wn.y, 0.0, 1.0);
		float high_wall = smoothstep(2.2, 4.6, v_world_pos.y) * wall_mask;
		float soot = clamp((ceil_mask * 0.92 + high_wall * 0.85) * (0.50 + 0.78 * soot_n), 0.0, 1.0) * ceiling_soot_strength;
		alb *= (1.0 - soot * 0.78);
		rough = mix(rough, 0.97, soot * 0.75);
	}

	// Damp mineral sheen & seepage puddles on crypt flagstones & lower walls
	if (damp_sheen_strength > 0.001) {
		float damp_n = _fbm3(v_world_pos * 0.42 + vec3(21.7, 1.3, 6.8));
		float damp_patch = smoothstep(0.50, 0.78, damp_n) * (floor_m * 0.95 + grime * 0.90) * damp_sheen_strength;
		alb *= (1.0 - damp_patch * 0.30);
		rough = mix(rough, 0.18, damp_patch * 0.74);
	}

	// World-space triplanar normal blending (swizzled per axis)
	vec3 tnx = unpack_normal(texture(normal_tex, v_world_pos.zy * uv_scale).rgb);
	vec3 tny = unpack_normal(texture(normal_tex, v_world_pos.xz * uv_scale).rgb);
	vec3 tnz = unpack_normal(texture(normal_tex, v_world_pos.xy * uv_scale).rgb);

	vec3 nx = vec3(tnx.z * sign(wn.x), tnx.y, tnx.x);
	vec3 ny = vec3(tny.x, tny.z * sign(wn.y), tny.y);
	vec3 nz = vec3(tnz.x, tnz.y, tnz.z * sign(wn.z));
	vec3 blended_wn = normalize(nx * w.x + ny * w.y + nz * w.z);

	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.08, 0.98);
	AO = ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(blended_wn, 0.0)).xyz);

	if (use_emissive) {
		vec3 em = triplanar_sample(emissive_tex, v_world_pos, w).rgb;
		float pulse = 0.72 + 0.28 * sin(TIME * emissive_pulse_speed + v_world_pos.x * 0.4 + v_world_pos.z * 0.4);
		EMISSION = em * emissive_energy * pulse;
	}
}
