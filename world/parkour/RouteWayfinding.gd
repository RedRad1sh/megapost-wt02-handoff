extends RefCounted
## Указатель только по запросу, без непрерывного обхода сцены и без постоянного HUD.
const KIT := preload("res://world/parkour/FacadeRouteKit.gd")

static func place_legend(parent: Node3D, route: Dictionary, origin: Vector3) -> void:
	if not route.starter: return
	var normal: Vector3 = route.normal
	var basis := Basis.looking_at(normal,Vector3.UP,true)
	var label := Label3D.new()
	label.name = "DepotRouteKey"
	label.text = "КУРЬЕРСКИЙ ХОД   /   01\n▬ ХВАТ     » ОТСКОК     ↕ ТРУБА [E]"
	label.font_size = 46
	label.pixel_size = 0.00525
	label.outline_size = 4
	label.modulate = Color("#f7f6e9")
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 28.0
	label.transform = Transform3D(basis,(route.legend_at as Vector3)-origin)
	parent.add_child(label)

static func toggle(streamer: Node3D) -> void:
	var existing := streamer.get_node_or_null("CourierRouteBeacon")
	if existing != null:
		existing.queue_free(); return
	var player := streamer.get("player") as Node3D
	if not is_instance_valid(player): return
	var best: Dictionary = {}; var near := INF
	var owner_chunk: Node3D
	var grips := false
	for data: Dictionary in streamer.get("walk").current.values():
		var holder: Node3D = data.node
		for key: StringName in [&"parkour_routes", &"facade_grip_routes"]:
			for r: Dictionary in holder.get_meta(key, []):
				var dist := player.global_position.distance_squared_to(r.entry)
				if dist < near:
					near=dist; best=r; owner_chunk=holder; grips=key==&"facade_grip_routes"
	var gm := streamer.get_node_or_null("/root/GameManager")
	if best.is_empty():
		if gm: gm.emit_signal(&"status_message","Размеченных ходов на загруженных галереях поблизости нет")
		return
	var label := Label3D.new(); label.name="CourierRouteBeacon"
	label.text="ФАСАДНЫЕ ЗАЦЕПЫ\nПРОБЕЛ / W — ВЫШЕ" if grips else "КУРЬЕРСКИЙ ХОД\n▬  ХВАТ   »  ОТСКОК   ↕  ТРУБА"
	label.modulate=KIT.GRAB; label.outline_size=8; label.font_size=32; label.pixel_size=0.0011
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED; label.fixed_size=true; label.no_depth_test=true; label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streamer.add_child(label); label.global_position=(best.entry as Vector3)+Vector3.UP*1.8
	# Removing the owning Walk chunk also clears the marker; never point at unloaded routes.
	owner_chunk.tree_exiting.connect(label.queue_free,CONNECT_ONE_SHOT)
	if gm:
		var hint := "Фасадные зацепы: %d м. Прыгни к нижней кромке. W или пробел — выше, Ctrl — отпустить." if grips else "Курьерский ход: %d м. Жёлтая кромка — хват, бирюзовые шевроны — отскок. Синяя труба: держать E, W — вверх, S — вниз."
		gm.emit_signal(&"status_message", hint % roundi(sqrt(near)))
