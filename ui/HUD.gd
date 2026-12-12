extends CanvasLayer

const _Grid := preload("res://world/gen/WorldGrid.gd")
const _NotebookModal := preload("res://ui/NotebookModal.gd")

@onready var deliveries_label: Label = $RootControl/TopBar/DeliveriesLabel
@onready var district_label: Label = $RootControl/TopBar/DistrictLabel
@onready var objective_label: Label = $RootControl/TopBar/ObjectiveLabel
@onready var class_label: Label = $RootControl/OrderPanel/VBox/ClassLabel
@onready var address_label: Label = $RootControl/OrderPanel/VBox/AddressLabel
@onready var hint_label: Label = $RootControl/OrderPanel/VBox/HintLabel
@onready var prompt_label: Label = $RootControl/PromptLabel
@onready var status_banner: Label = $RootControl/StatusBanner
@onready var dialogue_modal: PanelContainer = $RootControl/DialogueModal
@onready var dialogue_speaker: Label = $RootControl/DialogueModal/Margin/VBox/SpeakerLabel
@onready var dialogue_body: Label = $RootControl/DialogueModal/Margin/VBox/DialogueBody
@onready var dialogue_choices: Label = $RootControl/DialogueModal/Margin/VBox/ChoicesLabel
@onready var notebook_modal: _NotebookModal = $RootControl/NotebookModal
@onready var crosshair_label: Label = $RootControl/Crosshair
@onready var loading_panel: PanelContainer = $RootControl/LoadingPanel
@onready var startup_cover: ColorRect = $RootControl/StartupCover
@onready var loading_label: Label = $RootControl/LoadingPanel/VBox/LoadingLabel
@onready var loading_progress: ProgressBar = $RootControl/LoadingPanel/VBox/LoadingProgress
@onready var chip_route_line: Control = $RootControl/ChipRouteLine
@onready var chip_route: Label = $RootControl/ChipPanel/VBox/ChipRoute
@onready var chip_deadline: Label = $RootControl/ChipPanel/VBox/ChipDeadline
@onready var chip_rating: Label = $RootControl/ChipPanel/VBox/ChipRating
@onready var chip_anomaly: Label = $RootControl/ChipPanel/VBox/ChipAnomaly
@onready var chip_anomaly_bar: ProgressBar = $RootControl/ChipPanel/VBox/ChipAnomalyBar
@onready var chip_header: Label = $RootControl/ChipPanel/VBox/ChipHeader
@onready var chip_panel: PanelContainer = $RootControl/ChipPanel
@onready var chip_message: Label = $RootControl/ChipMessage

var player_ref: Node = null
## Диегетический чип: срок, рейтинг, аномалия, режим маршрута.
var chip: ChipState = null
var banner_timer: float = 0.0
## Цель маршрута в мире (паллета приёма), к которой чип тянет линию.
var chip_target_world: Vector3 = Vector3.ZERO
var chip_has_target: bool = false
## Официальный маршрут: сколько секунд он длится по программе (для панели).
const CHIP_OFFICIAL_SECONDS: float = 24.0 * 60.0
const CHIP_ILLEGAL_SECONDS: float = 14.0 * 60.0
var chip_panel_offset: Vector2 = Vector2.ZERO
var chip_message_timer: float = 0.0
## Стеклянный HUD из аддона. Прежний текстовый слой остаётся логикой и мостом данных.
var glass: Node = null
var _glass_target_cell: Vector3i = Vector3i.ZERO
var _restore_mouse_capture: bool = false

func _ready() -> void:
	add_to_group("ui_hud")
	dialogue_modal.visible = false
	# Стеклянный HUD рисует свой прицел — свой отключаем, иначе в центре две точки.
	if crosshair_label:
		crosshair_label.visible = false
	if notebook_modal:
		notebook_modal.visible = false
		notebook_modal.close_requested.connect(_on_notebook_close_requested)

	GameManager.parcel_delivered.connect(_on_parcel_delivered)
	GameManager.parcel_assigned.connect(_on_parcel_assigned)
	GameManager.parcel_cleared.connect(_on_parcel_cleared)
	GameManager.status_message.connect(_on_status_message)
	GameManager.dialogue_started.connect(_on_dialogue_started)
	GameManager.dialogue_closed.connect(_on_dialogue_closed)
	GameManager.story_phase_changed.connect(_on_story_phase_changed)
	chip = ChipState.new()
	chip.changed.connect(_refresh_chip)
	chip.chip_event.connect(_on_chip_event)

	# Стеклянный HUD — единственный видимый: всё состояние игры идёт в него.
	glass = null
	var scene_root: Node = get_tree().current_scene
	if scene_root != null:
		glass = scene_root.get_node_or_null("CourierHUD")
	if glass == null:
		glass = get_parent().get_node_or_null("CourierHUD")
	if glass != null:
		glass.call("set_chip", "НА ЛИНИИ", 0.0)
		glass.call("set_cargo", 0, -1.0, -1.0, false)
		_hide_duplicate_panels()

	if chip_route_line:
		chip_route_line.set("state", chip)
	_refresh_chip()

	_on_parcel_delivered(null, Vector3i.ZERO)
	_on_parcel_cleared()
	loading_panel.visible = true
	# Сцена собрана: применить настройки, которым нужны узлы, и запустить вступление.
	GameManager.begin_session()

func _process(delta: float) -> void:
	_update_loading_state()
	var modal := GameManager.is_modal_open()
	# Прицел и подсказку действия рисует стеклянный HUD; свои только гасим.
	if crosshair_label:
		crosshair_label.visible = false
	if prompt_label:
		prompt_label.visible = false
	if player_ref == null:
		player_ref = get_tree().get_first_node_in_group("player_courier")
	elif player_ref.has_method("get_interaction_prompt"):
		_update_district_label()

	if chip != null:
		chip.tick(delta)
		_update_chip_target()
		_apply_chip_faults(delta)
		_push_to_glass()

	if banner_timer > 0.0:
		banner_timer -= delta
		if banner_timer <= 0.0:
			status_banner.text = ""

## Стеклянный HUD показывает те же данные — свои текстовые панели убираем,
## но оставляем всё остальное: дневник, диалоги, загрузку, баннер статуса.
func _hide_duplicate_panels() -> void:
	for n in ["TopBar", "OrderPanel", "ControlsHint", "ChipPanel", "ChipMessage", "ChipRouteLine"]:
		var node := get_node_or_null("RootControl/" + n)
		if node is CanvasItem:
			(node as CanvasItem).visible = false


func _update_loading_state() -> void:
	var streamer := get_tree().get_first_node_in_group("world_streamer")
	if streamer == null or not streamer.has_method("loading_snapshot"):
		startup_cover.hide()
		return
	startup_cover.visible = not streamer.stream_ready
	var snapshot: Dictionary = streamer.loading_snapshot()
	var complete := bool(snapshot.get("complete", false))
	loading_panel.visible = not complete
	loading_progress.value = float(snapshot.get("progress", 0.0)) * 100.0
	loading_label.text = "МИР · %s · %d осталось · %d%%" % [String(snapshot.get("phase", "ЗАГРУЗКА")), int(snapshot.get("pending", 0)), int(loading_progress.value)]

func _on_dialogue_started(speaker: String, lines: Array[String], choices: Array[String]) -> void:
	if speaker.begins_with("ЗАПИСКА // "):
		dialogue_modal.visible = false
		var note_title := speaker.trim_prefix("ЗАПИСКА // ")
		var note_text := "\n\n".join(lines)
		_remember_cursor_and_show()
		if notebook_modal:
			notebook_modal.open_note(note_title, note_text, false)
		AudioDirector.play_paper_rustle(false)
		return
	if notebook_modal and notebook_modal.visible:
		notebook_modal.close_modal()
		_restore_cursor_if_needed()
	dialogue_modal.visible = true
	dialogue_speaker.text = "▌ " + speaker
	dialogue_body.text = "\n\n".join(lines)
	dialogue_choices.text = "   ".join(choices) if not choices.is_empty() else "[E / Пробел] Продолжить"
	AudioDirector.play_voice_line(speaker, " ".join(lines))

func _on_dialogue_closed() -> void:
	dialogue_modal.visible = false
	if notebook_modal and notebook_modal.visible:
		notebook_modal.close_modal()
		_restore_cursor_if_needed()
		AudioDirector.play_paper_rustle(true)

func toggle_personal_notebook() -> void:
	if GameManager.is_dialogue_open:
		return
	if GameManager.is_notebook_open:
		close_personal_notebook()
	else:
		open_personal_notebook()

func open_personal_notebook() -> void:
	if GameManager.is_dialogue_open or GameManager.is_notebook_open:
		return
	GameManager.is_notebook_open = true
	_remember_cursor_and_show()
	if notebook_modal:
		notebook_modal.open_personal_archive()
	AudioDirector.play_paper_rustle(false)

func close_personal_notebook() -> void:
	if not GameManager.is_notebook_open and (notebook_modal == null or not notebook_modal.visible):
		return
	GameManager.is_notebook_open = false
	if notebook_modal:
		notebook_modal.close_modal()
	_restore_cursor_if_needed()
	AudioDirector.play_paper_rustle(true)

func _on_notebook_close_requested() -> void:
	if GameManager.is_dialogue_open:
		GameManager.close_dialogue()
	else:
		close_personal_notebook()

func _remember_cursor_and_show() -> void:
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_restore_mouse_capture = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _restore_cursor_if_needed() -> void:
	if _restore_mouse_capture:
		_restore_mouse_capture = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _on_story_phase_changed(_phase: int, obj_text: String) -> void:
	objective_label.text = obj_text

## Чип наводит линию на цель из GameManager и проектирует её через камеру курьера.
func _update_chip_target() -> void:
	if chip == null or chip_route_line == null:
		return
	var parcel: ParcelData = GameManager.active_parcel
	if parcel == null:
		chip_has_target = false
		chip_route_line.set("has_target", false)
		chip_route_line.set("camera", null)
		return
	var camera: Camera3D = null
	if player_ref != null and player_ref.get("camera") is Camera3D:
		camera = player_ref.get("camera")
	if camera == null:
		chip_has_target = false
		chip_route_line.set("has_target", false)
		return
	chip_target_world = _Grid.node_pos(parcel.target_cell)
	chip_has_target = true
	chip_route_line.set("camera", camera)
	chip_route_line.set("target_world", chip_target_world)
	chip_route_line.set("has_target", true)

	# Официальный путь идёт по программе: срезы (паркур вне маршрута) чип помечает сам.
	var illegal: bool = _chip_reads_illegal(parcel)
	chip.set_route_mode(&"illegal" if illegal else &"official")


## Курьер ушёл с официального маршрута (паркур-состояния выше нормы) — это срез.
func _chip_reads_illegal(parcel: ParcelData) -> bool:
	if player_ref == null:
		return false
	var motor = player_ref.get("parkour")
	if motor == null:
		return false
	var state_name: int = int(motor.state)
	# WALLRUN / WALLCLIMB / LEDGE_HANG / LEDGE_PULLUP — вне программы.
	for s in [4, 5, 6, 7]:
		if state_name == s:
			return true
	return false


## Чип как диегетический интерфейс: при высоком надзоре приказ начинает сбоить.
## Это не «эффект», а сигнал: программа теряет над курьером контроль.
func _apply_chip_faults(delta: float) -> void:
	if chip == null:
		return
	if chip_message_timer > 0.0:
		chip_message_timer = maxf(0.0, chip_message_timer - delta)
		if chip_message_timer <= 0.0:
			chip_message.text = ""
	var inst: float = chip.integrity()
	# Амплитуда дрожания растёт вместе с аномалией: от нуля в норме до 3.5 px при охоте.
	var amp: float = (1.0 - inst) * 3.5
	var base_y: float = 1080.0 - 196.0
	if amp > 0.05:
		var t: float = Time.get_ticks_msec() * 0.001
		chip_panel_offset = Vector2(sin(t * 23.0), cos(t * 31.0)) * amp
		chip_panel.position = Vector2(28.0 + chip_panel_offset.x, base_y + chip_panel_offset.y)
	else:
		chip_panel_offset = Vector2.ZERO
		chip_panel.position = Vector2(28.0, base_y)
	# Потерянные строки: при надзоре часть приказа пропадает на миг.
	if chip.tier >= 3 and randf() < 0.04:
		chip_route.text = ""
	elif chip.route_text() != chip_route.text:
		chip_route.text = chip.route_text()
	chip_route_line.set("fault_amp", (1.0 - inst) * 5.0)


## Передача состояния в стеклянный HUD: дистанция, срок, аномалия, подсказка действия.
func _push_to_glass() -> void:
	if glass == null or chip == null:
		return
	var dist: float = -1.0
	var secs: int = -1
	if player_ref != null and chip.has_order and GameManager.active_parcel != null:
		dist = player_ref.global_position.distance_to(chip_target_world)
		secs = int(chip.time_left)
	glass.call("update_navigation", dist, secs)
	# Процент аномалии уходит только когда она есть: при -1 панель процентов скрыта.
	var dev: float = chip.anomaly * 100.0 if chip.anomaly > 0.001 else -1.0
	glass.call("set_chip", chip.route_text().replace("МАРШРУТ · ", ""), dev)
	# Скорость и высота — только когда включён Show Motion.
	if player_ref != null:
		var v: Vector3 = player_ref.velocity
		glass.call("set_motion", Vector2(v.x, v.z).length(), player_ref.global_position.y)
	# Подсказка действия: интерактивный объект в фокусе.
	var hint := ""
	if player_ref.has_method("get_interaction_prompt"):
		hint = String(player_ref.call("get_interaction_prompt"))
	if hint.is_empty():
		glass.call("set_interaction_hint")
	else:
		glass.call("set_interaction_hint", "E", hint)


func _on_chip_event(text: String, kind: StringName) -> void:
	chip_message.text = "ПРИКАЗ ЧИПА · " + text
	chip_message_timer = 5.0
	# Предупреждение надзора — краснее, обычное сообщение — синий контур.
	chip_message.modulate = Color(1.0, 0.62, 0.5) if kind == &"tier" else Color(1.0, 1.0, 1.0)
	if kind == &"tier" and chip.tier >= 2:
		AudioDirector.play_tone_burst(55.0 + 12.0 * float(chip.tier), 0.25)


func _refresh_chip() -> void:
	if chip == null:
		return
	chip_route.text = chip.route_text()
	chip_deadline.text = chip.time_text()
	chip_rating.text = "РЕЙТИНГ %s   ДОСТАВЛЕНО %d" % [chip.rating_text(), chip.deliveries]
	chip_anomaly.text = "АНОМАЛИЯ · %s" % chip.anomaly_text()
	chip_anomaly_bar.value = chip.anomaly * 100.0
	# Чип ломается: чем выше аномалия, тем тусклее и «грязнее» текст.
	var integrity: float = chip.integrity()
	chip_header.text = "ЧИП · СЛУЖЕБНЫЙ КОНТУР" if integrity > 0.6 else "ЧИП · КОНТУР НЕ СТАБИЛЕН"
	chip_header.modulate.a = lerpf(0.45, 1.0, integrity)
	# Срок краснеет, когда программа давит.
	var urgency: float = 0.0
	if chip.has_order and chip.deadline_total > 0.0:
		urgency = clampf(1.0 - chip.time_left / chip.deadline_total, 0.0, 1.0)
	# Цвета через modulate, а не theme_override: override выделяет новый RID на каждый
	# вызов, а чип обновляется дважды в секунду — это утечка и спам в лог.
	chip_deadline.modulate = Color(1.0, 1.0, 1.0).lerp(Color(1.0, 0.42, 0.34), urgency)
	# Аномалия выше «проверки» — предупреждение надзирателей вместо спокойного текста.
	chip_anomaly.modulate = Color(1.0, 1.0, 1.0).lerp(
		Color(1.0, 0.45, 0.34), clampf(float(chip.tier) / 4.0, 0.0, 1.0))


func _on_parcel_delivered(_parcel: ParcelData, _cell: Vector3i) -> void:
	deliveries_label.text = "ДОСТАВЛЕНО: %d" % GameManager.deliveries_total
	if chip != null:
		# Доставка в срок и по программе поднимает рейтинг; срез — не поднимает.
		chip.on_delivered(chip.time_left > 0.0 or not chip.has_order, chip.route_mode == &"illegal")
	if glass != null:
		glass.call("clear_delivery", "Доставлено · ожидание следующего заказа")
		glass.call("set_cargo", 0, -1.0, -1.0, false)

func _on_parcel_assigned(parcel: ParcelData) -> void:
	class_label.text = "ПОСЫЛКА " + parcel.id
	class_label.modulate = ParcelData.CARDBOARD.lightened(0.3)
	address_label.text = "АДРЕС: " + parcel.target_address
	hint_label.text = "Оставьте посылку на паллете приёмной ячейки [ЛКМ / G]"
	if glass != null:
		_glass_target_cell = parcel.target_cell
		glass.call("set_delivery", parcel.id, parcel.target_address,
			"Доставьте посылку на паллету приёма", -1.0, int(CHIP_OFFICIAL_SECONDS))
		glass.call("set_cargo", 1, 100.0, 1.2, false)
	if chip != null:
		# Каждый заказ — приказ программы: срок стартует с выдачи.
		chip.order_started(CHIP_OFFICIAL_SECONDS)

func _on_parcel_cleared() -> void:
	class_label.text = "РУКИ СВОБОДНЫ"
	class_label.modulate = Color(0.75, 0.78, 0.82)
	address_label.text = "Можно нести посылку или поднимать предметы [%s]" % GameSettings.binding_label("interact")
	hint_label.text = "Ожидание следующего отправления"

func _on_status_message(msg: String) -> void:
	status_banner.modulate = Color(0.95, 0.92, 0.75)
	status_banner.text = msg
	banner_timer = 5.0

## Район и адрес ячейки, где стоит курьер.
func _update_district_label() -> void:
	var streamer := get_tree().get_first_node_in_group("world_streamer")
	if streamer == null or not streamer.has_method("cell_for_position"):
		return
	var cell: Vector3i = streamer.cell_for_position((player_ref as Node3D).global_position)
	district_label.text = "%s — %s" % [_Grid.district(cell), _Grid.address(cell)]
