extends RefCounted
## Only used in text-only builds without the interior_staff scenes.
## Combine the work clothes by material. The head turns independently.
var batches := {}
var owner: Node3D
var room: Node3D
var sphere := SphereMesh.new()

func _add(role: String, mesh: Mesh, basis: Basis, at: Vector3) -> void:
	if not batches.has(role):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[role] = tool
	batches[role].append_from(mesh,0,Transform3D(basis,at))

func _flush() -> void:
	for role in batches:
		var part := MeshInstance3D.new()
		part.mesh = batches[role].commit()
		part.material_override = room.finish(role)
		owner.add_child(part)
	batches.clear()

func _oval(role: String, at: Vector3, size: Vector3, angle := Vector3.ZERO) -> void:
	_add(role,sphere,Basis.from_euler(angle).scaled_local(size),at)

func _link(role: String, a: Vector3, b: Vector3, bottom: float, top: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.radial_segments = 12
	mesh.rings = 0
	mesh.height = a.distance_to(b)
	_add(role,mesh,Basis(Quaternion(Vector3.UP,a.direction_to(b))),(a+b)*0.5)

func build(q: Node3D, actor: Node3D, clerk: bool) -> void:
	room = q
	owner = actor
	sphere.radial_segments = 12
	sphere.rings = 7
	var suit := "felt" if clerk else "enamel"
	var shirt := "linen" if clerk else "cloth"
	var chest := Vector3(0,1.22,0.12)
	_oval(suit,Vector3(0,0.903,0.04),Vector3(0.422,0.356,0.341))
	_oval(suit,chest,Vector3(0.478,0.747,0.368),Vector3(0.225,0,0))
	_oval("oak",Vector3(0,0.978,0.057),Vector3(0.435,0.09,0.362))
	_link("skin",Vector3(0,1.426,0.165),Vector3(0,1.61,0.249),0.099,0.078)
	for i in 4:
		_oval("brass",Vector3(0,1.135+i*0.079,0.289+0.009*i),Vector3(0.022,0.023,0.013))
	for s in [-1,1]:
		var hip := Vector3(s*0.115,0.879,0.025)
		var knee := Vector3(s*0.122,0.498,0.051)
		var ankle := Vector3(s*0.134,0.108,-0.023)
		_link("felt",hip,knee,0.107,0.089)
		_link("felt",knee,ankle,0.092,0.074)
		_oval("felt",knee,Vector3(0.183,0.165,0.189))
		_oval("rubber",ankle+Vector3(0,-0.02,0.073),Vector3(0.178,0.176,0.336))
		_oval(shirt,Vector3(0.067*s,1.45,0.269),Vector3(0.09,0.173,0.062),Vector3(0,0,-0.54*s))
		var shoulder := Vector3(s*0.218,1.423,0.164)
		var elbow := Vector3(s*0.254,1.475,0.452) if clerk else Vector3(s*0.247,1.172,0.254)
		var wrist := Vector3(s*0.063,1.479,0.514) if clerk else Vector3(s*0.222,1.318,0.465)
		var cuff := shoulder.lerp(elbow,0.87)
		_oval(shirt,shoulder,Vector3(0.205,0.208,0.22))
		_link(shirt,shoulder,cuff,0.096,0.081)
		_link(shirt,cuff,elbow,0.096,0.094)
		_oval(shirt,elbow,Vector3(0.158,0.151,0.148))
		_link("skin" if clerk else shirt,elbow,wrist,0.066,0.046)
		_oval("skin" if clerk else "wool",wrist,Vector3(0.142,0.092,0.124))
		if clerk:
			for i in 4:
				_oval("skin",wrist+Vector3(-s*0.031,0.002,0.005+i*0.018),Vector3(0.081,0.041,0.019))
	_flush()
	owner = Node3D.new()
	owner.name = "Look"
	owner.position = Vector3(0,1.676,0.268) if clerk else Vector3(0,1.647,0.238)
	actor.add_child(owner)
	_oval("skin",Vector3.ZERO,Vector3(0.229,0.297,0.228))
	_oval("skin",Vector3(0,-0.067,0.033),Vector3(0.189,0.181,0.156))
	_oval("skin",Vector3(0,-0.021,0.116),Vector3(0.041,0.087,0.063),Vector3(-0.2,0,0))
	_oval("skin",Vector3(0,-0.052,0.128),Vector3(0.054,0.032,0.037))
	var hair := "ink" if clerk else "oak"
	_oval(hair,Vector3(0,0.017,-0.049),Vector3(0.238,0.282,0.176))
	for s in [-1,1]:
		_oval("skin",Vector3(s*0.111,-0.022,0),Vector3(0.034,0.075,0.032))
		_oval(hair,Vector3(s*0.102,0.043,0.015),Vector3(0.039,0.118,0.095))
		_oval("skin",Vector3(s*0.051,-0.042,0.085),Vector3(0.08,0.082,0.049))
		_oval("ink",Vector3(s*0.044,0.021,0.106),Vector3(0.068,0.017,0.02),Vector3(0,0,0.13*s))
		_oval("wet",Vector3(s*0.044,0.001,0.105),Vector3(0.044,0.012,0.013))
		_oval("ticket",Vector3(s*0.042,0.002,0.111),Vector3(0.005,0.005,0.005))
		if clerk:
			_oval(hair,Vector3(s*0.024,-0.072,0.108),Vector3(0.058,0.026,0.019),Vector3(0,0,-0.19*s))
	_oval("wet",Vector3(0,-0.089,0.106),Vector3(0.065,0.008,0.007))
	if clerk:
		_oval("ink",Vector3(0,-0.126,0.053),Vector3(0.147,0.078,0.105))
		_oval("felt",Vector3(0,0.106,-0.017),Vector3(0.274,0.127,0.281),Vector3(0,0,-0.059))
		_oval("felt",Vector3(0,0.079,0.08),Vector3(0.239,0.035,0.205),Vector3(0.094,0,0))
	else:
		_oval("oak",Vector3(0,0.065,-0.146),Vector3(0.153,0.139,0.118))
		_oval("wool",Vector3(0,0.087,0),Vector3(0.266,0.145,0.263))
		_oval("linen",Vector3(0,0.065,0),Vector3(0.269,0.04,0.267))
	_flush()
