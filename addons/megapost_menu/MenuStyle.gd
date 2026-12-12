extends RefCounted
## Стиль меню = стиль стеклянного HUD: те же шрифты DejaVu (свободная лицензия
## Bitstream Vera / public domain — addons/megapost_hud/fonts/LICENSE.txt), та же
## палитра и тонкие линии. Все иконки рисуются в коде из пиксельных строк —
## внешних ассетов нет. Код аддона: MIT (см. LICENSE.txt).

const MONO = preload("res://addons/megapost_hud/fonts/DejaVuSansMono-HUD.ttf")
const PROSE = preload("res://addons/megapost_hud/fonts/DejaVuSansCondensed-HUD.ttf")
const BOLD = preload("res://addons/megapost_hud/fonts/DejaVuSansCondensed-BoldHUD.ttf")
const GLASS = preload("res://addons/megapost_hud/GlassPlate.gdshader")

const TEXT := Color("#e0ebf1")
const MUTED := Color("#becdd7")
const CYAN := Color("#b0cee2")
const CAUTION := Color("#d4b494")
const RED := Color("#eda298")
const RAIL := Color(0.58, 0.68, 0.75, 0.38)
const RAIL_SOLID := Color(0.58, 0.68, 0.75)
const PANEL := Color(0.040, 0.062, 0.083, 0.43)
const VEIL := Color(0.028, 0.044, 0.063)
const OUTLINE := Color(0.025, 0.045, 0.065, 0.65)
## Логический размер, как у HUD: от него считается масштаб интерфейса.
const LOGICAL := Vector2(1440.0, 810.0)

const KEY_NAMES := {
	KEY_SPACE: "Пробел", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt",
	KEY_ESCAPE: "Esc", KEY_TAB: "Tab", KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter",
	KEY_BACKSPACE: "Backspace", KEY_DELETE: "Del", KEY_INSERT: "Ins",
	KEY_UP: "Вверх", KEY_DOWN: "Вниз", KEY_LEFT: "Влево", KEY_RIGHT: "Вправо",
	KEY_HOME: "Home", KEY_END: "End", KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn",
	KEY_CAPSLOCK: "Caps Lock", KEY_NUMLOCK: "Num Lock", KEY_MENU: "Menu",
	KEY_META: "Super", KEY_PLUS: "+", KEY_MINUS: "-", KEY_EQUAL: "=", KEY_SLASH: "/",
	KEY_BACKSLASH: "\\", KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'", KEY_COMMA: ",",
	KEY_PERIOD: ".", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_QUOTELEFT: "`",
}

const ARROW_DOWN := ["########", ".######.", "..####..", "...##..."]
const ARROW_UP := ["...##...", "..####..", ".######.", "########"]
const ARROW_LEFT := ["#...", "##..", "###.", "####", "###.", "##..", "#..."]
const ARROW_RIGHT := ["...#", "..##", ".###", "####", ".###", "..##", "...#"]


## Человекочитаемое имя клавиши (для подписи физического кода клавиши).
static func key_label(code: int) -> String:
	if code <= 0:
		return "—"
	if KEY_NAMES.has(code):
		return KEY_NAMES[code]
	if code >= KEY_F1 and code <= KEY_F35:
		return "F%d" % (code - KEY_F1 + 1)
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return "Num %d" % (code - KEY_KP_0)
	var text := ""
	if DisplayServer.get_name() != "headless":
		var mapped := DisplayServer.keyboard_get_keycode_from_physical(code)
		text = OS.get_keycode_string(mapped) if mapped > 0 else ""
	if text.is_empty() or text.begins_with("("):
		text = OS.get_keycode_string(code)
	return text if not text.is_empty() else "0x%X" % code


## Масштаб интерфейса: как у HUD — от логических 1440×810, с настройкой масштаба.
static func scale_factor(screen: Vector2, ui_scale: float = 1.0) -> float:
	if screen.x <= 0.0 or screen.y <= 0.0:
		return 1.0
	var factor := minf(screen.x / LOGICAL.x, screen.y / LOGICAL.y)
	return clampf(factor * ui_scale, 0.56, 1.55)


# ---------- Виджеты ----------

static func label(text: String, pixels: int = 15, color: Color = TEXT, font: Font = PROSE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", pixels)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func mono(text: String, pixels: int = 12, color: Color = MUTED) -> Label:
	return label(text, pixels, color, MONO)


static func heading(text: String, pixels: int = 20) -> Label:
	return label(text, pixels, TEXT, BOLD)


## Клавиша-кейкап: [E], [Пробел] — рамка RAIL, текст CYAN, моноширинный.
static func keycap(text: String) -> Label:
	var l := mono(text, 12, CYAN)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.08, 0.10, 0.60)
	box.set_border_width_all(1)
	box.border_color = RAIL
	box.set_corner_radius_all(2)
	box.content_margin_left = 6.0
	box.content_margin_right = 6.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 1.0
	l.add_theme_stylebox_override("normal", box)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func hairline(color: Color = Color(RAIL, 0.45)) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func spacer(horizontal: bool = true) -> Control:
	var s := Control.new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL if horizontal else Control.SIZE_SHRINK_CENTER
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER if horizontal else Control.SIZE_EXPAND_FILL
	return s


## Кнопка в стиле консоли: левая рейка 2 px, текст в верхнем регистре.
static func button(text: String, pixels: int = 15, width: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.add_theme_font_size_override("font_size", pixels)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if width > 0.0:
		b.custom_minimum_size.x = width
	return b


## Плотная пластина-рамка (диалоги): вуаль цвета стекла, рамка 1 px.
static func frame_box(alpha: float = 0.90, padding: Vector2 = Vector2(16.0, 14.0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(VEIL, alpha)
	box.set_border_width_all(1)
	box.border_color = Color(RAIL_SOLID, 0.55)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box


## Мягкая пластина без рамки (внутренние блоки страницы).
static func soft_box(color: Color = Color(PANEL, 1.0), padding: Vector2 = Vector2(12.0, 10.0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box


# ---------- Иконки (пиксельные) ----------

static func _icon(rows: Array, a: Color, b: Color = Color(0, 0, 0, 0)) -> ImageTexture:
	var h := rows.size()
	var w := (rows[0] as String).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var row := rows[y] as String
		for x in w:
			match row[x]:
				"#":
					img.set_pixel(x, y, a)
				"o":
					img.set_pixel(x, y, b)
	return ImageTexture.create_from_image(img)


static func _bar(width: int, height: int) -> Array:
	var rows: Array = []
	for _i in height:
		rows.append("#".repeat(width))
	return rows


## Квадрат с рамкой '#' и (опционально) внутренней заливкой 'o'.
static func _box(size: int, filled: bool, inset: int = 2) -> Array:
	var rows: Array = []
	for y in size:
		var row := ""
		for x in size:
			var border := x == 0 or y == 0 or x == size - 1 or y == size - 1
			var inner := filled and x >= inset and y >= inset and x < size - inset and y < size - inset
			row += "#" if border else ("o" if inner else ".")
		rows.append(row)
	return rows


# ---------- Тема ----------

## Единая Theme для стандартных виджетов: кнопки, списки, ползунки, флажки.
static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = PROSE
	t.default_font_size = 15

	# Label
	t.set_font("font", "Label", PROSE)
	t.set_font_size("font_size", "Label", 15)
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", OUTLINE)
	t.set_constant("outline_size", "Label", 2)

	# Button — его же наследуют OptionButton и CheckBox
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(VEIL, 0.45)
	normal.border_width_left = 2
	normal.border_color = Color(CYAN, 0.42)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.07, 0.105, 0.14, 0.62)
	hover.border_color = CYAN
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.10, 0.145, 0.185, 0.72)
	pressed.border_color = TEXT
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.set_border_width_all(1)
	focus.border_color = Color(CYAN, 0.55)
	focus.content_margin_left = 12.0
	focus.content_margin_right = 10.0
	focus.content_margin_top = 6.0
	focus.content_margin_bottom = 6.0
	var disabled := StyleBoxFlat.new()
	disabled.bg_color = Color(0, 0, 0, 0)
	disabled.border_width_left = 2
	disabled.border_color = Color(RAIL_SOLID, 0.25)
	disabled.content_margin_left = 12.0
	disabled.content_margin_right = 10.0
	disabled.content_margin_top = 6.0
	disabled.content_margin_bottom = 6.0
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_font("font", "Button", PROSE)
	t.set_font_size("font_size", "Button", 15)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", CYAN)
	t.set_color("font_hover_pressed_color", "Button", CYAN)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.45))
	t.set_color("font_outline_color", "Button", OUTLINE)
	t.set_constant("outline_size", "Button", 2)
	t.set_constant("h_separation", "Button", 8)

	# OptionButton
	t.set_icon("arrow", "OptionButton", _icon(ARROW_DOWN, MUTED))
	t.set_constant("arrow_margin", "OptionButton", 10)
	t.set_color("modulate_arrow", "OptionButton", Color.WHITE)

	# CheckBox
	t.set_icon("checked", "CheckBox", _icon(_box(14, true), RAIL_SOLID, CYAN))
	t.set_icon("unchecked", "CheckBox", _icon(_box(14, false), RAIL_SOLID))
	t.set_icon("checked_disabled", "CheckBox", _icon(_box(14, true), Color(RAIL_SOLID, 0.4), Color(CYAN, 0.4)))
	t.set_icon("unchecked_disabled", "CheckBox", _icon(_box(14, false), Color(RAIL_SOLID, 0.4)))
	t.set_constant("h_separation", "CheckBox", 8)

	# HSlider: тонкий трек 4 px, заполнение CYAN, захваты — вертикальные чёрточки
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.43, 0.53, 0.60, 0.30)
	track.content_margin_top = 7.0
	track.content_margin_bottom = 7.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = CYAN
	fill.content_margin_top = 7.0
	fill.content_margin_bottom = 7.0
	var fill_hover: StyleBoxFlat = fill.duplicate()
	fill_hover.bg_color = Color.WHITE
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hover)
	t.set_icon("grabber", "HSlider", _icon(_bar(3, 16), CYAN))
	t.set_icon("grabber_highlight", "HSlider", _icon(_bar(3, 16), Color.WHITE))
	t.set_icon("grabber_disabled", "HSlider", _icon(_bar(3, 16), Color(MUTED, 0.4)))

	# PopupMenu — выпадающие списки OptionButton
	var menu := StyleBoxFlat.new()
	menu.bg_color = Color(0.022, 0.036, 0.05, 0.97)
	menu.set_border_width_all(1)
	menu.border_color = Color(RAIL_SOLID, 0.7)
	menu.set_content_margin_all(4.0)
	var menu_hover := StyleBoxFlat.new()
	menu_hover.bg_color = Color(CYAN, 0.16)
	menu_hover.content_margin_left = 4.0
	menu_hover.content_margin_right = 4.0
	menu_hover.content_margin_top = 2.0
	menu_hover.content_margin_bottom = 2.0
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_stylebox("hover", "PopupMenu", menu_hover)
	t.set_font("font", "PopupMenu", PROSE)
	t.set_font_size("font_size", "PopupMenu", 15)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color(MUTED, 0.5))
	t.set_constant("v_separation", "PopupMenu", 5)
	t.set_constant("h_separation", "PopupMenu", 10)
	t.set_icon("radio_checked", "PopupMenu", _icon(_box(9, true, 3), RAIL_SOLID, CYAN))
	t.set_icon("radio_unchecked", "PopupMenu", _icon(_box(9, false, 3), RAIL_SOLID))
	t.set_icon("checked", "PopupMenu", _icon(_box(14, true), RAIL_SOLID, CYAN))
	t.set_icon("unchecked", "PopupMenu", _icon(_box(14, false), RAIL_SOLID))

	# ScrollBar
	var sb_track := StyleBoxFlat.new()
	sb_track.bg_color = Color(0.03, 0.05, 0.07, 0.5)
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color(RAIL_SOLID, 0.7)
	var sb_grab_hi: StyleBoxFlat = sb_grab.duplicate()
	sb_grab_hi.bg_color = CYAN
	for kind in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", kind, sb_track)
		t.set_stylebox("scroll_focus", kind, StyleBoxEmpty.new())
		t.set_stylebox("grabber", kind, sb_grab)
		t.set_stylebox("grabber_highlight", kind, sb_grab_hi)
		t.set_stylebox("grabber_pressed", kind, sb_grab_hi)
	t.set_icon("increment", "VScrollBar", _icon(ARROW_DOWN, MUTED))
	t.set_icon("decrement", "VScrollBar", _icon(ARROW_UP, MUTED))
	t.set_icon("increment_highlight", "VScrollBar", _icon(ARROW_DOWN, TEXT))
	t.set_icon("decrement_highlight", "VScrollBar", _icon(ARROW_UP, TEXT))
	t.set_icon("increment", "HScrollBar", _icon(ARROW_RIGHT, MUTED))
	t.set_icon("decrement", "HScrollBar", _icon(ARROW_LEFT, MUTED))

	# Контейнеры
	t.set_stylebox("panel", "PanelContainer", frame_box(0.6, Vector2(10.0, 8.0)))
	t.set_stylebox("panel", "Panel", frame_box(0.6, Vector2(10.0, 8.0)))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	# RichTextLabel (лицензии)
	t.set_font("normal_font", "RichTextLabel", MONO)
	t.set_font_size("normal_font_size", "RichTextLabel", 13)
	t.set_font("bold_font", "RichTextLabel", BOLD)
	t.set_font_size("bold_font_size", "RichTextLabel", 14)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_color("font_selected_color", "RichTextLabel", Color(0.02, 0.035, 0.05))
	t.set_color("selection_color", "RichTextLabel", Color(CYAN, 0.55))
	var rtl := StyleBoxEmpty.new()
	rtl.content_margin_left = 2.0
	rtl.content_margin_right = 6.0
	rtl.content_margin_top = 2.0
	rtl.content_margin_bottom = 2.0
	t.set_stylebox("normal", "RichTextLabel", rtl)
	t.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())

	# Подсказки
	t.set_stylebox("panel", "TooltipPanel", menu)
	t.set_font("font", "TooltipLabel", MONO)
	t.set_font_size("font_size", "TooltipLabel", 12)
	t.set_color("font_color", "TooltipLabel", TEXT)
	return t
