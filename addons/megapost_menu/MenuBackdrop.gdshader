shader_type canvas_item;
render_mode unshaded;

// Фон главного меню: градиент цвета мегаструктуры, медленно ползущие «балки»,
// статичные колонны, виньетка и лёгкая строка развёртки. Оригинальный шейдер (MIT).

uniform vec3 top_color : source_color = vec3(0.016, 0.030, 0.046);
uniform vec3 bottom_color : source_color = vec3(0.040, 0.058, 0.076);
uniform vec2 rect_size = vec2(1440.0, 810.0);
uniform float girder_spacing = 90.0;
uniform float drift_speed = 3.0;

void fragment() {
	vec2 px = UV * rect_size;
	float t = smoothstep(0.0, 1.0, UV.y);
	vec3 col = mix(top_color, bottom_color, t);

	// Горизонтальные балки: каждая пятая ярче.
	float gy = px.y + TIME * drift_speed;
	float cell = fract(gy / girder_spacing);
	float dist = min(cell, 1.0 - cell) * girder_spacing;
	float beam = 1.0 - smoothstep(0.0, 1.0, dist);
	float index = floor(gy / girder_spacing);
	float major = 1.0 - step(0.01, fract(index / 5.0));
	col += vec3(0.10, 0.13, 0.16) * beam * (0.35 + 0.65 * major);

	// Вертикальные колонны.
	float vx = fract(px.x / 360.0);
	float vdist = min(vx, 1.0 - vx) * 360.0;
	float column = 1.0 - smoothstep(0.0, 2.0, vdist);
	col += vec3(0.06, 0.08, 0.10) * column * 0.6;

	// Виньетка и строки развёртки.
	float d = distance(UV, vec2(0.5, 0.5));
	col *= 1.0 - 0.50 * smoothstep(0.30, 0.95, d);
	col *= 1.0 - 0.035 * step(0.5, fract(px.y * 0.5));
	COLOR = vec4(col, 1.0);
}
