extends SceneTree
## Сверху вниз (с высоты 18 м) на гнездо самостроя: видно ли разнообразие планировки.
## И проверка: сколько хижин в гнезде, их отступы и повороты, что попадает в кадр.
const P := preload("res://world/city/CityPlan.gd")
const R := preload("res://world/city/CityResidential.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var hud := game.get_node_or_null("HUD")
	if hud:
		hud.visible = false
		for c in hud.get_children():
			if c is CanvasItem:
				(c as CanvasItem).visible = false
	courier.set_physics_process(false)
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	var shown := 0
	for radius in range(0, 12):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if shown >= 3 or maxi(absi(dx), absi(dz)) != radius:
					continue
				var k := Vector2i(dx, dz)
				for t in P.deck_tiers(k):
					for ns in R.nests(k, t):
						if shown >= 3 or (ns.huts as Array).size() < 3 or not ns.res:
							continue
						var b: AABB = ns.bounds
						var n: Vector3 = ns.n
						var c := b.get_center()
						var line := PackedStringArray()
						for h in ns.huts:
							line.append("L%d %.1fx%.1f yaw%.0f" % [h.level, h.w, h.d, rad_to_deg(float(h.yaw))])
						print("TOP %d lot=%s t=%d %s" % [shown, k, t, ", ".join(line)])
						courier.global_position = c + n * 10.0 + Vector3.UP * 14.0
						var d := c - (courier.global_position + Vector3.UP * 1.7)
						courier.rotation.y = atan2(-d.x, -d.z)
						cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
						ws._replan(true)
						t0 = Time.get_ticks_msec()
						while Time.get_ticks_msec() - t0 < 20000 and ws.pending_count() > 0:
							await process_frame
						for i in 30:
							await process_frame
						root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://captures/city_v4/29_shack_top_%d.png" % shown))
						shown += 1
	quit(0)
