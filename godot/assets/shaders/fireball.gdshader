shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.72);
uniform vec3 mid_color : source_color = vec3(1.0, 0.44, 0.06);
uniform vec3 outer_color : source_color = vec3(0.65, 0.06, 0.01);
uniform float emission_strength = 4.2;
uniform float noise_scale = 3.4;
uniform float flow_speed = 6.5;
uniform float displace_amp = 0.22;
uniform float is_shell = 0.0;

varying vec3 v_local_pos;
varying vec3 v_normal_dir;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i + vec3(0,0,0)), hash3(i + vec3(1,0,0)), f.x),
			mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
			mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.08 + vec3(1.7, 3.1, 2.3);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	vec3 n_pos = VERTEX * noise_scale + vec3(0.0, -TIME * flow_speed * 0.45, -TIME * flow_speed);
	float turb = fbm(n_pos) * 2.0 - 1.0;

	// Stretch rear (+Z in look_at space) into a whipping comet tail of flame
	float tail_factor = clamp(VERTEX.z * 2.8 + 0.35, 0.0, 1.8);
	vec3 displaced = VERTEX + NORMAL * (turb * displace_amp * (0.65 + tail_factor * 0.75));
	if (VERTEX.z > 0.0) {
		displaced.z *= 1.0 + 0.95 + is_shell * 0.75;
		displaced.xy *= max(0.28, 1.0 - VERTEX.z * 0.55);
	}
	VERTEX = displaced;
	v_local_pos = VERTEX;
	v_normal_dir = NORMAL;
}

void fragment() {
	vec3 sample_p = v_local_pos * (noise_scale * 1.15) + vec3(0.0, -TIME * flow_speed * 0.5, -TIME * flow_speed * 1.25);
	float f1 = fbm(sample_p);
	float f2 = fbm(sample_p * 1.9 + vec3(f1 * 1.4, TIME * 2.5, -TIME * 3.8));
	float flame = clamp(f1 * 0.55 + f2 * 0.65, 0.0, 1.0);

	float ndotv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel = pow(1.0 - ndotv, 1.6);

	// Hotter at the leading front (-Z) and center, cooler/licking at the rear (+Z) and edges
	float tail_cool = clamp(v_local_pos.z * 1.4, 0.0, 0.65);
	float heat = clamp(flame * 1.25 + ndotv * 0.55 - fresnel * 0.55 - tail_cool, 0.0, 1.0);

	vec3 col = mix(outer_color, mid_color, smoothstep(0.12, 0.55, heat));
	col = mix(col, core_color, smoothstep(0.58, 0.92, heat));

	if (is_shell > 0.5) {
		float alpha = smoothstep(0.32, 0.78, flame - tail_cool * 0.45) * (0.45 + fresnel * 0.55);
		if (alpha < 0.06) {
			discard;
		}
		ALBEDO = col * (emission_strength * 0.85);
		ALPHA = clamp(alpha * 0.85, 0.0, 0.92);
	} else {
		ALBEDO = col * (emission_strength * (0.75 + heat * 0.75));
	}
}
