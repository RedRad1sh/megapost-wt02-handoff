extends "WorkshopMesh.gd"
# Local origin is the centre between the two rear receiver plates; +X points into the load.
static var _crate_mesh: ArrayMesh

func _ready() -> void:
	if _crate_mesh == null:
		_crate_mesh = _build_shell()
	var shell := MeshInstance3D.new()
	shell.name = "CassetteShell"
	shell.mesh = _crate_mesh
	add_child(shell)
	var label := Color("#dad8ba")
	lettering(self,"ПГ–042",Vector3(2.026,.15,.14),PI/2,.28,label)
	lettering(self,"ПОЧТОВЫЙ ГРУЗ",Vector3(2.027,-.15,.14),PI/2,.092,label)

func _build_shell() -> ArrayMesh:
	var paint := Color("#496163")
	var rail := Color("#273637")
	var iron := Color("#798486")
	add_batch_box(Vector3(1.04,-0.13,0),Vector3(1.86,1.94,5.86),paint,.42)
	for z in [-2.62,2.62]:
		add_batch_box(Vector3(.055,0,z),Vector3(.11,1.28,.55),iron,.63)
	for y in [-1.04,.84]:
		add_batch_box(Vector3(1.04,y,0),Vector3(2.04,.13,5.99),rail,.48)
	for z in [-2.92,2.92]:
		for x in [.16,1.92]:
			add_batch_box(Vector3(x,-.10,z),Vector3(.17,2.0,.16),rail,.48)
			add_batch_box(Vector3(x,-1.18,z*.86),Vector3(.35,.15234,.38),rail,.4)
		for x in [.60,1.48]:
			add_batch_box(Vector3(x,-.06,z),Vector3(.055,1.65,.12),iron,.50)
	for z in [-2.30,-1.90,-1.50,-1.10,-.70,1.18,1.58,1.98,2.38]:
		add_batch_box(Vector3(1.98,-.10,z),Vector3(.09,1.73,.068),rail,.42)
	add_batch_box(Vector3(1.998,.08,.14),Vector3(.05,.86,1.55),rail,.32)
	for z in [-2.02,2.02]:
		add_batch_box(Vector3(1.04,.916,z),Vector3(1.80,.015,.08),Color("#bc9760"),.18)
	return finish_box_batch()
