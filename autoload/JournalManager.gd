extends Node

const SAVE_PATH: String = "user://megapost_save.cfg"
const MARGIN_STAMPS: Array[String] = ["", "✓ Проверено", "! Важно", "? Проверить"]

var deliveries_total: int = 0
var read_letters: Array[String] = []
var margin_marks: Dictionary = {}
var margin_notes: Dictionary = {}
## Visited cells for the field notebook map (string key "x,y,z" → district name).
var visited_cells: Dictionary = {}
## Optional user-placed map pins (string key "x,y,z" → pin label string).
var map_pins: Dictionary = {}

func _ready() -> void:
	load_progress()

func record_delivery(total: int) -> void:
	deliveries_total = maxi(deliveries_total, total)
	save_progress()

func record_letter_read(text: String) -> void:
	if not read_letters.has(text):
		read_letters.append(text)
		save_progress()

func set_margin_mark(text: String, mark: String) -> void:
	if text.is_empty():
		return
	if mark.is_empty():
		margin_marks.erase(text)
	else:
		margin_marks[text] = mark
	save_progress()

func cycle_margin_mark(text: String) -> String:
	var cur := get_margin_mark(text)
	var idx := MARGIN_STAMPS.find(cur)
	var next_mark := MARGIN_STAMPS[(idx + 1) % MARGIN_STAMPS.size()]
	set_margin_mark(text, next_mark)
	return next_mark

func get_margin_mark(text: String) -> String:
	return str(margin_marks.get(text, ""))

func set_margin_note(text: String, note: String) -> void:
	if text.is_empty():
		return
	var cleaned := note.strip_edges()
	if cleaned.is_empty():
		margin_notes.erase(text)
	else:
		margin_notes[text] = cleaned
	save_progress()

func get_margin_note(text: String) -> String:
	return str(margin_notes.get(text, ""))

# ---------------------------------------------------------------- map exploration

const _Grid := preload("res://world/gen/WorldGrid.gd")

func _cell_key(cell: Vector3i) -> String:
	return "%d,%d,%d" % [cell.x, cell.y, cell.z]

func _key_to_cell(key: String) -> Vector3i:
	var parts := key.split(",")
	if parts.size() != 3:
		return Vector3i.ZERO
	return Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))

func record_visit(cell: Vector3i) -> void:
	var k := _cell_key(cell)
	if visited_cells.has(k):
		return
	visited_cells[k] = _Grid.district(cell)
	# Don't save on every step — batch saves happen with other journal writes.

func has_visited(cell: Vector3i) -> bool:
	return visited_cells.has(_cell_key(cell))

func get_visited_cells() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for k: String in visited_cells.keys():
		out.append(_key_to_cell(k))
	return out

func get_visited_district(cell: Vector3i) -> String:
	return str(visited_cells.get(_cell_key(cell), ""))

func set_map_pin(cell: Vector3i, label: String) -> void:
	var k := _cell_key(cell)
	if label.is_empty():
		map_pins.erase(k)
	else:
		map_pins[k] = label
	save_progress()

func get_map_pin(cell: Vector3i) -> String:
	return str(map_pins.get(_cell_key(cell), ""))

func get_all_map_pins() -> Dictionary:
	return map_pins.duplicate()

func save_progress() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "deliveries_total", deliveries_total)
	cfg.set_value("journal", "read_letters", read_letters)
	if not margin_marks.is_empty():
		cfg.set_value("journal", "margin_marks", margin_marks)
	if not margin_notes.is_empty():
		cfg.set_value("journal", "margin_notes", margin_notes)
	if not visited_cells.is_empty():
		cfg.set_value("journal", "visited_cells", visited_cells)
	if not map_pins.is_empty():
		cfg.set_value("journal", "map_pins", map_pins)
	cfg.save(SAVE_PATH)

func load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	deliveries_total = int(cfg.get_value("stats", "deliveries_total", 0))
	read_letters.assign(cfg.get_value("journal", "read_letters", []))
	var loaded_marks = cfg.get_value("journal", "margin_marks", {})
	margin_marks = loaded_marks.duplicate() if loaded_marks is Dictionary else {}
	var loaded_notes = cfg.get_value("journal", "margin_notes", {})
	margin_notes = loaded_notes.duplicate() if loaded_notes is Dictionary else {}
	var loaded_visited = cfg.get_value("journal", "visited_cells", {})
	visited_cells = loaded_visited.duplicate() if loaded_visited is Dictionary else {}
	var loaded_pins = cfg.get_value("journal", "map_pins", {})
	map_pins = loaded_pins.duplicate() if loaded_pins is Dictionary else {}
