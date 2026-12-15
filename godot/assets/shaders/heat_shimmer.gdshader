shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 shimmer_color : source_color = vec4(1.0, 0.44, 0.12, 0.24);
uniform float speed = 0.85;

void fragment() {
	float t = TIME * speed;
	float wave1 = sin(UV.x * 16.0 + t * 2.4 + UV.y * 6.0);
	float wave2 = cos(UV.x * 26.0 - t * 3.1 + UV.y * 9.0);
	float wisp = smoothstep(0.15, 0.92, (wave1 * 0.5 + wave2 * 0.5) * 0.5 + 0.5);
	float fade_v = sin(UV.y * PI) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.45, UV.y);
	float fade_h = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	float a = wisp * fade_v * fade_h * shimmer_color.a;
	ALBEDO = shimmer_color.rgb * (1.2 + wisp * 0.8);
	ALPHA = a;
}
