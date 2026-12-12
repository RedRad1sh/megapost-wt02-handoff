extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + msg)

func _run() -> void:
	var Notes = load("res://world/gen/ResidentialNotes.gd")
	var HUD_SCENE: PackedScene = load("res://ui/HUD.tscn")
	var gm := root.get_node("GameManager")
	var journal := root.get_node("JournalManager")
	gm.close_dialogue()

	# 1. Verify ~200-note catalog completeness, uniqueness and margin metadata
	_check(Notes.NOTES.size() >= 200, "catalog must contain at least 200 entries, got %d" % Notes.NOTES.size())
	var titles := {}
	var texts := {}
	for i in Notes.NOTES.size():
		var row: Array = Notes.NOTES[i]
		_check(row.size() == 8, "row %d must have 8 fields" % i)
		var t := str(row[0])
		var body := str(row[1])
		var margin := str(row[2])
		var sub := str(row[3])
		var stamp := str(row[4])
		var tier := str(row[5])
		var code := str(row[6])
		var ink := int(row[7])
		_check(not t.is_empty() and body.length() > 35, "entry %d valid title/body" % i)
		_check(not margin.is_empty() and not stamp.is_empty() and not tier.is_empty() and not code.is_empty(), "entry %d valid margin/stamp/tier/code" % i)
		_check(sub.length() > 0, "entry %d valid margin_sub" % i)
		_check(ink >= 0 and ink <= 3, "entry %d valid ink style" % i)
		_check(not titles.has(t), "duplicate title at %d: %s" % [i, t])
		_check(not texts.has(body), "duplicate body at %d: %s" % [i, t])
		titles[t] = true
		texts[body] = true
		var resolved: Dictionary = Notes.metadata_for(t, body)
		_check(resolved.margin == margin and resolved.stamp == stamp and resolved.index == i, "metadata_for roundtrip at %d" % i)

	# 2. Verify all GameManager.RARE_SHORT_NOTES have rich custom SPECIAL_METADATA
	for r_txt: String in gm.RARE_SHORT_NOTES:
		var rm: Dictionary = Notes.metadata_for("", r_txt)
		_check(not rm.margin.is_empty() and rm.stamp != "ПОЛЕВАЯ ЗАПИСЬ", "rare note uses curated SPECIAL_METADATA: %s" % rm.title)

	# 3. Verify HUD + NotebookModal spread behavior, margin stamps & save restoration
	var save_path: String = journal.SAVE_PATH
	var existed := FileAccess.file_exists(save_path)
	var original := PackedByteArray()
	if existed:
		var sf := FileAccess.open(save_path, FileAccess.READ)
		original = sf.get_buffer(sf.get_length())
		sf.close()
	var old_letters: Array = journal.read_letters.duplicate()
	var old_marks: Dictionary = journal.margin_marks.duplicate()
	var old_notes: Dictionary = journal.margin_notes.duplicate()

	var hud := HUD_SCENE.instantiate()
	root.add_child(hud)
	await process_frame

	_check(not ResourceLoader.has_cached("res://assets/models/apartment_kit/binder_notebook.glb"), "HUD must not eagerly cache binder_notebook.glb")

	var e1: Dictionary = Notes.entry_full(42, 0)
	var e2: Dictionary = Notes.entry_full(42, 1)
	journal.record_letter_read(e1.text)
	journal.record_letter_read(e2.text)

	var note_lines: Array[String] = [str(e1.text)]
	var note_choices: Array[String] = ["[1 / E] Убрать"]
	gm.open_dialogue("ЗАПИСКА // " + str(e1.title), note_lines, note_choices)
	await process_frame
	_check(hud.notebook_modal.visible, "note dialogue opens immersive NotebookModal")
	_check(not hud.dialogue_modal.visible, "plain DialogueModal stays hidden for notes")
	_check(hud.notebook_modal._title_label.text == e1.title, "notebook renders note title")
	_check(hud.notebook_modal._body_label.text == e1.text, "notebook renders note text")
	_check(hud.notebook_modal._margin_primary_label.text.contains(e1.margin), "notebook renders resident margin note")
	_check(hud.notebook_modal._margin_sub_label.text.contains(e1.margin_sub), "notebook renders pencil margin sub-note")
	_check(hud.notebook_modal._stamp_label.text == str(e1.stamp).to_upper(), "notebook renders bureau stamp")

	# Page flip & courier margin stamp
	hud.notebook_modal.cycle_margin_mark()
	var stamped: String = journal.get_margin_mark(e1.text)
	_check(stamped == "✓ Проверено", "first cycle stamps ✓ Проверено, got: " + stamped)
	_check(hud.notebook_modal._courier_stamp_panel.visible, "courier stamp badge appears on margin")
	journal.set_margin_note(e1.text, "зайти перед следующей сменой")
	_check(journal.get_margin_note(e1.text) == "зайти перед следующей сменой", "custom margin note stored")

	hud.notebook_modal.next_page()
	await process_frame
	_check(hud.notebook_modal._body_label.text == e2.text, "page flip moves to second entry")

	gm.close_dialogue()
	await process_frame
	_check(not hud.notebook_modal.visible, "closing dialogue closes note spread")

	# Personal notebook mode via HUD ([R])
	hud.toggle_personal_notebook()
	await process_frame
	_check(gm.is_notebook_open and hud.notebook_modal.visible, "personal notebook opens via toggle")
	hud.toggle_personal_notebook()
	await process_frame
	_check(not gm.is_notebook_open and not hud.notebook_modal.visible, "personal notebook closes via toggle")

	# Regular NPC dialogue still opens DialogueModal normally
	var npc_lines: Array[String] = ["Проверка связи."]
	var npc_choices: Array[String] = ["[1 / E] Далее"]
	gm.open_dialogue("СТАРШИЙ СМЕНЫ КОРНЕЛИЙ", npc_lines, npc_choices)
	await process_frame
	_check(hud.dialogue_modal.visible and not hud.notebook_modal.visible, "NPC dialogue still uses DialogueModal")
	gm.close_dialogue()

	hud.queue_free()
	await process_frame
	await process_frame

	# Restore save state cleanly
	journal.read_letters.assign(old_letters)
	journal.margin_marks = old_marks
	journal.margin_notes = old_notes
	if existed:
		var rf := FileAccess.open(save_path, FileAccess.WRITE)
		rf.store_buffer(original)
		rf.close()
	elif FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

	_check(not ResourceLoader.has_cached("res://assets/models/apartment_kit/binder_notebook.glb"), "binder_notebook.glb remained uncached")

	if failures == 0:
		print("PASS: notebook catalog (%d notes), margin metadata, HUD NotebookModal, margin stamps & save restoration" % Notes.NOTES.size())
	quit(0 if failures == 0 else 1)
