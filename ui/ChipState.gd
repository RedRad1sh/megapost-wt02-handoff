class_name ChipState
extends RefCounted
## ChipState — состояние диегетического чипа курьера (HUD-лор «ПОЧТА»).
##
## Лор: каждый живёт по программе. Чип выдаёт приказ — маршрут, срок, рейтинг.
## Всё, что курьер делает вне программы (срезы, крыши, шахты, срывы), копится
## как аномалия: чем она выше, тем внимательнее надзиратели и тем сильнее
## интерфейс сбоит. По ходу арки чип либо учится обманывать хозяев, либо ломается.
##
## Класс не знает про UI: только цифры и текст. HUD рисует.

signal changed()
signal anomaly_tier_changed(tier: int)
signal chip_event(text: String, kind: StringName)

## Уровни аномалии: 0 — норма, дальше надзиратели замечают.
const TIER_NAMES: Array[String] = [
	"НОРМА",
	"ВНИМАНИЕ",
	"ПРОВЕРКА",
	"НАДЗОР",
	"ОХОТА",
]
const TIER_THRESHOLDS: Array[float] = [0.0, 0.25, 0.5, 0.72, 0.9]

## Максимальный срок на один заказ: минуты с момента выдачи (только диегетика, без провала).
@export var nominal_deadline_minutes: float = 24.0
## Скорость натекания аномалии в секунду за нелегальный участок маршрута.
@export var anomaly_gain_illegal: float = 0.035
## Скорость натекания при срыве в пустоту (падение ниже безопасной точки).
@export var anomaly_gain_fall: float = 0.16
## Скорость пассивного остывания, пока курьер идёт по официальному маршруту.
@export var anomaly_cool_rate: float = 0.010

var anomaly: float = 0.0
var tier: int = 0
## 0..1 — рейтинг курьера «по программе»: растёт доставками, падает аномалией.
var rating: float = 0.62
var deliveries: int = 0
var fall_streak: int = 0
## Секунды до конца срока текущего заказа.
var time_left: float = 0.0
var deadline_total: float = nominal_deadline_minutes * 60.0
var has_order: bool = false
## «ОФИЦИАЛЬНЫЙ» или «СРЕЗ»: текущий маршрут по программе или в обход.
var route_mode: StringName = &"official"
## Арка чипа: 0 — слушается, 1 — подозревает, 2 — приспосабливается, 3 — обманывает хозяев.
var arc_phase: int = 0
## Накопленное «непослушание»: аномалия выше порога и не сброшена.
var disobedience: float = 0.0

var _t: float = 0.0
var _last_tier_emit: int = 0


func order_started(seconds: float = -1.0) -> void:
	has_order = true
	deadline_total = (seconds if seconds > 0.0 else nominal_deadline_minutes * 60.0)
	time_left = deadline_total
	route_mode = &"official"
	changed.emit()


func order_cleared() -> void:
	has_order = false
	time_left = 0.0
	changed.emit()


## Доставка вовремя и по программе: рейтинг вверх, аномалия чуть остывает.
func on_delivered(on_time: bool, illegal_route: bool) -> void:
	deliveries += 1
	var gain: float = 0.06 if on_time else 0.01
	if illegal_route:
		gain *= 0.5
	rating = clampf(rating + gain, 0.0, 1.0)
	if on_time and not illegal_route:
		anomaly = maxf(0.0, anomaly - 0.08)
		fall_streak = 0
	order_cleared()
	_recompute_tier()


## Любое отклонение от программы: нелегальный участок, срыв, вскрытая посылка.
func add_anomaly(amount: float, reason: String = "") -> void:
	if amount <= 0.0:
		return
	anomaly = clampf(anomaly + amount, 0.0, 1.0)
	disobedience = clampf(disobedience + amount, 0.0, 1.0)
	if not reason.is_empty():
		chip_event.emit(reason, &"anomaly")
	_recompute_tier()


func on_fall(from_height: float) -> void:
	fall_streak += 1
	add_anomaly(anomaly_gain_fall * (0.5 + minf(from_height, 40.0) / 40.0), "СРЫВ С МАРШРУТА")


## Курьер идёт по официальному маршруту — аномалия медленно остывает.
func cool(delta: float) -> void:
	if anomaly <= 0.0:
		return
	var rate: float = anomaly_cool_rate * (1.0 if route_mode == &"official" else 0.0)
	if rate > 0.0:
		anomaly = maxf(0.0, anomaly - rate * delta * 3.0)
		_recompute_tier()


func set_route_mode(mode: StringName) -> void:
	if route_mode == mode:
		return
	route_mode = mode
	if mode == &"illegal":
		add_anomaly(0.06, "МАРШРУТ В ОБХОД ПРОГРАММЫ")
	else:
		chip_event.emit("ВОЗВРАТ НА ОФИЦИАЛЬНЫЙ МАРШРУТ", &"route")
	changed.emit()


func tick(delta: float) -> void:
	_t += delta
	var was_tier: int = tier
	if has_order:
		time_left = maxf(0.0, time_left - delta)
	if route_mode == &"illegal":
		anomaly = clampf(anomaly + anomaly_gain_illegal * delta, 0.0, 1.0)
	else:
		cool(delta)
	_recompute_tier()
	if tier != was_tier:
		changed.emit()
	elif int(_t * 2.0) != int((_t - delta) * 2.0):
		changed.emit()


func _recompute_tier() -> void:
	var new_tier: int = 0
	for i in range(TIER_THRESHOLDS.size()):
		if anomaly >= TIER_THRESHOLDS[i]:
			new_tier = i
	if new_tier != tier:
		tier = new_tier
		if tier > _last_tier_emit:
			chip_event.emit(_tier_line(tier), &"tier")
		_last_tier_emit = tier
		anomaly_tier_changed.emit(tier)


func _tier_line(t: int) -> String:
	match t:
		1:
			return "ЧИП: отклонение зафиксировано. Надзиратели смотрят внимательнее."
		2:
			return "ЧИП: маршрут помечен. Вас проверяют — официальный путь длиннее, но безопаснее."
		3:
			return "ЧИП: надзор активен. Срезы ускоряют, но каждый стоит вам рейтинга."
		4:
			return "ЧИП: вы в охоте. Программа больше не защищает."
		_:
			return "ЧИП: в норме."


# ---------------------------------------------------------------- текст для HUD

func tier_name() -> String:
	return TIER_NAMES[clampi(tier, 0, TIER_NAMES.size() - 1)]


func time_text() -> String:
	if not has_order:
		return "--:--"
	var m: int = int(time_left) / 60
	var s: int = int(time_left) % 60
	return "%02d:%02d" % [m, s]


func rating_text() -> String:
	return "%.2f" % rating


## Форма статуса: чем выше аномалия, тем «грязнее» рисуется чип.
func integrity() -> float:
	return clampf(1.0 - anomaly * 0.9, 0.05, 1.0)


func route_text() -> String:
	if route_mode == &"illegal":
		return "МАРШРУТ · В ОБХОД ПРОГРАММЫ"
	if not has_order:
		return "ПРОГРАММА · ОЖИДАНИЕ ЗАКАЗА"
	return "МАРШРУТ · ОФИЦИАЛЬНЫЙ"


func anomaly_text() -> String:
	return "%s %d%%" % [tier_name(), int(anomaly * 100.0)]
