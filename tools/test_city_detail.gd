extends SceneTree
## Детализированность генерации города: фасады generic-клеток, кровельное оборудование,
## членение macro core. Инварианты проходов проверяются отдельными тестами; здесь — плотность детали.
## Run: Godot --headless --path <project> --script res://tools/test_city_detail.gd

const Grid := preload("res://world/gen/WorldGrid.gd")
var Builder: GDScript
var Streamer: GDScript
var Mats: GDScript
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _glass_boxes(batch) -> int:
	var warm = Mats.window_glass_warm()
	var cold = Mats.window_glass()
	var total := 0
	for mat in batch._boxes:
		if mat == warm or mat == cold:
			total += batch._boxes[mat].size()
	return total


func _roof_boxes(batch, cp: Vector3) -> int:
	var roof_mat = Mats.roof_membrane()
	var pipe_mat = Mats.mega_rust_pipe()
	var rust_mat = Mats.mega_rust_steel()
	var total := 0
	for mat in batch._boxes:
		if mat == roof_mat or mat == pipe_mat or mat == rust_mat:
			for item: Array in batch._boxes[mat]:
				var xf: Transform3D = item[0]
				var size: Vector3 = item[1]
				var local_bottom := xf.origin.y - cp.y - size.y * 0.5
				if local_bottom >= 3.5 and absf(xf.origin.x - cp.x) <= 9.0 and absf(xf.origin.z - cp.z) <= 9.0:
					total += 1
	return total


func _total_boxes(batch) -> int:
	var total := 0
	for mat in batch._boxes:
		total += batch._boxes[mat].size()
	return total


func _volumes(cell: Vector3i, dy: int) -> Dictionary:
	var batch = load("res://core/WorldBatch.gd").new()
	batch.batch_detail = true
	batch.micro_detail = true
	var cp := Grid.node_pos(cell)
	Builder._build_local_building_volumes(batch, cell, Vector3i(1, dy, 1), cp, Grid.district(cell))
	return {"glass": _glass_boxes(batch), "roof": _roof_boxes(batch, cp), "total": _total_boxes(batch)}


func _find_cell(dist: String, dy: int) -> Vector3i:
	for x in range(-6, 7):
		for z in range(-6, 7):
			for ty in range(-2, 3):
				var b := Vector3i(x * 4, ty * 3, z * 4)
				var cell := b + Vector3i(1, dy, 1)
				if Grid.district(cell) == dist and Grid.district(b) == dist:
					return cell
	return Vector3i(999999, 999999, 999999)


func _macro_shell_bands() -> Dictionary:
	# Measure horizontal thin boxes spanning the core and window glazing from the committed mesh.
	var host := Node3D.new()
	root.add_child(host)
	var streamer = Streamer.new()
	streamer.low_graphics = false
	streamer.player = Node3D.new()
	host.add_child(streamer.player)
	streamer.player.position = Vector3(48, 1, 48)
	var shell := Node3D.new()
	host.add_child(shell)
	streamer._build_solid_macro_shell(shell, Vector3i.ZERO, 0.0, 0.0, 0.0, Vector3(Grid.MACRO_SIZE) * Grid.CELL_SIZE)
	var band_levels: Dictionary = {}
	var core_glass := 0
	var warm = Mats.window_glass_warm()
	var cold = Mats.window_glass()
	for child in shell.get_children():
		if not child is MeshInstance3D or child.mesh == null:
			continue
		var mat = child.material_override
		var is_glass: bool = mat == warm or mat == cold
		for surface in child.mesh.get_surface_count():
			var arrays: Array = child.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if is_glass:
				core_glass += vertices.size() / 24
			# A floor band is a wide thin horizontal slab near the core (x,z within ±12 of 48).
			var i := 0
			while i + 2 < vertices.size():
				var a := vertices[i]
				var b := vertices[i + 1]
				var c := vertices[i + 2]
				var center := (a + b + c) / 3.0
				var span_x := maxf(maxf(a.x, b.x), c.x) - minf(minf(a.x, b.x), c.x)
				var span_z := maxf(maxf(a.z, b.z), c.z) - minf(minf(a.z, b.z), c.z)
				var span_y := maxf(maxf(a.y, b.y), c.y) - minf(minf(a.y, b.y), c.y)
				if span_x > 10.0 and span_z > 10.0 and span_y < 0.7 and absf(center.x - 48.0) < 13.0 and absf(center.z - 48.0) < 13.0:
					band_levels[int(round(center.y))] = true
				i += 3
	streamer.free()
	host.free()
	return {"bands": band_levels.size(), "glass": core_glass}


func _run() -> void:
	Builder = load("res://world/gen/CellBuilder.gd")
	Streamer = load("res://world/WorldStreamer.gd")
	Mats = load("res://world/WorldMaterials.gd")
	var districts := ["ЖИЛОЙ", "АРХИВ", "СОРТИРОВКА", "ПНЕВМОМАГИСТРАЛЬ", "МАШИННЫЙ ЗАЛ"]
	var signatures: Dictionary = {}
	for dist in districts:
		for dy in [0, 2]:
			var cell := _find_cell(dist, dy)
			_check(cell.x != 999999, "no generic cell found for %s dy%d" % [dist, dy])
			if cell.x == 999999:
				continue
			var m := _volumes(cell, dy)
			print("CITY DETAIL cell=%s dist=%s dy%d glass=%d roof=%d total=%d" % [cell, dist, dy, m["glass"], m["roof"], m["total"]])
			_check(int(m["roof"]) >= 3, "%s dy%d has no roof equipment (roof=%d)" % [dist, dy, m["roof"]])
			_check(int(m["glass"]) >= 44, "%s dy%d facade too sparse (glass=%d)" % [dist, dy, m["glass"]])
			_check(int(m["total"]) >= 200, "%s dy%d massing too sparse (total=%d)" % [dist, dy, m["total"]])
			signatures["%s%d" % [dist, dy]] = m["total"]
	# Districts must not be identical copies: at least two distinct massing signatures among dy0.
	var dy0_totals: Array = []
	for dist in districts:
		dy0_totals.append(signatures.get("%s0" % dist, -1))
	var unique: Dictionary = {}
	for t in dy0_totals:
		unique[t] = true
	_check(unique.size() >= 2, "all districts share identical generic massing")
	var macro := _macro_shell_bands()
	print("CITY DETAIL macro bands=%d glass=%d" % [macro["bands"], macro["glass"]])
	_check(int(macro["bands"]) >= 16, "macro core lacks floor articulation (bands=%d)" % macro["bands"])
	_check(int(macro["glass"]) >= 320, "macro core window grid too sparse (glass=%d)" % macro["glass"])
	if failures.is_empty():
		print("CITY DETAIL PASS")
		quit(0)
	else:
		print("CITY DETAIL FAIL count=%d: %s" % [failures.size(), "; ".join(failures.slice(0, 12))])
		quit(1)