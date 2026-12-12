extends HBoxContainer
## Строка привязки клавиши: слева действие и подсказка, справа кейкап-кнопка текущей клавиши.
## Клик → «НАЖМИТЕ КЛАВИШУ…», следующая клавиша привязывается; Esc — отмена.

signal listening_started(row: Node)
signal listening_ended(row: Node)

const Style = preload("res://addons/megapost_menu/MenuStyle.gd")

var action := ""
var listening := false
var _key_button: Button


func _init(action_name: String) -> void:
	action = action_name
	add_theme_constant_override("separation", 10)


func _ready() -> void:
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	text.add_child(Style.label(GameSettings.ACTION_LABELS.get(action, action), 14))
	text.add_child(Style.mono("по умолчанию: %s" % GameSettings.default_binding_label(action), 11, Color(Style.MUTED, 0.8)))
	add_child(text)
	_key_button = Style.button("", 13, 150.0)
	_key_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_button.tooltip_text = "Нажмите, чтобы переназначить"
	_key_button.pressed.connect(_start_listening)
	add_child(_key_button)
	GameSettings.bindings_changed.connect(refresh)
	refresh()


func _start_listening() -> void:
	if listening:
		return
	listening = true
	_key_button.text = "НАЖМИТЕ КЛАВИШУ…"
	_key_button.add_theme_color_override("font_color", Style.CAUTION)
	listening_started.emit(self)


## Получить клавишу из события. Возвращает true, если событие обработано строкой.
func capture(event: InputEvent) -> bool:
	if not listening:
		return false
	if event is InputEventKey and event.pressed:
		var key := (event as InputEventKey).physical_keycode
		_stop_listening()
		if key != KEY_ESCAPE:
			GameSettings.rebind(action, key)
		refresh()
		return true
	return false


func cancel() -> void:
	if listening:
		_stop_listening()
		refresh()


func refresh() -> void:
	if _key_button == null:
		return
	_key_button.text = GameSettings.binding_label(action).to_upper()


func _stop_listening() -> void:
	listening = false
	_key_button.remove_theme_color_override("font_color")
	listening_ended.emit(self)
