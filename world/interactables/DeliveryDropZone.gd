class_name DeliveryDropZone
extends Area3D
## Зона паллета приёмной ячейки: посылка, упавшая сюда, сдаётся через GameManager.deliver_parcel.
## Не та ячейка — без штрафа: посылка остаётся, табличка показывает верный адрес.

const _Grid := preload("res://world/gen/WorldGrid.gd")

@export var zone_cell: Vector3i = Vector3i.ZERO

const Sign = preload("res://world/WorldSign.gd")
var zone_label: MeshInstance3D
@onready var border_box: CSGBox3D = $ZonePadVisual
@onready var beacon_light: OmniLight3D = $ZoneLight

func _ready() -> void:
	zone_label = Sign.create(self, "PARCEL INTAKE", Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.19, 1.1)), Vector2(1.8, 0.35), "IntakePlate")
	body_entered.connect(_on_body_entered)
	_update_visuals()

func configure_cell(cell: Vector3i) -> void:
	zone_cell = cell
	if is_inside_tree():
		reset_visual_state()

func _update_visuals() -> void:
	if zone_label:
		zone_label.mesh.text = "PARCEL INTAKE"

func get_prompt_text() -> String:
	return "[E / ЛКМ / G] Оставить посылку на паллете (%s)" % _Grid.address(zone_cell)

func interact_with_courier() -> void:
	var courier: Node = get_tree().get_first_node_in_group("player_courier")
	if courier and courier.get("is_holding_something") and courier.has_method("throw_or_drop_held_object"):
		courier.call("throw_or_drop_held_object", 1.2)

func _on_body_entered(body: Node3D) -> void:
	if not (body is PhysicalParcel):
		return
	var pkg := body as PhysicalParcel
	if pkg.is_delivered_settled or pkg.parcel_data == null:
		return
	if GameManager.deliver_parcel(pkg.parcel_data, zone_cell):
		pkg.is_delivered_settled = true
		if beacon_light:
			beacon_light.light_color = Color(0.2, 1.0, 0.45)
			beacon_light.light_energy = 2.8
		GameManager.status_message.emit("Посылка принята: " + pkg.parcel_data.id)
	else:
		GameManager.status_message.emit("Неверный адрес: " + pkg.parcel_data.target_address)

func reset_visual_state() -> void:
	if beacon_light:
		beacon_light.light_color = Color(1.0, 0.82, 0.28)
		beacon_light.light_energy = 2.4
	_update_visuals()
