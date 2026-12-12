class_name IntakeVisual
extends Node3D
# Поза = чистая функция от intake_elapsed_s. Никаких Tween, никакой привязки к взгляду.

const T_SETTLE := 1.2
const T_TAB := 3.0
const T_TAPE := 5.0
const T_GONE := 8.0     # после 8 с коробки снаружи нет
const T_TOTAL := 10.0
const T_PULL := 5.0

const RECESS := Vector3(0.0, 0.11, 0.18)   # выемка на лотке (серый макет, подбирается)
const THROAT := Vector3(0.0, 0.12, -0.30)  # закрытая горловина в стене
const TAB := Vector3(0.03, 0.14, 0.16)
const STRAND_REST := [
	Vector3(-0.09, 0.05, -0.26), Vector3(0.0, 0.05, -0.28), Vector3(0.09, 0.05, -0.26)]

var _adapter: PrologueOrderAdapter
var _last_t: float = -1.0

@onready var _box: MeshInstance3D = $Box
@onready var _tape: MeshInstance3D = $Tape
@onready var _glue: MeshInstance3D = $Glue
@onready var _strands: Array = [$Strand0, $Strand1, $Strand2]
@onready var _snd_tape: AudioStreamPlayer3D = get_node_or_null("../SndTape")
@onready var _snd_thunk: AudioStreamPlayer3D = get_node_or_null("../SndThunk")


func _ready() -> void:
	if _glue and _glue.material_override:
		_glue.material_override = _glue.material_override.duplicate()  # свой альфа


func bind(a: PrologueOrderAdapter) -> void:
	_adapter = a


func _enter_tree() -> void:
	_last_t = -1.0   # вход в комнату не перезапускает ни позу, ни звуки


func _process(_delta: float) -> void:
	if _adapter == null:
		return
	var snap := _adapter.snapshot()
	var st := String(snap.get("state", ""))
	if st != "intake" and st != "done":
		_hide_all()
		_last_t = -1.0
		return
	var t: float = float(snap.get("intake_elapsed_s", 0.0))
	_apply(compute_pose(t))
	_fire_sounds(t)
	_last_t = t


# -------- чистая детерминированная поза (тестируется без рендера) --------
static func compute_pose(t: float) -> Dictionary:
	t = clampf(t, 0.0, T_TOTAL)
	var out := {
		"phase": "",
		"box_visible": t < T_GONE,
		"box_pos": RECESS,
		"box_scale": Vector3.ONE,
		"tape_visible": false,
		"tape_peel": 0.0,
		"strands": [STRAND_REST[0], STRAND_REST[1], STRAND_REST[2]],
		"glue_visible": false,
		"glue_alpha": 0.0,
	}

	# коробка: 0–1,2 осадка; 1,2–5 стоит; 5–8 втягивается и сминается
	if t < T_SETTLE:
		out["phase"] = "settle"
		var damp := 1.0 - t / T_SETTLE
		out["box_pos"] = RECESS + Vector3(0.0, sin(t * 55.0) * 0.004 * damp, 0.0)
	elif t < T_PULL:
		out["phase"] = "tab" if t < T_TAB else "tape"
		out["box_pos"] = RECESS
	else:
		out["phase"] = "pull"
		var k := clampf((t - T_PULL) / (T_GONE - T_PULL), 0.0, 1.0)
		var ke := k * k   # к концу ускоряется — подмена формы уже в горловине
		out["box_pos"] = RECESS.lerp(THROAT, ke)
		out["box_scale"] = Vector3.ONE.lerp(Vector3(0.6, 0.78, 0.35), ke)

	# лента: 3–5 с
	if t >= T_TAB and t < T_PULL:
		out["tape_visible"] = true
		out["tape_peel"] = clampf((t - T_TAB) / (T_TAPE - T_TAB), 0.0, 1.0)
	elif t >= 0.0 and t < T_TAB:
		out["tape_visible"] = true

	# жгуты
	var tips := [STRAND_REST[0], STRAND_REST[1], STRAND_REST[2]]
	if t >= T_SETTLE and t < T_TAB:
		var r := clampf((t - T_SETTLE) / (T_TAB - T_SETTLE), 0.0, 1.0)
		var slip := sin(r * PI * 2.0) * 0.02 * (1.0 - r)   # два соскока, затухая
		tips[0] = STRAND_REST[0].lerp(TAB, r) + Vector3(slip, 0.0, 0.0)
	elif t >= T_TAB and t < T_PULL:
		tips[0] = TAB
	elif t >= T_PULL and t < T_GONE:
		var k := clampf((t - T_PULL) / (T_GONE - T_PULL), 0.0, 1.0)
		for i in 3:
			tips[i] = STRAND_REST[i].lerp(THROAT, k)
	elif t >= T_GONE:
		var g := clampf((t - T_GONE) / (T_TOTAL - T_GONE), 0.0, 1.0)
		tips[0] = RECESS.lerp(THROAT, 0.15) + Vector3(sin(g * 20.0) * 0.01, 0.0, 0.0)
	out["strands"] = tips

	# полоска клея: 8–10 с, гаснет
	if t >= T_GONE:
		out["glue_visible"] = true
		out["glue_alpha"] = clampf(1.0 - (t - T_GONE) / (T_TOTAL - T_GONE), 0.0, 1.0)

	return out


# -------- применение позы к мешам --------
func _apply(p: Dictionary) -> void:
	_box.visible = p["box_visible"]
	_box.position = p["box_pos"]
	_box.scale = p["box_scale"]
	_tape.visible = p["tape_visible"]
	_tape.scale = Vector3(1.0 - 0.95 * float(p["tape_peel"]), 1.0, 1.0)
	var tips: Array = p["strands"]
	for i in mini(_strands.size(), tips.size()):
		_strands[i].position = tips[i]
	_glue.visible = p["glue_visible"]
	_set_glue_alpha(float(p["glue_alpha"]))


func _hide_all() -> void:
	for n in [_box, _tape, _glue, _strands[0], _strands[1], _strands[2]]:
		if n: n.visible = false


func _set_glue_alpha(a: float) -> void:
	if _glue and _glue.material_override and _glue.material_override is StandardMaterial3D:
		var m: StandardMaterial3D = _glue.material_override
		var c := m.albedo_color
		c.a = a
		m.albedo_color = c


func _fire_sounds(t: float) -> void:
	if _last_t < 0.0:
		return   # первый кадр после входа в комнату — не переигрывать
	if _last_t < T_TAB and t >= T_TAB and _snd_tape:
		_snd_tape.play()    # заглушка
	if _last_t < T_PULL and t >= T_PULL and _snd_thunk:
		_snd_thunk.play()   # заглушка
