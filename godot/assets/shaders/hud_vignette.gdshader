shader_type canvas_item;

uniform float damage_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float low_hp_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float parry_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	// Slight horizontal squeeze so corners match 16:9 screens gracefully
	vec2 aspect_v = centered * vec2(1.12, 1.0);
	float dist = length(aspect_v);
	float angle = atan(centered.y, centered.x);

	// Subtle organic edge ripple for blood/vein feel (zero texture fetches)
	float ripple = sin(angle * 7.0 + time_sec * 2.2) * 0.025 + cos(angle * 13.0 - time_sec * 1.4) * 0.015;
	float edge = smoothstep(0.36, 0.80, dist + ripple);

	// Heartbeat pulse when low health
	float beat = 0.65 + 0.35 * pow(max(0.0, sin(time_sec * 5.2)), 2.0);
	float low_mask = edge * low_hp_intensity * beat * 0.58;

	// Hit damage burst
	float dmg_mask = smoothstep(0.30, 0.78, dist + ripple * 1.4) * damage_intensity * 0.82;

	// Crisp outer rim flash on Iron Parry
	float parry_mask = smoothstep(0.42, 0.76, dist) * parry_intensity * 0.68;

	vec3 dmg_col = vec3(0.78, 0.05, 0.04);
	vec3 low_col = vec3(0.48, 0.02, 0.03);
	vec3 parry_col = vec3(0.35, 0.88, 1.0);

	float total_alpha = clamp(dmg_mask + low_mask + parry_mask, 0.0, 0.85);
	vec3 col = dmg_col * dmg_mask + low_col * low_mask + parry_col * parry_mask;
	if (total_alpha > 0.001) {
		col /= max(dmg_mask + low_mask + parry_mask, 0.001);
	}
	COLOR = vec4(col, total_alpha);
}
