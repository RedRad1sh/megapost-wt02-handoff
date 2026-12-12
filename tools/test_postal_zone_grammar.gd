extends SceneTree
## Structural grammar for postal zones, not a visual acceptance test.
## Run: Godot --headless --path <project> --script res://tools/test_postal_zone_grammar.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	_check(grid.has_method("postal_zone"), "postal_zone() is missing")
	_check(grid.has_method("postal_zone_profile"), "postal_zone_profile() is missing")
	_check(grid.has_method("zone_transition_kind"), "zone_transition_kind() is missing")
	if not grid.has_method("postal_zone") or not grid.has_method("postal_zone_profile"):
		_finish()
		return
	_check(grid.postal_zone(Vector3i(0, -150, 0)) == "LOWER_TRANSIT", "lower transit is not assigned")
	_check(grid.postal_zone(Vector3i(0, -60, 0)) == "HEAVY_SORTING", "heavy sorting is not assigned")
	_check(grid.postal_zone(Vector3i(0, 0, 0)) == "RESIDENTIAL_SERVICE", "residential service is not assigned")
	_check(grid.postal_zone(Vector3i(0, 30, 0)) == "MACHINE_CORE", "machine core is not assigned")
	_check(grid.postal_zone(Vector3i(0, 60, 0)) == "ARCHIVE_ADMIN", "archive admin is not assigned")
	_check(grid.postal_zone(Vector3i(0, 75, 0)) == "UPPER_NETWORK", "upper network is not assigned")
	_check(grid.postal_zone(Vector3i(96, 0, 96)) == grid.postal_zone(Vector3i(0, 0, 0)), "horizontal cells lost the residential band")
	_check(grid.postal_zone_profile(Vector3i(96, 0, 96))["mass_profile"] != grid.postal_zone_profile(Vector3i(0, 0, 0))["mass_profile"], "horizontal mass variation is absent")
	for cell: Vector3i in [Vector3i(0, -150, 0), Vector3i(0, -60, 0), Vector3i(0, 0, 0), Vector3i(0, 30, 0), Vector3i(0, 60, 0), Vector3i(0, 75, 0), Vector3i(96, 0, 96)]:
		var profile: Dictionary = grid.postal_zone_profile(cell)
		for key: String in ["name", "district", "vertical_band", "density", "mass_profile", "infrastructure"]:
			_check(profile.has(key), "zone profile lacks %s at %s" % [key, cell])
		_check(not String(profile.get("infrastructure", "")).is_empty(), "zone has no postal infrastructure at %s" % cell)
	_check(grid.zone_transition_kind(Vector3i(0, 0, 0), Vector3i(0, 3, 0)) != "", "vertical transition is not classified")
	_check(grid.zone_transition_kind(Vector3i(0, 0, 0), Vector3i(96, 0, 96)) != "", "horizontal transition is not classified")
	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("POSTAL ZONE GRAMMAR PASS")
		quit(0)
	else:
		print("POSTAL ZONE GRAMMAR FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
