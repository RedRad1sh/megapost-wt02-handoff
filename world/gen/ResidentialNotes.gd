extends RefCounted
## Furniture-local paper props; reading and journal persistence belong to StoryInteractable.
const STORY := preload("res://world/interactables/RareNoteAndNPC.gd")
const Catalog := preload("res://world/gen/ResidentialNoteCatalog.gd")
const NOTES := Catalog.ENTRIES
const RULED_NOTE_TEXTURE := "res://assets/textures/folded_note_ruled.jpg"
const WRITTEN_BINDER_TEXTURE := "res://assets/textures/binder_notebook_written_diff.jpg"
const PAPER_NORMAL_TEXTURE := "res://assets/materials/paper_note/normal.jpg"
const PAPER_ROUGH_TEXTURE := "res://assets/materials/paper_note/rough.jpg"

static var _meta_by_text: Dictionary = {}

static func entry(seed: int, slot: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# Consecutive slots cannot repeat, without consuming the world's RNG.
	var index := posmod(int(rng.randi() % NOTES.size()) + posmod(slot, NOTES.size()), NOTES.size())
	return {"title": NOTES[index][0], "text": NOTES[index][1]}

static func entry_full(seed: int, slot: int) -> Dictionary:
	var basic := entry(seed, slot)
	return metadata_for(basic.title, basic.text)

static func metadata_for(title: String, text: String) -> Dictionary:
	if _meta_by_text.is_empty():
		for i in NOTES.size():
			var row: Array = NOTES[i]
			_meta_by_text[str(row[1])] = {
				"title": str(row[0]),
				"text": str(row[1]),
				"margin": str(row[2]),
				"margin_sub": str(row[3]),
				"stamp": str(row[4]),
				"tier": str(row[5]),
				"code": str(row[6]),
				"ink": int(row[7]),
				"index": i
			}
	if _meta_by_text.has(text):
		return (_meta_by_text[text] as Dictionary).duplicate()
	if Catalog.SPECIAL_METADATA.has(text):
		var sp: Dictionary = (Catalog.SPECIAL_METADATA[text] as Dictionary).duplicate()
		if title.is_empty():
			sp["title"] = str(sp.get("title", "Записка"))
		else:
			sp["title"] = title
		sp["text"] = text
		sp["index"] = -1
		return sp
	# Fallback deterministic margin details for any standalone/custom text
	var h := absi(hash(title + text))
	var fallback_margins := [
		"сверка с описью не завершена",
		"перепроверить в конце смены",
		"см. обратную сторону листа",
		"передать на нижний пост"
	]
	var fallback_subs := [
		"без входящего номера",
		"чернила выцвели по краю",
		"закладка №884",
		"архивный обрывок"
	]
	return {
		"title": title if not title.is_empty() else "Полевая записка",
		"text": text,
		"margin": fallback_margins[h % fallback_margins.size()],
		"margin_sub": fallback_subs[(h / 7) % fallback_subs.size()],
		"stamp": "ПОЛЕВАЯ ЗАПИСЬ",
		"tier": "МЕГАСТРУКТУРА // СЕКТОР",
		"code": "ЗПС-%03d" % (h % 900 + 100),
		"ink": h % 4,
		"index": -1
	}

static func attach(parent: Node3D, seed: int, slot: int) -> void:
	var data := entry(seed, slot)
	var note := STORY.new()
	note.name = "ResidentialNote_%d" % slot
	note.custom_title = data.title
	note.custom_text = data.text
	note.position = Vector3(0.05, 0.792, 0.06) if slot == 0 else Vector3(0, 0.16, 0)
	# Paper-thin interaction collider stays above the desk without a tall invisible obstacle.
	note.collision_layer = 1
	note.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.22, 0.004, 0.28)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	note.add_child(collision)
	parent.add_child(note)
	var paper := StandardMaterial3D.new()
	if ResourceLoader.exists(RULED_NOTE_TEXTURE):
		paper.albedo_color = Color(0.84, 0.81, 0.75)
		paper.albedo_texture = load(RULED_NOTE_TEXTURE)
		paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		paper.albedo_color = Color(0.78, 0.75, 0.61)
	if ResourceLoader.exists(PAPER_NORMAL_TEXTURE):
		paper.normal_enabled = true
		paper.normal_scale = 0.45
		paper.normal_texture = load(PAPER_NORMAL_TEXTURE)
	if ResourceLoader.exists(PAPER_ROUGH_TEXTURE):
		paper.roughness_texture = load(PAPER_ROUGH_TEXTURE)
	paper.roughness = 0.92
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Fan around the centre, with two gently lifted corners (not a flat decal).
	var rim := PackedVector3Array([
		Vector3(-0.11, 0.002, -0.14), Vector3(0.085, 0.002, -0.14),
		Vector3(0.11, 0.006, -0.115), Vector3(0.11, 0.002, 0.14),
		Vector3(-0.085, 0.002, 0.14), Vector3(-0.11, 0.005, 0.115)
	])
	var center := Vector3(0, 0.002, 0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rim.size():
		var v0 := center
		var v1 := rim[i]
		var v2 := rim[(i + 1) % rim.size()]
		surface.set_uv(Vector2(v0.x / 0.22 + 0.5, v0.z / 0.28 + 0.5))
		surface.add_vertex(v0)
		surface.set_uv(Vector2(v1.x / 0.22 + 0.5, v1.z / 0.28 + 0.5))
		surface.add_vertex(v1)
		surface.set_uv(Vector2(v2.x / 0.22 + 0.5, v2.z / 0.28 + 0.5))
		surface.add_vertex(v2)
	surface.generate_normals()
	surface.generate_tangents()
	var sheet := MeshInstance3D.new()
	sheet.name = "FoldedPaper"
	sheet.mesh = surface.commit()
	sheet.material_override = paper
	note.add_child(sheet)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.14, 0.17, 0.24, 0.35)
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.roughness = 0.95
	# Subtle pen underline accents beneath handwritten rows without covering text
	for i in 3:
		_mark(note, Vector3(0.014, 0.0024, -0.056 + i * 0.052), Vector3(0.085 if i < 2 else 0.055, 0.0002, 0.0010), ink)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.50, 0.14, 0.10, 0.60)
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	red.roughness = 0.95
	# Fine stamped bureau border reinforcement at bottom right
	for z in [0.095, 0.118]:
		_mark(note, Vector3(0.056, 0.0024, z), Vector3(0.048, 0.0002, 0.0012), red)
	for x in [0.032, 0.080]:
		_mark(note, Vector3(x, 0.0024, 0.1065), Vector3(0.0012, 0.0002, 0.023), red)

static func _mark(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mark := MeshInstance3D.new()
	mark.name = "Print%02d" % parent.get_child_count()
	mark.mesh = mesh
	mark.material_override = material
	mark.position = pos
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mark)
