extends SceneTree
## Замер интерьеров из патчей: время генерации, габариты (локально), вход/выход.

const KINDS := [
	["relay", "res://world/districts/relay_core/Works.gd"],
	["slit", "res://world/districts/return_spurs/Works.gd"],
	["balance", "res://world/districts/return_spurs/Works.gd"],
	["ribwell", "res://world/districts/arched_works/Works.gd"],
	["transfer", "res://world/districts/arched_works/Works.gd"],
	["pump", "res://world/districts/service_depths/PostServiceDepths.gd"],
	["void", "res://world/districts/service_depths/PostServiceDepths.gd"],
]

func _initialize() -> void:
	for k in KINDS:
		var src = load(k[1])
		for seed_value in [12074, 12075, 777, 4242, 1, 2, 3, 99, 31337, 5150]:
			var t0 := Time.get_ticks_usec()
			var room: Node3D
			if k[0] == "pump":
				room = src.generate(0, seed_value)
			elif k[0] == "void":
				room = src.generate(1, seed_value)
			else:
				room = src.generate(k[0], seed_value)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			var box := _bounds(room, Transform3D.IDENTITY)
			var e := room.get_node("Entry") as Marker3D
			var x := room.get_node_or_null("Exit") as Marker3D
			var fwd := -e.transform.basis.z
			var n := [0, 0]
			_count(room, n)
			print("INT %s seed=%d ms=%.1f aabb=%s..%s entry=%s fwd=%s exit=%s inst=%d lights=%d" % [k[0], seed_value, ms,
				box.position.snapped(Vector3.ONE * 0.1), box.end.snapped(Vector3.ONE * 0.1), e.position.snapped(Vector3.ONE * 0.01),
				fwd.snapped(Vector3.ONE * 0.01), x.position.snapped(Vector3.ONE * 0.01) if x else "-", n[0], n[1]])
			room.free()
	quit(0)


func _bounds(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var t := xf * (n as Node3D).transform if n is Node3D else xf
	if n is MultiMeshInstance3D or n is MeshInstance3D:
		var local: AABB = (n as MultiMeshInstance3D).multimesh.get_aabb() if n is MultiMeshInstance3D else (n as MeshInstance3D).get_aabb()
		var b: AABB = t * local
		out = b
		first = false
	for c in n.get_children():
		var cb := _bounds(c, t)
		if cb.size != Vector3.ZERO:
			out = cb if first else out.merge(cb)
			first = false
	return out


func _count(n: Node, acc: Array) -> void:
	if n is MultiMeshInstance3D:
		acc[0] += (n as MultiMeshInstance3D).multimesh.instance_count
	if n is OmniLight3D or n is SpotLight3D:
		acc[1] += 1
	for c in n.get_children():
		_count(c, acc)
