extends Node3D
## Все светящиеся детали находятся снаружи курьера. Никаких оболочек, OmniLight у глаз и полноэкранных вспышек.

const SHEET := preload("res://world/scanners/ScanSheet.gdshader")
const RANGE := 24.0
const EYE_RADIUS := 1.55
const RAY_COLOR := Color(0.13,0.58,0.53)
const ALERT := Color(0.87,0.21,0.24)
const ARC_COLOR := Color(0.55,0.79,0.96)

var _fan: MeshInstance3D
var _sheet: ShaderMaterial
var _beam: MeshInstance3D
var _lamp: MeshInstance3D
var _arc: MeshInstance3D
var _arc_time := 0.0
var _scan_mat: StandardMaterial3D
var _alert_mat: StandardMaterial3D
var _zap_mat: StandardMaterial3D
var _charge: AudioStreamPlayer3D
var _snap: AudioStreamPlayer3D

func _tint(color: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color,alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _part(label: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.visible = false
	add_child(node)
	return node

func _sfx(asset: String, db: float) -> AudioStreamPlayer3D:
	var speaker := AudioStreamPlayer3D.new()
	speaker.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	speaker.stream = load("res://assets/audio/scanner/observer/" + asset + ".wav") as AudioStream
	speaker.volume_db = db
	speaker.unit_size = 8.0
	speaker.max_distance = 45.0
	add_child(speaker)
	return speaker

func _ready() -> void:
	_sheet = ShaderMaterial.new()
	_sheet.shader = SHEET
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		mesh.surface_set_uv(corner)
		mesh.surface_add_vertex(Vector3((corner.x - 0.5) * (0.04 + 1.36 * corner.y), corner.y, 0.0))
	mesh.surface_end()
	_fan = _part("OpticalSheet", mesh, _sheet)
	_scan_mat = _tint(Color(0.47,0.79,0.77),0.42)
	_alert_mat = _tint(ALERT,0.97)
	_zap_mat = _tint(ARC_COLOR,0.90)
	var line := CylinderMesh.new()
	line.top_radius = 0.009
	line.bottom_radius = 0.021
	line.height = 1.0
	line.rings = 0
	line.radial_segments = 6
	_beam = _part("SamplingRay",line,_scan_mat)
	var diode := SphereMesh.new()
	diode.radius = 0.063
	diode.height = 0.126
	diode.radial_segments = 12
	diode.rings = 6
	_lamp = _part("EmitterPilot",diode,_alert_mat)
	_arc = _part("DischargeArc",null,_zap_mat)
	_arc.top_level = true
	_charge = _sfx("charge",-8.5)
	_snap = _sfx("pulse",-7.0)

func warning() -> void:
	_charge.play()

func cancel_warning() -> void:
	_charge.stop()

## Первый вход от эмиттера в сферу вокруг глаз. Работает и если луч пролетел камеру насквозь.
func _before_eye(a: Vector3, b: Vector3, eye: Vector3) -> Vector3:
	var d := a.direction_to(b)
	var rel := a - eye
	if rel.length_squared() <= EYE_RADIUS * EYE_RADIUS: return a
	var k := rel.dot(d)
	var disc := k*k - (rel.length_squared() - EYE_RADIUS*EYE_RADIUS)
	if k >= 0.0 or disc <= 0.0: return b
	var t := -k - sqrt(disc)
	return a + d * t if t < a.distance_to(b) else b

func present(mode: String, age: float, from: Vector3, feet: Vector3, aim: Vector3, eye: Vector3, los: bool, dt: float) -> void:
	var sampling := mode == "SCAN" and los
	var charging := mode in ["CHARGE","WARNING"] and los
	_lamp.visible = sampling or charging
	if _lamp.visible:
		_lamp.global_position = from
		_lamp.material_override = _alert_mat if charging else _scan_mat
		_lamp.scale = Vector3.ONE * ((0.68 + 0.23 * sin(11.0 * age) + (0.62 if mode == "CHARGE" else 0.0)) if charging else 0.40)
	_beam.visible = sampling
	_fan.visible = false
	if sampling:
		var towards := aim - feet
		var phase := fposmod(age, 5.8) / 5.8
		var level := 0.5 + 0.5 * cos(phase * TAU * 2.0)
		var nominal := feet + towards * (0.16 + 1.38 * level)
		var to := _before_eye(from,nominal,eye)
		var len := from.distance_to(to)
		_beam.visible = len > 0.25
		if _beam.visible:
			var axis := from.direction_to(to)
			var right := axis.cross(Vector3.UP)
			if right.length_squared() > 0.01:
				right = right.normalized()
				_fan.global_transform = Transform3D(Basis(right, axis * len, right.cross(axis)), from)
				_sheet.set_shader_parameter("phase", phase)
				_fan.visible = true
			_beam.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,to.direction_to(from))).scaled_local(Vector3(1,len,1)),from.lerp(to,0.5))
	if _arc.visible:
		_arc_time -= dt
		if _arc_time <= 0.0: _arc.visible = false

func quiet() -> void:
	_fan.hide()
	_beam.hide()
	_lamp.hide()
	_arc.hide()
	_arc_time = 0.0
	_charge.stop()
	_snap.stop()

func discharge(from: Vector3, contact: Vector3, eye: Vector3) -> void:
	_charge.stop()
	_snap.play()
	var end := _before_eye(from,contact,eye)
	var d := end - from
	var length := d.length()
	if length < 0.20: return
	var along := d / length
	var lateral := along.cross(Vector3.UP)
	if lateral.length_squared() < 0.04: lateral = along.cross(Vector3.RIGHT)
	lateral = lateral.normalized()
	var up := along.cross(lateral).normalized()
	var steps := clampi(ceili(length * 1.35),4,26)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := Vector3.ZERO
	for i in range(1,steps+1):
		var t := float(i)/steps
		var bend := sin(PI*t) * 0.085
		var point := d*t + (lateral*sin(i*7.13) + up*cos(i*4.23)) * bend
		for wing: Vector3 in [lateral*0.022,up*0.021]:
			for v: Vector3 in [last-wing,last+wing,point+wing,last-wing,point+wing,point-wing]:
				mesh.surface_add_vertex(v)
		last = point
	mesh.surface_end()
	_arc.mesh = mesh
	_arc.global_transform = Transform3D(Basis.IDENTITY,from)
	_arc.visible = true
	_arc_time = 0.14
