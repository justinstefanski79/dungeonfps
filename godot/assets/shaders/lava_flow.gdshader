shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float flow_speed = 0.14;
uniform float emissive_energy = 4.2;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.04 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

float magma_field(vec2 p, float t) {
	vec2 flow = vec2(t * flow_speed, -t * flow_speed * 0.65);
	// Two-stage domain warp for realistic viscous churning fluid
	vec2 q = vec2(
		fbm(p * 0.45 + flow * 0.6),
		fbm(p * 0.45 + vec2(5.2, 1.3) - flow * 0.5)
	);
	vec2 r = vec2(
		fbm(p * 0.65 + 2.4 * q + vec2(1.7, 9.2) + flow * 0.35),
		fbm(p * 0.65 + 2.4 * q + vec2(8.3, 2.8) - flow * 0.28)
	);
	float f = fbm(p * 0.55 + 1.9 * r);
	// Ridged fissure veins where molten lava breaks through cooling basalt crust
	float ridge = 1.0 - abs(f * 2.0 - 1.0);
	return clamp(pow(ridge, 1.65) * 0.85 + f * 0.28, 0.0, 1.0);
}

vec3 blackbody_lava(float temp) {
	// Physically inspired volcanic magma temperature ramp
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
	// Gentle slow viscous magma swell in 3D
	float swell = sin(wp.x * 0.75 + TIME * 1.15) * cos(wp.z * 0.68 - TIME * 0.92) * 0.065
	            + sin((wp.x + wp.z) * 1.35 - TIME * 1.6) * 0.025;
	VERTEX.y += swell;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float t = TIME;

	float temp = magma_field(p, t);
	// Subtle fine-grained crust detail from baked texture
	vec2 crust_uv = p * 0.22 + vec2(t * 0.012, -t * 0.008);
	float crust_grain = texture(albedo_tex, crust_uv).r;
	vec3 crust_n = texture(normal_tex, crust_uv).rgb;

	// Finite-difference slope for raised cooling basalt plates vs recessed magma fissures
	float eps = 0.08;
	float h0 = 1.0 - smoothstep(0.32, 0.65, temp);
	float hx = 1.0 - smoothstep(0.32, 0.65, magma_field(p + vec2(eps, 0.0), t));
	float hz = 1.0 - smoothstep(0.32, 0.65, magma_field(p + vec2(0.0, eps), t));
	vec3 wn = normalize(vec3((h0 - hx) * 2.4, 1.0, (h0 - hz) * 2.4));
	wn = normalize(wn + vec3((crust_n.x - 0.5) * 0.45, 0.0, (crust_n.y - 0.5) * 0.45) * h0);

	// Molten glow mask
	float glow_mask = smoothstep(0.38, 0.88, temp);
	float pulse = 0.90 + 0.10 * sin(t * 2.1 + p.x * 0.45 + p.y * 0.35);
	vec3 magma_col = blackbody_lava(temp);

	// Cooled basalt crust albedo (matte dark volcanic rock)
	vec3 basalt = mix(vec3(0.06, 0.05, 0.055), vec3(0.16, 0.13, 0.13), crust_grain);

	ALBEDO = mix(basalt, magma_col * 0.35, glow_mask);
	ROUGHNESS = mix(0.92, 0.28, glow_mask);
	METALLIC = 0.04;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	EMISSION = magma_col * glow_mask * glow_mask * emissive_energy * pulse;
}
