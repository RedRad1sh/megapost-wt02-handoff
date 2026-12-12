extends Area3D
## Триггер только у размеченного стояка; горизонтальные полосы и обычные трубы не захватывают курьера.
var bottom_local := Vector3.ZERO
var top_local := Vector3.UP
var face_local := Vector3.BACK
## Feet on a real upper deck, not the decorative end of the cylinder.
## An older/descent-only placement need not provide a dismount.
var landing_local := Vector3.INF

func configure(bottom: Vector3, top: Vector3, facing: Vector3, landing := Vector3.INF) -> void:
	bottom_local = bottom
	top_local = top
	face_local = Vector3(facing.x,0.0,facing.z).normalized()
	landing_local = landing

func _ready() -> void:
	collision_layer = 0 # Не закрывает InteractRay и лучи моторики.
	collision_mask = 1
	monitorable = false
	var hit := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.21
	shape.height = maxf(0.1,top_local.y-bottom_local.y+0.70)
	hit.position = (bottom_local+top_local)*0.5
	hit.shape = shape
	add_child(hit)
	body_entered.connect(_entered)
	body_exited.connect(_left)

func _entered(body:Node3D) -> void:
	if body.has_method(&"register_downpipe"): body.call(&"register_downpipe",self,true)

func _left(body:Node3D) -> void:
	if body.has_method(&"register_downpipe"): body.call(&"register_downpipe",self,false)

func bottom_point() -> Vector3: return to_global(bottom_local)
func top_point() -> Vector3: return to_global(top_local)
func upper_landing() -> Vector3: return to_global(landing_local) if landing_local.is_finite() else Vector3.INF
func outward() -> Vector3: return (global_basis*face_local).normalized()
