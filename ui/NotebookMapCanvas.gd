class_name NotebookMapCanvas
extends Control
## Рисует схематическую карту мегаструктуры от руки чернилами прямо на страницах полевого блокнота.
## Показывает только посещённые ячейки, текущее положение курьера, цель доставки и пользовательские метки.

const _Grid := preload("res://world/gen/WorldGrid.gd")
const FONT_MONO := "res://assets/fonts/IBMPlexMono-Regular.ttf"
const FONT_SCRIPT := "res://assets/fonts/BadScript-Regular.ttf"

## Pixels per cell unit on screen at zoom=1.0
const BASE_SCALE := 28.0
## Extra jitter for hand-drawn feel (px)
const JITTER_PX := 1.4

## District → color palette (ink-on-paper style)
const DISTRICT_COLORS := {
	"ЖИЛОЙ": Color(0.22, 0.36, 0.18, 0.85),
	"АРХИВ": Color(0.34, 0.28, 0.16, 0.85),
	"СОРТИРОВКА": Color(0.42, 0.22, 0.14, 0.85),
	"ПНЕВМОМАГИСТРАЛЬ": Color(0.16, 0.28, 0.46, 0.85),
	"МАШИННЫЙ ЗАЛ": Color(0.38, 0.16, 0.34, 0.85),
	"МОНОЛИТ": Color(0.24, 0.24, 0.28, 0.85),
	"КОЛОДЕЦ": Color(0.14, 0.36, 0.48, 0.85),
}

var _font_mono: Font
var _font_script: Font
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _pan_start: Vector2 = Vector2.ZERO
## Current Y-layer being viewed
var _view_y: int = 0
## Cached player cell (updated each frame the map is visible)
var _player_cell: Vector3i = Vector3i.ZERO
var _delivery_cell: Vector3i = Vector3i.ZERO
var _has_delivery: bool = false

func _ready() -> void:
	_font_mono = load(FONT_MONO) as Font if ResourceLoader.exists(FONT_MONO) else null
	_font_script = load(FONT_SCRIPT) as Font if ResourceLoader.exists(FONT_SCRIPT) else null
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP

func update_state() -> void:
	var streamer = _get_streamer()
	if streamer:
		_player_cell = streamer.get_player_cell()
		_delivery_cell = streamer.get_delivery_cell()
		_has_delivery = streamer._has_delivery
	else:
		_player_cell = Vector3i.ZERO
		_delivery_cell = Vector3i.ZERO
		_has_delivery = false
	_view_y = _player_cell.y
	queue_redraw()

func center_on_player() -> void:
	_pan = Vector2.ZERO
	_view_y = _player_cell.y
	queue_redraw()

func shift_layer(delta: int) -> void:
	_view_y += delta
	queue_redraw()

func zoom_in() -> void:
	_zoom = minf(_zoom * 1.25, 4.0)
	queue_redraw()

func zoom_out() -> void:
	_zoom = maxf(_zoom / 1.25, 0.3)
	queue_redraw()

func _get_streamer():
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("world_streamer")

## Map coordinate: cell (x,z) → pixel position on the canvas, centered at player with pan
func _cell_to_px(cx: int, cz: int) -> Vector2:
	var scale := BASE_SCALE * _zoom
	var center := size * 0.5
	var dx := float(cx - _player_cell.x) * scale
	var dz := float(cz - _player_cell.z) * scale
	return center + Vector2(dx, dz) + _pan

## Deterministic jitter based on cell coordinates for hand-drawn feel
func _jitter(cx: int, cz: int, salt: int) -> Vector2:
	var h := absi(cx * 73856093 + cz * 19349663 + salt * 83492791) & 0xFFFF
	var jx := (float(h & 0xFF) / 127.5 - 1.0) * JITTER_PX
	var jy := (float((h >> 8) & 0xFF) / 127.5 - 1.0) * JITTER_PX
	return Vector2(jx, jy)

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 8.0 or h <= 8.0:
		return

	var visited := JournalManager.get_visited_cells()
	var scale := BASE_SCALE * _zoom
	var half_cell := scale * 0.42

	# Gather cells at current y-layer
	var layer_cells: Array[Vector3i] = []
	var adjacent_cells: Array[Vector3i] = []  # y ± 1 for ghost outlines
	for cell: Vector3i in visited:
		if cell.y == _view_y:
			layer_cells.append(cell)
		elif absi(cell.y - _view_y) == 1:
			adjacent_cells.append(cell)

	# Draw adjacent layer cells as faint ghosts first
	for cell: Vector3i in adjacent_cells:
		var center := _cell_to_px(cell.x, cell.z) + _jitter(cell.x, cell.z, 0)
		if center.x < -scale or center.x > w + scale or center.y < -scale or center.y > h + scale:
			continue
		var ghost_col := Color(0.38, 0.35, 0.30, 0.18)
		var r := Rect2(center - Vector2(half_cell, half_cell), Vector2(half_cell * 2, half_cell * 2))
		draw_rect(r, ghost_col, false, 1.0)

	# Draw edges between visible cells
	for cell: Vector3i in layer_cells:
		if not JournalManager.has_visited(cell):
			continue
		var center := _cell_to_px(cell.x, cell.z)
		# Check backbone edges for horizontal connections
		if _Grid.is_backbone(cell):
			for neighbor: Vector3i in _Grid.edges(cell):
				if neighbor.y != _view_y:
					continue
				if not JournalManager.has_visited(neighbor):
					continue
				var n_center := _cell_to_px(neighbor.x, neighbor.z)
				var kind := _Grid.edge_kind(cell, neighbor)
				_draw_edge(center, n_center, kind, cell, neighbor)

	# Draw current layer cells
	for cell: Vector3i in layer_cells:
		var center := _cell_to_px(cell.x, cell.z) + _jitter(cell.x, cell.z, 1)
		if center.x < -scale * 2 or center.x > w + scale * 2 or center.y < -scale * 2 or center.y > h + scale * 2:
			continue
		var district := JournalManager.get_visited_district(cell)
		var col: Color = DISTRICT_COLORS.get(district, Color(0.30, 0.28, 0.26, 0.75))

		# Cell rectangle
		var r := Rect2(center - Vector2(half_cell, half_cell), Vector2(half_cell * 2, half_cell * 2))
		draw_rect(r, Color(col.r, col.g, col.b, 0.14), true)
		draw_rect(r, col, false, 1.6 if _Grid.is_backbone(cell) else 1.0)

		# Backbone nodes get a small inner cross
		if _Grid.is_backbone(cell):
			var s := half_cell * 0.35
			draw_line(center + Vector2(-s, 0), center + Vector2(s, 0), col, 1.0, true)
			draw_line(center + Vector2(0, -s), center + Vector2(0, s), col, 1.0, true)

		# District initial label for backbone cells (small)
		if _Grid.is_backbone(cell) and _zoom >= 0.6 and _font_mono:
			var short := _district_short(district)
			draw_string(_font_mono, center + Vector2(-half_cell + 3, half_cell - 4), short, HORIZONTAL_ALIGNMENT_LEFT, half_cell * 2 - 6, 9, Color(col.r, col.g, col.b, 0.65))

		# Map pin
		var pin := JournalManager.get_map_pin(cell)
		if not pin.is_empty() and _font_script:
			draw_string(_font_script, center + Vector2(half_cell + 4, 4), pin, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.58, 0.14, 0.12, 0.90))

	# Draw player position marker (filled circle + arrow label)
	var player_px := _cell_to_px(_player_cell.x, _player_cell.z)
	if _player_cell.y == _view_y:
		_draw_player_marker(player_px)
	elif absi(_player_cell.y - _view_y) <= 2:
		# Show off-layer player as a ghost ring
		draw_arc(player_px, 6.0, 0.0, TAU, 12, Color(0.62, 0.22, 0.16, 0.35), 1.5, true)

	# Draw delivery target marker
	if _has_delivery and _delivery_cell.y == _view_y:
		var target_px := _cell_to_px(_delivery_cell.x, _delivery_cell.z)
		_draw_target_marker(target_px)

	# Layer indicator (top-right corner)
	_draw_layer_indicator(w, 0.0)

	# Legend (bottom area)
	if _zoom >= 0.5:
		_draw_mini_legend(8.0, h - 72.0)


func _draw_edge(a: Vector2, b: Vector2, kind: String, cell_a: Vector3i, cell_b: Vector3i) -> void:
	var j1 := _jitter(cell_a.x, cell_a.z, 7)
	var j2 := _jitter(cell_b.x, cell_b.z, 7)
	var p1 := a + j1
	var p2 := b + j2
	var edge_col := Color(0.32, 0.30, 0.28, 0.55)
	match kind:
		"gallery":
			draw_line(p1, p2, edge_col, 1.8, true)
		"bridge":
			# Dashed line
			var steps := maxi(int(p1.distance_to(p2) / 8.0), 2)
			for i in range(0, steps, 2):
				var t0 := float(i) / float(steps)
				var t1 := minf(float(i + 1) / float(steps), 1.0)
				draw_line(p1.lerp(p2, t0), p1.lerp(p2, t1), edge_col, 1.6, true)
		"tunnel":
			draw_line(p1, p2, Color(0.24, 0.24, 0.28, 0.65), 2.4, true)
			draw_line(p1, p2, Color(0.42, 0.40, 0.36, 0.35), 1.0, true)
		"pipe":
			draw_line(p1, p2, Color(0.16, 0.28, 0.46, 0.45), 1.0, true)
		_:
			draw_line(p1, p2, edge_col, 1.0, true)


func _draw_player_marker(center: Vector2) -> void:
	# Filled red-ink circle
	draw_circle(center + Vector2(1, 1), 7.0, Color(0.0, 0.0, 0.0, 0.25))
	draw_circle(center, 6.0, Color(0.68, 0.18, 0.14, 0.90))
	draw_circle(center, 3.5, Color(0.95, 0.85, 0.72, 0.95))
	# Arrow showing current direction (north = -Z on map)
	draw_line(center + Vector2(0, -6), center + Vector2(0, -11), Color(0.68, 0.18, 0.14, 0.90), 2.0, true)
	draw_line(center + Vector2(-3, -8), center + Vector2(0, -11), Color(0.68, 0.18, 0.14, 0.90), 1.5, true)
	draw_line(center + Vector2(3, -8), center + Vector2(0, -11), Color(0.68, 0.18, 0.14, 0.90), 1.5, true)
	# "ВЫ" label
	if _font_mono:
		draw_string(_font_mono, center + Vector2(10, 5), "ВЫ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.18, 0.14, 0.95))


func _draw_target_marker(center: Vector2) -> void:
	# Crosshair / target circle with dashed ring
	for i in range(0, 12, 2):
		var a0 := float(i) / 12.0 * TAU
		var a1 := float(i + 1) / 12.0 * TAU
		draw_arc(center, 9.0, a0, a1, 4, Color(0.14, 0.48, 0.22, 0.85), 2.0, true)
	draw_line(center + Vector2(-12, 0), center + Vector2(-5, 0), Color(0.14, 0.48, 0.22, 0.85), 1.5, true)
	draw_line(center + Vector2(5, 0), center + Vector2(12, 0), Color(0.14, 0.48, 0.22, 0.85), 1.5, true)
	draw_line(center + Vector2(0, -12), center + Vector2(0, -5), Color(0.14, 0.48, 0.22, 0.85), 1.5, true)
	draw_line(center + Vector2(0, 5), center + Vector2(0, 12), Color(0.14, 0.48, 0.22, 0.85), 1.5, true)
	if _font_mono:
		draw_string(_font_mono, center + Vector2(14, 5), "ЦЕЛЬ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.14, 0.48, 0.22, 0.90))


func _draw_layer_indicator(x: float, y: float) -> void:
	if _font_mono == null:
		return
	var tier_text := "ЯРУС %+d" % _view_y
	var player_text := ""
	if _player_cell.y != _view_y:
		player_text = " (курьер: %+d)" % _player_cell.y
	draw_string(_font_mono, Vector2(x - 180, y + 22), tier_text + player_text, HORIZONTAL_ALIGNMENT_RIGHT, 174, 14, Color(0.48, 0.16, 0.14, 0.85))
	# Layer arrows
	draw_string(_font_mono, Vector2(x - 180, y + 40), "[W] ▲  [S] ▼  ярус", HORIZONTAL_ALIGNMENT_RIGHT, 174, 11, Color(0.36, 0.32, 0.28, 0.55))


func _draw_mini_legend(x: float, y: float) -> void:
	if _font_mono == null:
		return
	var col := Color(0.36, 0.32, 0.28, 0.55)
	var font_sz := 10
	draw_string(_font_mono, Vector2(x, y), "УСЛОВНЫЕ ОБОЗНАЧЕНИЯ:", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)
	draw_string(_font_mono, Vector2(x, y + 14), "── галерея  - - мост  ═ тоннель", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)
	draw_string(_font_mono, Vector2(x, y + 28), "○ курьер  ⊕ цель  + узел", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)
	draw_string(_font_mono, Vector2(x, y + 42), "Тяни мышью · колёсико = масштаб", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)
	draw_string(_font_mono, Vector2(x, y + 56), "[C] центр на курьере  [P] метка", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)


func _district_short(district: String) -> String:
	match district:
		"ЖИЛОЙ":
			return "ЖИЛ"
		"АРХИВ":
			return "АРХ"
		"СОРТИРОВКА":
			return "СРТ"
		"ПНЕВМОМАГИСТРАЛЬ":
			return "ПНМ"
		"МАШИННЫЙ ЗАЛ":
			return "МАШ"
		"МОНОЛИТ":
			return "МОН"
		"КОЛОДЕЦ":
			return "КОЛ"
	return "???"


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_in()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_out()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_drag_start = event.position
				_pan_start = _pan
			else:
				_dragging = false
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_pan = _pan_start + (event.position - _drag_start)
		queue_redraw()
		accept_event()
