extends CanvasLayer
## Displays courier telemetry supplied by the game. Gameplay owns all state and input.

enum CargoState { EMPTY, HELD, ON_GROUND }

const MONO = preload("res://addons/megapost_hud/fonts/DejaVuSansMono-HUD.ttf")
const PROSE = preload("res://addons/megapost_hud/fonts/DejaVuSansCondensed-HUD.ttf")
const BOLD = preload("res://addons/megapost_hud/fonts/DejaVuSansCondensed-BoldHUD.ttf")
const Components = preload("res://addons/megapost_hud/ConsoleComponents.gd")
const TEXT := Color("#e0ebf1")
const MUTED := Color("#becdd7")
const CYAN := Color("#b0cee2")
const CAUTION := Color("#d4b494")
const RED := Color("#eda298")
const RAIL := Color(0.58, 0.68, 0.75, 0.38)
const PANEL := Color(0.040, 0.062, 0.083, 0.43)

@export var show_reticle := true
@export var show_notebook_hint := false
@export var show_compass := false
@export var show_motion := false
@export var use_glass_blur := true
@export var drop_key := "G"
@export var notebook_key := "R"
@export_range(0.75, 1.25, 0.05) var ui_scale := 1.0

var _order_id := ""
var _destination := ""
var _objective := "Ожидание заказа"
var _distance_m := -1.0
var _seconds_left := -1
var _cargo := CargoState.EMPTY
var _integrity := -1.0
var _mass_kg := -1.0
var _fragile := false
var _chip_status := "НА ЛИНИИ"
var _deviation := -1.0
var _heading := NAN
var _speed := -1.0
var _altitude := NAN
var _show_compass_at_size := false
var _interaction_key := ""
var _interaction_action := ""

@onready var _screen: Control = $Screen
var _layout: MarginContainer
var _delivery_panel: PanelContainer
var _cargo_panel: PanelContainer
var _chip_panel: PanelContainer
var _hints: BoxContainer
var _compass: Components.Compass
var _motion_panel: PanelContainer
var _speed_station: VBoxContainer
var _height_station: VBoxContainer
var _speed_value: Label
var _height_value: Label

var _order: Label
var _address_row: HBoxContainer
var _target: Label
var _distance: Label
var _task: Label
var _clock: Label
var _clock_row: HBoxContainer
var _navigation_row: HBoxContainer

var _cargo_status: Label
var _cargo_meta: Label
var _integrity_value: Label
var _integrity_row: HBoxContainer
var _integrity_bar: Components.Meter

var _chip: Label
var _deviation_value: Label
var _deviation_row: HBoxContainer

var _interaction_hint: PanelContainer
var _hint_key: Label
var _hint_text: Label
var _drop_hint: PanelContainer
var _notebook_hint: PanelContainer
var _reticle: Control


func _ready() -> void:
	_build_layout()
	_screen.resized.connect(_resize_layout)
	_resize_layout()
	_refresh_delivery()
	_refresh_cargo()
	_refresh_chip()
	_refresh_motion()


## Negative distance and time hide the corresponding fields. Time is whole seconds.
func set_delivery(
	order_id: String,
	destination: String,
	objective: String,
	distance_m: float = -1.0,
	seconds_left: int = -1
) -> void:
	_order_id = order_id
	_destination = destination
	_objective = objective
	update_navigation(distance_m, seconds_left)


func update_navigation(distance_m: float, seconds_left: int) -> void:
	_distance_m = distance_m
	_seconds_left = seconds_left
	if _layout != null:
		_refresh_delivery()


func clear_delivery(objective: String = "Ожидание заказа") -> void:
	set_delivery("", "", objective)


## Percentages are in 0–100. A negative value denotes missing telemetry.
func set_cargo(
	state: CargoState, integrity: float = -1.0, mass_kg: float = -1.0, fragile: bool = false
) -> void:
	_cargo = state
	_integrity = integrity
	_mass_kg = mass_kg
	_fragile = fragile
	if _layout != null:
		_refresh_cargo()


func set_chip(status: String, deviation: float = -1.0) -> void:
	_chip_status = status
	_deviation = deviation
	if _layout != null:
		_refresh_chip()


## Call with no arguments to clear the contextual hint when leaving a target.
func set_interaction_hint(keycap: String = "", action: String = "") -> void:
	_interaction_key = keycap
	_interaction_action = action
	if _layout != null:
		_refresh_hints()


## Bearing in degrees clockwise from the project's north. Pass NAN to hide the tape.
func set_heading(degrees: float = NAN) -> void:
	_heading = degrees
	if _compass != null:
		_refresh_compass()


## Supply speed in m/s and altitude relative to the current datum, in metres.
func set_motion(speed_mps: float = -1.0, altitude_m: float = NAN) -> void:
	_speed = speed_mps
	_altitude = altitude_m
	if _motion_panel != null:
		_refresh_motion()


func _build_layout() -> void:
	if use_glass_blur:
		var backdrop := BackBufferCopy.new()
		backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		_screen.add_child(backdrop)
	_layout = MarginContainer.new()
	_layout.name = "Layout"
	_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(_layout)

	var bands := VBoxContainer.new()
	bands.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bands.add_theme_constant_override("separation", 8)
	_layout.add_child(bands)
	var top := _band(bands)
	var spacing := Control.new()
	spacing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bands.add_child(spacing)
	var bottom := _band(bands)

	_build_delivery(top)
	_add_spacer(top)
	_build_chip(top)
	_build_cargo(bottom)
	_add_spacer(bottom)
	var actions := _column(bottom)
	actions.size_flags_vertical = Control.SIZE_SHRINK_END
	actions.add_theme_constant_override("separation", 8)
	_build_motion(actions)
	_build_hints(actions)
	_build_compass()
	_build_reticle()


func _build_delivery(top: HBoxContainer) -> void:
	_delivery_panel = _plate(top, CYAN)
	_delivery_panel.name = "Delivery"
	var column := _column(_delivery_panel)
	_task = _label(column, "", 16, TEXT, false)
	_task.clip_text = false
	_task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task.max_lines_visible = 2
	_task.add_theme_font_override("font", BOLD)
	_address_row = _row(column)
	_target = _label(_address_row, "", 12, MUTED)
	_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_order = _free_label(_address_row, "", 11, MUTED)
	_navigation_row = _row(column)
	_distance = _free_label(_navigation_row, "", 13, CYAN)
	_distance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock_row = _row(_navigation_row)
	_free_label(_clock_row, "ДО СДАЧИ", 10, MUTED)
	_clock = _free_label(_clock_row, "", 13)


func _build_cargo(bottom: HBoxContainer) -> void:
	_cargo_panel = _plate(bottom, CYAN, Control.SIZE_SHRINK_END)
	_cargo_panel.name = "Cargo"
	var column := _column(_cargo_panel)
	_integrity_row = _row(column)
	_cargo_status = _label(_integrity_row, "", 12, TEXT)
	_cargo_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_integrity_value = _free_label(_integrity_row, "", 16, CYAN)
	_integrity_bar = Components.Meter.new()
	_integrity_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_integrity_bar.custom_minimum_size.y = 2
	column.add_child(_integrity_bar)
	_cargo_meta = _label(column, "", 11, MUTED)


func _build_chip(top: HBoxContainer) -> void:
	_chip_panel = _plate(top, CYAN)
	_chip_panel.name = "Chip"
	var column := _column(_chip_panel)
	_deviation_row = _row(column)
	var caption := _label(_deviation_row, "АНОМАЛИЯ", 12, MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deviation_value = _free_label(_deviation_row, "", 16, CYAN)
	_chip = _label(column, "", 11, MUTED)


func _build_motion(parent: VBoxContainer) -> void:
	_motion_panel = _plate(parent, CYAN)
	_motion_panel.name = "Motion"
	_motion_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	var row := _row(_motion_panel)
	row.add_theme_constant_override("separation", 15)
	_speed_station = _column(row)
	_free_label(_speed_station, "СКОРОСТЬ", 12, MUTED)
	_speed_value = _free_label(_speed_station, "", 19)
	_height_station = _column(row)
	_free_label(_height_station, "ВЫСОТА", 12, MUTED)
	_height_value = _free_label(_height_station, "", 19)


func _build_hints(bottom: VBoxContainer) -> void:
	_hints = BoxContainer.new()
	_hints.name = "Hints"
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hints.size_flags_vertical = Control.SIZE_SHRINK_END
	_hints.size_flags_horizontal = Control.SIZE_SHRINK_END
	_hints.alignment = BoxContainer.ALIGNMENT_END
	_hints.add_theme_constant_override("separation", 8)
	bottom.add_child(_hints)
	_interaction_hint = _add_hint("", "")
	var content := _interaction_hint.get_child(0)
	_hint_key = content.get_child(0).get_child(0) as Label
	_hint_text = content.get_child(1) as Label
	_hint_text.clip_text = true
	_hint_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_drop_hint = _add_hint(drop_key, "Положить груз")
	_notebook_hint = _add_hint(notebook_key, "Блокнот")


func _build_compass() -> void:
	_compass = Components.Compass.new()
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(_compass)


func _build_reticle() -> void:
	_reticle = Control.new()
	_reticle.name = "Reticle"
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.visible = show_reticle
	_screen.add_child(_reticle)
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var outer := ColorRect.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.position = Vector2(-2, -2)
	outer.size = Vector2(4, 4)
	outer.color = Color(0.04, 0.05, 0.06, 0.90)
	_reticle.add_child(outer)
	var inner := ColorRect.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.position = Vector2(-1, -1)
	inner.size = Vector2(2, 2)
	inner.color = TEXT
	_reticle.add_child(inner)


func _resize_layout() -> void:
	var screen_size := _screen.size
	if screen_size.x <= 0.0 or screen_size.y <= 0.0:
		return
	var factor := minf(screen_size.x / 1440.0, screen_size.y / 810.0)
	factor = clampf(factor * ui_scale, 0.56, 1.55)
	var logical_size := screen_size / factor
	var compact := logical_size.x < 1000.0
	var margin_x := 14 if compact else 23
	var margin_y := 14 if compact else 21
	_layout.scale = Vector2.ONE * factor
	_layout.add_theme_constant_override("margin_left", margin_x)
	_layout.add_theme_constant_override("margin_right", margin_x)
	_layout.add_theme_constant_override("margin_top", margin_y)
	_layout.add_theme_constant_override("margin_bottom", margin_y)
	var available := logical_size.x - 2 * margin_x - 8
	_delivery_panel.custom_minimum_size.x = clampf(available * 0.54, 0.0, 252.0)
	_chip_panel.custom_minimum_size.x = clampf(available * 0.46, 0.0, 143.0)
	_cargo_panel.custom_minimum_size.x = clampf(available * 0.46, 0.0, 174.0)
	_show_compass_at_size = logical_size.x >= 1110.0
	_compass.scale = Vector2.ONE * factor
	_compass.size = Vector2(300.0, 38.0)
	_compass.position = Vector2((screen_size.x - _compass.size.x * factor) * 0.5, 21.0 * factor)
	_refresh_compass()
	_hints.vertical = compact
	_fit_interaction_hint()
	# Apply the viewport size once the containers have updated their minimum sizes.
	_layout.set_deferred("size", logical_size)


## Настройка графики из меню: размытие стекла панелей на лету.
func set_glass_blur(on: bool) -> void:
	if use_glass_blur == on:
		return
	use_glass_blur = on
	if on and _screen.get_node_or_null("GlassCopy") == null:
		var backdrop := BackBufferCopy.new()
		backdrop.name = "GlassCopy"
		backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		_screen.add_child(backdrop)
		_screen.move_child(backdrop, 0)
	for plate in _screen.find_children("*", "PanelContainer", true, false):
		if plate.has_method("set_glass"):
			plate.set_glass(on)


func _refresh_delivery() -> void:
	_order.text = "№ %s" % _order_id
	_order.visible = not _order_id.is_empty()
	_target.text = _destination.to_upper()
	_target.visible = not _destination.is_empty()
	_address_row.visible = _order.visible or _target.visible
	_task.text = _objective
	_task.visible = not _objective.is_empty()
	_distance.visible = is_finite(_distance_m) and _distance_m >= 0.0
	if _distance.visible:
		_distance.text = _format_distance(_distance_m)
	_clock_row.visible = _seconds_left >= 0
	_navigation_row.visible = _clock_row.visible or _distance.visible
	_delivery_panel.visible = _navigation_row.visible or _address_row.visible or _task.visible
	if _clock_row.visible:
		var minutes := floori(_seconds_left / 60.0)
		_clock.text = "%02d:%02d" % [minutes, _seconds_left % 60]
		_clock.add_theme_color_override("font_color", RED if _seconds_left <= 30 else TEXT)


func _refresh_cargo() -> void:
	match _cargo:
		CargoState.HELD:
			_cargo_status.text = "ГРУЗ В РУКАХ"
		CargoState.ON_GROUND:
			_cargo_status.text = "ГРУЗ НА ЗЕМЛЕ"
		_:
			_cargo_status.text = "РУКИ СВОБОДНЫ"
	var has_cargo := _cargo != CargoState.EMPTY
	_integrity_value.visible = has_cargo and is_finite(_integrity) and _integrity >= 0.0
	_integrity_bar.visible = _integrity_value.visible
	if _integrity_value.visible:
		var percent := clampf(_integrity, 0.0, 100.0)
		var color := _integrity_color(percent)
		_integrity_bar.value = percent
		_integrity_bar.tint = color
		_integrity_value.text = "%d%%" % roundi(percent)
		_integrity_value.add_theme_color_override("font_color", color)
	var meta: PackedStringArray = []
	if has_cargo and is_finite(_mass_kg) and _mass_kg >= 0.0:
		meta.append("%s кг" % ("%.1f" % _mass_kg).replace(".", ","))
	if has_cargo and _fragile:
		meta.append("хрупкое")
	_cargo_meta.text = " · ".join(meta)
	_cargo_meta.visible = not meta.is_empty()
	_refresh_hints()


func _refresh_chip() -> void:
	_chip.text = "ЧИП / %s" % _chip_status.to_upper() if not _chip_status.is_empty() else "ЧИП"
	_deviation_row.visible = is_finite(_deviation) and _deviation >= 0.0
	if not _deviation_row.visible:
		return
	var percent := clampf(_deviation, 0.0, 100.0)
	var color := CYAN
	if percent >= 70.0:
		color = RED
	elif percent >= 45.0:
		color = CAUTION
	_deviation_value.add_theme_color_override("font_color", TEXT if percent == 0.0 else color)
	_deviation_value.text = "%d%%" % roundi(percent)


func _refresh_compass() -> void:
	_compass.visible = show_compass and _show_compass_at_size and is_finite(_heading)
	if _compass.visible:
		_compass.heading = _heading


func _refresh_motion() -> void:
	_speed_station.visible = is_finite(_speed) and _speed >= 0.0
	_height_station.visible = is_finite(_altitude)
	_motion_panel.visible = show_motion and (_speed_station.visible or _height_station.visible)
	if _speed_station.visible:
		_speed_value.text = "%s м/с" % ("%.1f" % _speed).replace(".", ",")
	if _height_station.visible:
		_height_value.text = "%+d м" % roundi(_altitude)


func _refresh_hints() -> void:
	_interaction_hint.visible = not _interaction_key.is_empty() and not _interaction_action.is_empty()
	_hint_key.text = _interaction_key
	_hint_text.text = _interaction_action
	_fit_interaction_hint()
	_drop_hint.visible = _cargo == CargoState.HELD and not drop_key.is_empty()
	_notebook_hint.visible = show_notebook_hint and not notebook_key.is_empty()


func _fit_interaction_hint() -> void:
	var text_width := PROSE.get_string_size(_interaction_action, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var available := _screen.size.x / _layout.scale.x - _cargo_panel.custom_minimum_size.x - 85.0
	var limit := clampf(available, 40.0, 210.0)
	_hint_text.custom_minimum_size.x = minf(ceilf(text_width) + 1.0, limit)


func _add_hint(keycap: String, action: String) -> PanelContainer:
	var hint := _panel(_hints, Color.TRANSPARENT, Control.SIZE_SHRINK_END, Vector2(6, 3))
	hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	var row := _row(hint)
	row.add_theme_constant_override("separation", 7)
	var key_box := _panel(row, Color.TRANSPARENT, Control.SIZE_SHRINK_CENTER, Vector2(4, 1))
	var style := key_box.get_theme_stylebox("panel") as StyleBoxFlat
	style.set_border_width_all(1)
	style.border_color = RAIL
	var key_label := _free_label(key_box, keycap, 13, CYAN)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.custom_minimum_size.x = 13
	var action_label := _label(row, action, 13, TEXT, false)
	action_label.clip_text = false
	action_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return hint


func _panel(
	parent: Control, rail_color: Color = Color.TRANSPARENT,
	vertical_flags: int = Control.SIZE_SHRINK_BEGIN, padding: Vector2 = Vector2(13, 9)
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = vertical_flags
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = rail_color
	style.border_width_left = 2 if rail_color.a > 0.0 else 0
	style.content_margin_left = padding.x
	style.content_margin_right = padding.x
	style.content_margin_top = padding.y
	style.content_margin_bottom = padding.y
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


func _band(parent: VBoxContainer) -> HBoxContainer:
	var band := _row(parent)
	band.add_theme_constant_override("separation", 4)
	return band


func _add_spacer(parent: HBoxContainer) -> void:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	parent.add_child(column)
	return column


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	return row


func _free_label(parent: Control, content: String, pixels: int, color: Color = TEXT) -> Label:
	var label := _label(parent, content, pixels, color)
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return label


func _label(
	parent: Control, content: String, pixels: int, color: Color = TEXT, monospace := true
) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = content
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", MONO if monospace else PROSE)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.025, 0.045, 0.065, 0.65))
	label.add_theme_constant_override("outline_size", 2)
	parent.add_child(label)
	return label


func _plate(parent: Control, accent: Color, align_vertical := Control.SIZE_SHRINK_BEGIN) -> PanelContainer:
	var panel := Components.Plate.new()
	panel.accent = accent
	panel.use_glass = use_glass_blur
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_vertical = align_vertical
	var spacing := StyleBoxEmpty.new()
	spacing.content_margin_left = 10
	spacing.content_margin_right = 10
	spacing.content_margin_top = 7
	spacing.content_margin_bottom = 7
	panel.add_theme_stylebox_override("panel", spacing)
	parent.add_child(panel)
	return panel


func _format_distance(meters: float) -> String:
	if meters >= 1000.0:
		return "%s км" % ("%.1f" % (meters / 1000.0)).replace(".", ",")
	return "%d м" % floori(meters)


func _integrity_color(percent: float) -> Color:
	if percent <= 25.0:
		return RED
	if percent <= 50.0:
		return CAUTION
	return CYAN
