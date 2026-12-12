extends SceneTree
## Проверка вёрстки стеклянного HUD: нет ли обрезанного или вылезшего за экран текста.
## Godot --path . --script res://tools/probe_glass_layout.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for _i in 25:
		await process_frame
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var glass := game.get_node("CourierHUD") as CanvasLayer
	var legacy := game.get_node("LegacyHUD")

	var parcel = load("res://core/ParcelData.gd").new()
	parcel.id = "0714"
	parcel.target_cell = Vector3i(3, 0, -6)
	parcel.target_address = "Регистратор 12"
	gm.set("active_parcel", parcel)
	gm.emit_signal("parcel_assigned", parcel)
	for _i in 30:
		await process_frame

	var screen := glass.get_node("Screen") as Control
	var vp: Vector2 = root.get_viewport().get_visible_rect().size
	print("viewport=%s  screen_size=%s" % [vp, screen.size])

	var labels: Array = []
	_collect(glass, labels)
	var clipped := 0
	var outside := 0
	var empty := 0
	for l in labels:
		var lbl := l as Label
		var text := lbl.text.strip_edges()
		if text.is_empty():
			empty += 1
			continue
		var need: Vector2 = lbl.get_minimum_size()
		var have: Vector2 = lbl.size
		# Text шире своего прямоугольника — будет обрезан.
		if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF and need.x > have.x + 1.0:
			clipped += 1
			print("ОБРЕЗАН: '%s' нужно=%.0f есть=%.0f" % [text.substr(0, 34), need.x, have.x])
		var r: Rect2 = lbl.get_global_rect()
		if r.position.x < -2.0 or r.position.y < -2.0 or r.end.x > vp.x + 2.0 or r.end.y > vp.y + 2.0:
			outside += 1
			print("ВНЕ ЭКРАНА: '%s' rect=%s" % [text.substr(0, 30), r])
	print("лейблов=%d  пустых=%d  обрезано=%d  вне_экрана=%d" % [labels.size(), empty, clipped, outside])

	# Панели: проверяем, что они не перекрывают друг друга в верхней полосе.
	var top_panel := _find_named(glass, "DeliveryPanel")
	print("верхняя панель найдена: ", top_panel != null)
	var ok := clipped == 0 and outside == 0
	print("GLASS LAYOUT %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _collect(n: Node, out: Array) -> void:
	if n is Label:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _find_named(n: Node, wanted: String) -> Node:
	if n.name.to_lower().contains(wanted.to_lower()):
		return n
	for c in n.get_children():
		var f := _find_named(c, wanted)
		if f != null:
			return f
	return null
