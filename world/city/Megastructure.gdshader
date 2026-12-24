shader_type spatial;
render_mode diffuse_burley;
// Материал мегаструктуры v4. Мировые UV (метры) + PBR-текстуры из assets/materials.
// INSTANCE_CUSTOM: r — тип (0 бетон, 1 металл, 2 тёмная панель, 3 настил, 4 панель, 5 лампа),
// r=6 — маршрутная эмаль на хватаемых кромках, стенах для отскока и спусковых трубах.
// g — доля щелей-окон, b — доля горящих, a — фаза (разнос тайлинга).

uniform sampler2D aggregate : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_concrete : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_panel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_panel : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_metal : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_metal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_deck : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_deck : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Метров на тайл и средняя яркость текстуры (линейная) для нормировки к цвету экземпляра.
uniform vec4 tile_m = vec4(9.0, 7.2, 3.2, 4.0);
uniform vec4 mean_lin = vec4(0.147, 0.085, 0.060, 0.155);
uniform float normal_strength = 0.88;
uniform float floor_pitch = 3.6;
uniform float abyss_y = -700.0;
uniform float sky_y = 1500.0;
#include "res://world/city/CityAir.gdshaderinc"
#include "res://world/city/RigidSurface.gdshaderinc"
uniform float fog_density = 0.00073;
uniform float horizon_end = 3400.0;
uniform float distance_softness : hint_range(0.5, 2.0) = 1.0;
// 7 — индикатор приёмки, 8 — видимая за затвором каретка.
// Время синхронно для частей дока, индивидуальный сдвиг задаёт info.a.
uniform sampler2D finish_v6 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool coated_v6 = false;
uniform float logistics_speed : hint_range(0.0, 3.0) = 1.0;
uniform float facade_contrast : hint_range(0.0, 1.0) = 0.51;
uniform float ambient_return : hint_range(0.0, 1.0) = 0.70;
// Clock in seconds, sector pitch, period and initial delay. Negative outside gameplay.
uniform vec4 district_clock = vec4(-1.0,780.0,180.0,18.0);
uniform vec3 wake_tower = vec3(0.0);
varying flat vec2 service;
varying vec3 box_coord;
varying flat float rigid_surface;
varying vec3 wp;
varying vec3 wn;
varying flat vec4 info;

// Барабан вращается вокруг локальной оси за 180 с. Движутся только лопасти.
vec3 rotor(vec3 v, bool across_x, float sn, float cs) {
	vec2 q = across_x ? v.zy : v.xy;
	q = vec2(cs*q.x-sn*q.y,sn*q.x+cs*q.y);
	return across_x ? vec3(v.x,q.y,q.x) : vec3(q,v.z);
}

float district_phase(vec2 at) {
	vec2 cell = floor(at/district_clock.y+0.5);
	return mod(district_clock.x-district_clock.w+dot(cell,vec2(37.0,71.0)),district_clock.z);
}

// Integral of a linear speed ramp. Each 180 s cycle advances exactly
// two turns: load, coast to zero, hold for 12 seconds, then restart.
float ramp_distance(float t, float a, float b) {
	float x = clamp(t-a,0.0,b-a);
	return 0.5*x*x/(b-a)+max(t-b,0.0);
}

float shaft_angle(vec2 centre) {
	if (district_clock.x<0.0) return TIME*0.034906585;
	float t = district_phase(centre);
	float brake = ramp_distance(t,36.0,48.0);
	float travel = t+(202.0/38.0)*(ramp_distance(t,0.0,8.0)-brake)-brake+ramp_distance(t,60.0,68.0);
	return travel*0.034906585;
}

void vertex() {
	box_coord = VERTEX;
	info = INSTANCE_CUSTOM;
	// CityParts.RIGID_OFFSET. Keep shared district signals and fog in world space.
	bool moving = info.r >= 16.0;
	if (moving) info.r -= 16.0;
	bool blade = info.r > 9.5 && info.r < 11.5;
	rigid_surface = (moving || blade) ? 1.0 : 0.0;
	paint_x = vec4(1.0,0.0,0.0,1.0);
	paint_z = vec3(0.0,0.0,1.0);
	if (moving || blade) {
		// Unposed local metres. Keep the projection face fixed through turns.
		mat3 model = mat3(MODEL_MATRIX);
		vec3 scale_m = paint_scale(model);
		paint_x = vec4(model[0]/scale_m.x,sign(determinant(model)));
		paint_z = model[2]/scale_m.z;
		box_coord = VERTEX*scale_m;
		wn = normalize(NORMAL/scale_m);
	} else {
		wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	}
	service = vec2(0.0);
	vec3 centre = MODEL_MATRIX[3].xyz;
	if (district_clock.x>=0.0 && (info.r==5.0 || info.g>0.0)) {
		// Select one time per instance so no boundary cuts across a face.
		float t = district_phase(centre.xz);
		float delay = 8.0*fract(centre.x/district_clock.y+0.5)+3.0*fract(centre.z/district_clock.y+0.5);
		service.x = smoothstep(delay,delay+1.5,t)*(1.0-smoothstep(42.0+delay,48.0+delay,t));
		if (wake_tower.z>0.0 && length(centre.xz-wake_tower.xy)<119.0) {
			service.y = smoothstep(0.0,2.0,wake_tower.z)*(1.0-smoothstep(15.0,17.0,wake_tower.z));
		}
	}
	if (blade) {
		bool x_axis = info.r < 10.5;
		vec3 pivot = x_axis ? vec3(0.0,info.b,info.g) : vec3(info.g,info.b,0.0);
		float angle = shaft_angle(centre.xz+pivot.xz)*logistics_speed*info.a;
		float sn = sin(angle), cs = cos(angle);
		mat3 basis_world = mat3(MODEL_MATRIX);
		mat3 inv_world = inverse(basis_world);
		paint_x.xyz = rotor(paint_x.xyz,x_axis,sn,cs);
		paint_z = rotor(paint_z,x_axis,sn,cs);
		VERTEX = inv_world * (rotor(basis_world*VERTEX - pivot,x_axis,sn,cs) + pivot);
		NORMAL = normalize(inv_world * rotor(basis_world*NORMAL,x_axis,sn,cs));
		info = vec4(1.0,0.0,0.0,0.0);
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float aa_line(float coord, float pitch, float width) {
	float d = abs(fract(coord / pitch + 0.5) - 0.5) * pitch;
	float px = max(fwidth(coord), 0.0005);
	float half_px = 0.5 * px;
	float coverage = clamp((width+half_px-d)/px,0.0,1.0) - clamp((half_px-width-d)/px,0.0,1.0);
	return coverage * (1.0-smoothstep(0.18,0.55,px/pitch));
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 col = COLOR.rgb;
	int k = int(info.r + 0.5);
	bool top = wn.y > 0.6;
	bool bottom = wn.y < -0.6;
	bool xface = abs(wn.x) > abs(wn.z);
	vec3 p = rigid_surface > 0.5 ? box_coord : wp;
	vec2 uv = top || bottom ? p.xz : vec2(xface ? p.z : p.x, p.y);
	vec3 T = top || bottom ? vec3(1.0, 0.0, 0.0) : (xface ? vec3(0.0, 0.0, sign(wn.x)) : vec3(-sign(wn.z), 0.0, 0.0));
	vec3 B = top || bottom ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);

	int set = 0;
	if (k == 1) { set = 2; }
	else if (k == 3 && top) { set = 3; }
	else if (k == 2 || k == 4 || k == 8) { set = 1; }
	float tile = set == 0 ? tile_m.x : (set == 1 ? tile_m.y : (set == 2 ? tile_m.z : tile_m.w));
	float mean = set == 0 ? mean_lin.x : (set == 1 ? mean_lin.y : (set == 2 ? mean_lin.z : mean_lin.w));
	vec2 tuv = uv / tile + info.a * 3.7;
	if (coated_v6 && set != 0) {
		// Плиточные швы и рифление имеют одно направление на всей плоскости.
		tuv = uv / tile;
	}
	vec2 tuv2 = vec2(tuv.y, -tuv.x) * 0.43 + 0.31;
	vec2 dx = dFdx(tuv), dy = dFdy(tuv);
	vec2 dx2 = dFdx(tuv2), dy2 = dFdy(tuv2);
	float texel = length(max(abs(dx), abs(dy)));
	float pixel_m = max(length(dFdx(uv)), length(dFdy(uv))) * distance_softness;
	float tex_fade = 1.0 - smoothstep(0.019, 0.16, texel*distance_softness);
	float normal_fade = 1.0 - smoothstep(0.004, 0.051, texel*distance_softness);
	float macro = texture(aggregate, uv * 0.006 + info.a).r;
	float blend_uv = set == 3 ? 0.0 : smoothstep(0.35, 0.65, macro);
	if (coated_v6) { blend_uv = 0.0; }
	// Derivatives above are unconditional. Once a contribution has faded
	// to zero, skip those anisotropic fetches entirely. Coated surfaces
	// and decks never blend in the rotated texture.
	vec3 a1 = vec3(1.0), a2 = vec3(1.0);
	vec3 n1 = vec3(0.5, 0.5, 1.0), n2 = vec3(0.5, 0.5, 1.0);
	if (tex_fade > 0.0) {
		if (set == 0) {
			a1 = textureGrad(tex_concrete, tuv, dx, dy).rgb;
			if (blend_uv > 0.0) { a2 = textureGrad(tex_concrete, tuv2, dx2, dy2).rgb; }
			if (normal_fade > 0.0) {
				n1 = textureGrad(nrm_concrete, tuv, dx, dy).rgb;
				if (blend_uv > 0.0) { n2 = textureGrad(nrm_concrete, tuv2, dx2, dy2).rgb; }
			}
		} else if (set == 1) {
			a1 = textureGrad(tex_panel, tuv, dx, dy).rgb;
			if (blend_uv > 0.0) { a2 = textureGrad(tex_panel, tuv2, dx2, dy2).rgb; }
			if (normal_fade > 0.0) {
				n1 = textureGrad(nrm_panel, tuv, dx, dy).rgb;
				if (blend_uv > 0.0) { n2 = textureGrad(nrm_panel, tuv2, dx2, dy2).rgb; }
			}
		} else if (set == 2) {
			a1 = textureGrad(tex_metal, tuv, dx, dy).rgb;
			if (blend_uv > 0.0) { a2 = textureGrad(tex_metal, tuv2, dx2, dy2).rgb; }
			if (normal_fade > 0.0) {
				n1 = textureGrad(nrm_metal, tuv, dx, dy).rgb;
				if (blend_uv > 0.0) { n2 = textureGrad(nrm_metal, tuv2, dx2, dy2).rgb; }
			}
		} else {
			a1 = textureGrad(tex_deck, tuv, dx, dy).rgb;
			if (normal_fade > 0.0) {
				n1 = textureGrad(nrm_deck, tuv, dx, dy).rgb;
			}
		}
	}
	// В Compatibility выборка альбедо и средняя яркость должны быть в одном пространстве.
	float norm_mean = OUTPUT_IS_SRGB ? 1.055*pow(max(mean,0.0032),1.0/2.4)-0.055 : mean;
	vec3 alb = mix(a1, a2, blend_uv) / max(norm_mean,0.001);
	if (set == 2) {
		alb = mix(alb, vec3(dot(alb, vec3(0.2126, 0.7152, 0.0722))) * vec3(0.95, 1.01, 1.04), coated_v6 ? 0.83 : 0.72);
	}
	// Обратный поворот второй пары касательных перед смешиванием.
	n1 = mix(n1, vec3(1.0 - n2.y, n2.x, n2.z), blend_uv);
	// Материал с низкими значениями шероховатости получает более широкий блик вдали.
	alb = vec3(1.0) + (clamp(alb, vec3(0.35), vec3(2.0)) - vec3(1.0)) * (facade_contrast * tex_fade);

	float big = texture(aggregate, uv * 0.011 + info.a).r;
	float streak = texture(aggregate, vec2(uv.x * 0.05, uv.y * 0.014 + info.a)).r;
	float seep = top ? 0.0 : smoothstep(0.6, 0.92, streak + big * 0.15);
	float tone = 1.0 + (big - 0.5) * 0.4 - seep * 0.35;
	if (top) {
		tone *= 0.88 - smoothstep(0.45, 0.8, big) * 0.14;
	}
	float detail = 1.0 - smoothstep(0.10, 1.35, pixel_m);
	if (set == 3 && top) {
		// Листы настила, швы, парные крепления. Тон и шаг заданы в метрах.
		vec2 pitch = vec2(2.4, 4.8);
		vec2 cell_id = floor(uv / pitch);
		vec2 local_uv = abs(fract(uv / pitch + vec2(0.5)) - vec2(0.5)) * pitch;
		float seams = max(aa_line(uv.x,pitch.x,0.012),aa_line(uv.y,pitch.y,0.014));
		float footprint = length(fwidth(uv));
		float bolt = 1.0 - smoothstep(0.022,0.032+footprint,length(local_uv-vec2(0.085)));
		float wear = smoothstep(0.28,0.68,big);
		tone *= 0.92 + 0.05+0.10*(hash2(cell_id)-0.5)*detail - detail*(0.34*seams + 0.28*bolt*(1.0-smoothstep(0.008,0.049,footprint)));
		col = mix(col, col*vec3(0.82,0.88,0.94),wear*0.55);
	}
	if (!top && !bottom && set == 0) {
		// Опалубочный бетон: крупные панели заливки, горизонтальные швы подъёма,
		// следы досок, вертикальные стыки щитов. Всё — только тон, без доп. сэмплов.
		vec2 panel = floor(vec2(uv.x / 9.6, uv.y / 11.5));
		tone += (hash2(panel + info.a * 7.0) - 0.5) * 0.12 * (1.0-smoothstep(1.1,4.2,pixel_m));
		// Швы заливки (подъём опалубки) — горизонтали каждые ~3.8 м, крупные и тёмные.
		float lift = aa_line(uv.y, 3.8, 0.05);
		// Следы досок опалубки — частые тонкие горизонтали, со случайным сдвигом панели; гаснут вдали.
		float boards = aa_line(uv.y + hash2(panel) * 0.3, 0.3, 0.012);
		// Вертикальные стыки щитов, со сдвигом через ряд.
		float joints = aa_line(uv.x + mod(panel.y, 2.0) * 4.8, 9.6, 0.05);
		tone -= (lift * 0.16 + joints * 0.12) * detail;
		tone -= boards * 0.055 * (1.0-smoothstep(0.032,0.127,pixel_m));
		// Копоть и слоистость по высоте: низ грязнее, верх чище.
		tone -= (1.0 - smoothstep(-200.0, 700.0, wp.y)) * 0.09 * (0.5 + 0.5 * big);
	}
	if (!top && !bottom && info.g > 0.0) {
		// Технические пояса вместо «жилых секций»: редкие горизонтальные полосы, в них —
		// узкие тёмные щели. Нет сетки ленточных окон; горящих единицы, холодные/угольные.
		float band_sel = texture(aggregate, vec2(uv.x * 0.004, uv.y * 0.02) + info.a * 3.1).b;
		float belt = mix(smoothstep(0.735, 0.825, band_sel),1.0,service.y);
		if (belt > 0.001) {
			float pitch_x = 3.0;
			vec2 cv = vec2(uv.x / pitch_x, uv.y / floor_pitch);
			vec2 cell = floor(cv);
			vec2 f = fract(cv);
			// Щель есть не в каждой ячейке — доля задаётся info.g; узкая вертикальная прорезь.
			float present = step(1.0 - mix(clamp(info.g, 0.0, 0.6),0.87,service.y), hash2(cell + info.a * 5.0));
			vec2 aa = clamp(vec2(pixel_m) / vec2(pitch_x, floor_pitch) * 0.60,vec2(0.001),vec2(0.23));
			vec2 aperture = vec2(1.0)-smoothstep(vec2(0.07,0.29)-aa,vec2(0.07,0.29)+aa,abs(f-vec2(0.49,0.51)));
			float slit = aperture.x*aperture.y*present;
			// Горящих единицы: малая доля щелей, холодный или угольный свет (не тёплая лампа).
			float h17 = hash2(cell + 17.0);
			float lit = slit * step(1.0 - clamp(info.b+0.16*service.x+service.y,0.0,1.0), h17);
			// Вдали щель меньше пикселя — не мерцает: усредняется в слабое затемнение пояса.
			float far_w = smoothstep(0.17, 0.70, pixel_m);
			tone -= mix(slit, 0.08*info.g, far_w) * 0.55 * belt;
			vec3 cold = mix(vec3(0.32, 0.39, 0.47), vec3(0.22, 0.15, 0.11), step(0.6, hash2(cell + 3.0)));
			float wake_mean = 0.87*0.14*0.58*service.y;
			EMISSION += mix(cold,vec3(0.72,0.85,0.89),service.y)*mix(lit,wake_mean,far_w)*(0.9+service.y*1.6)*belt;
		}
	}
	if (set == 2) {
		float rust = smoothstep(0.55, 0.85, streak + macro * 0.2);
		col = mix(col, col * vec3(1.3, 0.92, 0.72), rust * (coated_v6 ? 0.095 : 0.12));
	}
	if (set == 0 && !top) {
		// Ржавые подтёки на бетоне: узкие тёплые потёки по сильным стрикам (без доп. сэмплов).
		float crust = smoothstep(0.72, 0.95, streak + big * 0.10);
		col = mix(col, col * vec3(1.14, 0.84, 0.64), crust * (coated_v6 ? 0.085 : 0.10));
	}
	float h = clamp((wp.y - abyss_y) / (sky_y - abyss_y), 0.0, 1.0);
	float sky = mix(0.3, 1.0, pow(h, 0.9));
	// Под сводом — тень: свет приходит сбоку из «окон» между рёбрами, верх тёмный.
	sky *= 1.0 - 0.15 * smoothstep(1300.0, 2100.0, wp.y);
	if (bottom) {
		sky *= 0.75;
	}
	ALBEDO = col * alb * max(tone, 0.15) * sky;
	vec3 nt = n1 * 2.0 - 1.0;
	// В сжатых картах канал B может отсутствовать. Восстанавливаем Z из RG.
	nt.z = sqrt(max(0.0625, 1.0-dot(nt.xy,nt.xy)));
	float ns = normal_strength * (set == 0 ? 0.40 : 0.54) * normal_fade;
	vec3 n_ws = normalize(T * nt.x * ns + B * nt.y * ns + wn * max(nt.z, 0.2));
	if (rigid_surface > 0.5) n_ws = paint_world(n_ws,paint_x,paint_z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	ROUGHNESS = set == 2 ? 0.65 : 0.92;
	METALLIC = set == 2 ? 0.3 : 0.0;
	if (coated_v6) {
		vec4 response = textureGrad(finish_v6, tuv, dx, dy);
		float gloss_map = set == 0 ? response.r : (set == 1 ? response.g : (set == 2 ? response.b : response.a));
		// Гладкость глазури, вода на настиле и шероховатая окалина на стали.
		ROUGHNESS = mix(ROUGHNESS, clamp(gloss_map, 0.14, 0.97), tex_fade);
		if (set == 2 || set == 3) {
			METALLIC = (1.0 - smoothstep(0.59, 0.84, gloss_map)) * (set == 2 ? 0.62 : 0.39);
		}
		if (set == 0 && !top && !bottom) {
			float mineral_field = texture(aggregate, vec2(uv.x * 0.014,uv.y * 0.003) + info.a).r;
			float salt = smoothstep(0.47,0.79,mineral_field * 0.53 + streak * 0.63);
			ALBEDO *= mix(vec3(1.025),vec3(0.64,0.72,0.71),salt);
			ROUGHNESS = clamp(ROUGHNESS - 0.12*salt,0.27,0.98);
		}
	}
	if (k == 7 || k == 8) {
		float cycle = fract(TIME * logistics_speed / 24.0 + info.a - info.b);
		float open_time = smoothstep(0.05,0.12,cycle)*(1.0-smoothstep(0.45,0.53,cycle));
		if (k == 7) {
			ALBEDO = col*0.18;
			EMISSION = col*(0.05+2.25*open_time);
		} else {
			// Пара створок расходится, каретка останавливается на полке и уходит.
			float u = xface ? box_coord.z : box_coord.x;
			float v = box_coord.y;
			float pos = -0.76 + 0.76*smoothstep(0.10,0.23,cycle) + 0.76*smoothstep(0.32,0.45,cycle);
			float window = 1.0-smoothstep(0.0,0.012,abs(u)-open_time*0.5+0.013);
			float cart = (1.0-smoothstep(0.18,0.19,abs(u-pos)))*step(abs(v),0.4);
			float ridge = mix(smoothstep(0.68,0.9,fract((u-pos)*24.0)),0.21,smoothstep(0.08,0.45,pixel_m));
			float lock = (1.0-smoothstep(0.024,0.045,abs(v+0.26)))*(1.0-smoothstep(0.10,0.14,abs(u-pos)))*(1.0-smoothstep(0.04,0.17,pixel_m));
			ALBEDO = mix(vec3(0.065,0.078,0.084),vec3(0.015)+col*cart*(0.55+0.17*ridge),window);
			EMISSION = window*cart*(vec3(0.07,0.055,0.04) + lock*vec3(1.08,0.94,0.72));
			METALLIC = 0.46;
			ROUGHNESS = 0.65;
		}
	} else if (k == 9) {
		// Волна сигналов проходит по реальным секциям кольца за 42 секунды.
		float clock = district_clock.x >= 0.0 ? district_clock.x : TIME;
		float offset = abs(fract(clock * logistics_speed / 42.0 - info.a + 0.5) - 0.5);
		EMISSION = col * (0.035 + 3.2 * (1.0 - smoothstep(0.0,0.068,offset)));
		ALBEDO = col * 0.12;
	} else if (k == 5) {
		ALBEDO = col * 0.15;
		EMISSION = col*2.6+vec3(0.35,0.73,0.83)*service.x*2.1+vec3(1.0,1.15,1.2)*service.y;
	} else if (k == 6) {
		// Матовая эмаль. Читается в тени, но не светится белым, как лампа.
		vec3 enamel = pow(max(col, vec3(0.0)), vec3(2.0));
		ALBEDO = enamel * (0.62 + 0.16 * big);
		EMISSION = enamel * 0.32;
		ROUGHNESS = 0.78;
		METALLIC = 0.08;
	} else {
		// Отражённый свет: теневые стороны и низы консолей не уходят в чистый чёрный.
		// Не зависит от затемнения по высоте (sky) — иначе на нижних гранях он ~0.
		// Нижние поверхности получают рассеянный свет, площадки открыты к своду.
		float bounce = bottom ? 1.12 : (top ? 1.18 : 1.0);
		vec3 reflected_air = mix(vec3(dot(fog_light, vec3(0.2126,0.7152,0.0722))), fog_light, 0.58);
		EMISSION += max(col * alb, vec3(k == 2 ? 0.066 : 0.13)) * reflected_air * ambient_return * bounce * mix(0.65, 1.28, h);
		// Дно трущоб: тлеющий тёплый подсвет от костров и окон — тени не уходят в чистый чёрный.
		float slum = 1.0 - smoothstep(-700.0, -640.0, wp.y);
		EMISSION += max(col * alb, vec3(0.3)) * vec3(0.30, 0.19, 0.11) * slum;
	}
	// Туман: цвет зависит только от направления взгляда (как AbyssSky), плотность — вниз и в глубину.
	vec3 ray = wp - CAMERA_POSITION_WORLD;
	float dist = length(ray);
	float dir_y = ray.y / max(dist, 0.001);
	float deep = 1.0 - smoothstep(-500.0, 450.0, wp.y);
	// Вверх тоже дымка: колоссы и высотки растворяются в светлом зените, «потолка» нет.
	float high = smoothstep(1100.0, 1700.0, wp.y);
	float density = fog_density * (1.0 + 1.85 * smoothstep(0.0,0.62,-dir_y) + 1.2 * deep + 0.55 * high);
	float range_end = max(1.0,horizon_end);
	float remaining = exp(-max(dist-8.0,0.0)*density);
	float edge_fade = smoothstep(0.73*range_end,range_end,dist);
	float transmission = remaining*(1.0-edge_fade);
	vec3 fog_col = city_air(dir_y);
	float signal = (k == 5 || k == 7 || k == 9) ? 1.0 : 0.0;
	float glow_t = mix(transmission, pow(remaining,0.76)*(1.0-edge_fade),signal);
	ROUGHNESS = mix(max(ROUGHNESS,0.71),ROUGHNESS,normal_fade);
	SPECULAR = 0.39 * transmission;
	METALLIC *= transmission;
	ALBEDO *= transmission;
	EMISSION = EMISSION * glow_t + fog_col * (1.0-transmission);
	if (isnan(ALBEDO.r) || isnan(EMISSION.r) || isnan(NORMAL.x)) { ALBEDO = vec3(0.0); EMISSION = vec3(1.0, 0.0, 1.0); NORMAL = vec3(0.0, 0.0, 1.0); }
}
