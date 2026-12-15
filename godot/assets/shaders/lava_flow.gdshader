shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_noise_tex : filter_linear_mipmap, repeat_enable;

uniform float flow_speed = 0.14;
uniform float emissive_energy = 4.2;

varying vec3 v_world_pos;

vec3 blackbody_lava(float temp) {
	vec3 crust  = vec3(0.04, 0.025, 0.025);
	vec3 deep_r = vec3(0.55, 0.05, 0.008);
	vec3 orange = vec3(1.00, 0.32, 0.025);
	vec3 yellow = vec3(1.00, 0.78, 0.18);
	vec3 white  = vec3(1.00, 0.96, 0.76);

	vec3 c = mix(crust, deep_r, smoothstep(0.36, 0.52, temp));
	c = mix(c, orange, smoothstep(0.52, 0.70, temp));
	c = mix(c, yellow, smoothstep(0.70, 0.86, temp));
	c = mix(c, white,  smoothstep(0.86, 0.98, temp));
	return c;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swell = sin(wp.x * 0.75 + TIME * 1.15) * cos(wp.z * 0.68 - TIME * 0.92) * 0.065
	            + sin((wp.x + wp.z) * 1.35 - TIME * 1.6) * 0.025;
	VERTEX.y += swell;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz * 0.095;
	float t = TIME * flow_speed;

	// Fast dual-UV flowmap sampling with baked derivative normals (replaces 240 procedural hashes/px!)
	vec2 uv_a = p + vec2(t * 0.32, -t * 0.21);
	vec4 flow_a = texture(lava_noise_tex, uv_a);
	vec2 warp = (flow_a.gb - 0.5) * 0.14;
	vec2 uv_b = p * 1.45 - vec2(t * 0.18, t * 0.27) + warp;
	vec4 flow_b = texture(lava_noise_tex, uv_b);

	float temp = clamp(flow_a.r * 0.58 + flow_b.r * 0.52 + (flow_b.a - 0.5) * 0.16, 0.0, 1.0);
	vec2 crust_uv = v_world_pos.xz * 0.22 + vec2(t * 0.08, -t * 0.05) + warp * 0.35;
	float crust_grain = texture(albedo_tex, crust_uv).r;
	vec3 crust_n = texture(normal_tex, crust_uv).rgb;

	// Blend precomputed derivative slopes + basalt crust micro-normals
	float h0 = 1.0 - smoothstep(0.32, 0.68, temp);
	vec2 slope = ((flow_a.gb - 0.5) * 1.6 + (flow_b.gb - 0.5) * 1.3) * h0;
	vec3 wn = normalize(vec3(slope.x + (crust_n.x - 0.5) * 0.45 * h0, 1.0, slope.y + (crust_n.y - 0.5) * 0.45 * h0));

	float glow_mask = smoothstep(0.36, 0.88, temp);
	float pulse = 0.90 + 0.10 * sin(TIME * 2.1 + v_world_pos.x * 0.45 + v_world_pos.z * 0.35);
	vec3 magma_col = blackbody_lava(temp);
	vec3 basalt = mix(vec3(0.06, 0.05, 0.055), vec3(0.16, 0.13, 0.13), crust_grain);

	ALBEDO = mix(basalt, magma_col * 0.35, glow_mask);
	ROUGHNESS = mix(0.92, 0.26, glow_mask);
	METALLIC = 0.04;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	EMISSION = magma_col * glow_mask * glow_mask * emissive_energy * pulse;
}
