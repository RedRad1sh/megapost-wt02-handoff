extends SceneTree
## Sequential short structural/behavioral suite; preserves every child exit code and output.
## Run: Godot --headless --path <project> --script res://tools/test_postal_generation_suite.gd

const CASES: Array[Dictionary] = [
	{"script": "res://tools/test_grid.gd", "pass": "GRID PASS"},
	{"script": "res://tools/test_cell_build.gd", "pass": "CELLS PASS"},
		{"script": "res://tools/test_structural_supports.gd", "pass": "STRUCTURAL SUPPORTS PASS"},
		{"script": "res://tools/test_postal_fixtures.gd", "pass": "POSTAL FIXTURES PASS"},
		{"script": "res://tools/test_local_volume_clearance.gd", "pass": "LOCAL VOLUME CLEARANCE PASS"},
		{"script": "res://tools/test_district_boundaries.gd", "pass": "DISTRICT BOUNDARIES PASS"},
	{"script": "res://tools/test_vertical_world_contract.gd", "pass": "VERTICAL WORLD CONTRACT PASS"},
	{"script": "res://tools/test_vertical_traversal.gd", "pass": "VERTICAL TRAVERSAL PASS"},
	{"script": "res://tools/test_lower_endpoint_traversal.gd", "pass": "LOWER ENDPOINT TRAVERSAL PASS"},
	{"script": "res://tools/test_recovery_bounds.gd", "pass": "RECOVERY BOUNDS PASS"},
	{"script": "res://tools/test_stream_budget.gd", "pass": "STREAM BUDGET PASS"},
	{"script": "res://tools/test_postal_zone_grammar.gd", "pass": "POSTAL ZONE GRAMMAR PASS"},
	{"script": "res://tools/test_prop_collisions.gd", "pass": "PROP COLLISIONS PASS"},
	{"script": "res://tools/test_ladder_geometry.gd", "pass": "LADDER GEOMETRY PASS"},
	{"script": "res://tools/test_ladder_placement.gd", "pass": "LADDER PLACEMENT PASS"},
	{"script": "res://tools/test_terminal_platforms.gd", "pass": "TERMINAL PLATFORMS PASS"},
	{"script": "res://tools/test_highrise_profiles.gd", "pass": "HIGHRISE PROFILES PASS"},
	{"script": "res://tools/test_grappling_route.gd", "pass": "GRAPPLING ROUTE PASS"},
	{"script": "res://tools/test_observation_points.gd", "pass": "OBSERVATION POINTS PASS", "engine_args": ["--fixed-fps", "60"]},
		{"script": "res://tools/test_graphics_profile.gd", "pass": "LOW GRAPHICS PASS"},
		{"script": "res://tools/test_detail_profile.gd", "pass": "DETAIL PROFILE PASS"},
		{"script": "res://tools/test_readable_detail_lod.gd", "pass": "READABLE DETAIL LOD PASS"},
	{"script": "res://tools/test_residential_layout.gd", "pass": "RESIDENTIAL WORLD PLACEMENT"},
	{"script": "res://tools/test_residential_complex.gd", "pass": "RESIDENTIAL STREAM PASS", "engine_args": ["--fixed-fps", "60"], "script_args": ["--", "--streamed"]},
	{"script": "res://tools/test_spectator_mode.gd", "pass": "SPECTATOR PASS"},
	{"script": "res://tools/test_movement.gd", "pass": "MOVEMENT PASS"},
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	var runtime_error_tests := 0
	var executable := OS.get_executable_path()
	var project_path := ProjectSettings.globalize_path("res://")
	for case in CASES:
		var script_path: String = case["script"]
		print("SUITE RUN " + script_path)
		var output: Array = []
		var arguments: PackedStringArray = ["--headless", "--path", project_path, "--script", script_path]
		arguments.append_array(case.get("engine_args", []))
		arguments.append_array(case.get("script_args", []))
		var exit_code := OS.execute(executable, arguments, output, true)
		var combined := ""
		for chunk in output:
			var text := String(chunk)
			combined += text + "\n"
			print(text)
		var has_pass := combined.contains(String(case["pass"]))
		var has_runtime_errors := combined.contains("SCRIPT ERROR:") or combined.contains("ERROR:")
		if exit_code != 0 or not has_pass:
			failures += 1
		if has_runtime_errors:
			runtime_error_tests += 1
		print("SUITE RESULT script=%s exit=%d marker=%s runtime_errors=%s" % [script_path, exit_code, str(has_pass), str(has_runtime_errors)])
	if failures == 0 and runtime_error_tests == 0:
		print("POSTAL GENERATION SUITE PASS tests=%d failures=0 runtime_error_tests=0" % CASES.size())
		quit(0)
	else:
		print("POSTAL GENERATION SUITE FAIL tests=%d failures=%d runtime_error_tests=%d" % [CASES.size(), failures, runtime_error_tests])
		quit(1)
