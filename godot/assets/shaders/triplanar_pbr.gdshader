shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise_tex : filter_linear_mipmap, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float albedo_boost = 1.48;
uniform float uv_scale = 0.28;
uniform float normal_strength = 1.15;
uniform float metallic_val = 0.0;
uniform float roughness_scale = 1.0;
uniform float ao_strength = 0.85;
uniform float pom_depth : hint_range(0.0, 0.08) = 0.026;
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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Fast ray-marched Parallax Occlusion Mapping on a single dominant triplanar UV plane
vec2 parallax_uv(vec2 base_uv, vec2 view_uv, float view_n, float depth_scale) {
	if (depth_scale <= 0.0005 || view_n <= 0.12) {
		return base_uv;
	}
	vec2 max_off = (view_uv / max(view_n, 0.28)) * depth_scale;
	const int STEPS = 6;
	float layer_step = 1.0 / float(STEPS);
	vec2 delta_uv = max_off * layer_step;
	vec2 cur_uv = base_uv;
	float cur_layer = 0.0;
	// ao_tex encodes crevices/mortar dark (0) and raised masonry/plate bright (1)
	float cur_h = texture(ao_tex, cur_uv).r;
	float prev_h = cur_h;
	for (int i = 0; i < STEPS; i++) {
		if (cur_layer >= 1.0 - cur_h) {
			break;
		}
		prev_h = cur_h;
		cur_uv -= delta_uv;
		cur_layer += layer_step;
		cur_h = texture(ao_tex, cur_uv).r;
	}
	// Linear interpolation between final two ray steps for smooth micro-relief
	vec2 prev_uv = cur_uv + delta_uv;
	float after_d = (1.0 - cur_h) - cur_layer;
	float before_d = (1.0 - prev_h) - (cur_layer - layer_step);
	float weight = clamp(after_d / min(-0.0001, after_d - before_d), 0.0, 1.0);
	return mix(cur_uv, prev_uv, weight);
}

vec4 triplanar_sample_uv(sampler2D tex, vec2 uvx, vec2 uvy, vec2 uvz, vec3 w) {
	return texture(tex, uvx) * w.x + texture(tex, uvy) * w.y + texture(tex, uvz) * w.z;
}

vec3 unpack_normal(vec3 n) {
	return normalize(vec3((n.xy * 2.0 - 1.0) * normal_strength, max(0.05, n.z * 2.0 - 1.0)));
}

void fragment() {
	vec3 wn = normalize(v_world_normal);
	vec3 abs_n = abs(wn);
	vec3 w = pow(abs_n, vec3(6.0));
	w /= max(w.x + w.y + w.z, 0.0001);

	vec2 uvx = v_world_pos.zy * uv_scale;
	vec2 uvy = v_world_pos.xz * uv_scale;
	vec2 uvz = v_world_pos.xy * uv_scale;

	// Distance-faded ray-marched Parallax Occlusion Mapping on dominant projection axis
	vec3 to_cam = CAMERA_POSITION_WORLD - v_world_pos;
	float cam_dist = length(to_cam);
	float pom_fade = smoothstep(18.0, 5.5, cam_dist) * pom_depth;
	if (pom_fade > 0.0005) {
		vec3 vdir = to_cam / max(cam_dist, 0.001);
		if (abs_n.x >= abs_n.y && abs_n.x >= abs_n.z) {
			uvx = parallax_uv(uvx, vdir.zy, abs_n.x * max(dot(vdir, wn), 0.0), pom_fade);
		} else if (abs_n.y >= abs_n.x && abs_n.y >= abs_n.z) {
			uvy = parallax_uv(uvy, vdir.xz, abs_n.y * max(dot(vdir, wn), 0.0), pom_fade);
		} else {
			uvz = parallax_uv(uvz, vdir.xy, abs_n.z * max(dot(vdir, wn), 0.0), pom_fade);
		}
	}

	vec3 alb = triplanar_sample_uv(albedo_tex, uvx, uvy, uvz, w).rgb * albedo_tint.rgb * albedo_boost;
	float rough = triplanar_sample_uv(roughness_tex, uvx, uvy, uvz, w).r * roughness_scale;
	float ao = mix(1.0, triplanar_sample_uv(ao_tex, uvx, uvy, uvz, w).r, ao_strength * 0.72);
	float metal = metallic_val;

	// Fast baked 4-channel macro noise (replaces 112 procedural 3D hashes/px!)
	vec2 noise_uv = (v_world_pos.xz + vec2(v_world_pos.y * 0.65, -v_world_pos.y * 0.45)) * 0.075;
	vec4 mn = texture(macro_noise_tex, noise_uv);
	vec4 mn_hi = texture(macro_noise_tex, (v_world_pos.xz + vec2(v_world_pos.y * 0.35, v_world_pos.y * 0.25)) * 0.28 + vec2(0.17, 0.43));
	float macro_n = mn.r;
	float detail_n = mn_hi.g;
	float damp_n = mn.a;

	float wall_mask = 1.0 - abs_n.y;
	float floor_m = clamp(wn.y, 0.0, 1.0);
	if (weathering_strength > 0.001) {
		float mottle = (macro_n - 0.5) * 0.60 + (detail_n - 0.5) * 0.24;
		alb *= clamp(1.0 + mottle * weathering_strength, 0.35, 1.32);
		rough += (0.5 - macro_n) * 0.32 * weathering_strength;

		float pat_mask = smoothstep(0.46, 0.80, macro_n * 0.68 + detail_n * 0.42) * weathering_strength;
		alb = mix(alb, alb * patina_color.rgb * 1.15, pat_mask * 0.78);
		alb *= (1.0 - pat_mask * 0.22);
		rough = mix(rough, clamp(rough + 0.22, 0.25, 0.98), pat_mask * 0.78);
		metal = mix(metal, metal * 0.28, pat_mask * 0.80);

		if (floor_m > 0.25) {
			float dirt_mask = smoothstep(0.40, 0.76, mn_hi.r * 0.70 + detail_n * 0.38) * floor_m * weathering_strength;
			vec3 mud_col = patina_color.rgb * 0.55;
			alb = mix(alb, mud_col, dirt_mask * 0.52);
			alb *= (1.0 - dirt_mask * 0.26);
			rough = mix(rough, 0.95, dirt_mask * 0.65);
		}

		if (streak_strength > 0.001 && wall_mask > 0.05) {
			float st_coord = (v_world_pos.x + v_world_pos.z) * 0.24;
			vec2 streak_uv = vec2(st_coord, v_world_pos.y * 0.045);
			float st = texture(macro_noise_tex, streak_uv).b;
			float st_fine = texture(macro_noise_tex, vec2(st_coord * 2.4, v_world_pos.y * 0.09)).g;
			float streak_mask = smoothstep(0.46, 0.80, st * 0.66 + st_fine * 0.44) * wall_mask * streak_strength;
			alb = mix(alb, alb * patina_color.rgb * 0.88, streak_mask * 0.78);
			alb *= (1.0 - streak_mask * 0.44);
			rough = mix(rough, clamp(rough + 0.16, 0.25, 0.98), streak_mask * 0.68);
		}
	}

	// Organic height-based damp grime near lower walls
	float grime_noise = (weathering_strength > 0.001) ? (0.64 + 0.72 * mn_hi.b) : 1.0;
	float grime = (1.0 - smoothstep(0.0, floor_grime_height * grime_noise, max(v_world_pos.y, 0.0))) * wall_mask;
	alb *= mix(1.0, 1.0 - floor_grime_strength, grime);
	rough = mix(rough, rough * 0.74, grime * 0.62);

	// Torch-smoke ceiling & upper-wall soot darkening
	if (ceiling_soot_strength > 0.001) {
		float ceil_mask = clamp(-wn.y, 0.0, 1.0);
		float high_wall = smoothstep(2.2, 4.6, v_world_pos.y) * wall_mask;
		float soot = clamp((ceil_mask * 0.92 + high_wall * 0.85) * (0.50 + 0.78 * mn.b), 0.0, 1.0) * ceiling_soot_strength;
		alb *= (1.0 - soot * 0.78);
		rough = mix(rough, 0.97, soot * 0.75);
	}

	// Damp mineral sheen & seepage puddles on crypt flagstones & lower walls
	if (damp_sheen_strength > 0.001) {
		float damp_patch = smoothstep(0.50, 0.78, damp_n) * (floor_m * 0.95 + grime * 0.90) * damp_sheen_strength;
		alb *= (1.0 - damp_patch * 0.30);
		rough = mix(rough, 0.14, damp_patch * 0.78);
	}

	// Whiteout triplanar normal blending (preserves underlying ramp/pillar curvature & avoids face inversion)
	vec3 tnx = unpack_normal(texture(normal_tex, uvx).rgb);
	vec3 tny = unpack_normal(texture(normal_tex, uvy).rgb);
	vec3 tnz = unpack_normal(texture(normal_tex, uvz).rgb);

	vec3 nx = vec3(tnx.z * wn.x, tnx.y + wn.y, tnx.x + wn.z);
	vec3 ny = vec3(tny.x + wn.x, tny.z * wn.y, tny.y + wn.z);
	vec3 nz = vec3(tnz.x + wn.x, tnz.y + wn.y, tnz.z * wn.z);
	vec3 blended_wn = normalize(nx * w.x + ny * w.y + nz * w.z);

	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.08, 0.98);
	AO = ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(blended_wn, 0.0)).xyz);

	if (use_emissive) {
		vec3 em = triplanar_sample_uv(emissive_tex, uvx, uvy, uvz, w).rgb;
		float pulse = 0.72 + 0.28 * sin(TIME * emissive_pulse_speed + v_world_pos.x * 0.4 + v_world_pos.z * 0.4);
		EMISSION = em * emissive_energy * pulse;
	}
}
