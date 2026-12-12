extends SceneTree
## Postal fixtures must be real mounted lights, not emissive-only boxes.
## Run: Godot --headless --path <project> --script res://tools/test_postal_fixtures.gd

var _fails: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var node := Node3D.new()
	root.add_child(node)
	var station_batch = batch_script.new()
	builder._build_full_platform(node, station_batch, Vector3i.ZERO, Vector3.ZERO, Vector3(-8, 0, -8), false, Vector3.ZERO, 24.0)
	_check_station_supports(builder, batch_script)
	var bridge_batch = batch_script.new()
	var grid = load("res://world/gen/WorldGrid.gd")
	var bridge_a := Vector3i.ZERO
	var bridge_b := Vector3i(4, 0, 0)
	for x in range(-16, 17, 4):
		for z in range(-16, 17, 4):
			var candidate := Vector3i(x, 0, z)
			if grid.edge_kind(candidate, candidate + Vector3i(4, 0, 0)) == "bridge":
				bridge_a = candidate
				bridge_b = candidate + Vector3i(4, 0, 0)
	builder._build_horizontal_edge(bridge_batch, bridge_a, bridge_b, node)
	var local_batch = batch_script.new()
	builder._build_local_building_volumes(local_batch, Vector3i(1, 0, 1), Vector3i(1, 0, 1), Vector3(24.0, 0.0, 24.0), "СОРТИРОВКА")
	_check(bridge_batch.support_links.size() > 0, "bridge fixture build did not produce support links")
	_check(local_batch._instances.size() == 0, "local volume retains detached panel model instances")
	var mats = load("res://world/WorldMaterials.gd")
	_check(bridge_batch._boxes.get(mats.emissive_amber_dim(), []).is_empty(), "bridge retains emissive-only lamp boxes")
	_check(bridge_batch._boxes.get(mats.emissive_cyan(), []).is_empty(), "bridge retains emissive-only cyan boxes")
	_check(local_batch._boxes.get(mats.emissive_amber(), []).is_empty(), "local gallery retains emissive-only lamp boxes")
	var fixtures := node.get_tree().get_nodes_in_group("postal_luminaire")
	_check(fixtures.size() > 0, "no postal luminaires were created")
	for fixture: Node in fixtures:
		var lights := fixture.find_children("*", "Light3D", true, false)
		_check(lights.size() > 0, "fixture has no real Light3D")
		if lights.size() > 0:
			var light := lights[0] as Light3D
			_check(light.light_energy > 0.0, "fixture light has no energy")
			var range_ok := (light is OmniLight3D and (light as OmniLight3D).omni_range >= 4.0) or (light is SpotLight3D and (light as SpotLight3D).spot_range >= 4.0)
			_check(range_ok, "fixture light range is too short")
		_check(fixture.get_meta("role", "") != "", "fixture has no role metadata")
		_check(fixture.get_meta("light_path", "") != "", "fixture has no light path metadata")
		_check(fixture.get_meta("mount_position", Vector3.INF) != Vector3.INF, "fixture has no mount position metadata")
		_check(fixture.find_children("*", "MeshInstance3D", true, false).size() > 0, "fixture has no housing mesh")
		_check(fixture.get_meta("mount_link", {}) is Dictionary and not (fixture.get_meta("mount_link", {}) as Dictionary).is_empty(), "fixture has no mount link")
	node.free()
	await process_frame
	if _fails.is_empty():
		print("POSTAL FIXTURES PASS")
		quit(0)
	else:
		print("POSTAL FIXTURES FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)

func _check_station_supports(builder, batch_script) -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	for upper in [false, true]:
		for elevator in [false, true]:
			var parent := Node3D.new()
			root.add_child(parent)
			var batch = batch_script.new()
			var cell := Vector3i(0, grid.MAX_BACKBONE_TIER_Y if upper else 0, 0)
			var offset := Vector3(48, 96, -48)
			builder._build_full_platform(parent, batch, cell, offset, Vector3(-8, 0, -8), elevator, Vector3(8, 0, 8), 24.0)
			var pylons: Array[Vector3] = []
			for shape in batch._shapes:
				var size: Vector3 = shape[1]
				if is_equal_approx(size.x, 2.5) and is_equal_approx(size.z, 2.5):
					var center: Vector3 = shape[0].origin - offset
					pylons.append(center)
					_check(is_equal_approx(absf(center.x), 13.2) and is_equal_approx(absf(center.z), 13.2), "station pylon is not outside reserved corner lanes")
					_check(is_equal_approx(size.y, 2.4 if upper else 26.0), "station pylon height changed")
			_check(pylons.size() == 4, "station must retain all four pylons (upper=%s elevator=%s)" % [upper, elevator])
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var present := false
					for center in pylons:
						present = present or center.is_equal_approx(Vector3(sx * 13.2, 0.2 if upper else 11.0, sz * 13.2))
					_check(present, "station is missing a distinct fixed-alignment corner")
			var links: Array[Dictionary] = []
			for link: Dictionary in batch.support_links:
				if link.kind != "beam" or not str(link.role).begins_with("station_"):
					continue
				links.append(link)
				# Check real emitted geometry, not just descriptive support metadata.
				var found := false
				for boxes in batch._boxes.values():
					for box in boxes:
						var xf: Transform3D = box[0]
						var half: Vector3 = box[1] * 0.5
						if (xf * Vector3(0, -half.y, 0)).is_equal_approx(link.from) and (xf * Vector3(0, half.y, 0)).is_equal_approx(link.to):
							found = true
							var bounds := xf * AABB(-half, half * 2.0)
							for corridor in [AABB(Vector3(-11, 0, -2.1), Vector3(22, 3.2, 4.2)), AABB(Vector3(-2.1, 0, -11), Vector3(4.2, 3.2, 22))]:
								_check(not bounds.intersects(AABB(offset + corridor.position, corridor.size)), "station support obstructs walking corridor")
							_check(not bounds.intersects(AABB(offset + Vector3(-9.5, -24, -9.5), Vector3(3, 48, 3))), "station support obstructs corner ladder shaft")
							if elevator:
								_check(not bounds.intersects(AABB(offset + Vector3(4.5, -24, 4.5), Vector3(7, 48, 7))), "station support obstructs elevator shaft")
							for lane in [Vector3(-2, 0, -7.2), Vector3(2, 0, -7.2), Vector3(-2, 0, 7.2), Vector3(2, 0, 7.2), Vector3(2.9, 0, -5.6)]:
								_check(not bounds.intersects(AABB(offset + lane - Vector3(0.9, 0, 0.9), Vector3(1.8, 24, 1.8))), "station support obstructs incoming ladder")
				_check(found, "station support endpoints have no matching beam geometry")
			var mount := offset + Vector3(0, 6, 0)
			var fixture_anchor_found := false
			for child in parent.get_children():
				if child.get_meta("role", "") == "station_hub":
					var mount_link: Dictionary = child.get_meta("mount_link", {})
					fixture_anchor_found = (mount_link.get("from", Vector3.INF) as Vector3).is_equal_approx(mount)
			_check(fixture_anchor_found, "support network must meet the actual station fixture anchor")
			var reached: Array[Vector3] = [mount]
			for iteration in range(links.size() + 1):
				for link in links:
					for pair in [[link.from, link.to], [link.to, link.from]]:
						if reached.has(pair[0]) and not reached.has(pair[1]):
							reached.append(pair[1])
			for pylon in pylons:
				var connected := false
				var floor_connected := false
				var bounds := AABB(offset + pylon - Vector3(1.25, 1.2 if upper else 13.0, 1.25), Vector3(2.5, 2.4 if upper else 26.0, 2.5))
				for point in reached:
					connected = connected or bounds.has_point(point)
				for link in links:
					var start: Vector3 = link.from - offset
					if link.role != "station_brace" or absf(start.x) > 11.0 or absf(start.z) > 11.0 or start.y >= -0.9:
						continue
					floor_connected = floor_connected or bounds.has_point(link.to)
					for continuation in links:
						if continuation.role == "station_brace" and continuation.from == link.to and bounds.has_point(continuation.to):
							floor_connected = true
				_check(connected, "lamp mount has no connected beam path to pylon")
				_check(floor_connected, "pylon brace does not reach platform edge")
			parent.free()
	# Inspect the actual mesh vertices' bounds for a standalone short pylon.
	var kit = load("res://world/gen/StationStructureKit.gd").new()
	var short_parent := Node3D.new()
	kit.pylon(Vector3(0, 0.2, 0), 2.4)
	kit.commit(short_parent)
	for mesh: MeshInstance3D in short_parent.get_children():
		var bounds := mesh.mesh.get_aabb()
		_check(bounds.position.y >= -1.001 and bounds.end.y <= 1.401, "short pylon has floating geometry outside its actual height: %s" % bounds)
	short_parent.free()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)
