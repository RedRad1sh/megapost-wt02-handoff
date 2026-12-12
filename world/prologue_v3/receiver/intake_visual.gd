class_name IntakeVisual
extends Node3D
# Поза = чистая функция от intake_elapsed_s. Никаких Tween, никакой привязки к взгляду.

const Folds := preload("res://world/prologue_v3/receiver/Folds.gd")
const T_SETTLE := 1.2
const T_TAB := 3.0
const T_TAPE := 5.0
const T_GONE := 8.0     # после 8 с коробки снаружи нет
const T_TOTAL := 10.0
const T_PULL := 5.0

const RECESS := Vector3(0.0, 0.154, 0.18)
const THROAT := Vector3(0.0, 0.12, -0.63)  # закрытая горловина в стене
const TAB := Vector3(0.07, 0.31, 0.36)
const STRAND_REST := [
	Vector3(-0.09, 0.05, -0.26), Vector3(0.0, 0.05, -0.28), Vector3(0.09, 0.05, -0.26)]

var _cords := []
var _beads: Array[MeshInstance3D] = []
var _ticket: MeshInstance3D
var _adapter: PrologueOrderAdapter
var _last_t: float = -1.0

@onready var _box: MeshInstance3D = $Box
@onready var _tape: MeshInstance3D = $Tape
@onready var _glue: MeshInstance3D = $Glue
@onready var _strands: Array = [$Strand0, $Strand1, $Strand2]
@onready var _snd_tape: AudioStreamPlayer3D = get_node_or_null("../SndTape")
@onready var _snd_thunk: AudioStreamPlayer3D = get_node_or_null("../SndThunk")


func _finish(color: Color, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func _ready() -> void:
	_glue.material_override = _glue.material_override.duplicate()
	_glue.position = Vector3(0.07,0.012,0.155)
	_glue.rotation.y = PI/2
	_box.material_override = _finish(ParcelData.CARDBOARD,0.85)
	_tape.material_override = _finish(Color("a06b36"),0.35)
	_tape.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box.mesh = Folds.new().carton(0.0)
	_tape.mesh = Folds.new().ribbon(0.0)
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.014
	var water := _finish(Color(0.47,0.62,0.65,0.60),0.09)
	for i in 9:
		var bead := MeshInstance3D.new()
		bead.mesh = drop
		bead.material_override = water
		add_child(bead)
		_beads.append(bead)
	_ticket = MeshInstance3D.new()
	var label := BoxMesh.new()
	label.size = Vector3(0.115,0.064,0.004)
	_ticket.mesh = label
	_ticket.material_override = _finish(Color("dad3bb"),0.84)
	_ticket.position = Vector3(-0.06,0.018,0.193)
	_box.add_child(_ticket)
	var number := Label3D.new()
	number.text = "884"
	number.pixel_size = 0.001
	number.outline_size = 0
	number.position.z = 0.003
	number.modulate = Color("32332c")
	_ticket.add_child(number)
	for i in 7:
		var chain := []
		var radius := 0.023 if i < 3 else 0.004
		var rubber := _finish(Color("171a1d") if i<3 else Color(0.44,0.48,0.46,0.62),0.22)
		var tube := CylinderMesh.new()
		tube.top_radius = radius
		tube.bottom_radius = radius
		tube.height = 1
		tube.radial_segments = 10
		for j in 14:
			var link := MeshInstance3D.new()
			link.mesh = tube
			link.material_override = rubber
			add_child(link)
			chain.append(link)
		_cords.append(chain)
	_hide_all()
	_rest()

func _rest() -> void:
	for i in 3:
		_strands[i].material_override = _cords[i][0].material_override
		_strands[i].visible = true
		_strands[i].position = STRAND_REST[i]
		_curve(i,Vector3((i-1)*0.17,0.33,-0.54),STRAND_REST[i],0.0)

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
		if _last_t >= 0.0:
			_hide_all()
			_rest()
		_last_t = -1.0
		return
	var t := minf(T_TOTAL,float(snap.get("intake_elapsed_s", 0.0)))
	if t == _last_t:
		return
	_apply(compute_pose(t),t)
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
		# Two contractions separated by a jam. The ticket crosses the lip last.
		var pull := 0.29*smoothstep(5.0,5.96,t)+0.16*smoothstep(6.35,6.78,t)+0.55*smoothstep(7.06,8.0,t)
		out["box_pos"] = RECESS.lerp(Vector3(0,RECESS.y,-0.68), pull)
		out["box_scale"] = Vector3.ONE.lerp(Vector3(0.91,1.0,0.66),pull)

	# лента: 3–5 с
	if t >= T_TAB and t < T_PULL:
		out["tape_visible"] = true
		out["tape_peel"] = clampf((t - T_TAB) / (T_TAPE - T_TAB), 0.0, 1.0)
	elif t >= 0.0 and t < T_TAB:
		out["tape_visible"] = true

	# Curl over the top before reaching across the parcel, never through its centre.
	var tips := STRAND_REST.duplicate()
	for i in 3:
		var reach := smoothstep(1.2+i*1.1,2.95+i*1.04,t)
		var slip := 0.0
		if i==0:
			slip = 0.046*(sin(PI*smoothstep(2.18,2.5,t))+sin(PI*smoothstep(2.54,2.87,t)))
		var dest: Vector3 = [TAB, Vector3(-0.12,0.304,0.2),Vector3(0.145,0.31,0.09)][i]
		if i==0:
			var peel: float = smoothstep(3.0,5.0,t)
			dest += Vector3(0.042*peel,0.079*sin(PI*peel),-0.61*peel)
		var lift := smoothstep(0,0.36,reach)
		var tip: Vector3 = STRAND_REST[i].lerp(dest,smoothstep(0.29,1.0,reach))
		tip.y = lerpf(0.05,dest.y,lift) + 0.06*sin(PI*reach)
		tip.x += slip
		tip.z -= slip*1.9
		if t>=5.0:
			tip.z += (out.box_pos as Vector3).z-RECESS.z
			tip.z = maxf(-0.44,tip.z)
			tip.y -= 0.13*smoothstep(5.2+i*0.49,7.5,t)
		tips[i] = tip.lerp(STRAND_REST[i],smoothstep(7.59,8.0,t))
	out["strands"] = tips

	# полоска клея: 8–10 с, гаснет
	if t >= T_GONE:
		out["glue_visible"] = true
		out["glue_alpha"] = clampf(1.0 - (t - T_GONE) / (T_TOTAL - T_GONE), 0.0, 1.0)

	return out


# -------- применение позы к мешам --------
func _apply(p: Dictionary,t: float) -> void:
	_box.visible = p.box_visible
	_box.position = p.box_pos
	_box.scale = p.box_scale
	_box.rotation.y = 0.21 * sin(PI * smoothstep(5.0,7.8,t))
	_tape.visible = p.tape_visible
	var lift := float(p.tape_peel)
	if p.tape_visible and (t>=T_TAB or _last_t<0):
		_tape.mesh = Folds.new().ribbon(smoothstep(0.0,1.0,lift))
	if p.box_visible and (t>=3.1 or _last_t<0):
		_box.mesh = Folds.new().carton(t)
		_ticket.position.y = 0.018-0.076*smoothstep(6.9,7.99,t)
	for i in _beads.size():
		var u := 0.16+i*0.072
		var bead := _beads[i]
		bead.visible = t<3.0
		bead.position = _point(i%3,Vector3((i%3-1)*0.17,0.33,-0.54),p.strands[i%3],t,u)+Vector3(0,-0.016,0.014)
		bead.scale = Vector3.ONE * maxf(0.01,smoothstep(i*0.063,1.2,t)*(1.0-smoothstep(1.6,2.9,t)))
	for i in 3:
		var base := Vector3((i-1)*0.17,0.33,-0.54)
		var end: Vector3 = p.strands[i]
		_strands[i].visible = true
		_strands[i].position = end
		_curve(i,base,end,t)
	for i in range(3,7):
		var f := smoothstep(1.2,2.85,t)
		var tip: Vector3 = p.strands[0] + Vector3(0.012*(i-4),0.002*i,0.035*f)
		if t > 6.8:
			var wipe := Vector3(0.069 + 0.012*sin(t*21),0.018,0.24-0.16*smoothstep(8,9.9,t))
			tip = tip.lerp(wipe,smoothstep(6.8,8,t)).lerp(STRAND_REST[0],smoothstep(9.72,10,t))
		_curve(i, Vector3(-0.13,0.34,-0.5), tip,t)
	_glue.visible = p.glue_visible
	_set_glue_alpha(p.glue_alpha)

func _point(i: int, a: Vector3, b: Vector3, t: float, u: float) -> Vector3:
	var flex := sin(PI*smoothstep(1.2,8,t))
	var crown := 0.065+0.024*sin(i+t*7)*flex
	if i>=3 and t>7: crown += 0.15*smoothstep(7,8,t)
	var side := 0.04*sin(i*8.0+t*4.0)*flex
	return a.lerp(b,u) + Vector3(side,crown,0)*sin(u*PI)

func _curve(i: int, a: Vector3, b: Vector3, t: float) -> void:
	var prev := a
	for j in 14:
		var u := (j+1)/14.0
		var pt := _point(i,a,b,t,u)
		var d := pt - prev
		var link: MeshInstance3D = _cords[i][j]
		link.visible = i<3 or (t>1.2 and t<10 and (i==3 or t<7.8))
		var pulse := sin(PI*smoothstep(3.1,7.9,t))*exp(-pow((t-3.2-i*0.56-1.4*u)*5,2))
		var width := 1.0+0.42*pulse
		link.transform = Transform3D(Basis(Quaternion(Vector3.UP,d.normalized())).scaled_local(
			Vector3(width,d.length()+0.003,width)), (pt+prev)*0.5)
		prev = pt

func _hide_all() -> void:
	for bead in _beads: bead.hide()
	for n in [_box, _tape, _glue, _strands[0], _strands[1], _strands[2]]:
		n.visible = false
	for chain in _cords:
		for link in chain:
			link.visible = false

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
		_snd_tape.play()
	if _last_t < T_PULL and t >= T_PULL and _snd_thunk:
		_snd_thunk.play()
