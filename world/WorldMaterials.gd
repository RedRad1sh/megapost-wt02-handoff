class_name WorldMaterials
extends RefCounted
## Архитектурная палитра мира на CC0-материалах ambientCG (assets/materials/<роль>/, лицензия — manifest.json).
##
## Каждый материал — полноценный PBR: albedo + normal (GL) + roughness (+ metal, + ao). UV боксов считаются
## в WorldBatch._append_box в мировых метрах (1 тайл = 1/UV_PER_M м), поэтому tile_m здесь — реальный размер
## повтора текстуры в метрах. Старые имена (concrete(), steel(), facade() ...) сохранены, их используют
## CellBuilder / MegaFacade / BuildingGen; новые роли — по именам папок.

const ROOT := "res://assets/materials/"
## Должно совпадать с множителем UV в WorldBatch._append_box.
const UV_PER_M := 0.085
## Не используем stochastic blending на фасадных плоскостях: на тонких перекрывающихся
## коробках он даёт рябь, грязные границы и shimmer в gl_compatibility.
const USE_STOCHASTIC_FACADE := false

## Доля metallic у металлических ролей (см. role()).
const METAL_STRENGTH := 0.8

static var _cache: Dictionary = {}


# ---------------------------------------------------------------- старые имена -> роли

## Плиты, полы, мостики.
static func concrete() -> Material:
	return _tile_mat("concrete_seamless", 8.0, 0.30, 2.0)


## Опоры, рёбра, нижние пояса, козырьки.
static func concrete_dark() -> Material:
	return _tile_mat("concrete_seamless", 8.0, 0.22, 2.2)


## Стены корпусов (холодные).
static func facade() -> Material:
	return _tile_mat("concrete_seamless", 16.0, 0.30, 1.8)


## Стены корпусов (тёплые).
static func facade_warm() -> Material:
	return _tile_mat("concrete_seamless", 16.0, 0.34, 1.8, Color(1.0, 0.95, 0.88))


static func steel() -> Material:
	return _tile_mat("steel_structural", 1.6, 0.16, 1.7)


static func dark_steel() -> Material:
	return _tile_mat("steel_dark", 1.6, 0.08, 1.7)


static func floor_lane() -> Material:
	return _tile_mat("deck_plate", 1.5, 0.10, 1.7)


# ---------------------------------------------------------------- новые роли

static func wall_dark() -> Material:
	return _tile_mat("concrete_seamless", 3.0, 0.13, 1.8)


static func ceiling() -> Material:
	return _tile_mat("concrete_seamless", 3.0, 0.12, 1.8)


static func grating() -> Material:
	return _tile_mat("grating", 1.4, 0.09, 1.7)


static func girder() -> Material:
	return _tile_mat("girder_sooty", 2.4, 0.09, 1.7)


static func corrugated() -> Material:
	return _tile_mat("corrugated_dark", 2.0, 0.10, 1.7)

static func roof_membrane() -> Material:
	return _tile_mat("floor_dark", 4.0, 0.18, 2.2)


## Крупные бетонные поверхности: кастомный шейдер с мировой макро-вариацией против тайлинга.
## detail-слой StandardMaterial3D не рендерится в gl_compatibility, поэтому вариация здесь.
static func _tile_mat(role_name: String, tile_m: float, target_lum: float, normal_depth: float, tint: Color = Color.WHITE) -> Material:
	var key := "tile|%s|%.2f|%.3f|%s" % [role_name, tile_m, target_lum, tint.to_html()]
	if _cache.has(key):
		return _cache[key]
	var dir := ROOT + role_name + "/"
	var k_srgb := clampf(pow(target_lum / maxf(_src_lum(role_name), 0.001), 1.0 / 2.2), 0.25, 2.4)
	var base_scale := 1.0 / (tile_m * UV_PER_M)
	var mat := ShaderMaterial.new()
	mat.shader = _tile_shader()
	mat.set_shader_parameter("base_tex", _tex(dir + "albedo.jpg"))
	mat.set_shader_parameter("normal_tex", _tex(dir + "normal.jpg"))
	mat.set_shader_parameter("rough_tex", _tex(dir + "rough.jpg"))
	mat.set_shader_parameter("base_color", Color(k_srgb * tint.r, k_srgb * tint.g, k_srgb * tint.b, 1.0))
	mat.set_shader_parameter("base_scale", base_scale)
	# вторая, другая текстура + мировая маска: единого повторяющегося тайла нет
	mat.set_shader_parameter("second_tex", _tex(ROOT + "wall_board/albedo.jpg") if USE_STOCHASTIC_FACADE else _white_texture())
	mat.set_shader_parameter("normal2_tex", _tex(ROOT + "wall_board/normal.jpg") if USE_STOCHASTIC_FACADE else _flat_normal_texture())
	mat.set_shader_parameter("second_scale", base_scale * 0.7)
	var stochastic_world_m := 1.0
	mat.set_shader_parameter("stochastic_cell", stochastic_world_m / tile_m)
	mat.set_shader_parameter("second_stochastic_cell", stochastic_world_m * 0.7 / tile_m)
	var metal_tex := _tex(dir + "metal.jpg")
	mat.set_shader_parameter("metal_tex", metal_tex if metal_tex != null else _white_texture())
	mat.set_shader_parameter("metallic_strength", METAL_STRENGTH if _is_metal_role(role_name) else 0.0)
	mat.set_shader_parameter("mask_tex", _tex(ROOT + "macro_grunge/albedo.jpg") if USE_STOCHASTIC_FACADE else _white_texture())
	mat.set_shader_parameter("mask_scale", 0.03 if USE_STOCHASTIC_FACADE else 0.0)
	mat.set_shader_parameter("normal_depth", normal_depth if USE_STOCHASTIC_FACADE else 0.72)
	mat.set_shader_parameter("use_stochastic", 1.0 if USE_STOCHASTIC_FACADE else 0.0)
	_cache[key] = mat
	return mat

static var _tile_shader_res: Shader = null
static var _tile_shader_fogless: Shader = null

static func _tile_shader(fogless: bool = false) -> Shader:
	if fogless:
		if _tile_shader_fogless == null:
			_tile_shader_fogless = _build_tile_shader(true)
		return _tile_shader_fogless
	if _tile_shader_res == null:
		_tile_shader_res = _build_tile_shader(false)
	return _tile_shader_res

static func _build_tile_shader(fogless: bool) -> Shader:
	var s := Shader.new()
	var rm := "blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx"
	if fogless:
		rm += ", fog_disabled"
	s.code = """
shader_type spatial;
render_mode %s;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float base_scale = 5.0;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_depth = 1.7;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic;
uniform sampler2D metal_tex : filter_linear_mipmap_anisotropic;
uniform float metallic_strength = 0.0;
uniform sampler2D second_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal2_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float second_scale = 3.5;
uniform float stochastic_cell = 1.0;
uniform float second_stochastic_cell = 1.0;
uniform sampler2D mask_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float mask_scale = 0.03;
uniform float use_stochastic = 0.0;
varying vec3 wpos;
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
vec2 rotate_uv(vec2 uv, float angle) {
	vec2 center = vec2(0.5);
	float c = cos(angle);
	float s = sin(angle);
	uv -= center;
	return vec2(c * uv.x - s * uv.y, s * uv.x + c * uv.y) + center;
}
vec2 rotate_derivative(vec2 derivative, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * derivative.x - s * derivative.y, s * derivative.x + c * derivative.y);
}
vec3 rotate_normal(vec3 normal, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec3(c * normal.x - s * normal.y, s * normal.x + c * normal.y, normal.z);
}
vec4 stochastic_sample(sampler2D tex, vec2 uv, vec2 duv_dx, vec2 duv_dy, float cell_size, bool normal_map) {
	vec2 scaled_uv = uv / cell_size;
	vec2 cell = floor(scaled_uv);
	vec2 local_uv = fract(scaled_uv);
	vec2 blend = smoothstep(vec2(0.14), vec2(0.86), local_uv);
	vec4 sum = vec4(0.0);
	for (int y = 0; y <= 1; y++) {
		for (int x = 0; x <= 1; x++) {
			vec2 neighbor = cell + vec2(float(x), float(y));
			vec2 r = hash2(neighbor);
			float angle = floor(r.x * 4.0) * 1.5707963;
			vec2 sample_uv = rotate_uv(local_uv, angle) + r * 0.73;
			vec2 dudx = rotate_derivative(duv_dx / cell_size, angle);
			vec2 dudy = rotate_derivative(duv_dy / cell_size, angle);
			vec4 sample_value = textureGrad(tex, sample_uv, dudx, dudy);
			if (normal_map) {
				sample_value.xyz = rotate_normal(sample_value.xyz * 2.0 - 1.0, -angle) * 0.5 + 0.5;
			}
			float weight_x = mix(1.0 - blend.x, blend.x, float(x));
			float weight_y = mix(1.0 - blend.y, blend.y, float(y));
			sum += sample_value * weight_x * weight_y;
		}
	}
	return sum;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 buv = UV * base_scale;
	vec2 suv = UV * second_scale;
	vec2 muv = vec2(wpos.x + wpos.z, wpos.y) * mask_scale;
	float m = mask_scale > 0.0 ? smoothstep(0.78, 1.0, texture(mask_tex, muv).r) : 0.0;
	vec2 base_dx = dFdx(buv);
	vec2 base_dy = dFdy(buv);
	vec2 second_dx = dFdx(suv);
	vec2 second_dy = dFdy(suv);
	vec3 a = (use_stochastic > 0.5 ? stochastic_sample(base_tex, buv, base_dx, base_dy, stochastic_cell, false) : textureGrad(base_tex, buv, base_dx, base_dy)).rgb;
	vec3 b = (use_stochastic > 0.5 ? stochastic_sample(second_tex, suv, second_dx, second_dy, second_stochastic_cell, false) : textureGrad(second_tex, suv, second_dx, second_dy)).rgb;
	vec3 n1 = (use_stochastic > 0.5 ? stochastic_sample(normal_tex, buv, base_dx, base_dy, stochastic_cell, true) : textureGrad(normal_tex, buv, base_dx, base_dy)).rgb;
	vec3 n2 = (use_stochastic > 0.5 ? stochastic_sample(normal2_tex, suv, second_dx, second_dy, second_stochastic_cell, true) : textureGrad(normal2_tex, suv, second_dx, second_dy)).rgb;
	ROUGHNESS = use_stochastic > 0.5 ? stochastic_sample(rough_tex, buv, base_dx, base_dy, stochastic_cell, false).r : textureGrad(rough_tex, buv, base_dx, base_dy).r;
	METALLIC = (use_stochastic > 0.5 ? stochastic_sample(metal_tex, buv, base_dx, base_dy, stochastic_cell, false).r : textureGrad(metal_tex, buv, base_dx, base_dy).r) * metallic_strength;
	ALBEDO = mix(a, b, m) * base_color.rgb * COLOR.rgb;
	NORMAL_MAP = mix(n1, n2, m);
	// При свёртке карты рельефа световой блик также должен становиться шире.
	float footprint = max(length(base_dx), length(base_dy));
	float micro = 1.0-smoothstep(0.003,0.040,footprint);
	NORMAL_MAP_DEPTH = min(normal_depth,1.2)*micro;
	ROUGHNESS = mix(max(ROUGHNESS,0.70),max(ROUGHNESS,0.24),micro);
	SPECULAR = mix(0.26,0.42,micro);
}
""" % rm
	return s

## Клонирует anti-tile ShaderMaterial с отключённым туманом (для дальних силуэтов мегаструктур).
static func fogless_clone(mat: Material) -> Material:
	if not mat is ShaderMaterial:
		return mat
	var sm := mat as ShaderMaterial
	var out := ShaderMaterial.new()
	out.shader = _tile_shader(true)
	for u in sm.shader.get_shader_uniform_list():
		out.set_shader_parameter(String(u["name"]), sm.get_shader_parameter(String(u["name"])))
	return out


static func pipe() -> StandardMaterial3D:
	return role("pipe_gunmetal", 1.2, 0.09)


static func rail() -> StandardMaterial3D:
	return role("rail_worn", 1.0, 0.10)


static func panel_painted() -> Material:
	return _tile_mat("concrete_seamless", 2.0, 0.16, 1.7)


static func painted_panel_variant(index: int = 0) -> Material:
	var tones: Array[Color] = [
		Color(0.70, 0.82, 0.76),
		Color(0.82, 0.68, 0.42),
		Color(0.58, 0.72, 0.80),
		Color(0.76, 0.63, 0.52),
	]
	return _tile_mat("concrete_seamless", 16.0, 0.23, 1.7, tones[posmod(index, tones.size())])


static func corrugated_grey_variant(index: int = 0) -> Material:
	var tones: Array[Color] = [
		Color(0.72, 0.79, 0.82),
		Color(0.78, 0.76, 0.68),
		Color(0.58, 0.70, 0.73),
	]
	return _tile_mat("corrugated_grey", 1.8, 0.24, 1.7, tones[posmod(index, tones.size())])


## Умножает базовый цвет материала независимо от типа (Standard или anti-tile Shader).
static func mul_albedo(mat: Material, c: Color) -> void:
	if mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_color *= c
	elif mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		var cur: Color = sm.get_shader_parameter("base_color")
		sm.set_shader_parameter("base_color", cur * c)


# ---------------------------------------------------------------- фактурные PBR-роли для Мегаструктур и мокрых крыш

## Пятнистый грубый монолитный бетон с выраженным рельефом опалубки для циклопических стен.
static func mega_concrete_stained() -> Material:
	return _tile_mat("concrete_seamless", 40.0, 0.16, 2.4, Color(0.94, 0.95, 0.97))


## Тёмный почерневший бетон контрфорсов, глубоких щелей и нависающих консолей.
static func mega_concrete_dark() -> Material:
	return _tile_mat("girder_sooty", 4.6, 0.075, 2.6, Color(0.88, 0.90, 0.94))


## Светло-серый бетон с дощатой опалубкой и вертикальными потёками (для ребристых башен и Рассечённого Монолита).
static func mega_concrete_board() -> Material:
	return _tile_mat("concrete_seamless", 4.8, 0.18, 2.4, Color(0.96, 0.97, 0.98))


## Глубокая закопчённая ржаво-угольная порода для трещин, разломов и выщербленных пустот.
static func mega_fracture_void() -> StandardMaterial3D:
	var m := role("rust_dark", 3.2, 0.032, Color(0.82, 0.85, 0.90))
	m.normal_scale = 2.8
	m.ao_light_affect = 0.96
	return m


## Ржавая ячеистая решётка-соты для отвесных стен-ульев Мегаструктуры.
static func mega_hive_grate() -> StandardMaterial3D:
	var m := role("grating", 3.2, 0.075, Color(1.06, 0.84, 0.68))
	m.normal_scale = 2.8
	m.ao_light_affect = 0.94
	return m


## Окисленные ржаво-медные пневмотрубы и индустриальные артерии на фасаде Мегаструктуры.
static func mega_rust_pipe() -> StandardMaterial3D:
	var m := role("corrugated_rust", 3.4, 0.105, Color(1.32, 0.78, 0.46))
	m.normal_scale = 2.6
	m.ao_light_affect = 0.90
	return m


## Тёмная ржавая сталь для старых перил, мостов над пропастью, цепей и крановых ферм.
static func mega_rust_steel() -> StandardMaterial3D:
	var m := role("steel_rust", 3.0, 0.085, Color(1.18, 0.80, 0.56))
	m.normal_scale = 2.4
	m.ao_light_affect = 0.90
	return m


## Мокрая тёмная бетонная крыша/мостовая после дождя с текстурой бетона и зеркальным бликом.
static func wet_rooftop() -> StandardMaterial3D:
	if not _cache.has("wet_rooftop_pbr"):
		var m := role("floor_damp", 3.4, 0.075, Color(0.88, 0.92, 0.98)).duplicate() as StandardMaterial3D
		m.roughness = 0.22
		m.metallic = 0.36
		m.normal_scale = 1.45
		_cache["wet_rooftop_pbr"] = m
	return _cache["wet_rooftop_pbr"]


# ---------------------------------------------------------------- без текстур

static func window_dark() -> StandardMaterial3D:
	if not _cache.has("window_dark"):
		var m := _flat(Color(0.06, 0.085, 0.115), 0.22, 0.55)
		_cache["window_dark"] = m
	return _cache["window_dark"]

## Тёмное стекло: отражает небо и соседние фасады, не заменяет окно светящейся пластиной.
static func window_glass() -> StandardMaterial3D:
	if not _cache.has("window_glass"):
		var m := _flat(Color(0.075, 0.115, 0.145), 0.065, 0.72)
		_cache["window_glass"] = m
	return _cache["window_glass"]

## Стекло перед слабо освещённым помещением; янтарь остаётся за поверхностью стекла.
static func window_glass_warm() -> StandardMaterial3D:
	if not _cache.has("window_glass_warm"):
		var m := _flat(Color(0.15, 0.125, 0.085), 0.09, 0.64)
		_cache["window_glass_warm"] = m
	return _cache["window_glass_warm"]

## Прозрачное стекло квартирного окна: сквозь него видна собранная комната.
static func window_glass_clear() -> StandardMaterial3D:
	if not _cache.has("window_glass_clear"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.62, 0.72, 0.76, 0.14)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.06
		m.metallic = 0.35
		m.metallic_specular = 0.8
		_cache["window_glass_clear"] = m
	return _cache["window_glass_clear"]

## Дальний силуэт не растворяется в compatibility fog, но остаётся холодным и менее контрастным, чем ближняя архитектура.
static func horizon_silhouette(accent: bool = false) -> StandardMaterial3D:
	var key := "horizon_silhouette_accent" if accent else "horizon_silhouette"
	if not _cache.has(key):
		var source := role("girder_sooty", 4.6, 0.075, Color(0.88, 0.90, 0.94)) if accent else role("wall_hero", 5.2, 0.14, Color(0.94, 0.95, 0.97))
		var m := source.duplicate() as StandardMaterial3D
		m.roughness = maxf(m.roughness, 0.88)
		m.metallic = 0.0
		m.disable_fog = true
		_cache[key] = m
	return _cache[key]


## Небольшой светильник внутри оконного блока, а не вся его площадь.
static func window_lamp() -> StandardMaterial3D:
	if not _cache.has("window_lamp"):
		_cache["window_lamp"] = _emissive(Color(0.48, 0.32, 0.15), Color(0.90, 0.62, 0.28), 0.38)
	return _cache["window_lamp"]


static func emissive_amber() -> StandardMaterial3D:
	if not _cache.has("emissive_amber"):
		_cache["emissive_amber"] = _emissive(Color(0.88, 0.54, 0.18), Color(1.0, 0.56, 0.16), 2.1)
	return _cache["emissive_amber"]


static func emissive_amber_dim() -> StandardMaterial3D:
	if not _cache.has("emissive_amber_dim"):
		_cache["emissive_amber_dim"] = _emissive(Color(0.32, 0.22, 0.11), Color(0.85, 0.48, 0.16), 0.55)
	return _cache["emissive_amber_dim"]


static func emissive_cyan() -> StandardMaterial3D:
	if not _cache.has("emissive_cyan"):
		_cache["emissive_cyan"] = _emissive(Color(0.18, 0.50, 0.66), Color(0.28, 0.76, 1.0), 1.75)
	return _cache["emissive_cyan"]


static func emissive_red() -> StandardMaterial3D:
	if not _cache.has("emissive_red"):
		_cache["emissive_red"] = _emissive(Color(0.65, 0.09, 0.06), Color(1.0, 0.10, 0.05), 2.0)
	return _cache["emissive_red"]


static func district_boundary_marker() -> StandardMaterial3D:
	if not _cache.has("district_boundary_marker"):
		var marker := role("steel_dark", 1.0, 0.12, Color(0.18, 0.52, 0.78)).duplicate() as StandardMaterial3D
		marker.emission_enabled = true
		marker.emission = Color(0.08, 0.38, 0.85)
		marker.emission_energy_multiplier = 2.2
		marker.roughness = 0.42
		_cache["district_boundary_marker"] = marker
	return _cache["district_boundary_marker"]


# ---------------------------------------------------------------- построение

## PBR-материал роли (папка assets/materials/<role>/). tile_m — метров на один повтор текстуры.
## target_lum — целевая линейная отражательная способность альбедо (0.1 — тёмная сталь, 0.17 — бетон):
## albedo-карты ambientCG сняты при разной экспозиции (0.13 .. 0.73), поэтому яркость приводится к цели по
## измеренной статистике (assets/materials/stats.json, пишет tools/prepare_material_imports.py).
## tint дополнительно подкрашивает (например, холоднее/теплее). Кэш по (role, tile, target, tint).
static func role(role_name: String, tile_m: float = 2.0, target_lum: float = 0.15, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "%s|%.2f|%.3f|%s" % [role_name, tile_m, target_lum, tint.to_html()]
	if _cache.has(key):
		return _cache[key]
	var dir := ROOT + role_name + "/"
	var mat := StandardMaterial3D.new()
	var src_lum := _src_lum(role_name)
	# albedo_color умножает albedo в sRGB-пространстве; коэффициент по яркости в линейном -> в sRGB степень 1/2.2.
	var k_srgb := clampf(pow(target_lum / maxf(src_lum, 0.001), 1.0 / 2.2), 0.25, 2.4)
	mat.albedo_color = Color(clampf(tint.r * k_srgb, 0.0, 1.0), clampf(tint.g * k_srgb, 0.0, 1.0), clampf(tint.b * k_srgb, 0.0, 1.0))
	var albedo := _tex(dir + "albedo.jpg")
	if albedo != null:
		mat.albedo_texture = albedo
	var normal := _tex(dir + "normal.jpg")
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 1.7
	var rough := _tex(dir + "rough.jpg")
	if rough != null:
		mat.roughness = 1.0
		mat.roughness_texture = rough
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		mat.roughness = 0.85
	var metal := _tex(dir + "metal.jpg")
	if metal != null and _is_metal_role(role_name):
		# Окружение без отражений (фон — плоский цвет): полный metallic даёт почти чёрную сталь.
		# 0.5 оставляет блик и тёмный тон, но фактура и цвет читаются.
		mat.metallic = METAL_STRENGTH
		mat.metallic_texture = metal
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		mat.metallic = 0.0
	var ao := _tex(dir + "ao.jpg")
	if ao != null:
		mat.ao_enabled = true
		mat.ao_texture = ao
		mat.ao_light_affect = 0.6
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	# WorldBatch даёт UV = мировые метры * UV_PER_M; scale приводит к нужному размеру повтора.
	var k := 1.0 / (tile_m * UV_PER_M)
	mat.uv1_scale = Vector3(k, k, k)
	# Макро-вариация против тайлинга: крупная grunge в 10× реже базы, multiply по UV2.
	var macro := _tex(ROOT + "macro_grunge/albedo.jpg")
	if macro != null:
		mat.detail_enabled = true
		mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		mat.uv2_scale = Vector3(k * 0.1, k * 0.1, k * 0.1)
		mat.detail_albedo = macro
		mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.vertex_color_use_as_albedo = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = mat
	return mat


static var _stats: Dictionary = {}


## Линейная яркость исходного альбедо роли (stats.json); 0.3, если статистики нет.
static func _src_lum(role_name: String) -> float:
	if _stats.is_empty():
		var f := FileAccess.open(ROOT + "stats.json", FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_stats = parsed
		if _stats.is_empty():
			_stats = {"_": {"lum_lin": 0.3}}
	if _stats.has(role_name):
		return float((_stats[role_name] as Dictionary)["lum_lin"])
	return 0.3


static func _is_metal_role(role_name: String) -> bool:
	for p in ["steel", "deck", "grating", "girder", "corrugated", "pipe", "rail", "conduit", "bulkhead", "rust"]:
		if role_name.begins_with(p):
			return true
	return false


static var _white_tex: Texture2D = null
static var _flat_normal_tex: Texture2D = null


static func _white_texture() -> Texture2D:
	if _white_tex == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGB8)
		image.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(image)
	return _white_tex


static func _flat_normal_texture() -> Texture2D:
	if _flat_normal_tex == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGB8)
		image.fill(Color(0.5, 0.5, 1.0))
		_flat_normal_tex = ImageTexture.create_from_image(image)
	return _flat_normal_tex


static func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func _flat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


static func _emissive(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := _flat(color, 0.42, 0.18)
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat
