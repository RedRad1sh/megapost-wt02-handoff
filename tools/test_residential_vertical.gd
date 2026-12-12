extends SceneTree

const Layout = preload("res://world/gen/ResidentialLayout.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var anchor := Vector3i(1, 0, 1)
	var plan := Layout.plan(anchor, 3)
	var upper_cells := [anchor + Vector3i(0, 1, 0), anchor + Vector3i(1, 1, 0), anchor + Vector3i(0, 1, 1)]
	for cell in upper_cells:
		if Layout.section(plan, cell).is_empty():
			errors.append("missing upper section " + str(cell))
	if not errors.is_empty():
		finish()
		return
	check(Layout.section(plan, upper_cells[1]).get("floors", 2) == 1, "middle wing does not step down to three floors")
	check(Layout.section(plan, anchor + Vector3i(2, 0, 0)).get("floors", 2) == 2, "low postal wing lost its two-floor silhouette")
	var host := Node3D.new()
	root.add_child(host)
	var builder = load("res://world/gen/CellBuilder.gd")
	var ladders: Array = []
	for section in plan.sections:
		var built: Dictionary = builder.build_cell(host, section.cell, false, plan)
		ladders.append_array(built.ladders)
	check(ladders.size() == 3, "vertical connections must be owned once by lower sections")
	await physics_frame
	await physics_frame
	var space := root.get_world_3d().direct_space_state
	for cell in upper_cells:
		var section := Layout.section(plan, cell)
		var basis := Basis(Vector3.UP, section.turns * PI * 0.5)
		var top := Vector3(cell) * Vector3(24, 8, 24) + basis * Vector3(5.5, 0, 5.5)
		var ray := PhysicsRayQueryParameters3D.create(top - Vector3.UP, top + Vector3.UP * 2)
		check(space.intersect_ray(ray).is_empty(), "upper landing seals ladder shaft " + str(cell))
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	host.add_child(player)
	player.set_physics_process(false)
	for ladder: Node3D in ladders:
		player.global_position = ladder.global_position + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		player.set("_ladder", ladder)
		for tick in 215:
			await physics_frame
			player._climb(1.0 / 60.0, Vector2(0, -1), Vector3.ZERO)
		check(player.global_position.y > ladder.global_position.y + 8.0, "courier cannot climb to next tier at %s reached %s" % [ladder.global_position, player.global_position])
		for tick in 65:
			await physics_frame
			player._climb(1.0 / 60.0, Vector2.ZERO, -ladder.global_basis.x)
		check((player.global_position - ladder.global_position).dot(-ladder.global_basis.x) > 1.0, "courier cannot leave ladder onto upper landing")
		player.global_position = ladder.global_position + Vector3.UP * 8.2
		player.velocity = Vector3.ZERO
		player.set("_ladder", ladder)
		for tick in 210:
			await physics_frame
			player._climb(1.0 / 60.0, Vector2(0, 1), Vector3.ZERO)
			if player.global_position.y < ladder.global_position.y + 0.2:
				break
		check(player.global_position.y < ladder.global_position.y + 0.2, "courier cannot descend to lower tier")
	for cell in upper_cells:
		var section := Layout.section(plan, cell)
		var orientation := Basis(Vector3.UP, section.turns * PI * 0.5)
		var origin := Vector3(cell) * Vector3(24, 8, 24)
		player.global_position = origin + orientation * Vector3(3.5, 0.05, 5.5)
		player.velocity = Vector3.ZERO
		var path := [Vector3(0, 0, 5.5), Vector3.ZERO, Vector3(0, 0, -2.45), Vector3(-1.1, 0, -2.45), Vector3(4.4, 0, -2.45)]
		if section.floors == 2:
			path.append_array([Vector3(0, 0, -2.45), Vector3.ZERO, Vector3(-5.85, 0, -0.85), Vector3(-5.85, 0, -2), Vector3(-5.85, 1.8, -5.6), Vector3(-5.85, 1.8, -6.55), Vector3(-7.5, 1.8, -6.55), Vector3(-7.5, 1.8, -5.6), Vector3(-7.5, 3.6, -2), Vector3(-7.5, 3.6, -1.35), Vector3(-4, 3.6, -1.35), Vector3(-0.5 if section.profile == 3 else -3.5, 3.6, -2.45)])
		for point in path:
			if not await walk(player, origin + orientation * point):
				break
	player.free()
	host.free()
	finish()

func walk(player: CharacterBody3D, target: Vector3) -> bool:
	for tick in 350:
		await physics_frame
		var delta := target - player.global_position
		delta.y = 0
		if delta.length() < 0.12:
			check(absf(player.global_position.y - target.y) < 0.2, "wrong upper floor height")
			return true
		if not player.is_on_floor():
			player.velocity.y -= 9.8 / 60.0
		var movement := delta.normalized() * 3.4
		player.velocity.x = movement.x
		player.velocity.z = movement.z
		player.move_and_slide()
	check(false, "upper route blocked toward %s at %s" % [target, player.global_position])
	return false

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func finish() -> void:
	print("RESIDENTIAL VERTICAL PASS" if errors.is_empty() else "RESIDENTIAL VERTICAL FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
