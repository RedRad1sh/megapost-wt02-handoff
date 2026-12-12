shader_type sky;
// Небо мегаструктуры: продолжение массы, не атмосфера. Горизонта нет, низкого солнца нет,
// облаков нет, колоннады на горизонте нет. Цвет совпадает с туманом Megastructure.gdshader:
// при dir_y > 0 — mix(haze, zenith), при dir_y < 0 — fog_dark. Свет сверху — только редкие
// «прорехи в своде» высоко над головой, холодные, без диска и ореола.

uniform vec3 fog_light : source_color = vec3(0.37, 0.38, 0.40);
uniform vec3 fog_dark : source_color = vec3(0.150, 0.150, 0.160);
uniform vec3 zenith : source_color = vec3(0.20, 0.27, 0.36);
// Прорехи в своде: доля «окон» и холодный свет из щелей. 0 — глухой потолок.
uniform float shaft_density = 0.16;
uniform float shaft_energy = 0.5;
uniform vec3 shaft_col : source_color = vec3(0.42, 0.50, 0.58);
uniform float down_start = 0.04;
uniform float down_end = -0.75;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * n2(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	// Те же три точки, что и у тумана материала: fog_light (пыль у горизонта), zenith (глубь свода),
	// fog_dark (бездна вниз). Формула идентична mix(mix(haze, zenith, ...), fog_dark, down).
	vec3 haze = mix(fog_light, vec3(0.55, 0.47, 0.38), 0.35);
	float up = max(d.y, 0.0);
	float down = smoothstep(down_start, down_end, d.y);
	vec3 upper = mix(haze, zenith, smoothstep(0.02, 0.75, up));
	vec3 base = mix(upper, fog_dark, down);
	// Прорехи в своде: не «облака», а редкие холодные пятна высоко над головой. Гаснут ниже
	// d.y = 0.35 (не формируют слой у горизонта) и не читаются как диск.
	if (d.y > 0.35 && shaft_density > 0.001) {
		vec2 uv = d.xz / (d.y + 0.08);
		float cells = fbm(uv * 0.85);
		float gap = smoothstep(1.0 - shaft_density, 1.0 - shaft_density + 0.08, cells);
		float high = smoothstep(0.35, 0.78, d.y);
		base += shaft_col * (gap * high * shaft_energy);
	}
	COLOR = base;
}
