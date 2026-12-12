extends RefCounted
## Двери квартир рядом с курьером. Проходимый чанк хранит описания дверей (meta "home_doors") и рисует
## статичные створки отдельным MultiMesh "DoorLeaves". В радиусе SPAWN от курьера створка прячется и
## на её место ставится настоящий ResidentialDoor (открывание, номер, мебель старого форка); дальше
## DESPAWN — дверь удаляется, створка возвращается. Так в сцене десятки дверей, а не тысячи.

const HomeDoor := preload("res://world/interactables/ResidentialDoor.gd")

const SPAWN := 22.0
const DESPAWN := 40.0
const PERIOD_MS := 100

var layers: Array = []           # ChunkLayer'ы, в чанках которых лежат двери
var active: Dictionary = {}      # "chunk_id:i" -> [door, leaves, index, leaf_xf]
var _next := 0


func _init(layer_list) -> void:
	layers = layer_list if layer_list is Array else [layer_list]


func step(pos: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now < _next:
		return
	_next = now + PERIOD_MS
	var seen := {}
	var nodes: Array = []
	for layer in layers:
		for key in layer.current:
			nodes.append(layer.current[key].node)
	for node: Node3D in nodes:
		if not is_instance_valid(node) or not node.has_meta("home_doors"):
			continue
		var bounds: AABB = node.get_meta("home_doors_aabb")
		if pos.distance_to(pos.clamp(bounds.position, bounds.end)) > DESPAWN:
			continue
		var leaves := node.get_node_or_null("DoorLeaves") as MultiMeshInstance3D
		var specs: Array = node.get_meta("home_doors")
		var nid := node.get_instance_id()
		for i in specs.size():
			var sp: Array = specs[i]
			var xf: Transform3D = sp[0]
			var d := pos.distance_to(xf.origin)
			var id := "%d:%d" % [nid, i]
			if active.has(id):
				var door: Node3D = active[id][0]
				if d < DESPAWN or (is_instance_valid(door) and bool(door.get("is_open"))):
					seen[id] = true
					_sync(active[id])
				continue
			if d < SPAWN:
				var door := HomeDoor.new()
				door.name = "HomeDoor_%s" % sp[3]
				door.configure(sp[1], sp[2], sp[3])
				door.set_meta("residential", true)
				node.add_child(door)
				door.global_transform = xf
				load("res://world/city/CityParts.gd").set_layer(door, 2)
				var leaf_xf := Transform3D.IDENTITY
				if leaves and int(sp[4]) < leaves.multimesh.instance_count:
					leaf_xf = leaves.multimesh.get_instance_transform(int(sp[4]))
				active[id] = [door, leaves, int(sp[4]), leaf_xf, true]
				_sync(active[id])
				seen[id] = true
	for id in active.keys():
		if seen.has(id):
			continue
		var e: Array = active[id]
		if is_instance_valid(e[0]):
			(e[0] as Node).queue_free()
		if is_instance_valid(e[1]):
			(e[1] as MultiMeshInstance3D).multimesh.set_instance_transform(e[2], e[3])
		active.erase(id)


## Закрыта — видна створка (шейдер города), створка настоящей двери скрыта; открыта — наоборот.
func _sync(e: Array) -> void:
	var door: Node3D = e[0]
	if not is_instance_valid(door):
		return
	var shut := not bool(door.get("is_open")) and not bool(door.get("is_animating"))
	if bool(e[4]) == shut and door.has_meta("synced"):
		return
	door.set_meta("synced", true)
	e[4] = shut
	var hinge := door.get_node_or_null("Hinge") as Node3D
	if hinge:
		for c in hinge.get_children():
			if c is VisualInstance3D:
				(c as VisualInstance3D).visible = not shut
	if is_instance_valid(e[1]):
		var lt: Transform3D = e[3]
		(e[1] as MultiMeshInstance3D).multimesh.set_instance_transform(e[2], lt if shut else Transform3D(Basis.from_scale(Vector3.ONE * 0.001), lt.origin))
