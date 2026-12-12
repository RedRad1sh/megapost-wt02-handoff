class_name MegaMeshLib
extends RefCounted
## Кэш тяжёлых GLB для процедурного мира.
##
## Для каждой модели хранит:
##   mesh   — исходный меш (с авто-LOD импортёра) и запечённой трансформацией узла;
##   proxy  — грубый силуэт (~2.5k треугольников) для дальних планов;
##   ghost  — сверхгрубый силуэт (~400 треугольников) для горизонта мегаструктуры;
##   aabb   — габарит после трансформации узла (Y-up, метры модели).
## Прокси строятся один раз через ImporterMesh с сохранением UV-швов
## и кэшируются в user://mega_cache, поэтому повторный запуск их не пересчитывает.

const CACHE_DIR := "user://mega_cache"
const CACHE_VERSION := 11
## generate_lod принимает число ИНДЕКСОВ, поэтому треугольники * 3.
const PROXY_TRIS := 3000
const GHOST_TRIS := 600

static var _entries: Dictionary = {}
static var _tinted: Dictionary = {}

static func entry(path: String) -> Dictionary:
	if _entries.has(path):
		return _entries[path]
	var e := _build_entry(path)
	_entries[path] = e
	return e

## Материал с умноженным цветом для одноповерхностных моделей; null — оставить материалы меша.
static func tinted_material(path: String, tint: Color) -> Material:
	var e := entry(path)
	if not e.get("ok", false) or (e["mesh"] as Mesh).get_surface_count() != 1:
		return null
	var key := path + "|" + tint.to_html()
	if _tinted.has(key):
		return _tinted[key]
	var src = e["material"]
	var base_tex: Texture2D = null
	var normal_tex: Texture2D = null
	var base_color := tint
	var emission := Color.BLACK
	var rough := 0.9
	if src is BaseMaterial3D:
		base_tex = (src as BaseMaterial3D).albedo_texture
		normal_tex = (src as BaseMaterial3D).normal_texture
		base_color = (src as BaseMaterial3D).albedo_color * tint
		rough = (src as BaseMaterial3D).roughness
		if (src as BaseMaterial3D).emission_enabled:
			emission = (src as BaseMaterial3D).emission * (src as BaseMaterial3D).emission_energy_multiplier
	var mat := anti_tile_from_params(base_tex, normal_tex, base_color, emission, rough)
	_tinted[key] = mat
	return mat

## Мировая макро-вариация поверх базовой текстуры: сбивает тайлинг на мешах без UV2
## (достроенные GLB-стены мегаструктур), где detail-слой по UV2 не работает.
static func anti_tile_from(src: Material) -> Material:
	if src is ShaderMaterial:
		return src
	var b := src as BaseMaterial3D
	var base_tex: Texture2D = null
	var normal_tex: Texture2D = null
	var base_color := Color.WHITE
	var emission := Color.BLACK
	var rough := 0.9
	if b != null:
		base_tex = b.albedo_texture
		normal_tex = b.normal_texture
		base_color = b.albedo_color
		rough = b.roughness
		if b.emission_enabled:
			emission = b.emission * b.emission_energy_multiplier
	return anti_tile_from_params(base_tex, normal_tex, base_color, emission, rough)

static var _white_tex: Texture2D = null
static var _flat_normal: Texture2D = null

static func _solid_tex(normal: bool) -> Texture2D:
	if normal:
		if _flat_normal == null:
			var im := Image.create(1, 1, false, Image.FORMAT_RGB8)
			im.fill(Color(0.5, 0.5, 1.0))
			_flat_normal = ImageTexture.create_from_image(im)
		return _flat_normal
	if _white_tex == null:
		var im2 := Image.create(1, 1, false, Image.FORMAT_RGB8)
		im2.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(im2)
	return _white_tex

static func anti_tile_from_params(base_tex: Texture2D, normal_tex: Texture2D, base_color: Color, emission: Color, rough: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _anti_tile_shader()
	mat.set_shader_parameter("base_tex", base_tex if base_tex != null else _solid_tex(false))
	mat.set_shader_parameter("normal_tex", normal_tex if normal_tex != null else _solid_tex(true))
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("emission", emission)
	mat.set_shader_parameter("roughness", rough)
	mat.set_shader_parameter("grunge_tex", load("res://assets/materials/macro_grunge/albedo.jpg"))
	mat.set_shader_parameter("macro_scale", 0.02)
	mat.set_shader_parameter("macro_strength", 0.6)
	return mat

static var _anti_tile: Shader = null

static func _anti_tile_shader() -> Shader:
	if _anti_tile != null:
		return _anti_tile
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D grunge_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 emission : source_color = vec4(0.0);
uniform float roughness = 0.9;
uniform float macro_scale = 0.02;
uniform float macro_strength = 0.6;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 base = texture(base_tex, UV);
	vec2 muv = vec2(wpos.x + wpos.z, wpos.y) * macro_scale;
	float g = texture(grunge_tex, muv).r;
	float m = mix(1.0, g, macro_strength);
	ALBEDO = base.rgb * base_color.rgb * m;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	EMISSION = emission.rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.5;
}
"""
	_anti_tile = s
	return s

static func preload_all(paths: Array) -> void:
	for p in paths:
		entry(String(p))

static func _build_entry(path: String) -> Dictionary:
	var empty := {"ok": false}
	if not ResourceLoader.exists(path):
		push_warning("MegaMeshLib: missing " + path)
		return empty
	var ps := load(path) as PackedScene
	if ps == null:
		return empty
	var inst := ps.instantiate() as Node3D
	var mis := inst.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty():
		inst.free()
		return empty
	if mis.size() > 1:
		push_warning("MegaMeshLib: %s has %d meshes, only the first is batched" % [path, mis.size()])
	var mi := mis[0] as MeshInstance3D
	# Трансформация узла относительно корня GLB (у raw-моделей это поворот Z-up -> Y-up).
	var xf := Transform3D.IDENTITY
	var cur: Node = mi
	while cur != null and cur != inst:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	var mesh: Mesh = mi.mesh
	var mat: Material = mi.get_active_material(0)
	inst.free()
	var aabb: AABB = xf * mesh.get_aabb()
	if path.ends_with("raw_4864655c7f.glb"):
		mesh = _open_stair_doors(mesh, xf, aabb, mat)
	var e := {"ok": true, "mesh": mesh, "xf": xf, "aabb": aabb, "material": mat}
	e["proxy"] = _proxy(path, mesh, mat, PROXY_TRIS, "p")
	e["ghost"] = _proxy(path, mesh, mat, GHOST_TRIS, "g")
	return e

static func _cache_path(path: String, tag: String) -> String:
	return CACHE_DIR.path_join("%s_%s_%s_%d_v%d.res" % [path.get_file().get_basename(), path.md5_text().substr(0, 10), tag, FileAccess.get_modified_time(path), CACHE_VERSION])

static func _proxy(path: String, mesh: Mesh, mat: Material, target: int, tag: String) -> Mesh:
	var cp := _cache_path(path, tag)
	if ResourceLoader.exists(cp):
		var cached := ResourceLoader.load(cp, "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		if cached != null:
			cached.surface_set_material(0, mat)
			return cached
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	# Лёгкие меши не упрощаем: прокси = исходник.
	var src_tris := (idx.size() if not idx.is_empty() else verts.size()) / 3
	if src_tris <= target * 2 or mesh.get_surface_count() > 1:
		return mesh
	if idx.is_empty():
		idx.resize(verts.size())
		for i in verts.size():
			idx[i] = i
		arr[Mesh.ARRAY_INDEX] = idx
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	importer.generate_lods(60.0, 60.0, [])
	var lod := idx
	for level in importer.get_surface_lod_count(0):
		var candidate := importer.get_surface_lod_indices(0, level)
		if candidate.size() < lod.size() and candidate.size() >= target * 3:
			lod = candidate
	# Keep seam vertices and their original attributes; position-only welding corrupts texture islands.
	arr[Mesh.ARRAY_INDEX] = lod
	var out := SurfaceTool.new()
	out.create_from_arrays(arr)
	out.deindex()
	out.index()
	var am := out.commit()
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	ResourceSaver.save(am, cp)
	am.surface_set_material(0, mat)
	return am


## В модели лестницы raw_4864655c7f.glb четыре дверных проёма изначально закрыты глухими полотнами/перилами.
## Вырезаем вертикальные треугольники внутри дверных створок (оставляя дверные коробки и полы площадок),
## чтобы все 4 двери были открыты и сквозные.
static func _open_stair_doors(mesh: Mesh, xf: Transform3D, aabb: AABB, mat: Material) -> Mesh:
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(verts.size())
		for i in verts.size():
			idx[i] = i
	var sc := 10.4 / aabb.size.y
	var piv := aabb.position + aabb.size * Vector3(0.5, 0.0, 0.5)
	# Двери №2 и №4 смотрят вдоль оси Z (|n.z| > 0.45), двери №1 и №3 смотрят вдоль оси X (|n.x| > 0.45).
	# Высота дверных полотен в масштабе 10.4 м составляет ~2.55 м над уровнем площадки.
	var z_door_boxes: Array[AABB] = [
		# Верхняя дверь №4 на ярусе +8.0 м (-Z):
		AABB(Vector3(0.05, 7.95, -8.50), Vector3(2.30, 2.30, 1.30)),
		# Средняя дверь №2 + секция перил перед ней на площадке +4.0 м (-Z слева, Z ≈ -2.3..-0.4, Y = 4.0..6.68):
		AABB(Vector3(-3.95, 4.02, -2.45), Vector3(2.40, 2.66, 2.10)),
	]
	var x_door_boxes: Array[AABB] = [
		# Боковой проём №3 на средней площадке +4.0 м (+X справа, Y = 4.0..6.68):
		AABB(Vector3(4.05, 4.02, -2.80), Vector3(1.30, 2.66, 2.55)),
		# Нижняя боковая дверь №1 на отметке +0.2 м (-X слева внизу, Z ≈ +5.2..+7.4, Y = 0.2..2.68):
		AABB(Vector3(-5.35, 0.18, 5.15), Vector3(1.35, 2.52, 2.35)),
	]
	var new_idx := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var i0 := idx[t]
		var i1 := idx[t + 1]
		var i2 := idx[t + 2]
		var p0 := ((xf * verts[i0]) - piv) * sc
		var p1 := ((xf * verts[i1]) - piv) * sc
		var p2 := ((xf * verts[i2]) - piv) * sc
		var c := (p0 + p1 + p2) / 3.0
		var n := (p1 - p0).cross(p2 - p0).normalized()
		var blocked := false
		if absf(n.y) < 0.68:
			if absf(n.z) > 0.42:
				for db in z_door_boxes:
					if db.has_point(c):
						blocked = true
						break
			if not blocked and absf(n.x) > 0.42:
				for xb in x_door_boxes:
					if xb.has_point(c):
						blocked = true
						break
		if not blocked:
			new_idx.append(i0)
			new_idx.append(i1)
			new_idx.append(i2)
	arr[Mesh.ARRAY_INDEX] = new_idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if mat != null:
		am.surface_set_material(0, mat)
	return am
