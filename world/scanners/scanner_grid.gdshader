shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Сетчатая «оболочка» вокруг игрока: кирпичная/гекс-подобная сетка, яркая полоса сканирования,
// просканированная часть тлеет, непросканированная почти не видна.

uniform vec4 scan_color : source_color = vec4(0.05, 0.95, 0.8, 1.0);
uniform float band_y = 0.0;        // локальная высота полосы, -1.1 .. 1.1
uniform float reveal = 0.0;        // 0..1, появление/исчезание оболочки
uniform float columns = 30.0;
uniform float row_height = 0.11;

varying float ly;

float line_at(float x, float px) {
	float fw = fwidth(x) * px;
	float dist = abs(fract(x) - 0.5);
	return 1.0 - smoothstep(0.5 - fw - 0.002, 0.5 - fw * 0.2, 0.5 - dist);
}

void vertex() {
	ly = VERTEX.y;
}

void fragment() {
	float row = floor(ly / row_height);
	float stagger = mod(row, 2.0) * 0.5;
	float v_lines = line_at(UV.x * columns + stagger, 1.1);
	float h_lines = line_at(ly / row_height, 1.1);
	float grid = max(v_lines * 0.9, h_lines);
	float d = ly - band_y;
	float band = exp(-d * d * 22.0);
	float scanned = smoothstep(0.0, -0.25, d);          // 1 ниже полосы
	float glitch = step(0.985, fract(sin(row * 12.9898 + floor(TIME * 8.0)) * 43758.5453));
	float cell_flash = glitch * scanned * 0.9;
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float fill = band * 0.4 + scanned * 0.03;
	float a = grid * (0.12 + scanned * 0.3 + band * 1.8) + fill + cell_flash * grid + edge * (0.1 + band * 1.1);
	ALBEDO = scan_color.rgb;
	EMISSION = scan_color.rgb * (1.8 + band * 3.0);
	ALPHA = clamp(a * reveal, 0.0, 1.0);
}
