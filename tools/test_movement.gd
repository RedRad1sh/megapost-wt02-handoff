extends SceneTree
## Headless test for player traversal (Task 4): mantle, crouch, ladder, limp, deep-fall recovery.
## Run: Godot --headless --path <project> --script res://tools/test_movement.gd
## Prints "MOVEMENT PASS" (exit 0) or "MOVEMENT FAIL <reasons>" (exit 1).
## Классы проекта по имени не упоминаются: скрипт компилируется до автозагрузок.

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _finish() -> void:
	for a in ["move_forward", "jump", "crouch", "sprint"]:
		if InputMap.has_action(a):
			Input.action_release(a)
	if _fails.is_empty():
		print("MOVEMENT PASS")
		quit(0)
	else:
		print("MOVEMENT FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 30)))
		quit(1)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _box(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)


func _close_dialogue() -> void:
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")


func _capsule_height(p: Node) -> float:
	var cs := p.get_node("CollisionShape3D") as CollisionShape3D
	return (cs.shape as CapsuleShape3D).height


func _run() -> void:
	await _sandbox_checks()
	await _recovery_check()
	_finish()


## Песочница без мира: пол, препятствие 1.2 м, низкий потолок, лестница.
func _sandbox_checks() -> void:
	var world := Node3D.new()
	world.name = "MoveSandbox"
	root.add_child(world)
	_box(world, Vector3(0, -0.5, 0), Vector3(60, 1, 60))           # пол, верх y=0
	_box(world, Vector3(0, 0.6, -3.0), Vector3(4, 1.2, 2))          # препятствие 1.2 м перед игроком (-Z)
	_box(world, Vector3(12, 1.2 + 0.25, 0), Vector3(4, 0.5, 6))     # низкий потолок: низ на 1.2 м
	_box(world, Vector3(20, 0.775, -3.0), Vector3(4, 1.55, 2))      # 1.55 м: прыжком (≈1.1 м) не взять, только mantle
	_box(world, Vector3(28, 2.0, -3.0), Vector3(4, 4.0, 2))         # 4.0 м: выше предела хвата за уступ (2.35 м)
	var ladder_scene = load("res://world/interactables/Ladder.tscn")
	var ladder: Node3D = ladder_scene.instantiate()
	ladder.set("height", 10.0)
	ladder.position = Vector3(-12, 0, 0)
	world.add_child(ladder)
	var player := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	player.position = Vector3(0, 0.05, 0)
	world.add_child(player)
	await _frames(4)
	_close_dialogue()
	await _frames(10)
	for m in ["recover_from_fall", "mantle_available"]:
		_check(player.has_method(m), "player missing %s()" % m)
	for prop in ["crouching", "last_safe_position"]:
		_check(prop in player, "player missing property %s" % prop)
	if not _fails.is_empty():
		return
	_check(InputMap.has_action("crouch"), "no 'crouch' input action")

	# Mantle: вперёд + прыжок у препятствия 1.2 м -> игрок наверху.
	Input.action_press("move_forward")
	Input.action_press("jump")
	var climbed := false
	for _i in 120:
		await physics_frame
		if player.global_position.y > 1.1 and player.global_position.z < -2.1:
			climbed = true
			break
	Input.action_release("jump")
	Input.action_release("move_forward")
	_check(climbed, "mantle failed: player at %s" % player.global_position)
	await _frames(20)
	_check(await _try_climb(player, Vector3(20, 0.05, 0), 1.45), "mantle onto 1.55 m failed: player at %s" % player.global_position)
	_check(not await _try_climb(player, Vector3(28, 0.05, 0), 3.6), "climbed a 4.0 m wall (above ledge-grab limit)")

	# Crouch: высота капсулы 1.0 м и обратно; под низким потолком встать нельзя.
	player.global_position = Vector3(0, 0.05, 6)
	player.velocity = Vector3.ZERO
	await _frames(10)
	_check(absf(_capsule_height(player) - 1.85) < 0.01, "standing capsule height %.2f != 1.85" % _capsule_height(player))
	Input.action_press("crouch")
	await _frames(6)
	_check(bool(player.get("crouching")), "crouch action did not set crouching")
	_check(absf(_capsule_height(player) - 1.0) < 0.01, "crouched capsule height %.2f != 1.0" % _capsule_height(player))
	player.global_position = Vector3(12, 0.05, 0)
	await _frames(6)
	Input.action_release("crouch")
	await _frames(10)
	_check(bool(player.get("crouching")), "player stood up under a 1.2 m ceiling")
	player.global_position = Vector3(0, 0.05, 6)
	await _frames(10)
	_check(not bool(player.get("crouching")) and absf(_capsule_height(player) - 1.85) < 0.01, "player did not stand up in open space")

	# Ladder: вперёд у лестницы -> подъём.
	player.global_position = Vector3(-12, 0.05, 0.3)
	player.velocity = Vector3.ZERO
	await _frames(6)
	Input.action_press("move_forward")
	await _frames(90)
	Input.action_release("move_forward")
	_check(player.global_position.y > 3.0, "ladder climb failed: y=%.2f" % player.global_position.y)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(90)
	_check(player.global_position.y < 0.5, "jump did not release the ladder (y=%.2f)" % player.global_position.y)

	# Падение с 12 м -> хромота: скорость ходьбы вдвое ниже.
	player.global_position = Vector3(6, 12.0, 6)
	player.velocity = Vector3.ZERO
	await _frames(150)
	_check(player.is_on_floor(), "player did not land after 12 m drop")
	_check(float(player.get("limp_time_left")) > 1.0, "no limp after 12 m drop (limp_time_left=%s)" % player.get("limp_time_left"))
	# Падение выше 5.3 м без кувырка даёт жёсткую посадку на 1.8 с (FallingLandHard) — ждём её конца.
	var parkour_state = player.get("parkour").state
	var waited := 0
	while int(parkour_state) == int(player.get("parkour").S.HARD_LANDING) and waited < 200:
		await physics_frame
		parkour_state = player.get("parkour").state
		waited += 1
	_check(waited > 0 and int(parkour_state) == int(player.get("parkour").S.GROUND), "hard landing did not release control")
	Input.action_press("move_forward")
	await _frames(30)
	var hs := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_forward")
	_check(hs > 0.5 and hs <= 3.4 * 0.5 + 0.05, "limp speed %.2f not ~half of walk" % hs)
	await _frames(200)
	_check(float(player.get("limp_time_left")) <= 0.0, "limp lasted longer than 3 s")
	world.queue_free()
	await _frames(4)


## Вперёд + прыжок у препятствия; true, если верх курьера поднялся выше top_y за стеной.
func _try_climb(player: CharacterBody3D, start: Vector3, top_y: float) -> bool:
	player.global_position = start
	player.velocity = Vector3.ZERO
	await _frames(8)
	Input.action_press("move_forward")
	Input.action_press("jump")
	var ok := false
	for _i in 120:
		await physics_frame
		if player.global_position.y > top_y and player.global_position.z < -2.1:
			ok = true
			break
	Input.action_release("jump")
	Input.action_release("move_forward")
	await _frames(20)
	return ok


## Падение глубже 60 м ниже последнего пола -> восстановление на полу узла с посылкой.
func _recovery_check() -> void:
	if not _fails.is_empty():
		return
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	# Player physics stays paused behind the startup cover; wait for the spawn gate, not a frame count.
	var streamer := game.get_node("WorldStreamer")
	var gate_deadline := Time.get_ticks_msec() + 40000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < gate_deadline:
		await process_frame
	_check(bool(streamer.get("stream_ready")), "spawn gate did not open")
	await _frames(30)
	_close_dialogue()
	await _frames(30)
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	_check(courier.is_on_floor(), "player not grounded at home before fall test")
	var safe0: Vector3 = courier.get("last_safe_position")
	_check(absf(safe0.y - courier.global_position.y) < 0.5, "last_safe_position not recorded on floor (%s)" % safe0)
	var parcel = load("res://core/ParcelData.gd").new()
	parcel.id = "TEST-884"
	courier.call("give_new_parcel_to_hands", parcel)
	var gm := root.get_node("GameManager")
	gm.set("active_parcel", parcel)
	courier.global_position = Vector3(1000, safe0.y - 70.0, 1000)
	courier.velocity = Vector3.ZERO
	await _frames(240)
	var space := courier.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(courier.global_position + Vector3.UP, courier.global_position + Vector3.DOWN * 2.0)
	q.exclude = [courier.get_rid()]
	_check(not space.intersect_ray(q).is_empty(), "no floor under player after recovery (%s)" % courier.global_position)
	_check(courier.is_on_floor(), "player not grounded after recovery (%s)" % courier.global_position)
	_check(courier.global_position.distance_to(Vector3(1000, safe0.y - 70.0, 1000)) < 120.0, "recovery jumped far from the fall point (%s)" % courier.global_position)
	_check(courier.get("held_parcel_data") == parcel, "held parcel lost after recovery")
	_check(gm.get("active_parcel") == parcel, "active parcel cleared after recovery")
	var fade := courier.get_node_or_null("FadeLayer/FadeRect") as ColorRect
	_check(fade != null and fade.color.a < 0.05, "fade overlay missing or still dark after recovery")
	game.queue_free()
	await _frames(4)
