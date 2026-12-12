class_name ReceivingCell
extends Node3D
## Приёмная ячейка назначения: паллет с зоной сброса, табличка с адресом и терминал автомата.
## configure(cell) задаёт адрес и регистрирует ячейку в WorldStreamer (выгрузка её не трогает).
## Начало узла — уровень пола; всё стоит в пределах 3.5 м от него.

const _Grid := preload("res://world/gen/WorldGrid.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _ZoneScene := preload("res://world/interactables/DeliveryDropZone.tscn")

var cell: Vector3i = Vector3i.ZERO
var _zone: DeliveryDropZone
var _sign: MeshInstance3D
const Sign = preload("res://world/WorldSign.gd")


func _ready() -> void:
	_build()
	_apply_cell()


func configure(target_cell: Vector3i) -> void:
	cell = target_cell
	if is_inside_tree():
		_apply_cell()
	var streamer := get_tree().get_first_node_in_group("world_streamer") if is_inside_tree() else null
	if streamer and streamer.has_method("register_receiving_cell"):
		streamer.register_receiving_cell(cell)


func get_prompt_text() -> String:
	return "[E] Автомат приёма — %s" % _Grid.address(cell)


func interact_with_courier() -> void:
	var courier: Node = get_tree().get_first_node_in_group("player_courier")
	var parcel: ParcelData = courier.get("held_parcel_data") if courier else null
	if parcel != null and parcel.target_cell == cell and courier.has_method("throw_or_drop_held_object"):
		courier.call("throw_or_drop_held_object", 1.2)
		return
	GameManager.status_message.emit("Автомат приёма %s. Оставьте посылку на паллете." % _Grid.address(cell))


func _apply_cell() -> void:
	if _zone:
		_zone.configure_cell(cell)
	if _sign:
		_sign.mesh.text = "RECEIVING\n%s" % Sign.address(_Grid.address(cell))


func _build() -> void:
	var pallet := StaticBody3D.new()
	pallet.name = "Pallet"
	add_child(pallet)
	_box(pallet, Vector3(0, 0.07, 0), Vector3(2.4, 0.14, 2.4), _Mats.steel(), true)
	_zone = _ZoneScene.instantiate() as DeliveryDropZone
	_zone.name = "DropZone"
	add_child(_zone)
	var terminal := StaticBody3D.new()
	terminal.name = "MachineTerminal"
	terminal.position = Vector3(2.4, 0, -1.2)
	terminal.set_script(load("res://world/interactables/ReceivingTerminal.gd"))
	add_child(terminal)
	_box(terminal, Vector3(0, 0.9, 0), Vector3(1.0, 1.8, 0.8), _Mats.dark_steel(), true)
	_box(terminal, Vector3(-0.42, 1.25, 0), Vector3(0.06, 0.5, 0.6), _Mats.emissive_amber(), false)
	_sign = Sign.create(terminal, "RECEIVING\n%s" % Sign.address(_Grid.address(cell)), Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0.45)), Vector2(0.88, 0.50), "AddressPlate")


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, collide: bool) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if collide and parent is CollisionObject3D:
		var shape := BoxShape3D.new()
		shape.size = size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = pos
		parent.add_child(cs)
