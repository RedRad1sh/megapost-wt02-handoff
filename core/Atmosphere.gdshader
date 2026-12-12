shader_type canvas_item;
// Атмосферный пост-эффект (Compatibility): грейдинг, мягкое свечение, виньетка,
// хроматическая аберрация, анаморфные блики, леттербокс. Пресеты задаёт core/CineCam.gd.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 1.0;
uniform vec3 shadows_tint = vec3(0.92, 0.97, 1.06);
uniform vec3 highlights_tint = vec3(1.08, 1.0, 0.88);
uniform float saturation = 0.85;
uniform float contrast = 1.08;
uniform float exposure = 1.0;
uniform float bloom = 0.35;
uniform float bloom_threshold = 0.62;
uniform float streak = 0.0;
uniform float vignette = 0.45;
uniform float grain : hint_range(0.0, 0.025) = 0.0;
uniform float aberration = 0.0;
uniform float letterbox = 0.0;   // доля высоты кадра на одну полосу
uniform float haze = 0.0;        // молочная дымка в светах
uniform vec3 haze_color = vec3(0.75, 0.72, 0.66);

float h12(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

vec3 bright(vec2 uv, float lod) {
	vec3 c = textureLod(screen_tex, uv, lod).rgb;
	return max(c - bloom_threshold, vec3(0.0));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	// Аберрация растёт к краям кадра.
	float ab = aberration * dot(d, d) * 4.0;
	vec3 col;
	col.r = textureLod(screen_tex, uv + d * ab, 0.0).r;
	col.g = textureLod(screen_tex, uv, 0.0).g;
	col.b = textureLod(screen_tex, uv - d * ab, 0.0).b;
	vec3 src = textureLod(screen_tex, uv, 0.0).rgb;
	// Свечение: яркое из нескольких мип-уровней.
	vec3 glow = bright(uv, 2.0) * 0.5 + bright(uv, 3.5) * 0.35 + bright(uv, 5.0) * 0.25;
	// Анаморфный горизонтальный блик от ламп.
	vec3 st = vec3(0.0);
	if (streak > 0.0) {
		for (int i = 1; i <= 6; i++) {
			float o = float(i) * 0.018;
			st += bright(uv + vec2(o, 0.0), 3.0) + bright(uv - vec2(o, 0.0), 3.0);
		}
		st *= vec3(0.55, 0.75, 1.0) / 12.0;
	}
	col += glow * bloom + st * streak;
	col *= exposure;
	// Дымка: светлые участки уходят в молоко (воздух, пыль).
	float lum0 = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(col, haze_color * (0.6 + lum0 * 0.6), haze * smoothstep(0.15, 0.9, lum0));
	// Сплит-тонинг, насыщенность, контраст.
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col *= mix(shadows_tint, highlights_tint, smoothstep(0.1, 0.8, lum));
	col = mix(vec3(lum), col, saturation);
	col = (col - 0.5) * contrast + 0.5;
	// Виньетка и зерно.
	float v = 1.0 - smoothstep(0.20, 0.85, length(d * vec2(1.0, 0.8)) * (0.6 + vignette));
	col *= mix(1.0, v, vignette);
	// Статичная фактура доступна вручную. Штатные режимы не вносят шум.
	if (grain > 0.0) {
		float g = h12(floor(FRAGCOORD.xy)) - 0.5;
		col += g * min(grain, 0.025) * (1.0 - clamp(lum, 0.0, 1.0));
	}
	col = mix(src, clamp(col, 0.0, 1.0), strength);
	// Леттербокс.
	if (letterbox > 0.0 && (uv.y < letterbox || uv.y > 1.0 - letterbox)) {
		col = vec3(0.0);
	}
	COLOR = vec4(col, 1.0);
}
