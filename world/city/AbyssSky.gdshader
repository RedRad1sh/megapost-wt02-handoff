shader_type sky;
#include "res://world/city/CityAir.gdshaderinc"
// Прорехи в своде: доля «окон» и холодный свет из щелей. 0 — глухой потолок.
uniform float shaft_density = 0.16;
uniform float shaft_energy = 0.29;
uniform vec3 shaft_col : source_color = vec3(0.42, 0.50, 0.58);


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
	vec3 base = city_air(d.y);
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
