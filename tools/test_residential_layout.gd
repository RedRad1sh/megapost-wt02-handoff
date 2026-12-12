extends SceneTree

const PATH := "res://world/gen/ResidentialLayout.gd"
# Independent occupancy oracle: entries are (relative x, relative z, turns).
const EXPECTED := [
	[[0, 0, 0]],
	[[0, 0, 0], [1, 0, 0], [2, 0, 0]],
	[[0, 0, 0], [1, 0, 0], [1, 1, 1]],
	[[0, 0, 0], [1, 0, 0], [2, 0, 0], [0, 1, 1], [2, 1, 3]],
	[[0, 0, 0], [0, 1, 2]],
	[[0, 0, 0], [1, 0, 0], [1, 1, 0], [2, 1, 0]],
]
var failures := 0
var checks := 0
var layout: Script


func _initialize() -> void:
	if not FileAccess.file_exists(PATH):
		_check(false, "ResidentialLayout API is missing (expected RED before implementation)")
		_finish()
		return
	layout = load(PATH)
	if layout == null or not layout.has_method("plan") or not layout.has_method("section"):
		_check(false, "ResidentialLayout must expose plan and section")
		_finish()
		return
	for anchor in [Vector3i.ZERO, Vector3i(-17, -3, -29), Vector3i(21, 7, -8)]:
		for kind in range(6):
			_test_plan(anchor, kind)
	_test_seeded_appearance()
	_test_world_placement()
	_finish()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _finish() -> void:
	print("ResidentialLayout: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _adjacent(a: Vector3i, b: Vector3i) -> bool:
	return a.y == b.y and absi(a.x - b.x) + absi(a.z - b.z) == 1


func _test_plan(anchor: Vector3i, kind: int) -> void:
	var data: Dictionary = layout.plan(anchor, kind)
	_check(data.kind == kind and data.anchor == anchor, "plan identity")
	_check(data.name is String and not data.name.is_empty(), "named composition")
	_check(data.sections is Array and data.sections.is_typed() and data.sections.get_typed_builtin() == TYPE_DICTIONARY, "typed sections")
	_check(data.sections.size() == EXPECTED[kind].size() + (3 if kind == 3 else 0), "actual occupancy count for %d" % kind)
	var cells: Dictionary = {}
	for entry in EXPECTED[kind]:
		var cell := anchor + Vector3i(entry[0], 0, entry[1])
		var descriptor: Dictionary = layout.section(data, cell)
		_check(not descriptor.is_empty(), "expected occupied cell %s" % cell)
		if descriptor.is_empty():
			return
		_check(descriptor.cell == cell and descriptor.turns == entry[2], "cell and orientation")
		cells[cell] = descriptor
	if kind == 3:
		for offset: Vector3i in [Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(0, 1, 1)]:
			var descriptor: Dictionary = layout.section(data, anchor + offset)
			_check(not descriptor.is_empty(), "upper tier occupancy")
			cells[anchor + offset] = descriptor
	_check(layout.section(data, anchor + Vector3i(99, 1, 99)).is_empty(), "absent section")
	_check(layout.section({}, anchor).is_empty(), "empty plan lookup")
	var forward: Dictionary = {}
	var reverse: Dictionary = {}
	var order: Array = cells.keys()
	for cell in order:
		forward[cell] = layout.section(data, cell).duplicate(true)
	order.reverse()
	var rebuilt: Dictionary = layout.plan(anchor, kind)
	rebuilt.sections.reverse()
	for cell in order:
		reverse[cell] = layout.section(rebuilt, cell).duplicate(true)
	_check(forward == reverse, "forward/reverse deep descriptor equality")
	_check(data == layout.plan(anchor, kind), "repeat plan is independent of previous calls")
	for cell in cells:
		var s: Dictionary = cells[cell]
		for field in ["turns", "profile", "palette", "lower_doors"]:
			_check(s[field] is int, "integer parameter " + field)
		_check(s.turns >= 0 and s.turns <= 3, "turn range")
		_check(s.profile >= 0 and s.profile <= 4, "profile range")
		_check(s.palette >= 0 and s.palette <= 3, "palette range")
		_check(s.lower_doors in [2, 3], "entrance count")
		if kind == 0:
			_check(s.profile == 0 and s.palette == 0 and s.lower_doors == 2, "reference preserved")
		for field in ["links", "owned_links", "upper_links", "owned_upper_links"]:
			_check(s[field] is Array and s[field].is_typed() and s[field].get_typed_builtin() == TYPE_VECTOR3I, "typed cell links: " + field)
			var unique: Dictionary = {}
			for dst in s[field]:
				_check(cells.has(dst) and _adjacent(cell, dst), "link destination occupied cardinal neighbor")
				_check(not unique.has(dst), "no duplicate links")
				unique[dst] = true
		for dst in cells:
			var adjacent := _adjacent(cell, dst)
			var upper: bool = adjacent and (kind == 4 or (kind == 1 and cell.z == dst.z))
			_check(s.links.has(dst) == adjacent, "complete ground adjacency")
			_check(s.upper_links.has(dst) == upper, "exact upper topology")
			_check(s.owned_links.has(dst) == (adjacent and cell < dst), "lexicographic ground owner")
			_check(s.owned_upper_links.has(dst) == (upper and cell < dst), "lexicographic upper owner")
			for pair in [["links", "owned_links"], ["upper_links", "owned_upper_links"]]:
				if s[pair[0]].has(dst):
					_check(cells[dst][pair[0]].has(cell), "symmetric link")
					_check(int(s[pair[1]].has(dst)) + int(cells[dst][pair[1]].has(cell)) == 1, "exactly one owner")
	var visited := {anchor: true}
	var queue: Array[Vector3i] = [anchor]
	while not queue.is_empty():
		var current: Vector3i = queue.pop_front()
		var neighbors: Array = cells[current].links.duplicate()
		if cells[current].get("vertical_up", false):
			neighbors.append(current + Vector3i.UP)
		if cells[current].get("vertical_down", false):
			neighbors.append(current + Vector3i.DOWN)
		for dst in neighbors:
			if not visited.has(dst):
				visited[dst] = true
				queue.append(dst)
	_check(visited.size() == cells.size(), "BFS reaches every section")


func _test_world_placement() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var seen := {}
	var samples := [Vector3i.ZERO, Vector3i(0, -150, 0), Vector3i(0, 72, 0), Vector3i(0, 75, 0), Vector3i(0, -153, 0)]
	for x in range(-24, 25):
		for z in range(-24, 25):
			samples.append(Vector3i(x * 4, 0, z * 4))
	for block: Vector3i in samples:
		var data: Dictionary = layout.world_plan(block)
		var eligible: bool = block.y >= -150 and block.y < 75 and grid.district(block) == "ЖИЛОЙ"
		_check(not data.is_empty() == eligible, "world placement follows district and height bounds at %s" % block)
		if data.is_empty():
			continue
		seen[data.kind] = true
		_check(data == layout.world_plan(block), "world placement is stable after other neighborhoods")
		var accesses := 0
		for descriptor: Dictionary in data.sections:
			var cell: Vector3i = descriptor.cell
			var relative := cell - block
			_check(relative.x >= 1 and relative.x <= 3 and relative.z >= 0 and relative.z <= 2 and relative.y >= 0 and relative.y <= 1, "section footprint stays in the reserved neighborhood: %s" % cell)
			_check(not (relative.x == 2 and relative.z == 2), "residential gallery intersects the central macro tower: %s" % cell)
			_check(not (relative.y == 0 and relative.z == 0), "residential facade replaces the backbone street")
			_check(grid.district(cell) == "ЖИЛОЙ" and not grid.is_backbone(cell), "residential section replaces another district or station")
			for street: Vector3i in descriptor.street_links:
				_check(_adjacent(cell, street) and layout.section(data, street).is_empty(), "street access targets an adjacent ordinary floor")
				_check(grid.snap_backbone(street) == block, "street access crosses a district boundary")
				accesses += 1
		_check(accesses > 0, "residential composition has no street entrance")
	_check(seen.size() == 6, "production placement must use all six residential compositions")
	var home: Dictionary = layout.world_plan(Vector3i.ZERO)
	_check(home.kind == 1 and home.sections.size() == 3, "home street must contain a connected row of homes")
	var reference: Dictionary = layout.section(home, Vector3i(1, 0, 1))
	_check(reference.reference_apartment == 1 and reference.profile == 0 and reference.palette == 0 and reference.lower_doors == 2, "world placement lost the reference apartment")
	print("RESIDENTIAL WORLD PLACEMENT kinds=%s" % str(seen.keys()))


func _test_seeded_appearance() -> void:
	var selected: Dictionary = {}
	var profiles: Dictionary = {}
	var palettes: Dictionary = {}
	var entrances: Dictionary = {}
	for kind in range(1, 6):
		var appearances: Dictionary = {}
		for i in range(32):
			var anchor := Vector3i(i - 19, i % 7 - 3, 13 - i * 3)
			var automatic: Dictionary = layout.plan(anchor)
			_check(automatic.kind >= 0 and automatic.kind < 6, "automatic kind range")
			_check(automatic == layout.plan(anchor, automatic.kind), "automatic/explicit agreement")
			_check(automatic == layout.plan(anchor), "automatic deterministic")
			selected[automatic.kind] = true
			var s: Dictionary = layout.section(layout.plan(anchor, kind), anchor)
			appearances[Vector3i(s.profile, s.palette, s.lower_doors)] = true
			profiles[s.profile] = true
			palettes[s.palette] = true
			entrances[s.lower_doors] = true
		_check(appearances.size() > 1, "anchor seeds alter appearance for kind %d" % kind)
	_check(selected.size() == 6, "coordinate selection exercises all kinds")
	_check(profiles.size() == 5 and palettes.size() == 4 and entrances.size() == 2, "seeded appearance exercises all parameter values")
	# A changed world seed must affect both selection and appearance: compile an
	# in-memory copy with only the Grid dependency replaced, without editing files.
	var other_grid := GDScript.new()
	other_grid.source_code = FileAccess.get_file_as_string("res://world/gen/WorldGrid.gd").replace("class_name WorldGrid", "").replace("418273", "418274")
	_check(other_grid.reload() == OK, "alternate seed Grid compiles")
	var source := FileAccess.get_file_as_string(PATH).replace("class_name ResidentialLayout", "")
	source = source.replace('const Grid = preload("res://world/gen/WorldGrid.gd")', 'static var Grid: Script')
	var other_layout := GDScript.new()
	other_layout.source_code = source
	_check(other_layout.reload() == OK, "alternate seed planner compiles")
	other_layout.set("Grid", other_grid)
	var changed_kind := false
	var changed_appearance := false
	for i in range(32):
		var anchor := Vector3i(i - 16, -2, i * 3)
		changed_kind = changed_kind or layout.plan(anchor).kind != other_layout.plan(anchor).kind
		var a: Dictionary = layout.section(layout.plan(anchor, 2), anchor)
		var b: Dictionary = other_layout.section(other_layout.plan(anchor, 2), anchor)
		changed_appearance = changed_appearance or Vector3i(a.profile, a.palette, a.lower_doors) != Vector3i(b.profile, b.palette, b.lower_doors)
	_check(changed_kind and changed_appearance, "WORLD_SEED affects selection and appearance")
