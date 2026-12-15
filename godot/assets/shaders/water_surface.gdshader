shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D ripple_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 shallow_color : source_color = vec4(0.06, 0.24, 0.22, 0.62);
uniform vec4 deep_color : source_color = vec4(0.02, 0.09, 0.11, 0.86);
uniform vec3 foam_color : source_color = vec3(0.32, 0.56, 0.52);
uniform float wave_speed = 0.045;
uniform float normal_strength = 0.42;

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 1.9 + TIME * 1.6) * cos(wp.z * 1.7 - TIME * 1.3) * 0.014;
	VERTEX.y += w;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_a = v_world_pos.xz * 0.14 + vec2(TIME * wave_speed, TIME * wave_speed * 0.65);
	vec2 uv_b = v_world_pos.xz * 0.21 + vec2(-TIME * wave_speed * 0.8, TIME * wave_speed * 0.9);

	vec4 na = texture(ripple_tex, uv_a);
	vec4 nb = texture(ripple_tex, uv_b);
	float h0 = (na.r + nb.g) * 0.5;
	float hx = (texture(ripple_tex, uv_a + vec2(0.02, 0.0)).r + texture(ripple_tex, uv_b + vec2(0.02, 0.0)).g) * 0.5;
	float hz = (texture(ripple_tex, uv_a + vec2(0.0, 0.02)).r + texture(ripple_tex, uv_b + vec2(0.0, 0.02)).g) * 0.5;

	vec3 wn = normalize(vec3((h0 - hx) * 7.0 * normal_strength, 1.0, (h0 - hz) * 7.0 * normal_strength));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float ndv = clamp(dot(view_n, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.6);

	float caustic = smoothstep(0.64, 0.86, na.b * 0.55 + nb.a * 0.55);
	vec3 col = mix(shallow_color.rgb, deep_color.rgb, 0.45 + 0.35 * (1.0 - h0));
	col = mix(col, foam_color, caustic * 0.22 + fresnel * 0.35);

	ALBEDO = col;
	ALPHA = clamp(mix(shallow_color.a, deep_color.a, fresnel * 0.65 + 0.25), 0.38, 0.92);
	ROUGHNESS = mix(0.06, 0.18, caustic);
	METALLIC = 0.12;
	NORMAL = view_n;
	EMISSION = foam_color * caustic * 0.08;
}
