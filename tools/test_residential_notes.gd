extends SceneTree

const BUILDER := "res://world/gen/ResidentialNotes.gd"
var failures: int = 0
var dialogue: Array = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _run() -> void:
	if not FileAccess.file_exists(BUILDER):
		printerr("FAIL: missing ResidentialNotes builder")
		quit(1)
		return
	var builder = load(BUILDER)
	var seen := {}
	for room_seed in range(-64, 64):
		var a: Dictionary = builder.entry(room_seed, 0)
		_check(a == builder.entry(room_seed, 0), "repeat seed must match")
		_check(a != builder.entry(room_seed, 1), "slots must differ")
		_check(not a.title.is_empty() and a.text.length() > 30, "readable title/text")
		_check(not a.text.contains("открытку с морем"), "resident knows forbidden outside-world geography")
		seen[a.text] = true
	_check(seen.size() >= 12, "at least twelve distinct texts")
	var world := Node3D.new()
	root.add_child(world)
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	# Do not load the unrelated parcel model in this focused interaction test.
	player.get_node("Head/Camera3D/HandSocket/HeldParcelSlot").set_script(null)
	world.add_child(player)
	player.set_physics_process(false)
	var assembly := Node3D.new()
	world.add_child(assembly)
	assembly.position = Vector3(2, 0, -1)
	assembly.rotation.y = 0.7
	var desk := StaticBody3D.new()
	var desk_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 0.05, 0.6)
	desk_shape.shape = box
	desk_shape.position.y = 0.755
	desk.add_child(desk_shape)
	assembly.add_child(desk)
	builder.attach(assembly, 12345, 0)
	var note: Node3D = assembly.get_child(1)
	_check(note is StaticBody3D, "real interactive static body")
	_check(note.get_script().resource_path == "res://world/interactables/RareNoteAndNPC.gd", "reuse StoryInteractable")
	_check(note.position.is_equal_approx(Vector3(0.05, 0.792, 0.06)), "desk local coordinates")
	var paper_bounds: AABB = note.get_node("FoldedPaper").mesh.get_aabb()
	_check(paper_bounds.size.y > 0.001, "paper has non-coplanar folded corners")
	_check(is_equal_approx(paper_bounds.size.x, 0.22) and is_equal_approx(paper_bounds.size.z, 0.28), "paper sheet dimensions")
	var target_shape: BoxShape3D = note.get_child(0).shape
	_check(target_shape.size.y <= 0.0041, "collision is paper-thin, not a movement obstacle")
	_check(note.position.y - target_shape.size.y * 0.5 > 0.78, "paper collider clears desk top")
	_check(note.get_child_count() >= 4, "paper has printed detail")
	var shelf := Node3D.new()
	world.add_child(shelf)
	builder.attach(shelf, 12345, 1)
	_check(shelf.get_child(0).position.is_equal_approx(Vector3(0, 0.16, 0)), "shelf local coordinates")
	_check(shelf.get_child(0).rotation.is_zero_approx(), "shelf paper stays horizontal")
	player.position = note.global_position + Vector3(0, -0.4, 1.4)
	player.camera.look_at(note.global_position)
	await physics_frame
	await physics_frame
	player.interact_ray.force_raycast_update()
	_check(player.interact_ray.get_collider() == note, "player ray hits paper above desk collider")
	var expected: Dictionary = builder.entry(12345, 0)
	_check(player.get_interaction_prompt().contains(expected.title), "existing player prompt names note")
	var gm := root.get_node("GameManager")
	var journal := root.get_node("JournalManager")
	gm.close_dialogue()
	gm.dialogue_started.connect(_on_dialogue)
	# Snapshot exact bytes before the real synchronous interaction/save, restore
	# before checking results. No test assertions or awaits inside this window.
	var save_path: String = journal.SAVE_PATH
	var existed := FileAccess.file_exists(save_path)
	var original := PackedByteArray()
	if existed:
		var source := FileAccess.open(save_path, FileAccess.READ)
		if source == null:
			printerr("FAIL: cannot snapshot player save; refusing interaction")
			quit(1)
			return
		original = source.get_buffer(source.get_length())
		source.close()
	var old_letters: Array = journal.read_letters.duplicate()
	journal.read_letters.clear()
	player._try_interact()
	var saved := ConfigFile.new()
	var saved_ok := saved.load(save_path) == OK
	var recorded: bool = journal.read_letters.has(expected.text)
	journal.read_letters.assign(old_letters)
	if existed:
		var restore := FileAccess.open(save_path, FileAccess.WRITE)
		if restore == null:
			printerr("FAIL: cannot restore player save")
			quit(1)
			return
		restore.store_buffer(original)
		restore.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	_check(recorded and saved_ok and expected.text in saved.get_value("journal", "read_letters", []), "real interaction saves journal text")
	_check(dialogue == ["ЗАПИСКА // " + expected.title, [expected.text], ["[1 / E] Убрать"]], "real interaction emits readable dialogue")
	_check(FileAccess.file_exists(save_path) == existed, "save existence restored")
	if existed:
		_check(FileAccess.get_file_as_bytes(save_path) == original, "player save bytes restored")
	gm.close_dialogue()
	world.queue_free()
	await process_frame
	if failures == 0:
		print("PASS: residential notes determinism, pool, slots, player ray/prompt, dialogue, journal save and restoration")
	quit(0 if failures == 0 else 1)

func _on_dialogue(speaker: String, lines: Array[String], choices: Array[String]) -> void:
	dialogue = [speaker, lines, choices]
