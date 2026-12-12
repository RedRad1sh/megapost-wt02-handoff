extends SceneTree
## Headless test for world/gen/WorldGrid.gd.
## Run: Godot --headless --path <project> --script res://tools/test_grid.gd
## Prints "GRID PASS" (exit 0) or "GRID FAIL <reasons>" (exit 1).

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _fsnap(v: int, step: int) -> int:
	return floori(float(v) / float(step)) * step


func _initialize() -> void:
	var Grid = load("res://world/gen/WorldGrid.gd")
	if Grid == null:
		print("GRID FAIL could not load res://world/gen/WorldGrid.gd")
		quit(1)
		return

	# --- constants
	_check(Grid.WORLD_SEED == 418273, "WORLD_SEED != 418273")
	_check(Grid.CELL_SIZE == Vector3(24, 8, 24), "CELL_SIZE wrong")

	# --- backbone predicate
	_check(Grid.is_backbone(Vector3i(0, 0, 0)), "origin not backbone")
	_check(Grid.is_backbone(Vector3i(4, 3, -4)), "(4,3,-4) not backbone")
	_check(not Grid.is_backbone(Vector3i(1, 0, 0)), "(1,0,0) is backbone")
	_check(not Grid.is_backbone(Vector3i(0, 1, 0)), "(0,1,0) is backbone")
	_check(Grid.is_backbone(Vector3i(-4, -3, -8)), "(-4,-3,-8) not backbone")

	# --- node_pos
	_check(Grid.node_pos(Vector3i(1, 2, -3)) == Vector3(24, 16, -72), "node_pos wrong")

	# --- edges
	var e0: Array = Grid.edges(Vector3i.ZERO)
	_check(e0.size() == 6, "edges(origin) size %d != 6" % e0.size())
	for d in [Vector3i(4, 0, 0), Vector3i(-4, 0, 0), Vector3i(0, 0, 4), Vector3i(0, 0, -4), Vector3i(0, 3, 0), Vector3i(0, -3, 0)]:
		_check(e0.has(d), "edges(origin) missing %s" % d)
	var en: Array = Grid.edges(Vector3i(-4, 0, 0))
	_check(en.has(Vector3i(-8, 0, 0)), "edges(-4,0,0) missing (-8,0,0)")
	var enb: Array = Grid.edges(Vector3i(-3, 1, -5))
	_check(enb.size() >= 2, "non-backbone edges < 2")
	_check(enb.has(Vector3i(-4, 0, -8)), "non-backbone (-3,1,-5) not attached to (-4,0,-8)")
	for c in enb:
		_check(Grid.is_backbone(c), "non-backbone attachment %s not backbone" % c)

	# --- paths
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for i in range(200):
		var target := Vector3i(rng.randi_range(-60, 60), rng.randi_range(-18, 18), rng.randi_range(-60, 60))
		target = Vector3i(_fsnap(target.x, 4), _fsnap(target.y, 3), _fsnap(target.z, 4))
		var path: Array = Grid.find_path(Vector3i.ZERO, target)
		if path.is_empty():
			_check(false, "no path to %s" % target)
			continue
		_check(path[0] == Vector3i.ZERO and path[path.size() - 1] == target, "path endpoints wrong for %s" % target)
		for k in range(path.size() - 1):
			if not Grid.edges(path[k]).has(path[k + 1]):
				_check(false, "path step %s->%s not an edge" % [path[k], path[k + 1]])
				break

	# --- determinism
	var probes := [Vector3i(0, 0, 0), Vector3i(13, -7, 22), Vector3i(-40, 9, 3), Vector3i(-1, -1, -1), Vector3i(400, 30, -260)]
	for p in probes:
		_check(Grid.district(p) == Grid.district(p), "district nondeterministic at %s" % p)
		_check(Grid.address(p) == Grid.address(p), "address nondeterministic at %s" % p)
		_check(Grid.hash3(p, 5) == Grid.hash3(p, 5), "hash3 nondeterministic at %s" % p)
		_check(Grid.hash3(p, 5) >= 0, "hash3 negative at %s" % p)
		var q: Vector3i = p + Vector3i(4, 0, 0)
		_check(Grid.edge_kind(p, q) == Grid.edge_kind(q, p), "edge_kind not symmetric at %s" % p)
		_check(Grid.edge_kind(p, q) == Grid.edge_kind(p, q), "edge_kind nondeterministic at %s" % p)
	_check(Grid.edge_kind(Vector3i.ZERO, Vector3i(0, 3, 0)) == "shaft", "vertical edge not shaft")
	var kinds := ["gallery", "bridge", "tunnel", "pipe"]
	for i in range(50):
		var a := Vector3i(i * 4, 0, -i * 4)
		var k: String = Grid.edge_kind(a, a + Vector3i(0, 0, 4))
		_check(kinds.has(k), "bad horizontal edge kind '%s'" % k)

	# --- address format
	var addr: String = Grid.address(Vector3i(13, -7, 22))
	var re := RegEx.new()
	re.compile("^БП-\\d{4}/[+-]\\d{4}-\\d{5}$")
	_check(re.search(addr) != null, "address format wrong: '%s'" % addr)
	_check(Grid.address(Vector3i(1, 0, 0)) != Grid.address(Vector3i(2, 0, 0)), "addresses not unique")

	# --- districts
	_check(Grid.district(Vector3i.ZERO) == "ЖИЛОЙ", "home district is '%s'" % Grid.district(Vector3i.ZERO))
	_check(Grid.district(Vector3i(3, 5, 3)) == "ЖИЛОЙ", "home macroblock interior not ЖИЛОЙ")
	var names := ["ЖИЛОЙ", "СОРТИРОВКА", "АРХИВ", "ПНЕВМОМАГИСТРАЛЬ", "КОЛОДЕЦ", "МОНОЛИТ", "МАШИННЫЙ ЗАЛ"]
	var well := 0
	var seen := {}
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 1234
	for i in range(300):
		var m := Vector3i(rng2.randi_range(-50, 50), rng2.randi_range(-10, 10), rng2.randi_range(-50, 50))
		var d: String = Grid.district(Vector3i(m.x * 4, m.y * 6, m.z * 4))
		_check(names.has(d), "unknown district '%s'" % d)
		seen[d] = true
		if d == "КОЛОДЕЦ":
			well += 1
	var frac := float(well) / 300.0
	_check(frac >= 0.25 and frac <= 0.5, "КОЛОДЕЦ fraction %.3f outside [0.25,0.5]" % frac)
	_check(seen.size() >= 5, "only %d district kinds seen" % seen.size())

	# --- destination
	for s in range(20):
		var dst: Vector3i = Grid.choose_destination(s * 7919 + 3)
		_check(dst == Grid.choose_destination(s * 7919 + 3), "choose_destination nondeterministic")
		_check(Grid.is_backbone(dst), "destination %s not backbone" % dst)
		var dist: float = Grid.node_pos(dst).length()
		_check(dist >= 600.0 and dist <= 1500.0, "destination %s distance %.1f out of range" % [dst, dist])
		_check(dst.y >= Grid.MIN_BACKBONE_TIER_Y and dst.y <= Grid.MAX_BACKBONE_TIER_Y, "destination %s tier outside world bounds" % dst)

	if _fails.is_empty():
		print("GRID PASS")
		quit(0)
	else:
		print("GRID FAIL ", "; ".join(_fails))
		quit(1)
