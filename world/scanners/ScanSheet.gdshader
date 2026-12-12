shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

// Объёмная кромка у линзы переходит в веер узких измерительных линий.
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.41, 0.76, 0.73, 1.0);

void fragment() {
	float lateral = abs(UV.x * 2.0 - 1.0);
	float depth = UV.y;
	float comb = pow(max(0.0, cos(lateral * 18.84956)), 14.0);
	float pulse = smoothstep(0.78, 1.0, cos(6.28318 * (depth * 2.0 - phase * 7.0)));
	float edge = smoothstep(0.96, 0.998, lateral);
	float fade = (1.0 - smoothstep(0.78, 1.0, depth)) * smoothstep(0.0, 0.08, depth);
	ALBEDO = tint.rgb * (1.2 + pulse * 0.44);
	ALPHA = fade * (0.055 + 0.052 * comb + 0.17 * edge + 0.046 * pulse);
}
