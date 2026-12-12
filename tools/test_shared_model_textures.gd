extends SceneTree
## Baseline атрибутов мешей, PBR и декодированных изображений до перепаковки GLB.
const MODELS := ["indoors/ceiling_rib_arch", "props/pneumatic_pipe", "props/conveyor_belt", "indoors/ghost_drop_chute"]
const FIXTURE := "res://tools/fixtures/shared_model_textures.json"
const TEX_PROPS := ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture", "orm_texture", "emission_texture"]
const MAT_PROPS := ["albedo_color", "metallic", "roughness", "normal_enabled", "normal_scale", "ao_enabled", "ao_light_affect", "emission_enabled", "emission", "emission_energy_multiplier", "uv1_scale", "uv1_offset", "cull_mode", "transparency", "roughness_texture_channel", "metallic_texture_channel", "ao_texture_channel", "texture_filter"]
var failures: Array[String] = []
var shared: Dictionary = {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func digest(value: Variant) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()

func texture_record(texture: Texture2D) -> Dictionary:
	var image := texture.get_image()
	check(image != null and not image.is_empty(), "texture pixels missing")
	if image == null or image.is_empty():
		return {}
	if image.is_compressed():
		check(image.decompress() == OK, "cannot decompress texture")
	# Сравниваем базовый RGBA-уровень, а не формат хранения или mipmaps.
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	return {"width": image.get_width(), "height": image.get_height(), "pixels": digest(image.get_data())}

func same_record(a: Variant, b: Variant, path: String) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			print("BASELINE DIFF keys ", path)
			return false
		for key in a:
			if not b.has(key) or not same_record(a[key], b[key], path + "/" + str(key)):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not same_record(a[i], b[i], path + "/" + str(i)):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return float(a) == float(b)
	if a != b:
		print("BASELINE DIFF ", path, " expected=", a, " actual=", b)
		return false
	return true

func run() -> void:
	var recording := "--record" in OS.get_cmdline_user_args()
	var expected: Dictionary = {} if recording else JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	check(recording or expected.size() == MODELS.size(), "baseline must cover every target model")
	var observed: Dictionary = {}
	var properties := {}
	for p in StandardMaterial3D.new().get_property_list():
		properties[p.name] = true
	for model in MODELS:
		var started := Time.get_ticks_usec()
		var packed := load("res://assets/models/%s.glb" % model) as PackedScene
		var loaded := Time.get_ticks_usec()
		check(packed != null, model + " did not load")
		if packed == null:
			continue
		var node := packed.instantiate() as Node3D
		var records: Array = []
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			check(mi.mesh != null and mi.mesh.get_surface_count() > 0, model + " has no mesh surfaces")
			var transform := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != node:
				if cur is Node3D:
					transform = (cur as Node3D).transform * transform
				cur = cur.get_parent()
			var surfaces: Array = []
			for surface in mi.mesh.get_surface_count():
				var material := mi.get_active_material(surface) as BaseMaterial3D
				check(material != null, model + " material missing")
				var params: Dictionary = {}
				var textures: Dictionary = {}
				for key in MAT_PROPS:
					if properties.has(key):
						params[key] = var_to_str(material.get(key))
				for key in TEX_PROPS:
					if not properties.has(key):
						continue
					var tex := material.get(key) as Texture2D
					if tex == null:
						continue
					var row := texture_record(tex)
					textures[key] = row
					var identity := str(row)
					if not recording and not "--baseline-only" in OS.get_cmdline_user_args():
						check(tex.resource_path.begins_with("res://assets/model_textures/shared/"), model + " still embeds " + key)
						if shared.has(identity):
							check(shared[identity] == tex, "identical pixels have separate texture resources: " + model + "/" + key)
						else:
							shared[identity] = tex
					surfaces.append({"geometry": digest(mi.mesh.surface_get_arrays(surface)), "material": params, "textures": textures})
			records.append({"transform": var_to_str(transform), "aabb": var_to_str(mi.mesh.get_aabb()), "surfaces": surfaces})
		check(not records.is_empty(), model + " contains no mesh instances")
		observed[model] = records
		print("SHARED MODEL LOAD %s %.3f ms" % [model, (loaded - started) / 1000.0])
		if not recording:
			check(expected.has(model) and same_record(expected.get(model), records, model), model + " geometry/PBR/pixels differ from original baseline")
		node.free()
	if recording:
		var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
		file.store_string(JSON.stringify(observed, "\t", true))
		file.close()
		print("SHARED TEXTURE BASELINE RECORDED")
	else:
		if not "--baseline-only" in OS.get_cmdline_user_args():
			check(shared.size() > 5, "shared-texture checks did not inspect enough resources")
		print("SHARED MODEL TEXTURES PASS" if failures.is_empty() else "SHARED MODEL TEXTURES FAIL (%d): " % failures.size() + "; ".join(failures.slice(0, 8)))
	quit(0 if failures.is_empty() else 1)
