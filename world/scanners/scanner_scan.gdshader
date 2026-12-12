shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Конус сканирования: узкий конец (+Y) у сканера, сетка из меридианов и бегущих колец, кромка по Френелю.

uniform vec4 scan_color : source_color = vec4(0.05, 0.95, 0.8, 1.0);
uniform float intensity = 1.0;
uniform float meridians = 22.0;
uniform float rings = 14.0;

varying float t_len;   // 0 у сканера, 1 у цели

float line_at(float x, float px) {
	float fw = fwidth(x) * px;
	float dist = abs(fract(x) - 0.5);
	return 1.0 - smoothstep(0.5 - fw - 0.002, 0.5 - fw * 0.2, 0.5 - dist);
}

void vertex() {
	t_len = clamp(0.5 - VERTEX.y, 0.0, 1.0);
}

void fragment() {
	float m = line_at(UV.x * meridians, 1.0);
	float r = line_at(t_len * rings - TIME * 1.8, 1.0);
	float grid = max(m * 0.8, r);
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float sweep = smoothstep(0.0, 0.06, 1.0 - abs(fract(t_len * 1.0 - TIME * 0.7) - 0.5) * 2.0) * 0.25;
	float fade = smoothstep(0.0, 0.18, t_len) * (0.55 + 0.45 * t_len);
	float a = (grid * 0.55 + fres * 0.18 + sweep * 0.6 + 0.015) * fade * intensity * 0.55;
	ALBEDO = scan_color.rgb;
	EMISSION = scan_color.rgb * (1.2 + grid * 1.6);
	ALPHA = clamp(a, 0.0, 1.0);
}
