class_name PhysicalParcel
extends RigidBody3D
## Посылка в мире: E — поднять, бросок/опускание — из рук курьера. Без классов опасности.

@export var parcel_data: ParcelData
@export var prop_display_name: String = "Почтовая посылка"

var is_delivered_settled: bool = false
var last_linear_speed: float = 0.0

func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_impact)
	_apply_visual_style()

func _physics_process(_delta: float) -> void:
	last_linear_speed = linear_velocity.length()

func _apply_visual_style() -> void:
	var box_mesh: CSGBox3D = get_node_or_null("VisualBox")
	if box_mesh == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ParcelData.CARDBOARD
	mat.roughness = 0.78
	box_mesh.material = mat

func get_prompt_text() -> String:
	if is_delivered_settled:
		return "Доставленная посылка (" + (parcel_data.id if parcel_data else prop_display_name) + ") — оставлена на паллете"
	if parcel_data != null:
		return "[E] Поднять посылку " + parcel_data.id + " → " + parcel_data.target_address
	return "[E] Поднять предмет: " + prop_display_name

func interact_with_courier() -> void:
	if is_delivered_settled:
		GameManager.status_message.emit("Эта посылка уже сдана и зарегистрирована на паллете.")
		return
	var player: Node = get_tree().get_first_node_in_group("player_courier")
	if player and player.has_method("pick_up_physical_object"):
		player.pick_up_physical_object(self)

func _on_body_impact(_body: Node) -> void:
	if last_linear_speed > 2.2:
		AudioDirector.play_tone_burst(190.0, 0.08)
