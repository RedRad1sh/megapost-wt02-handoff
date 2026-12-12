extends SceneTree
## Реальные GLB/PackedScene: ненужные текстуры не создаются, нужные PBR сохраняются.

var failures: Array[String] = []
var slot_script: GDScript
var fixtures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func legacy_empty() -> bool:
	return slot_script.get("_mip_concrete") == null and slot_script.get("_mip_facade") == null and slot_script.get("_mip_steel") == null

func clear_textures() -> void:
	# Сброс только тестового состояния между независимыми ветками.
	for key in ["_mip_concrete", "_mip_facade", "_mip_steel"]:
		slot_script.set(key, null)

func fixture(role: String, material: Material) -> String:
	var host := Node3D.new()
	var visual := MeshInstance3D.new()
	visual.mesh = BoxMesh.new()
	visual.mesh.surface_set_material(0, material)
	host.add_child(visual)
	visual.owner = host
	var packed := PackedScene.new()
	check(packed.pack(host) == OK, "cannot pack fixture")
	var path := "user://%s_slot_loading_fixture.tscn" % role
	check(ResourceSaver.save(packed, path) == OK, "cannot save fixture")
	fixtures.append(path)
	host.free()
	return path

func first_mesh(slot: Node) -> MeshInstance3D:
	if slot.get("loaded_instance") == null:
		check(false, "fixture model missing")
		return null
	var meshes: Array = slot.get("loaded_instance").find_children("*", "MeshInstance3D", true, false)
	check(not meshes.is_empty(), "fixture mesh missing")
	return null if meshes.is_empty() else meshes[0] as MeshInstance3D

func make_slot(path: String, triplanar: bool = false) -> Node:
	var slot = slot_script.new()
	slot.model_path = path
	slot.force_world_triplanar = triplanar
	root.add_child(slot)
	return slot

func run() -> void:
	slot_script = load("res://core/AutoModelSlot.gd")
	check(legacy_empty(), "probe must start without legacy textures")
	var slot = slot_script.new()
	slot.model_path = "res://assets/models/props/caged_wall_ladder.glb"
	var override := StandardMaterial3D.new()
	slot.pbr_override = override
	var started := Time.get_ticks_usec()
	root.add_child(slot)
	print("SLOT OVERRIDE first_ms=%.3f" % ((Time.get_ticks_usec() - started) / 1000.0))
	check(slot.loaded_instance != null, "override slot lost model")
	check(legacy_empty(), "override slot eagerly generated unrelated legacy textures")
	if slot.loaded_instance:
		var meshes: Array = slot.loaded_instance.find_children("*", "MeshInstance3D", true, false)
		check(not meshes.is_empty(), "GLB contains no meshes")
		for mi in meshes:
			for surface in mi.mesh.get_surface_count():
				check(mi.get_active_material(surface) == override, "PBR override was not preserved")
	slot.queue_free()
	await process_frame
	clear_textures()
	var authored = make_slot("res://assets/models/props/caged_wall_ladder.glb")
	check(authored.loaded_instance != null, "authored slot lost model")
	check(legacy_empty(), "authored materials eagerly generated legacy textures")
	if authored.loaded_instance:
		for mi in authored.loaded_instance.find_children("*", "MeshInstance3D", true, false):
			for surface in mi.mesh.get_surface_count():
				check(mi.get_active_material(surface) is BaseMaterial3D, "authored PBR missing")
	authored.queue_free()
	await process_frame
	clear_textures()
	var source := StandardMaterial3D.new()
	source.roughness = 0.39
	source.metallic = 0.62
	var authored_fixture = make_slot(fixture("authored", source))
	var mi := first_mesh(authored_fixture)
	if mi:
		var actual := mi.get_active_material(0) as StandardMaterial3D
		check(actual != null and actual != mi.mesh.surface_get_material(0), "authored material must remain per-slot")
		check(actual != null and is_equal_approx(actual.roughness, source.roughness) and is_equal_approx(actual.metallic, source.metallic), "authored PBR properties changed")
	check(legacy_empty(), "authored fixture loaded unrelated textures")
	authored_fixture.queue_free()
	await process_frame
	clear_textures()
	var steel_path := fixture("bridge_truss", null)
	var bare = make_slot(steel_path)
	mi = first_mesh(bare)
	var steel: Texture2D = slot_script.get("_mip_steel")
	check(steel != null, "untextured steel lost its fallback texture")
	check(slot_script.get("_mip_concrete") == null and slot_script.get("_mip_facade") == null, "steel fallback loaded unrelated textures")
	if mi:
		check((mi.get_active_material(0) as BaseMaterial3D).albedo_texture == steel, "steel fallback not assigned")
	bare.queue_free()
	await process_frame
	var tri_steel = make_slot(steel_path, true)
	mi = first_mesh(tri_steel)
	if mi:
		var material := mi.get_active_material(0) as BaseMaterial3D
		check(material.uv1_triplanar and material.uv1_world_triplanar and material.albedo_texture == steel, "world-space steel PBR changed")
	check(slot_script.get("_mip_steel") == steel, "steel cache regenerated")
	tri_steel.queue_free()
	await process_frame
	clear_textures()
	var facade_path := fixture("giga_facade_module", source)
	var facade = make_slot(facade_path, true)
	mi = first_mesh(facade)
	var facade_texture: Texture2D = slot_script.get("_mip_facade")
	check(facade_texture != null and slot_script.get("_mip_concrete") == null and slot_script.get("_mip_steel") == null, "facade must load only its own texture")
	if mi:
		var material := mi.get_active_material(0) as BaseMaterial3D
		check(material.uv1_world_triplanar and material.albedo_texture == facade_texture, "facade world-space texture missing")
	facade.queue_free()
	await process_frame
	clear_textures()
	var bare_facade = make_slot(fixture("abyss_pillar", null))
	mi = first_mesh(bare_facade)
	if mi:
		check((mi.get_active_material(0) as BaseMaterial3D).albedo_texture == slot_script.get("_mip_facade"), "untextured facade fallback missing")
	check(slot_script.get("_mip_facade") != null and slot_script.get("_mip_concrete") == null and slot_script.get("_mip_steel") == null, "bare facade loaded unrelated textures")
	bare_facade.queue_free()
	await process_frame
	for path in fixtures:
		check(DirAccess.remove_absolute(path) == OK, "fixture cleanup failed")
	print("MODEL SLOT LOADING PASS" if failures.is_empty() else "MODEL SLOT LOADING FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
