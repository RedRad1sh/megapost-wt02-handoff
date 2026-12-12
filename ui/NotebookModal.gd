class_name NotebookModal
extends Control
## Иммерсивный открытый полевой блокнот с чтением записок на полях, штампами и заметками курьера.

signal close_requested()

const Notes := preload("res://world/gen/ResidentialNotes.gd")
const NotebookMap := preload("res://ui/NotebookMapCanvas.gd")
const PAGE_TEXTURE_PATH := "res://assets/textures/notebook_page_ui.jpg"
const FONT_SCRIPT_A := "res://assets/fonts/BadScript-Regular.ttf"
const FONT_SCRIPT_B := "res://assets/fonts/MarckScript-Regular.ttf"
const FONT_SERIF := "res://assets/fonts/IBMPlexSerif-Regular.ttf"
const FONT_MONO := "res://assets/fonts/IBMPlexMono-Regular.ttf"

const EMPTY_PLACEHOLDER_TITLE := "Полевой блокнот курьера №884"
const EMPTY_PLACEHOLDER_TEXT := "Страницы пока чисты.\n\nОсматривайте записки на столах и полках жилых ячеек [E], а также редкие памятки в сортировочных камерах и залах бездны — все найденные тексты будут вклеены сюда вместе с пометками жильцов на полях.\n\nСвои отметки [✓ / ! / ?] и короткие заметки в правом поле блокнота сохраняются между сменами."

var _entries: Array[Dictionary] = []
var _current_idx: int = 0
var _is_personal_mode: bool = false
var _show_index: bool = true
var _current_raw_text: String = ""

var _font_a: Font
var _font_b: Font
var _font_serif: Font
var _font_mono: Font
var _paper_tex: Texture2D

var _binder_panel: Control
var _left_page: Control
var _right_page: Control
var _right_content: MarginContainer
var _counter_label: Label
var _tier_label: Label
var _code_label: Label
var _stamp_holder: CenterContainer
var _stamp_box: PanelContainer
var _stamp_label: Label
var _index_header: Label
var _index_scroll: ScrollContainer
var _index_list: VBoxContainer

var _page_tag_label: Label
var _title_label: Label
var _body_label: Label
var _margin_primary_holder: Control
var _margin_primary_label: Label
var _margin_sub_holder: Control
var _margin_sub_label: Label
var _courier_stamp_holder: CenterContainer
var _courier_stamp_panel: PanelContainer
var _courier_stamp_label: Label
var _mark_buttons: Dictionary = {}
var _custom_margin_edit: LineEdit

var _prev_btn: Button
var _next_btn: Button
var _cycle_mark_btn: Button
var _toggle_index_btn: Button
var _footer_status: Label
var _close_btn: Button
var _open_tween: Tween
var _flip_tween: Tween

## 0 = notes/записки, 1 = map/карта
var _mode: int = 0
var _map_canvas: NotebookMap
var _map_left_panel: Control
var _map_left_vbox: VBoxContainer
var _map_pos_label: Label
var _map_district_label: Label
var _map_layer_label: Label
var _map_visited_label: Label
var _map_pin_edit: LineEdit
var _mode_btn: Button


class RuledPageCanvas:
	extends Control
	var is_right_page: bool = false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 8.0 or h <= 8.0:
			return
		# Тёплая тень от центрального корешка переплёта
		if is_right_page:
			for i in 14:
				var a := 0.14 * pow(1.0 - float(i) / 14.0, 2.0)
				draw_rect(Rect2(float(i) * 2.0, 0.0, 2.0, h), Color(0.14, 0.11, 0.08, a))
		else:
			for i in 14:
				var a := 0.14 * pow(1.0 - float(i) / 14.0, 2.0)
				draw_rect(Rect2(w - float(i + 1) * 2.0, 0.0, 2.0, h), Color(0.14, 0.11, 0.08, a))

		# Выделенная чуть более тёплая полоса полей на правой странице (ровно посередине интервала колонок)
		var avail := maxf(10.0, w - 96.0)
		var margin_x := 42.0 + avail * 0.625 + 11.0
		if is_right_page:
			draw_rect(Rect2(margin_x + 4.0, 0.0, w - (margin_x + 4.0), h), Color(0.76, 0.68, 0.52, 0.12))

		# Горизонтальная линовка страницы (серо-синие линейки типографского блокнота)
		var y := 88.0
		while y < h - 34.0:
			draw_line(Vector2(18.0, y), Vector2(w - 18.0, y), Color(0.36, 0.48, 0.62, 0.23), 1.0, true)
			y += 33.0

		# Двойная красная линия полей на правой странице / тонкая рамка слева
		if is_right_page:
			draw_line(Vector2(margin_x, 16.0), Vector2(margin_x, h - 16.0), Color(0.68, 0.18, 0.16, 0.60), 1.6, true)
			draw_line(Vector2(margin_x + 4.0, 16.0), Vector2(margin_x + 4.0, h - 16.0), Color(0.68, 0.18, 0.16, 0.32), 1.0, true)
			# Рукописная вертикальная скобка-выноска напротив основной пометки на полях
			var bx := margin_x - 8.0
			draw_line(Vector2(bx, 118.0), Vector2(bx + 10.0, 118.0), Color(0.62, 0.16, 0.14, 0.58), 1.4, true)
			draw_line(Vector2(bx + 4.0, 118.0), Vector2(bx + 4.0, 188.0), Color(0.62, 0.16, 0.14, 0.45), 1.2, true)
			draw_line(Vector2(bx, 188.0), Vector2(bx + 10.0, 188.0), Color(0.62, 0.16, 0.14, 0.58), 1.4, true)
		else:
			draw_line(Vector2(36.0, 16.0), Vector2(36.0, h - 16.0), Color(0.62, 0.22, 0.20, 0.36), 1.2, true)

		# Перфорация листов под кольца папки
		var hole_x := 19.0 if is_right_page else w - 19.0
		for frac: float in [0.16, 0.38, 0.62, 0.84]:
			var hy: float = h * frac
			draw_circle(Vector2(hole_x + 1.0, hy + 1.0), 6.2, Color(0.18, 0.15, 0.12, 0.35))
			draw_circle(Vector2(hole_x, hy), 5.6, Color(0.16, 0.13, 0.11, 0.92))
			draw_arc(Vector2(hole_x, hy), 6.0, 0.0, TAU, 16, Color(0.45, 0.39, 0.32, 0.45), 1.1, true)


class SpineRingCanvas:
	extends Control

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 4.0 or h <= 8.0:
			return
		# Тёмная кожаная ложбинка корешка + центральная строчка
		draw_rect(Rect2(2.0, 0.0, w - 4.0, h), Color(0.14, 0.11, 0.09, 0.96))
		draw_rect(Rect2(w * 0.5 - 3.0, 0.0, 6.0, h), Color(0.08, 0.06, 0.05, 0.95))
		# Металлические скобы / кольца скоросшивателя
		for frac: float in [0.16, 0.38, 0.62, 0.84]:
			var ry: float = h * frac
			draw_rect(Rect2(2.0, ry - 4.0, w - 4.0, 11.0), Color(0.05, 0.04, 0.03, 0.55))
			draw_rect(Rect2(1.0, ry - 6.0, w - 2.0, 8.0), Color(0.56, 0.54, 0.49, 1.0))
			draw_rect(Rect2(1.0, ry - 5.0, w - 2.0, 3.0), Color(0.82, 0.80, 0.75, 0.95))


class BinderCornerDrawer:
	extends Control

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 24.0 or h <= 24.0:
			return
		# Уголки переплёта из тёмной потёртой латуни
		var cs := 26.0
		var brass := Color(0.55, 0.45, 0.28, 0.85)
		var dark := Color(0.20, 0.15, 0.10, 0.70)
		for corner in [
			[Vector2(0, 0), Vector2(cs, 0), Vector2(0, cs)],
			[Vector2(w, 0), Vector2(w - cs, 0), Vector2(w, cs)],
			[Vector2(0, h), Vector2(cs, h), Vector2(0, h - cs)],
			[Vector2(w, h), Vector2(w - cs, h), Vector2(w, h - cs)],
		]:
			draw_colored_polygon(PackedVector2Array(corner), dark)
			draw_polyline(PackedVector2Array([corner[1], corner[0], corner[2]]), brass, 2.2, true)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_load_resources()
	_build_ui()


func _load_resources() -> void:
	_font_a = load(FONT_SCRIPT_A) as Font if ResourceLoader.exists(FONT_SCRIPT_A) else null
	_font_b = load(FONT_SCRIPT_B) as Font if ResourceLoader.exists(FONT_SCRIPT_B) else null
	_font_serif = load(FONT_SERIF) as Font if ResourceLoader.exists(FONT_SERIF) else null
	_font_mono = load(FONT_MONO) as Font if ResourceLoader.exists(FONT_MONO) else null
	_paper_tex = load(PAGE_TEXTURE_PATH) as Texture2D if ResourceLoader.exists(PAGE_TEXTURE_PATH) else null


func _build_ui() -> void:
	var dimmer := ColorRect.new()
	dimmer.name = "DimmerBackdrop"
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.024, 0.032, 0.87)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	_binder_panel = Control.new()
	_binder_panel.name = "BinderFrame"
	_binder_panel.anchor_left = 0.09
	_binder_panel.anchor_top = 0.065
	_binder_panel.anchor_right = 0.91
	_binder_panel.anchor_bottom = 0.925
	_binder_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_binder_panel)

	var cover := Panel.new()
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cover_sb := StyleBoxFlat.new()
	cover_sb.bg_color = Color(0.17, 0.14, 0.11, 1.0)
	cover_sb.border_color = Color(0.34, 0.28, 0.21, 1.0)
	cover_sb.set_border_width_all(3)
	cover_sb.set_corner_radius_all(12)
	cover_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	cover_sb.shadow_size = 24
	cover_sb.shadow_offset = Vector2(0, 10)
	cover.add_theme_stylebox_override("panel", cover_sb)
	_binder_panel.add_child(cover)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 22)
	outer_margin.add_theme_constant_override("margin_top", 20)
	outer_margin.add_theme_constant_override("margin_right", 22)
	outer_margin.add_theme_constant_override("margin_bottom", 14)
	_binder_panel.add_child(outer_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	outer_margin.add_child(root_vbox)

	var spread_hbox := HBoxContainer.new()
	spread_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread_hbox.add_theme_constant_override("separation", 0)
	root_vbox.add_child(spread_hbox)

	_build_left_page(spread_hbox)
	_build_spine(spread_hbox)
	_build_right_page(spread_hbox)
	_build_map_pages(spread_hbox)
	_build_footer(root_vbox)

	var corners := BinderCornerDrawer.new()
	corners.set_anchors_preset(Control.PRESET_FULL_RECT)
	corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_binder_panel.add_child(corners)


func _build_left_page(parent: Control) -> void:
	_left_page = Control.new()
	_left_page.name = "LeftPage"
	_left_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_page.size_flags_stretch_ratio = 0.85
	_left_page.clip_contents = true
	parent.add_child(_left_page)

	_add_paper_backdrop(_left_page, Color(0.95, 0.93, 0.89), false)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 46)
	m.add_theme_constant_override("margin_top", 22)
	m.add_theme_constant_override("margin_right", 36)
	m.add_theme_constant_override("margin_bottom", 20)
	_left_page.add_child(m)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	m.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	var book_title := Label.new()
	book_title.text = "ПОЛЕВОЙ БЛОКНОТ КУРЬЕРА №884"
	book_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_font(book_title, _font_mono, 14, Color(0.32, 0.29, 0.25))
	header.add_child(book_title)

	_counter_label = Label.new()
	_counter_label.text = "СОБРАНО: 0 / 200+"
	_apply_font(_counter_label, _font_mono, 14, Color(0.55, 0.18, 0.14))
	header.add_child(_counter_label)

	var hr := ColorRect.new()
	hr.custom_minimum_size = Vector2(0, 1)
	hr.color = Color(0.45, 0.40, 0.34, 0.45)
	vbox.add_child(hr)

	# Карточка сектора и наклонённый штамп ведомства
	var stamp_card := HBoxContainer.new()
	stamp_card.add_theme_constant_override("separation", 12)
	vbox.add_child(stamp_card)

	var meta_col := VBoxContainer.new()
	meta_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_col.add_theme_constant_override("separation", 4)
	stamp_card.add_child(meta_col)

	_tier_label = Label.new()
	_tier_label.text = "ЯРУС 12-C // ЖИЛАЯ ЯЧЕЙКА"
	_tier_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_tier_label, _font_mono, 15, Color(0.20, 0.18, 0.16))
	meta_col.add_child(_tier_label)

	_code_label = Label.new()
	_code_label.text = "ДОК. № —"
	_apply_font(_code_label, _font_mono, 13, Color(0.42, 0.38, 0.34))
	meta_col.add_child(_code_label)

	_stamp_holder = CenterContainer.new()
	_stamp_holder.custom_minimum_size = Vector2(170, 56)
	stamp_card.add_child(_stamp_holder)

	_stamp_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.76, 0.22, 0.16, 0.08)
	sb.border_color = Color(0.62, 0.16, 0.13, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	_stamp_box.add_theme_stylebox_override("panel", sb)
	_stamp_box.rotation = deg_to_rad(-4.0)
	_stamp_box.resized.connect(func(): _stamp_box.pivot_offset = _stamp_box.size * 0.5)
	_stamp_holder.add_child(_stamp_box)

	_stamp_label = Label.new()
	_stamp_label.text = "ЛИЧНАЯ ЗАПИСКА"
	_stamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_stamp_label, _font_mono, 13, Color(0.60, 0.15, 0.12))
	_stamp_box.add_child(_stamp_label)

	var hr2 := ColorRect.new()
	hr2.custom_minimum_size = Vector2(0, 1)
	hr2.color = Color(0.45, 0.40, 0.34, 0.30)
	vbox.add_child(hr2)

	_index_header = Label.new()
	_index_header.text = "ВКЛЕЕННЫЕ ЗАПИСКИ (НАЖМИТЕ ДЛЯ ПЕРЕХОДА):"
	_apply_font(_index_header, _font_mono, 12, Color(0.38, 0.34, 0.30))
	vbox.add_child(_index_header)

	_index_scroll = ScrollContainer.new()
	_index_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_index_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_index_scroll)

	_index_list = VBoxContainer.new()
	_index_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index_list.add_theme_constant_override("separation", 4)
	_index_scroll.add_child(_index_list)


func _build_spine(parent: Control) -> void:
	var spine := SpineRingCanvas.new()
	spine.name = "SpineStrip"
	spine.custom_minimum_size = Vector2(34, 0)
	parent.add_child(spine)


func _build_right_page(parent: Control) -> void:
	_right_page = Control.new()
	_right_page.name = "RightPage"
	_right_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_page.size_flags_stretch_ratio = 1.25
	_right_page.clip_contents = true
	parent.add_child(_right_page)

	_add_paper_backdrop(_right_page, Color(1.0, 0.99, 0.96), true)

	_right_content = MarginContainer.new()
	_right_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_right_content.add_theme_constant_override("margin_left", 42)
	_right_content.add_theme_constant_override("margin_top", 22)
	_right_content.add_theme_constant_override("margin_right", 22)
	_right_content.add_theme_constant_override("margin_bottom", 20)
	_right_page.add_child(_right_content)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 32)
	_right_content.add_child(cols)

	# Основная колонка текста (до вертикальной красной линии полей)
	var main_col := VBoxContainer.new()
	main_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_col.size_flags_stretch_ratio = 0.625
	main_col.add_theme_constant_override("separation", 10)
	cols.add_child(main_col)

	_page_tag_label = Label.new()
	_page_tag_label.text = "ЛИСТ №001 // СОДЕРЖАНИЕ ЗАПИСКИ"
	_apply_font(_page_tag_label, _font_mono, 13, Color(0.42, 0.38, 0.33))
	main_col.add_child(_page_tag_label)

	_title_label = Label.new()
	_title_label.text = "Название записки"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_title_label, _font_serif, 25, Color(0.12, 0.11, 0.10))
	main_col.add_child(_title_label)

	var title_rule := ColorRect.new()
	title_rule.custom_minimum_size = Vector2(0, 2)
	title_rule.color = Color(0.24, 0.21, 0.18, 0.40)
	main_col.add_child(title_rule)

	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_col.add_child(body_scroll)

	_body_label = Label.new()
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_constant_override("line_spacing", 9)
	_apply_font(_body_label, _font_a, 21, Color(0.13, 0.12, 0.11))
	body_scroll.add_child(_body_label)

	# Выделенная колонка «НА ПОЛЯХ БЛОКНОТА» справа от двойной красной черты
	var margin_col := VBoxContainer.new()
	margin_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_col.size_flags_stretch_ratio = 0.375
	margin_col.add_theme_constant_override("separation", 12)
	cols.add_child(margin_col)

	var margin_hdr := Label.new()
	margin_hdr.text = "НА ПОЛЯХ:"
	_apply_font(margin_hdr, _font_mono, 13, Color(0.58, 0.16, 0.14))
	margin_col.add_child(margin_hdr)

	_margin_primary_holder = Control.new()
	_margin_primary_holder.custom_minimum_size = Vector2(0, 96)
	margin_col.add_child(_margin_primary_holder)

	_margin_primary_label = Label.new()
	_margin_primary_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin_primary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_margin_primary_label.add_theme_constant_override("line_spacing", 4)
	_margin_primary_label.rotation = deg_to_rad(-2.2)
	_margin_primary_label.resized.connect(func(): _margin_primary_label.pivot_offset = _margin_primary_label.size * 0.5)
	_apply_font(_margin_primary_label, _font_b, 22, Color(0.54, 0.12, 0.10))
	_margin_primary_holder.add_child(_margin_primary_label)

	var margin_sep := ColorRect.new()
	margin_sep.custom_minimum_size = Vector2(0, 1)
	margin_sep.color = Color(0.55, 0.25, 0.22, 0.32)
	margin_col.add_child(margin_sep)

	_margin_sub_holder = Control.new()
	_margin_sub_holder.custom_minimum_size = Vector2(0, 74)
	margin_col.add_child(_margin_sub_holder)

	_margin_sub_label = Label.new()
	_margin_sub_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_margin_sub_label.add_theme_constant_override("line_spacing", 3)
	_margin_sub_label.rotation = deg_to_rad(1.6)
	_margin_sub_label.resized.connect(func(): _margin_sub_label.pivot_offset = _margin_sub_label.size * 0.5)
	_apply_font(_margin_sub_label, _font_a, 18, Color(0.28, 0.27, 0.24))
	_margin_sub_holder.add_child(_margin_sub_label)

	_courier_stamp_holder = CenterContainer.new()
	_courier_stamp_holder.custom_minimum_size = Vector2(0, 52)
	margin_col.add_child(_courier_stamp_holder)

	_courier_stamp_panel = PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.14, 0.30, 0.52, 0.09)
	csb.border_color = Color(0.14, 0.30, 0.52, 0.85)
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(4)
	csb.content_margin_left = 10
	csb.content_margin_right = 10
	csb.content_margin_top = 4
	csb.content_margin_bottom = 4
	_courier_stamp_panel.add_theme_stylebox_override("panel", csb)
	_courier_stamp_panel.rotation = deg_to_rad(3.2)
	_courier_stamp_panel.resized.connect(func(): _courier_stamp_panel.pivot_offset = _courier_stamp_panel.size * 0.5)
	_courier_stamp_holder.add_child(_courier_stamp_panel)

	_courier_stamp_label = Label.new()
	_courier_stamp_label.text = ""
	_apply_font(_courier_stamp_label, _font_mono, 14, Color(0.14, 0.30, 0.52))
	_courier_stamp_panel.add_child(_courier_stamp_label)

	var margin_spacer := Control.new()
	margin_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin_col.add_child(margin_spacer)

	var my_mark_title := Label.new()
	my_mark_title.text = "МОЯ ОТМЕТКА НА ПОЛЯХ [F]:"
	_apply_font(my_mark_title, _font_mono, 12, Color(0.36, 0.32, 0.28))
	margin_col.add_child(my_mark_title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	margin_col.add_child(grid)

	var stamp_specs := [
		["", "Снять"],
		["✓ Проверено", "✓ Проверено"],
		["! Важно", "! Важно"],
		["? Проверить", "? Проверить"]
	]
	for spec: Array in stamp_specs:
		var mark_key: String = str(spec[0])
		var btn := Button.new()
		btn.text = str(spec[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		_style_paper_button(btn, false)
		btn.pressed.connect(func(): _on_select_margin_mark(mark_key))
		grid.add_child(btn)
		_mark_buttons[mark_key] = btn

	var edit_caption := Label.new()
	edit_caption.text = "СВОЯ ПРИПИСКА НА ПОЛЯХ:"
	_apply_font(edit_caption, _font_mono, 12, Color(0.38, 0.34, 0.30))
	margin_col.add_child(edit_caption)

	_custom_margin_edit = LineEdit.new()
	_custom_margin_edit.placeholder_text = "вписать карандашом..."
	_custom_margin_edit.max_length = 64
	_apply_line_edit_style(_custom_margin_edit)
	_custom_margin_edit.text_submitted.connect(_on_custom_margin_submitted)
	_custom_margin_edit.focus_exited.connect(func(): _save_custom_margin())
	_custom_margin_edit.gui_input.connect(_on_margin_edit_gui_input)
	margin_col.add_child(_custom_margin_edit)


func _build_map_pages(parent: Control) -> void:
	# Map left panel: legend, position info, pin editor
	_map_left_panel = Control.new()
	_map_left_panel.name = "MapLeftPage"
	_map_left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_left_panel.size_flags_stretch_ratio = 0.85
	_map_left_panel.clip_contents = true
	_map_left_panel.visible = false
	parent.add_child(_map_left_panel)

	_add_paper_backdrop(_map_left_panel, Color(0.95, 0.93, 0.89), false)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 46)
	m.add_theme_constant_override("margin_top", 22)
	m.add_theme_constant_override("margin_right", 36)
	m.add_theme_constant_override("margin_bottom", 20)
	_map_left_panel.add_child(m)

	_map_left_vbox = VBoxContainer.new()
	_map_left_vbox.add_theme_constant_override("separation", 10)
	m.add_child(_map_left_vbox)

	var map_header := Label.new()
	map_header.text = "ПОЛЕВАЯ КАРТА ЯРУСА"
	_apply_font(map_header, _font_mono, 14, Color(0.32, 0.29, 0.25))
	_map_left_vbox.add_child(map_header)

	var hr := ColorRect.new()
	hr.custom_minimum_size = Vector2(0, 1)
	hr.color = Color(0.45, 0.40, 0.34, 0.45)
	_map_left_vbox.add_child(hr)

	_map_pos_label = Label.new()
	_map_pos_label.text = "ПОЗ: (0,0,0)"
	_map_pos_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_map_pos_label, _font_mono, 14, Color(0.22, 0.20, 0.18))
	_map_left_vbox.add_child(_map_pos_label)

	_map_district_label = Label.new()
	_map_district_label.text = "РАЙОН: ЖИЛОЙ"
	_apply_font(_map_district_label, _font_mono, 15, Color(0.14, 0.30, 0.16))
	_map_left_vbox.add_child(_map_district_label)

	_map_layer_label = Label.new()
	_map_layer_label.text = "ПРОСМОТР ЯРУСА: 0"
	_apply_font(_map_layer_label, _font_mono, 13, Color(0.42, 0.38, 0.34))
	_map_left_vbox.add_child(_map_layer_label)

	_map_visited_label = Label.new()
	_map_visited_label.text = "РАЗВЕДАНО: 0 ячеек"
	_apply_font(_map_visited_label, _font_mono, 13, Color(0.42, 0.38, 0.34))
	_map_left_vbox.add_child(_map_visited_label)

	var hr2 := ColorRect.new()
	hr2.custom_minimum_size = Vector2(0, 1)
	hr2.color = Color(0.45, 0.40, 0.34, 0.30)
	_map_left_vbox.add_child(hr2)

	var legend_title := Label.new()
	legend_title.text = "УСЛОВНЫЕ ОБОЗНАЧЕНИЯ:"
	_apply_font(legend_title, _font_mono, 12, Color(0.38, 0.34, 0.30))
	_map_left_vbox.add_child(legend_title)

	var legend_entries := [
		["● — узел маршрута", Color(0.32, 0.30, 0.28)],
		["── галерея (крытый)", Color(0.32, 0.30, 0.28)],
		["- - - мост (открытый)", Color(0.32, 0.30, 0.28)],
		["═══ тоннель", Color(0.24, 0.24, 0.28)],
		["── труба (пневмо)", Color(0.16, 0.28, 0.46)],
		["◉ ВЫ ЗДЕСЬ", Color(0.68, 0.18, 0.14)],
		["⊕ ЦЕЛЬ ДОСТАВКИ", Color(0.14, 0.48, 0.22)],
		["░ ярус ±1 (призрак)", Color(0.38, 0.35, 0.30)],
	]
	for e: Array in legend_entries:
		var lbl := Label.new()
		lbl.text = str(e[0])
		_apply_font(lbl, _font_mono, 11, e[1] as Color)
		_map_left_vbox.add_child(lbl)

	var hr3 := ColorRect.new()
	hr3.custom_minimum_size = Vector2(0, 1)
	hr3.color = Color(0.45, 0.40, 0.34, 0.30)
	_map_left_vbox.add_child(hr3)

	var district_title := Label.new()
	district_title.text = "ЦВЕТА РАЙОНОВ:"
	_apply_font(district_title, _font_mono, 12, Color(0.38, 0.34, 0.30))
	_map_left_vbox.add_child(district_title)

	var district_legend := {
		"ЖИЛ — Жилой": Color(0.22, 0.36, 0.18),
		"АРХ — Архив": Color(0.34, 0.28, 0.16),
		"СРТ — Сортировка": Color(0.42, 0.22, 0.14),
		"ПНМ — Пневмомагистраль": Color(0.16, 0.28, 0.46),
		"МАШ — Машинный Зал": Color(0.38, 0.16, 0.34),
		"МОН — Монолит": Color(0.24, 0.24, 0.28),
		"КОЛ — Колодец": Color(0.14, 0.36, 0.48),
	}
	for key: String in district_legend.keys():
		var lbl := Label.new()
		lbl.text = key
		_apply_font(lbl, _font_mono, 11, district_legend[key] as Color)
		_map_left_vbox.add_child(lbl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_left_vbox.add_child(spacer)

	var pin_title := Label.new()
	pin_title.text = "МЕТКА НА КАРТЕ [P]:"
	_apply_font(pin_title, _font_mono, 12, Color(0.38, 0.34, 0.30))
	_map_left_vbox.add_child(pin_title)

	_map_pin_edit = LineEdit.new()
	_map_pin_edit.placeholder_text = "метка у текущей ячейки..."
	_map_pin_edit.max_length = 32
	_apply_line_edit_style(_map_pin_edit)
	_map_pin_edit.text_submitted.connect(_on_map_pin_submitted)
	_map_pin_edit.focus_exited.connect(func(): _save_map_pin())
	_map_pin_edit.gui_input.connect(_on_map_pin_gui_input)
	_map_left_vbox.add_child(_map_pin_edit)

	var controls_hint := Label.new()
	controls_hint.text = "[W/S] ярус  [C] центр  [P] метка\nМышь: тянуть + колёсико = зум"
	controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(controls_hint, _font_mono, 11, Color(0.42, 0.38, 0.34, 0.55))
	_map_left_vbox.add_child(controls_hint)

	# Map canvas on the right page area
	_map_canvas = NotebookMap.new()
	_map_canvas.name = "MapCanvas"
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_stretch_ratio = 1.25
	_map_canvas.visible = false
	parent.add_child(_map_canvas)

	# Paper backdrop for map
	_add_paper_backdrop(_map_canvas, Color(0.98, 0.97, 0.93), true)


func _build_footer(parent: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	parent.add_child(bar)

	_mode_btn = Button.new()
	_mode_btn.text = "[M] Карта"
	_mode_btn.focus_mode = Control.FOCUS_NONE
	_style_brass_button(_mode_btn)
	_mode_btn.pressed.connect(toggle_mode)
	bar.add_child(_mode_btn)

	_prev_btn = Button.new()
	_prev_btn.text = "◄ Пред. [A]"
	_prev_btn.focus_mode = Control.FOCUS_NONE
	_style_brass_button(_prev_btn)
	_prev_btn.pressed.connect(prev_page)
	bar.add_child(_prev_btn)

	_next_btn = Button.new()
	_next_btn.text = "След. [D] ►"
	_next_btn.focus_mode = Control.FOCUS_NONE
	_style_brass_button(_next_btn)
	_next_btn.pressed.connect(next_page)
	bar.add_child(_next_btn)

	_cycle_mark_btn = Button.new()
	_cycle_mark_btn.text = "[F] Отметка на полях"
	_cycle_mark_btn.focus_mode = Control.FOCUS_NONE
	_style_brass_button(_cycle_mark_btn)
	_cycle_mark_btn.pressed.connect(cycle_margin_mark)
	bar.add_child(_cycle_mark_btn)

	_toggle_index_btn = Button.new()
	_toggle_index_btn.text = "[Tab] Скрыть оглавление"
	_toggle_index_btn.focus_mode = Control.FOCUS_NONE
	_style_brass_button(_toggle_index_btn)
	_toggle_index_btn.pressed.connect(toggle_index)
	bar.add_child(_toggle_index_btn)

	_footer_status = Label.new()
	_footer_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_footer_status, _font_mono, 13, Color(0.84, 0.78, 0.66))
	bar.add_child(_footer_status)

	_close_btn = Button.new()
	_close_btn.text = "Убрать блокнот [E / R / Esc]"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_style_brass_button(_close_btn, true)
	_close_btn.pressed.connect(func(): close_requested.emit())
	bar.add_child(_close_btn)


func _add_paper_backdrop(page: Control, tint: Color, is_right: bool) -> void:
	if _paper_tex != null:
		var tex_rect := TextureRect.new()
		tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex_rect.texture = _paper_tex
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
		tex_rect.modulate = tint
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(tex_rect)
	else:
		var solid := ColorRect.new()
		solid.set_anchors_preset(Control.PRESET_FULL_RECT)
		solid.color = Color(0.92, 0.89, 0.80) * tint
		solid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(solid)

	var lines := RuledPageCanvas.new()
	lines.is_right_page = is_right
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(lines)


func _apply_font(lbl: Label, font: Font, font_size: int, col: Color) -> void:
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)


func _style_paper_button(btn: Button, active: bool) -> void:
	if _font_mono != null:
		btn.add_theme_font_override("font", _font_mono)
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", Color(0.16, 0.14, 0.12) if not active else Color(0.62, 0.14, 0.11))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.84, 0.78, 0.66, 0.45) if not active else Color(0.76, 0.24, 0.18, 0.16)
	normal.border_color = Color(0.48, 0.42, 0.34, 0.55) if not active else Color(0.68, 0.18, 0.14, 0.90)
	normal.set_border_width_all(1 if not active else 2)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 6
	normal.content_margin_right = 6
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.78, 0.70, 0.56, 0.65)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _style_brass_button(btn: Button, accent: bool = false) -> void:
	if _font_mono != null:
		btn.add_theme_font_override("font", _font_mono)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.36, 0.20, 0.15, 0.95) if accent else Color(0.24, 0.20, 0.16, 0.95)
	sb.border_color = Color(0.68, 0.48, 0.26, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	var h := sb.duplicate() as StyleBoxFlat
	h.bg_color = sb.bg_color.lightened(0.14)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)


func _apply_line_edit_style(le: LineEdit) -> void:
	if _font_a != null:
		le.add_theme_font_override("font", _font_a)
	le.add_theme_font_size_override("font_size", 16)
	le.add_theme_color_override("font_color", Color(0.16, 0.15, 0.13))
	le.add_theme_color_override("font_placeholder_color", Color(0.46, 0.42, 0.36, 0.8))
	le.add_theme_color_override("caret_color", Color(0.55, 0.15, 0.12))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.96, 0.90, 0.55)
	sb.border_color = Color(0.48, 0.40, 0.34, 0.75)
	sb.border_width_bottom = 2
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	le.add_theme_stylebox_override("normal", sb)
	var f := sb.duplicate() as StyleBoxFlat
	f.border_color = Color(0.66, 0.18, 0.14, 0.95)
	le.add_theme_stylebox_override("focus", f)


func open_note(title: String, text: String, personal_mode: bool = false) -> void:
	_is_personal_mode = personal_mode
	_rebuild_entries(title, text)
	_current_idx = 0
	for i in _entries.size():
		if str(_entries[i].get("text", "")) == text:
			_current_idx = i
			break
	visible = true
	_binder_panel.modulate = Color(1, 1, 1, 0.0)
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = create_tween()
	_open_tween.tween_property(_binder_panel, "modulate:a", 1.0, 0.16)
	_render_current_entry(false)


func open_personal_archive() -> void:
	var read := JournalManager.read_letters
	if not read.is_empty():
		var last_txt := str(read[read.size() - 1])
		var meta := Notes.metadata_for("", last_txt)
		open_note(str(meta.get("title", "")), last_txt, true)
	else:
		open_note(EMPTY_PLACEHOLDER_TITLE, EMPTY_PLACEHOLDER_TEXT, true)


func close_modal() -> void:
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	if _flip_tween != null and _flip_tween.is_valid():
		_flip_tween.kill()
	_save_custom_margin()
	if _custom_margin_edit and _custom_margin_edit.has_focus():
		_custom_margin_edit.release_focus()
	visible = false


func _exit_tree() -> void:
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	if _flip_tween != null and _flip_tween.is_valid():
		_flip_tween.kill()


func _rebuild_entries(active_title: String, active_text: String) -> void:
	_entries.clear()
	var seen_texts := {}
	for raw_txt: String in JournalManager.read_letters:
		if raw_txt.is_empty() or seen_texts.has(raw_txt):
			continue
		seen_texts[raw_txt] = true
		_entries.append(Notes.metadata_for("", raw_txt))
	if not active_text.is_empty() and not seen_texts.has(active_text):
		var cur := Notes.metadata_for(active_title, active_text)
		cur["is_placeholder"] = (active_text == EMPTY_PLACEHOLDER_TEXT)
		_entries.append(cur)


func _render_current_entry(animate_flip: bool) -> void:
	if _entries.is_empty():
		return
	_current_idx = clampi(_current_idx, 0, _entries.size() - 1)
	var entry: Dictionary = _entries[_current_idx]
	_current_raw_text = str(entry.get("text", ""))
	var is_placeholder := bool(entry.get("is_placeholder", false))

	var collected_count := JournalManager.read_letters.size()
	_counter_label.text = "СОБРАНО: %d / %d" % [collected_count, Notes.NOTES.size()]
	_tier_label.text = str(entry.get("tier", "ЯРУС 12-C"))
	var ink := int(entry.get("ink", 0))
	var ink_names := ["чёрные чернила", "синяя паста", "машинопись", "красный карандаш"]
	_code_label.text = "ДОК. № %s   |   %s" % [str(entry.get("code", "—")), ink_names[posmod(ink, ink_names.size())]]
	_stamp_label.text = str(entry.get("stamp", "ЗАПИСКА")).to_upper()

	var catalog_idx := int(entry.get("index", -1))
	if is_placeholder:
		_page_tag_label.text = "СМЕНА НАЧАТА // БЛОКНОТ ПУСТ"
	elif catalog_idx >= 0:
		_page_tag_label.text = "ЛИСТ №%03d ИЗ %d // РЕЕСТР ЖИЛЬЦОВ" % [catalog_idx + 1, Notes.NOTES.size()]
	else:
		_page_tag_label.text = "ОСОБАЯ ВКЛЕЙКА // ДЕЛА МЕГАСТРУКТУРЫ"

	_title_label.text = str(entry.get("title", "Записка"))
	_body_label.text = _current_raw_text

	# Выбор почерка и цвета чернил самой записки
	match ink:
		1:
			_apply_font(_body_label, _font_b, 22, Color(0.10, 0.21, 0.42))
			_apply_font(_margin_primary_label, _font_a, 21, Color(0.56, 0.14, 0.12))
		2:
			_apply_font(_body_label, _font_serif, 18, Color(0.14, 0.13, 0.12))
			_apply_font(_margin_primary_label, _font_b, 22, Color(0.12, 0.26, 0.50))
		3:
			_apply_font(_body_label, _font_a, 21, Color(0.48, 0.12, 0.10))
			_apply_font(_margin_primary_label, _font_b, 22, Color(0.18, 0.17, 0.15))
		_:
			_apply_font(_body_label, _font_a, 21, Color(0.12, 0.11, 0.10))
			_apply_font(_margin_primary_label, _font_b, 22, Color(0.56, 0.14, 0.11))

	if is_placeholder:
		_margin_primary_label.text = "пока нет вклеенных листов"
		_margin_sub_label.text = "// ищите записки на столах"
	else:
		_margin_primary_label.text = "«" + str(entry.get("margin", "")) + "»"
		var sub := str(entry.get("margin_sub", ""))
		_margin_sub_label.text = ("// " + sub) if not sub.is_empty() else ""

	_refresh_margin_controls(is_placeholder)
	_refresh_index_list()

	_prev_btn.disabled = _entries.size() <= 1
	_next_btn.disabled = _entries.size() <= 1
	_cycle_mark_btn.disabled = is_placeholder
	_footer_status.text = ("Вклейка %d из %d" % [_current_idx + 1, _entries.size()]) if not is_placeholder else "Нет найденных записок"

	if animate_flip and _right_content != null:
		if _flip_tween != null and _flip_tween.is_valid():
			_flip_tween.kill()
		_right_content.modulate = Color(1.0, 0.96, 0.88, 0.45)
		_flip_tween = create_tween()
		_flip_tween.tween_property(_right_content, "modulate", Color.WHITE, 0.16)


func _refresh_margin_controls(is_placeholder: bool) -> void:
	var active_mark := "" if is_placeholder else JournalManager.get_margin_mark(_current_raw_text)
	var custom_note := "" if is_placeholder else JournalManager.get_margin_note(_current_raw_text)
	if active_mark.is_empty():
		_courier_stamp_panel.visible = false
	else:
		_courier_stamp_panel.visible = true
		_courier_stamp_label.text = active_mark.to_upper()
		var col := Color(0.13, 0.34, 0.20)
		if active_mark.begins_with("!"):
			col = Color(0.64, 0.14, 0.12)
		elif active_mark.begins_with("?"):
			col = Color(0.46, 0.34, 0.10)
		_courier_stamp_label.add_theme_color_override("font_color", col)
		var csb := _courier_stamp_panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		csb.border_color = col
		csb.bg_color = Color(col.r, col.g, col.b, 0.10)
		_courier_stamp_panel.add_theme_stylebox_override("panel", csb)

	for key in _mark_buttons.keys():
		var btn: Button = _mark_buttons[key]
		btn.disabled = is_placeholder
		_style_paper_button(btn, key == active_mark and not is_placeholder)

	_custom_margin_edit.editable = not is_placeholder
	if _custom_margin_edit.text != custom_note:
		_custom_margin_edit.text = custom_note


func _refresh_index_list() -> void:
	for child in _index_list.get_children():
		child.queue_free()
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var row_txt := str(e.get("text", ""))
		var title := str(e.get("title", "Записка"))
		var mark := JournalManager.get_margin_mark(row_txt)
		var mark_tag := ""
		if mark.begins_with("✓"):
			mark_tag = " [✓]"
		elif mark.begins_with("!"):
			mark_tag = " [!]"
		elif mark.begins_with("?"):
			mark_tag = " [?]"
		var note_tag := " *" if not JournalManager.get_margin_note(row_txt).is_empty() else ""
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		var is_active := (i == _current_idx)
		btn.text = "%02d. %s%s%s" % [i + 1, title, mark_tag, note_tag]
		if _font_a != null:
			btn.add_theme_font_override("font", _font_a)
		btn.add_theme_font_size_override("font_size", 16)
		btn.add_theme_color_override("font_color", Color(0.56, 0.13, 0.10) if is_active else Color(0.18, 0.16, 0.14))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.76, 0.66, 0.48, 0.34) if is_active else Color(0.0, 0.0, 0.0, 0.0)
		if is_active:
			sb.border_color = Color(0.62, 0.18, 0.14, 0.75)
			sb.border_width_left = 3
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		var hv := sb.duplicate() as StyleBoxFlat
		hv.bg_color = Color(0.76, 0.66, 0.48, 0.24)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", hv)
		btn.add_theme_stylebox_override("pressed", hv)
		var target_i := i
		btn.pressed.connect(func(): select_entry(target_i))
		_index_list.add_child(btn)


func select_entry(idx: int) -> void:
	if _entries.is_empty() or idx == _current_idx:
		return
	_save_custom_margin()
	_current_idx = clampi(idx, 0, _entries.size() - 1)
	AudioDirector.play_paper_rustle(true)
	_render_current_entry(true)


func prev_page() -> void:
	if _entries.size() <= 1:
		return
	_save_custom_margin()
	_current_idx = posmod(_current_idx - 1, _entries.size())
	AudioDirector.play_paper_rustle(true)
	_render_current_entry(true)


func next_page() -> void:
	if _entries.size() <= 1:
		return
	_save_custom_margin()
	_current_idx = posmod(_current_idx + 1, _entries.size())
	AudioDirector.play_paper_rustle(true)
	_render_current_entry(true)


func cycle_margin_mark() -> void:
	if _entries.is_empty() or bool(_entries[_current_idx].get("is_placeholder", false)):
		return
	JournalManager.cycle_margin_mark(_current_raw_text)
	AudioDirector.play_stamp_thud()
	_refresh_margin_controls(false)
	_refresh_index_list()


func toggle_index() -> void:
	if _mode == 1:
		return  # Index is hidden in map mode
	_show_index = not _show_index
	_left_page.visible = _show_index
	_toggle_index_btn.text = "[Tab] Скрыть оглавление" if _show_index else "[Tab] Показать оглавление"
	AudioDirector.play_paper_rustle(true)


func toggle_mode() -> void:
	_mode = 1 - _mode
	_apply_mode()
	AudioDirector.play_paper_rustle(true)


func _apply_mode() -> void:
	if _mode == 0:
		# Notes mode
		_left_page.visible = _show_index
		_right_page.visible = true
		_right_content.visible = true
		if _map_left_panel:
			_map_left_panel.visible = false
		if _map_canvas:
			_map_canvas.visible = false
		_mode_btn.text = "[M] Карта"
		_prev_btn.visible = true
		_next_btn.visible = true
		_cycle_mark_btn.visible = true
		_toggle_index_btn.visible = true
	else:
		# Map mode
		_left_page.visible = false
		_right_page.visible = false
		_right_content.visible = false
		if _map_left_panel:
			_map_left_panel.visible = true
		if _map_canvas:
			_map_canvas.visible = true
			_map_canvas.update_state()
		_mode_btn.text = "[M] Записки"
		_prev_btn.visible = false
		_next_btn.visible = false
		_cycle_mark_btn.visible = false
		_toggle_index_btn.visible = false
		_update_map_info()


func _on_select_margin_mark(mark_key: String) -> void:
	if _entries.is_empty() or bool(_entries[_current_idx].get("is_placeholder", false)):
		return
	JournalManager.set_margin_mark(_current_raw_text, mark_key)
	AudioDirector.play_stamp_thud()
	_refresh_margin_controls(false)
	_refresh_index_list()


func _on_custom_margin_submitted(_new_text: String) -> void:
	_save_custom_margin()
	if _custom_margin_edit.has_focus():
		_custom_margin_edit.release_focus()
	AudioDirector.play_paper_rustle(true)
	_refresh_index_list()


func _save_custom_margin() -> void:
	if _custom_margin_edit == null or _entries.is_empty():
		return
	if bool(_entries[_current_idx].get("is_placeholder", false)):
		return
	JournalManager.set_margin_note(_current_raw_text, _custom_margin_edit.text)


func _on_margin_edit_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_save_custom_margin()
			_custom_margin_edit.release_focus()
			_refresh_index_list()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- map helpers

func _update_map_info() -> void:
	if _map_canvas == null:
		return
	var pc := _map_canvas._player_cell
	_map_pos_label.text = "ПОЗ: (%d, %d, %d)" % [pc.x, pc.y, pc.z]
	var dist := JournalManager.get_visited_district(pc)
	if dist.is_empty():
		dist = "НЕИЗВЕДАНО"
	_map_district_label.text = "РАЙОН: " + dist
	_map_layer_label.text = "ПРОСМОТР ЯРУСА: %+d" % _map_canvas._view_y
	_map_visited_label.text = "РАЗВЕДАНО: %d ячеек" % JournalManager.visited_cells.size()
	# Update pin edit
	var pin := JournalManager.get_map_pin(pc)
	if _map_pin_edit and _map_pin_edit.text != pin:
		_map_pin_edit.text = pin


func _save_map_pin() -> void:
	if _map_pin_edit == null or _map_canvas == null:
		return
	JournalManager.set_map_pin(_map_canvas._player_cell, _map_pin_edit.text)


func _on_map_pin_submitted(_new_text: String) -> void:
	_save_map_pin()
	if _map_pin_edit.has_focus():
		_map_pin_edit.release_focus()
	AudioDirector.play_paper_rustle(true)
	if _map_canvas:
		_map_canvas.queue_redraw()


func _on_map_pin_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_save_map_pin()
			_map_pin_edit.release_focus()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_M:
				toggle_mode()
				get_viewport().set_input_as_handled()
			KEY_A, KEY_LEFT:
				if _mode == 0:
					prev_page()
				get_viewport().set_input_as_handled()
			KEY_D, KEY_RIGHT:
				if _mode == 0:
					next_page()
				get_viewport().set_input_as_handled()
			KEY_F:
				if _mode == 0:
					cycle_margin_mark()
				get_viewport().set_input_as_handled()
			KEY_TAB:
				if _mode == 0:
					toggle_index()
				get_viewport().set_input_as_handled()
			KEY_W:
				if _mode == 1 and _map_canvas:
					_map_canvas.shift_layer(1)
					_update_map_info()
				get_viewport().set_input_as_handled()
			KEY_S:
				if _mode == 1 and _map_canvas:
					_map_canvas.shift_layer(-1)
					_update_map_info()
				get_viewport().set_input_as_handled()
			KEY_C:
				if _mode == 1 and _map_canvas:
					_map_canvas.center_on_player()
					_update_map_info()
				get_viewport().set_input_as_handled()
			KEY_P:
				if _mode == 1 and _map_pin_edit:
					_map_pin_edit.grab_focus()
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				close_requested.emit()
				get_viewport().set_input_as_handled()
			KEY_R:
				close_requested.emit()
				get_viewport().set_input_as_handled()
