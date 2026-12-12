shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Плоский диск на полу под игроком: концентрические кольца, радиальные метки, вращающийся сектор.

uniform vec4 scan_color : source_color = vec4(0.05, 0.95, 0.8, 1.0);
uniform float reveal = 0.0;
uniform float progress = 0.0;      // 0..1, дуга прогресса по внешнему кольцу


void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float ring_outer = smoothstep(0.035, 0.0, abs(r - 0.96));
	float ring_mid = smoothstep(0.02, 0.0, abs(r - 0.62)) * 0.7;
	float ring_in = smoothstep(0.02, 0.0, abs(r - 0.30)) * 0.55;
	float ticks = step(0.5, fract((ang + PI) / (2.0 * PI) * 72.0)) * smoothstep(0.88, 0.9, r) * (1.0 - smoothstep(0.94, 0.96, r)) * 0.8;
	float sweep_a = fract((ang + PI) / (2.0 * PI) - TIME * 0.35);
	float sweep = pow(sweep_a, 5.0) * smoothstep(1.0, 0.25, r) * step(r, 0.95) * 0.9;
	float rad_lines = smoothstep(0.012, 0.0, abs(fract((ang + PI) / (2.0 * PI) * 12.0) - 0.5) - 0.48 + 0.012) * smoothstep(0.3, 0.32, r) * step(r, 0.88) * 0.35;
	float arc = step((ang + PI) / (2.0 * PI), progress) * smoothstep(0.045, 0.0, abs(r - 0.9)) * 1.3;
	float a = ring_outer + ring_mid + ring_in + ticks + sweep + rad_lines + arc;
	a *= step(r, 1.0);
	ALBEDO = scan_color.rgb;
	EMISSION = scan_color.rgb * 2.0;
	ALPHA = clamp(a * reveal * 0.85, 0.0, 1.0);
}
