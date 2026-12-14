shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float uv_scale = 0.28;
uniform float normal_strength = 1.15;
uniform float metallic_val = 0.0;
uniform float roughness_scale = 1.0;
uniform float ao_strength = 0.85;
uniform float floor_grime_height = 1.35;
uniform float floor_grime_strength = 0.32;
uniform bool use_emissive = false;
uniform float emissive_energy = 2.6;
uniform float emissive_pulse_speed = 2.2;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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

	vec3 alb = triplanar_sample(albedo_tex, v_world_pos, w).rgb * albedo_tint.rgb * 1.48;
	float rough = triplanar_sample(roughness_tex, v_world_pos, w).r * roughness_scale;
	float ao = mix(1.0, triplanar_sample(ao_tex, v_world_pos, w).r, ao_strength * 0.72);

	// Subtle height-based damp grime near lower walls
	float wall_mask = 1.0 - abs(wn.y);
	float grime = (1.0 - smoothstep(0.0, floor_grime_height, max(v_world_pos.y, 0.0))) * wall_mask;
	alb *= mix(1.0, 1.0 - floor_grime_strength, grime);
	rough = mix(rough, rough * 0.72, grime * 0.65);

	// World-space triplanar normal blending (swizzled per axis)
	vec3 tnx = unpack_normal(texture(normal_tex, v_world_pos.zy * uv_scale).rgb);
	vec3 tny = unpack_normal(texture(normal_tex, v_world_pos.xz * uv_scale).rgb);
	vec3 tnz = unpack_normal(texture(normal_tex, v_world_pos.xy * uv_scale).rgb);

	vec3 nx = vec3(tnx.z * sign(wn.x), tnx.y, tnx.x);
	vec3 ny = vec3(tny.x, tny.z * sign(wn.y), tny.y);
	vec3 nz = vec3(tnz.x, tnz.y, tnz.z * sign(wn.z));
	vec3 blended_wn = normalize(nx * w.x + ny * w.y + nz * w.z);

	ALBEDO = alb;
	METALLIC = metallic_val;
	ROUGHNESS = clamp(rough, 0.08, 0.98);
	AO = ao;
	NORMAL = normalize((VIEW_MATRIX * vec4(blended_wn, 0.0)).xyz);

	if (use_emissive) {
		vec3 em = triplanar_sample(emissive_tex, v_world_pos, w).rgb;
		float pulse = 0.72 + 0.28 * sin(TIME * emissive_pulse_speed + v_world_pos.x * 0.4 + v_world_pos.z * 0.4);
		EMISSION = em * emissive_energy * pulse;
	}
}
