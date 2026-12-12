extends Node

signal parcel_assigned(parcel: ParcelData)
signal parcel_cleared()
## Посылка принята в своей ячейке.
signal parcel_delivered(parcel: ParcelData, cell: Vector3i)
## Новая цель маршрута (компас, путевой лист).
signal target_changed(cell: Vector3i, address: String)
signal status_message(msg: String)
signal dialogue_started(speaker: String, lines: Array[String], choices: Array[String])
signal dialogue_closed()
signal story_phase_changed(new_phase: int, objective_text: String)

enum StoryPhase {
	ACT1_INTRO_DISPATCH,       # Поговорить со старшим смены Корнелием в окне местной станции
	ACT1_LOCAL_DELIVERY_1,     # Отнести 1-ю местную посылку в Жилой Отсек #14 (открыть дверь [E], войти и бросить посылку [ЛКМ/G] в зону приёма)
	ACT1_RETURN_FOR_2,         # Вернуться к окну местной станции за 2-й посылкой
	ACT1_LOCAL_DELIVERY_2,     # Отнести 2-ю местную посылку в Сортировочную Камеру #22
	ACT2_TAKE_ELEVATOR_DOWN,   # Вызов в Бюро Маршрутов: встать на Грузовой Лифт и спуститься на 45м вниз в Зал Очередей
	ACT2_QUEUE_HALL_INSPECTOR, # Пройти сквозь Огромный Зал Очередей к Окну Назначений #14 и получить Посылку Дальнего Следования
	ACT3_DEEP_MEGASTRUCTURE    # Выйти через гермоворота EXIT - DEEP ZONE 9 в бесконечную 3D-мегаструктуру
}

const _Grid := preload("res://world/gen/WorldGrid.gd")

const RARE_SHORT_NOTES: Array[String] = [
	"«Не беги по мостам. Здесь расстояния меряют не метрами, а тем, сколько поколений строили опору под тобой.»",
	"«Я специально спустился на лифте на три яруса ниже маршрута. Там горел свет, работал конвейер, но не было ни одного следа пыли.»",
	"«Говорят, у колонн нет фундамента. Если бросить гайку за перила, она не стукнется о дно никогда.»",
	"«Из Зала Очередей №14 всех отправляют в Девятую Зону. Обратных лифтов в шахте не предусмотрено проектом.»",
	"«Не тряси жёлтые коробки. Вчера внутри одной что-то тихо вздохнуло и перестало стучать.»",
	"«Квитанция №004: Адресат выбыл сто сорок смен назад. Посылку оставить на паллете до востребования.»",
	"«Если на развилке мостов погасли оба фонаря — иди на низкий гул трансформатора. Холодный сквозняк всегда тянет в глухой провал, а не к жилому блоку.»",
	"«На стене третьего пролёта написано углём: “Я донёс”. Подпись затёрта, но стрелка смотрит вверх, хотя над нами только бетонная плита без люков.»",
	"«Квитанция без номера: Внутри пакета ничего нет по весу, кроме сухой пыли, но пломба стоит правительственная. Оставил в ящике дежурного на нижнем мосту.»",
	"«У каждой опоры есть номер краской. Когда дойдёшь до пятизначных, перестань их читать: на обратной стороне цифр написаны даты прошлых курьеров.»",
	"«Сектор Девятой Зоны не отмечен на общем плане не из секретности. Просто чертёжный станок сломался на этом месте сорок смен назад, а строить продолжили по памяти.»",
	"«Когда конвейерная лента останавливается на одну секунду ровно в половину смены — не оглядывайся. Все остальные в зале тоже стоят неподвижно и ждут щелчка.»"
]

var story_phase: StoryPhase = StoryPhase.ACT1_INTRO_DISPATCH
## Сколько посылок принято за всё время (сохраняется в JournalManager).
var deliveries_total: int = 0
var revealed_grapple_hints: Dictionary = {}

var active_parcel: ParcelData = null
var is_dialogue_open: bool = false
var is_notebook_open: bool = false
var current_dialogue_callback: Callable

func _ready() -> void:
	_setup_input_map()
	deliveries_total = JournalManager.deliveries_total
	# Профиль графики берётся из настроек (по умолчанию «низкий», как раньше).
	# Сцена ещё не готова: для world_streamer профиль повторит GameSettings.apply_session().
	GameSettings.apply_graphics(get_tree())

var _session_started := false


## Вызывается HUD игры, когда сцена собрана: применяет настройки, которым нужны узлы
## сцены (яркость, поле зрения, мышь, HUD), и один раз запускает вступительный диалог.
func begin_session() -> void:
	if _session_started:
		return
	_session_started = true
	GameSettings.apply_session(get_tree())
	_start_opening_intro()

func _setup_input_map() -> void:
	_ensure_key_action("move_forward", KEY_W)
	_ensure_key_action("move_back", KEY_S)
	_ensure_key_action("move_left", KEY_A)
	_ensure_key_action("move_right", KEY_D)
	_ensure_key_action("jump", KEY_SPACE)
	_ensure_key_action("sprint", KEY_SHIFT)
	_ensure_key_action("crouch", KEY_CTRL)
	_ensure_key_action("interact", KEY_E)
	_ensure_key_action("throw_drop_item", KEY_G)
	_ensure_key_action("grapple", KEY_F)
	var grapple_mouse := InputEventMouseButton.new()
	grapple_mouse.button_index = MOUSE_BUTTON_RIGHT
	if not InputMap.action_has_event(&"grapple", grapple_mouse):
		InputMap.action_add_event(&"grapple", grapple_mouse)
	_ensure_key_action("inspect_or_open", KEY_R)
	_ensure_key_action("regenerate_route", KEY_F5)
	_ensure_key_action("toggle_gpu_quality", KEY_F2)
	_ensure_key_action("dialogue_choice_1", KEY_1)
	_ensure_key_action("dialogue_choice_2", KEY_2)
	_ensure_key_action("pause_menu", KEY_ESCAPE)
	GameSettings.capture_default_keys()
	GameSettings.apply_key_bindings()

func _ensure_key_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action_name, ev)

func _start_opening_intro() -> void:
	story_phase = StoryPhase.ACT1_INTRO_DISPATCH
	story_phase_changed.emit(
		story_phase,
		"ЗАДАЧА: Подойдите к окну Местной Курьерской Станции [E], чтобы получить инструктаж и 1-ю локальную посылку"
	)
	open_dialogue(
		"СИСТЕМА УТРЕННЕГО РАЗВОДА",
		[
			"Ячейка 884 открыта. Смена началась.",
			"Впереди окно Корнелия. Подойдите и возьмите маршрут."
		],
		["[1 / E] Подойти к окну выдачи"],
		Callable()
	)

func reveal_grapple_hint(hint_id: String) -> void:
	if hint_id.is_empty():
		return
	revealed_grapple_hints[hint_id] = true
	get_tree().call_group("grapple_anchor", "reveal", hint_id)


func is_modal_open() -> bool:
	return is_dialogue_open or is_notebook_open

func open_dialogue(speaker: String, lines: Array[String], choices: Array[String], on_close: Callable = Callable()) -> void:
	is_notebook_open = false
	is_dialogue_open = true
	current_dialogue_callback = on_close
	dialogue_started.emit(speaker, lines, choices)

func close_dialogue() -> void:
	if not is_dialogue_open:
		return
	is_dialogue_open = false
	dialogue_closed.emit()
	if current_dialogue_callback.is_valid():
		var cb := current_dialogue_callback
		current_dialogue_callback = Callable()
		cb.call()

## Выдаёт посылку в ячейку мира: активная посылка, сигналы для руки/HUD и цели маршрута.
## Если в сцене есть WorldStreamer, ячейка становится защищённым назначением.
func assign_parcel(id_code: String, target_cell: Vector3i) -> ParcelData:
	var p := ParcelData.new()
	p.id = id_code
	p.target_cell = target_cell
	p.target_address = _Grid.address(target_cell)
	active_parcel = p
	var streamer := get_tree().get_first_node_in_group("world_streamer")
	if streamer and streamer.has_method("ensure_destination"):
		streamer.ensure_destination(target_cell)
	AudioDirector.play_tone_burst(520.0, 0.10)
	parcel_assigned.emit(p)
	target_changed.emit(target_cell, p.target_address)
	return p


## Посылка оставлена в ячейке cell. Не та ячейка — без штрафа: подсказка с верным адресом, false.
func deliver_parcel(parcel: ParcelData, cell: Vector3i) -> bool:
	if parcel == null:
		return false
	if cell != parcel.target_cell:
		AudioDirector.play_tone_burst(220.0, 0.12)
		status_message.emit("Не тот адрес. Посылка %s идёт в %s." % [parcel.id, parcel.target_address])
		return false
	if active_parcel == parcel:
		active_parcel = null
	deliveries_total += 1
	JournalManager.record_delivery(deliveries_total)
	AudioDirector.play_tone_burst(780.0, 0.18)
	parcel_cleared.emit()
	parcel_delivered.emit(parcel, cell)
	status_message.emit("ПРИНЯТО: %s // %s" % [parcel.id, parcel.target_address])
	return true
