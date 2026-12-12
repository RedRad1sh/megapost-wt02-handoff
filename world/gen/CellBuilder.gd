class_name CellBuilder
extends RefCounted
## Строит архитектурную геометрию ячейки мира по WorldGrid: узловые башни с несущими пилонами,
## консольные галереи и ферменные мосты с подкосами, многоэтажные корпуса локальных ячеек
## со световыми колодцами и фасадами человеческого масштаба.
##
## Инварианты (сохранены для стриминга, коллизий и всех тестов):
## * Владение (без двойной постройки): пролёт A→A+X / A→A+Z и шахта A→A+Y строятся ячейкой A;
##   локальная лестница dy→dy+1 строится нижней ячейкой.
## * Шахты чередуются по ярусам (_shaft_side): лестница яруса стоит на сплошном полу, а не над
##   люком нижней шахты, и падение в люк кончается полом яруса ниже, а не всей решёткой.
## * Колонна над узлом (dx == dz == 0) остаётся пустой для лестницы и лифта шахты, а несущие
##   угловые пилоны башни стоят по углам (±10.4, ±10.4) вне зон лестниц и лифта.
## * Каждая локальная ячейка внутри коробки 3×3 имеет массивные угловые корпуса и консольную
##   галерею с бетонными парапетами (top (-3,2,-3) всегда над полом; мостики -X/-Z на 12 м от центра).
## * Коллизия только у несущих полов, стен, пилонов и парапетов; фасадные детали и декор — без коллизии.

const _Biome := preload("res://world/gen/PostalBiome.gd")
const _PostalGeometry := preload("res://world/gen/PostalGeometry.gd")
const _Grid := preload("res://world/gen/WorldGrid.gd")
const _Skyline := preload("res://world/gen/PostalSkyline.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _Batch := preload("res://core/WorldBatch.gd")
const _Detail := preload("res://world/gen/FacadeDetailKit.gd")
const _StationStructure := preload("res://world/gen/StationStructureKit.gd")
const _Structure := preload("res://world/gen/StructuralKit.gd")
const _Fixture := preload("res://world/gen/PostalFixtureKit.gd")
const _CanyonDistrict := preload("res://world/districts/maintenance_canyon/CanyonDistrict.gd")
const _ResidentialCluster := preload("res://world/gen/ResidentialCluster.gd")
const _ResidentialLayout := preload("res://world/gen/ResidentialLayout.gd")
const _LadderScene := preload("res://world/interactables/Ladder.tscn")
const _ElevatorScene := preload("res://world/interactables/IndustrialElevator.tscn")
const _GrappleAnchorScene := preload("res://world/interactables/GrappleAnchor.tscn")

const MODEL_STRUT := "res://assets/models/props/support_strut_bracket.glb"
const MODEL_PIPE := "res://assets/models/props/pneumatic_pipe.glb"
const MODEL_CONVEYOR := "res://assets/models/props/conveyor_belt.glb"
const MODEL_CART := "res://assets/models/props/mail_push_cart.glb"
const MODEL_DELIVERY_DOOR := "res://assets/models/props/delivery_door.glb"
const MODEL_PODS := "res://assets/models/indoors/living_pod_stack.glb"
const MODEL_RIB := "res://assets/models/indoors/ceiling_rib_arch.glb"
const MODEL_PORTAL := "res://assets/models/indoors/tunnel_arch_portal.glb"
const MODEL_RACK := "res://assets/models/indoors/archive_shelf_rack.glb"
const MODEL_FILING := "res://assets/models/indoors/incident_filing_wall.glb"
const MODEL_DESK := "res://assets/models/indoors/bureau_desk.glb"
const MODEL_CHUTE := "res://assets/models/indoors/ghost_drop_chute.glb"
const MODEL_BOOTH := "res://assets/models/props/courier_booth.glb"
const MODEL_HUB_RING := "res://assets/models/raw_ingested/raw_40b8cad9a1.glb"
const MODEL_SPAN_GANTRY := "res://assets/models/raw_ingested/raw_a9e8348240.glb"
const MODEL_BLOCK_A := "res://assets/models/raw_ingested/raw_7a462c9f18.glb"
const MODEL_BLOCK_B := "res://assets/models/raw_ingested/raw_8feb935381.glb"
const MODEL_BLOCK_L := "res://assets/models/raw_ingested/raw_9b2c03f093.glb"
const MODEL_BLOCK_UTIL := "res://assets/models/raw_ingested/raw_1f736407ba.glb"
const MODEL_RACK_CAGE := "res://assets/models/raw_ingested/raw_9ad7fc4023.glb"
const MODEL_RACK_ARCH := "res://assets/models/raw_ingested/raw_dc9885102a.glb"
const MODEL_WORKBENCH := "res://assets/models/raw_ingested/raw_e676285b3d.glb"
const MODEL_MACH_A := "res://assets/models/raw_ingested/raw_3aeb4526d2.glb"
const MODEL_RESIDENTIAL := "res://assets/models/raw_ingested/raw_8536407810.glb"

const RAIL_H := 1.18
const RAIL_T := 0.28
const STRIP_W := 6.0
const PLATFORM_HALF := 11.0
const WELL_HALF := 5.0
const PAD_HALF := 8.8
const WALK_W := 3.4
const DOOR_HALF := 2.1
const LADDER_HOLE := 3.0
const LOCAL_HOLE := 2.2
const ELEV_HOLE := 7.0
const SHAFT_LADDER_H := 24.5
const EDGE_LEN := 96.0


class CellJob extends RefCounted:
	var entry: Dictionary
	var _node: Node3D
	var _batch := _Batch.new()
	var _stages: Array[Callable]
	var _mesh_job: _Batch.MeshCommit
	var _visual_start: int
	var _fallback: MeshInstance3D
	var _fallback_body: StaticBody3D
	var _published := false

	func _init(cell: Vector3i, detail: bool, plan: Dictionary, micro: bool, with_fallback: bool) -> void:
		_node = Node3D.new()
		_node.name = "Cell_%d_%d_%d" % [cell.x, cell.y, cell.z]
		_node.set_meta("postal_biome", _Biome.NAMES[_Biome.at_cell(cell, _Grid.district(cell))])
		_batch.batch_detail = detail
		_batch.micro_detail = micro
		entry = {"node": _node, "ladders": [], "elevators": [], "residential_plan": plan, "micro_detail": micro}
		if _Grid.is_backbone(cell):
			_stages = CellBuilder._backbone_stages(_node, _batch, cell, entry.ladders, entry.elevators)
		else:
			_stages = CellBuilder._local_stages(_node, _batch, cell, entry.ladders, plan)
		if with_fallback:
			_fallback = CellBuilder._streaming_fallback(_node, cell)
			_fallback_body = _node.get_node_or_null("StreamingFallbackCollision") as StaticBody3D


	func step(deadline: int) -> bool:
		while not _stages.is_empty() and Time.get_ticks_usec() < deadline:
			var stage: Callable = _stages.pop_front()
			stage.call()
		if Time.get_ticks_usec() >= deadline:
			return false
		if _mesh_job == null:
			_visual_start = _node.get_child_count()
			_mesh_job = _batch.begin_commit(_node, 192)
		if not _mesh_job.step(maxi(1, deadline - Time.get_ticks_usec())):
			return false
		entry["stats"] = _mesh_job.stats
		entry["visuals"] = CellBuilder._cell_visuals(_node, _visual_start)
		if is_instance_valid(_fallback):
			_fallback.free()
			_fallback = null
		if is_instance_valid(_fallback_body):
			_fallback_body.free()
			_fallback_body = null
		return true

	func publish(parent: Node3D) -> Dictionary:
		if not _published:
			parent.add_child(_node)
			_published = true
		return entry

	func release_node() -> void:
		if not _published and is_instance_valid(_node):
			_node.free()
		_node = null

	func publish_detail(previous: Dictionary) -> void:
		# Keep the existing collision bodies and interactables live during a LOD change.
		var parent_value = previous.get("node")
		if not is_instance_valid(parent_value) or not is_instance_valid(_node):
			return
		var parent := parent_value as Node3D
		if parent == null:
			return
		for visual: Node in previous.get("visuals", []):
			if is_instance_valid(visual):
				visual.free()
		for visual: Node3D in entry.get("visuals", []):
			if is_instance_valid(visual) and visual.get_parent() == _node:
				_node.remove_child(visual)
				parent.add_child(visual)
		previous["visuals"] = entry.get("visuals", [])
		previous["stats"] = entry.get("stats", {})
		previous["micro_detail"] = entry.get("micro_detail", false)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and is_instance_valid(_node):
			_node.free()


static func begin_cell(cell: Vector3i, residential_plan: Dictionary, micro_detail: bool, with_fallback: bool = false) -> CellJob:
	return CellJob.new(cell, true, residential_plan, micro_detail, with_fallback)


## Render-only city coverage, independent of the detail job and its resource loads.
class CoverageBoxes extends RefCounted:
	static var _cube: BoxMesh
	var transforms: Array[Transform3D] = []

	func box(pos: Vector3, size: Vector3, _material: Material = null, _collision: bool = false, basis: Basis = Basis.IDENTITY) -> void:
		transforms.append(Transform3D(basis * Basis.from_scale(size), pos))

	func make_mesh() -> MultiMeshInstance3D:
		if transforms.is_empty():
			return null
		if _cube == null:
			_cube = BoxMesh.new()
			_cube.size = Vector3.ONE
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _cube
		instances.instance_count = transforms.size()
		for i in transforms.size():
			instances.set_instance_transform(i, transforms[i])
		var result := MultiMeshInstance3D.new()
		result.multimesh = instances
		result.material_override = _Mats.horizon_silhouette()
		result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return result


static func coverage_mesh(cell: Vector3i, plan: Dictionary) -> MultiMeshInstance3D:
	var batch := CoverageBoxes.new()
	var p := _Grid.node_pos(cell)
	var district := _Grid.district(cell)
	var d := cell - _Grid.snap_backbone(cell)
	if _Grid.is_backbone(cell):
		var half := WELL_HALF if district == _Grid.DISTRICT_WELL else PLATFORM_HALF
		var holes: Array[Rect2] = []
		if district != _Grid.DISTRICT_WELL:
			var below := cell - Vector3i(0, _Grid.BACKBONE_STEP.y, 0)
			var ladder := _ladder_offset(below)
			holes.append(_centered_rect(ladder.x, ladder.z, LADDER_HOLE))
			if _has_elevator(below):
				var lift := _elevator_offset(below)
				holes.append(_centered_rect(lift.x, lift.z, ELEV_HOLE))
			var shaft_h := _Grid.CELL_SIZE.y * float(_Grid.BACKBONE_STEP.y)
			var terminal := cell.y == _Grid.MAX_BACKBONE_TIER_Y
			for sx: float in [-13.2, 13.2]:
				for sz: float in [-13.2, 13.2]:
					batch.box(p + Vector3(sx, 0.2 if terminal else shaft_h * 0.5 - 1.0, sz), Vector3(2.5, 2.4 if terminal else shaft_h + 2.0, 2.5))
		_slab_with_holes_mat(batch, p, Rect2(-half, -half, 2 * half, 2 * half), holes, null, 1.0, false)
		for edge: Vector3i in [Vector3i(_Grid.BACKBONE_STEP.x, 0, 0), Vector3i(0, 0, _Grid.BACKBONE_STEP.z)]:
			_build_horizontal_edge(batch, cell, cell + edge, null, true)
	elif cell.y < _Grid.MAX_BACKBONE_TIER_Y and (d.x != 0 or d.z != 0):
		var section := _ResidentialLayout.section(plan, cell)
		if not section.is_empty() or (district == "ЖИЛОЙ" and cell == Vector3i(1, 0, 1)):
			_ResidentialCluster.new().build(null, batch, p, section, true)
			for neighbor: Vector3i in section.get("street_links", []):
				var step := neighbor - cell
				if step.x < 0 or step.z < 0:
					_build_walkway(batch, p, Vector3(step), 0.0, true)
		elif district == _Grid.DISTRICT_WELL:
			_build_well_facade(batch, cell, d, p, true)
		elif district == _Grid.DISTRICT_MONOLITH:
			_build_monolith_cell(batch, d, p, true)
		else:
			_slab_with_holes_mat(batch, p, Rect2(-PAD_HALF, -PAD_HALF, 2 * PAD_HALF, 2 * PAD_HALF), _local_floor_holes(d, plan, cell), null, 1.0, false)
			for mass in _local_masses(cell, d):
				batch.box(p + mass.get_center(), mass.size)
			for step: Vector3i in [Vector3i.LEFT, Vector3i.FORWARD]:
				if _builds_walkway(d, step):
					_build_walkway(batch, p, Vector3(step), 0.0, true)
			for step: Vector3i in [Vector3i.RIGHT, Vector3i.BACK]:
				if _Grid.has_macro_connector(cell, step):
					_build_walkway(batch, p, Vector3(step), 0.0, true)
	return batch.make_mesh()


static func _streaming_fallback(node: Node3D, cell: Vector3i) -> MeshInstance3D:
	var fallback := MeshInstance3D.new()
	fallback.name = "StreamingFallback"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(18.0, 5.5, 18.0)
	fallback.mesh = mesh
	fallback.position = _Grid.node_pos(cell) + Vector3(0.0, 2.75, 0.0)
	fallback.material_override = _Mats.horizon_silhouette()
	fallback.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fallback.set_meta("streaming_fallback", true)
	node.add_child(fallback)
	var body := StaticBody3D.new()
	body.name = "StreamingFallbackCollision"
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(18.0, 1.0, 18.0)
	collision.shape = shape
	collision.position = _Grid.node_pos(cell) + Vector3(0.0, -0.5, 0.0)
	body.add_child(collision)
	node.add_child(body)
	return fallback


static func build_cell(parent: Node3D, cell: Vector3i, detail: bool = true, residential_plan: Dictionary = {}, micro_detail: bool = true) -> Dictionary:
	var node := Node3D.new()
	node.name = "Cell_%d_%d_%d" % [cell.x, cell.y, cell.z]
	parent.add_child(node)
	var district := _Grid.district(cell)
	node.set_meta("postal_biome", _Biome.NAMES[_Biome.at_cell(cell, district)])
	var batch := _Batch.new()
	batch.batch_detail = detail
	batch.micro_detail = micro_detail
	var ladders: Array = []
	var elevators: Array = []
	if _Grid.is_backbone(cell):
		for section: Dictionary in residential_plan.get("sections", []):
			assert(section.cell != cell, "Residential compositions must not replace backbone stations")
		_build_backbone(node, batch, cell, ladders, elevators)
	else:
		_build_local(node, batch, cell, ladders, residential_plan)
	var visual_start := node.get_child_count()
	var stats: Dictionary = batch.commit(node)
	return {"node": node, "stats": stats, "ladders": ladders, "elevators": elevators, "visuals": _cell_visuals(node, visual_start), "residential_plan": residential_plan}


static func _cell_visuals(node: Node3D, visual_start: int) -> Array[Node]:
	var visuals: Array[Node] = []
	for child in node.get_children():
		if child.get_meta("micro_detail_visual", false) or (child.get_index() >= visual_start and child is GeometryInstance3D):
			visuals.append(child)
	return visuals


# ---------------------------------------------------------------- shaft layout

static func _build_district_boundary_markers(node: Node3D, batch, cell: Vector3i, np: Vector3) -> void:
	var dist := _Grid.district(cell)
	var biome := _Biome.at_cell(cell, dist)
	for step: Vector3i in [Vector3i(-4, 0, 0), Vector3i(0, 0, -4)]:
		var destination := _Grid.district(cell + step)
		var destination_biome := _Biome.at_cell(cell + step, destination)
		if destination_biome == biome:
			continue
		# Подтипы одного района получают указатель. Несущие порталы остаются на старых границах.
		var physical_boundary := destination != dist
		var marker := _PostalGeometry.finish(_PostalGeometry.BIOME_SIGNAL_BASE + destination_biome)
		var along_x := step.x != 0
		var boundary := np
		var side := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		var entrance := Vector3(step.x, 0, step.z).normalized() * 3.55
		if physical_boundary:
			for offset: float in [-3.55, 3.55]:
				batch.box(boundary + entrance + side * offset + Vector3(0, 2.4, 0), Vector3(0.22, 4.8, 0.22), marker, false)
				# Колодец — узкая консоль: толстый невидимый коллайдер портала смыкается с
				# парапетом пустоты и перекрывает сход с мостика; визуальные стойки остаются.
				if dist != _Grid.DISTRICT_WELL:
					batch.collider(boundary + entrance + side * offset + Vector3(0, 2.6, 0), Vector3(0.94, 5.2, 0.94))
		var portal := Node3D.new()
		portal.name = "DistrictPortal_%d_%d_%d" % [step.x, step.y, step.z]
		portal.position = boundary
		portal.set_meta("source_district", dist)
		portal.set_meta("destination_district", destination)
		portal.set_meta("address", _Grid.address(cell))
		portal.set_meta("boundary_direction", Vector3(step.x, 0, step.z).normalized())
		node.add_child(portal)
		if physical_boundary:
			var structure := _StationStructure.new()
			structure.set_origin(Vector3.ZERO)
			structure.portal(entrance, Vector3(step.x, 0, step.z))
			structure.commit(portal)
			batch.box(boundary + entrance + Vector3.UP * 0.08, Vector3(0.20, 0.08, 7.1) if along_x else Vector3(7.1, 0.08, 0.20), marker, false)
		var sign_kit = preload("res://world/WorldSign.gd")
		var sign_position := entrance + side * 2.0 + Vector3.UP * 5.9
		var label := "%s\n-> %s\n%s" % [sign_kit.district_label(_Biome.NAMES[biome]), sign_kit.district_label(_Biome.NAMES[destination_biome]), sign_kit.address(_Grid.address(cell))]
		var sign := sign_kit.create(portal, label, Transform3D(Basis(Vector3.UP, atan2(float(step.x), float(step.z))), sign_position + Vector3.UP * 1.1), Vector2(7.2, 1.8), "DistrictAddress_%d_%d_%d" % [step.x, step.y, step.z])
		sign.material_override = marker
		sign.set_meta("source_district", dist)
		sign.set_meta("destination_district", destination)


static func _shaft_side(cell: Vector3i) -> float:
	var tier := floori(float(cell.y) / float(_Grid.BACKBONE_STEP.y))
	return 1.0 if posmod(tier, 2) == 0 else -1.0


static func _ladder_offset(cell: Vector3i) -> Vector3:
	return Vector3(8.0, 0.0, 8.0 * _shaft_side(cell))


static func _elevator_offset(cell: Vector3i) -> Vector3:
	return Vector3(-8.0, 0.0, -8.0 * _shaft_side(cell))


static func _has_elevator(lower: Vector3i) -> bool:
	var upper := lower + Vector3i(0, _Grid.BACKBONE_STEP.y, 0)
	if _Grid.district(lower) == _Grid.DISTRICT_WELL or _Grid.district(upper) == _Grid.DISTRICT_WELL:
		return false
	return _Grid.hash3(lower, 11) % 2 == 0


# ---------------------------------------------------------------- postal high-rise profiles


static func _profile_box(batch, np: Vector3, center: Vector3, size: Vector3, mat: Material, collision: bool, well: bool = false) -> void:
	# Reserved lanes and both vertical shafts stay free of profile masses.
	if center.y - size.y * 0.5 < 3.2 and (absf(center.x) - size.x * 0.5 < 2.1 or absf(center.z) - size.z * 0.5 < 2.1):
		return
	if absf(center.x - 8.0) < 2.0 and absf(absf(center.z) - 8.0) < 2.0:
		return
	if absf(center.x + 8.0) < 4.2 and absf(absf(center.z) - 8.0) < 4.2:
		return
	# Колодец — узкая консоль: наземные массы не должны перекрывать плиту, мостики и пятачки.
	if well and center.y - size.y * 0.5 < 2.0 and _overlaps_well_walkway(center, size):
		return
	_Structure.supported_mass(batch, np + center, size, np.y, mat, collision, "profile")


static func _overlaps_well_walkway(center: Vector3, size: Vector3) -> bool:
	var x0 := center.x - size.x * 0.5
	var x1 := center.x + size.x * 0.5
	var z0 := center.z - size.z * 0.5
	var z1 := center.z + size.z * 0.5
	var slab := x0 < WELL_HALF and x1 > -WELL_HALF and z0 < WELL_HALF and z1 > -WELL_HALF
	var bridge := x0 < 6.5 and x1 > 3.5 and ((z0 < 6.5 and z1 > 4.0) or (z0 < -4.0 and z1 > -6.5))
	var pad := x0 < 10.5 and x1 > 5.5 and ((z0 < 10.5 and z1 > 5.5) or (z0 < -5.5 and z1 > -10.5))
	return slab or bridge or pad


static func observation_point_spec(cell: Vector3i) -> Dictionary:
	if not _Grid.is_backbone(cell) or cell.y != _Grid.MAX_BACKBONE_TIER_Y:
		return {}
	var profile: Dictionary = _Grid.postal_zone_profile(cell)
	var profile_name: String = String(profile["mass_profile"])
	var kind := ""
	var origin := Vector3.ZERO
	match profile_name:
		"exchange_tower":
			kind = "rooftop_relay"
		"archive_stack":
			kind = "archive_atrium"
		"machine_spine":
			kind = "machine_catwalk"
		"truss_tower", "void_bridge":
			kind = "sorting_overlook"
		"service_stack":
			kind = "sorting_overlook"
		_:
			return {}
	var targets: Array[Vector3] = [
		_Skyline.HIVE_TARGET,
		_Skyline.GATE_TARGET,
	]
	var target := targets[0]
	var best_origin := Vector3.ZERO
	var best_score := -INF
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var candidate_origin := Vector3(sx * 7.2, 48.0, sz * 7.2)
			var candidate_site := _Grid.node_pos(cell) + candidate_origin
			var radial := Vector3(sx, 0.0, sz).normalized()
			for candidate: Vector3 in targets:
				var direction := Vector3(candidate.x - candidate_site.x, 0.0, candidate.z - candidate_site.z).normalized()
				var score := radial.dot(direction)
				if score > best_score:
					best_score = score
					target = candidate
					best_origin = candidate_origin
	origin = best_origin
	var site := _Grid.node_pos(cell) + origin
	var outward := Vector3(target.x - site.x, 0.0, target.z - site.z).normalized()
	var target_path := "UniqueMegastructures/HiveAbyssUnique" if target.x < 0.0 else "UniqueMegastructures/CleftGateUnique"
	return {
		"kind": kind,
		"origin": origin,
		"outward": outward,
		"zone": profile["name"],
		"profile": profile_name,
		"signature": kind + ("_3x3" if kind == "rooftop_relay" else "_8x8"),
		"node_name": "Observation_%s__%d_%d_%d" % [kind, cell.x, cell.y, cell.z],
		"camera_target": target,
		"target_path": target_path,
	}


static func _observation_access_ladder(point: Node3D, batch, origin: Vector3, np: Vector3, half: float, direction: Vector3) -> void:
	var base_y := np.y
	var entry := origin - direction * (half + 1.2)
	entry.y = base_y
	var exit := origin - direction * (half - 1.4)
	var ladder := _LadderScene.instantiate() as Node3D
	ladder.name = "AccessLadder"
	ladder.position = entry - point.position
	ladder.rotation.y = atan2(-direction.x, -direction.z)
	ladder.set("height", origin.y - base_y + 0.5)
	point.add_child(ladder)
	point.set_meta("access_entry", entry)
	point.set_meta("access_exit", exit)
	point.set_meta("access_ladder", ladder.get_path())
	var pad_size := Vector3(4.8, 0.6, 2.4) if absf(direction.x) > 0.5 else Vector3(2.4, 0.6, 4.8)
	batch.box(entry - direction * 1.2 + Vector3.DOWN * 0.3, pad_size, _Mats.concrete_dark(), true)
	for side: float in [-1.0, 1.0]:
		var support := origin + Vector3(side * (half - 0.35), 0.0, 0.0)
		_Structure.beam(batch, Vector3(support.x, base_y, support.z), support + Vector3.DOWN * 0.5, Vector2(0.55, 0.55), _Mats.dark_steel(), true, "observation_support")
	for y in range(6, int(origin.y - base_y), 6):
		var left := Vector3(origin.x - half + 0.35, base_y + y - 6.0, origin.z)
		var right := Vector3(origin.x + half - 0.35, base_y + y, origin.z)
		_Structure.beam(batch, left, right, Vector2(0.22, 0.22), _Mats.dark_steel(), true, "observation_diagonal")
		_Structure.beam(batch, Vector3(left.x, right.y, left.z), right, Vector2(0.28, 0.28), _Mats.dark_steel(), true, "observation_crossbeam")


static func _build_observation_point(node: Node3D, batch, cell: Vector3i, np: Vector3) -> void:
	var spec := observation_point_spec(cell)
	if spec.is_empty():
		return
	var kind: String = spec["kind"]
	var origin: Vector3 = np + (spec["origin"] as Vector3)
	var outward: Vector3 = spec["outward"]
	var half := 1.5 if kind == "rooftop_relay" else 4.0
	var access_direction := Vector3(signf(origin.x - np.x), 0.0, 0.0)
	var viewing_offset := outward * ((half - 0.85) / maxf(absf(outward.x), absf(outward.z)))
	var landing := origin + viewing_offset + Vector3.UP * 0.05
	var point := Node3D.new()
	point.name = spec["node_name"]
	point.position = origin
	node.add_child(point)
	point.set_meta("observation_point", true)
	point.set_meta("source_zone", spec["zone"])
	point.set_meta("source_profile", spec["profile"])
	point.set_meta("structural_signature", spec["signature"])
	point.set_meta("landing_position", landing)
	point.set_meta("camera_target", spec["camera_target"])
	point.set_meta("target_path", spec["target_path"])
	point.set_meta("outward", outward)
	point.set_meta("source_cell", cell)
	batch.box(origin + Vector3.DOWN * 0.5, Vector3(half * 2.0, 1.0, half * 2.0), _Mats.concrete(), true)
	_observation_access_ladder(point, batch, origin, np, half, access_direction)
	for side: float in [-1.0, 1.0]:
		var opening: Array[Vector2] = []
		if side == -access_direction.x:
			opening.append(Vector2(-1.0, 1.0))
		_parapet_run(batch, origin + Vector3(side * (half - 0.15), 0.0, 0.0), false, -half, half, opening)
		_parapet_run(batch, origin + Vector3(0.0, 0.0, side * (half - 0.15)), true, -half, half, [])
	var back_dir := Vector3(0.0, 0.0, -signf(outward.z))
	match kind:
		"rooftop_relay":
			batch.box(origin + Vector3(1.0, 2.0, 1.0), Vector3(0.25, 4.0, 0.25), _Mats.dark_steel(), false)
			batch.box(origin + Vector3(1.0, 4.0, 1.0), Vector3(1.8, 0.18, 0.18), _Mats.emissive_cyan(), false)
		"archive_atrium":
			for x: float in [-3.2, 3.2]:
				for z: float in [-3.2, 3.2]:
					batch.box(origin + Vector3(x, 2.2, z), Vector3(0.35, 4.4, 0.35), _Mats.dark_steel(), false)
			batch.box(origin + back_dir * 2.8 + Vector3(0.0, 1.1, 0.0), Vector3(0.8, 2.2, 4.0) if absf(back_dir.x) > 0.5 else Vector3(4.0, 2.2, 0.8), _Mats.facade(), true)
		"machine_catwalk":
			batch.box(origin + Vector3(0.0, 3.4, 3.0), Vector3(7.0, 0.5, 0.8), _Mats.dark_steel(), false)
			batch.box(origin + back_dir * 3.0 + Vector3(0.0, 1.7, 0.0), Vector3(0.45, 3.4, 0.45), _Mats.dark_steel(), true)
		"sorting_overlook":
			var desk_sz := Vector3(1.2, 1.3, 4.0) if absf(back_dir.x) > 0.5 else Vector3(4.0, 1.3, 1.2)
			var strip_sz := Vector3(1.0, 0.15, 3.8) if absf(back_dir.x) > 0.5 else Vector3(3.8, 0.15, 1.0)
			batch.box(origin + back_dir * 2.8 + Vector3(0.0, 0.65, 0.0), desk_sz, _Mats.dark_steel(), true)
			batch.box(origin + back_dir * 2.8 + Vector3(0.0, 1.4, 0.0), strip_sz, _Mats.emissive_amber_dim(), false)
	var sign_kit = preload("res://world/WorldSign.gd")
	var caption: String = sign_kit.address(_Grid.address(cell)) + "\n" + kind.replace("_", " ").capitalize()
	var pose := Transform3D(Basis(Vector3.UP, deg_to_rad(180.0)), Vector3(-0.8 if kind == "rooftop_relay" else -1.4, 2.1, back_dir.z * (half - 0.35)))
	sign_kit.create(point, caption, pose, Vector2(2.4, 0.7), "AddressSign")
	var light := OmniLight3D.new()
	light.light_color = Color(0.25, 0.7, 1.0) if kind == "rooftop_relay" else Color(1.0, 0.58, 0.22)
	light.light_energy = 1.4
	light.omni_range = 14.0
	light.position = Vector3.UP * 3.0
	point.add_child(light)


static func grapple_anchor_spec(cell: Vector3i) -> Dictionary:
	if not _Grid.is_backbone(cell) or cell.y < 60 or _Grid.hash3(cell, 233) % 4 != 0:
		return {}
	var profile: Dictionary = _Grid.postal_zone_profile(cell)
	var profile_name: String = String(profile["mass_profile"])
	if profile_name not in ["exchange_tower", "machine_spine", "service_stack"]:
		return {}
	var h := _Grid.hash3(cell, 227)
	var height := 16.0 + float((h >> 5) % 5) * 3.0
	var roof := Vector3.ZERO
	match profile_name:
		"exchange_tower":
			roof = Vector3(5.6, minf(height * 1.3, 20.0), -5.6)
		"machine_spine":
			roof = Vector3(4.0, minf(height, 20.0), -4.0)
		"service_stack":
			roof = Vector3(5.0, minf(height * 1.4, 20.0), -5.0)
	if cell.y == _Grid.MAX_BACKBONE_TIER_Y:
		roof = observation_point_spec(cell)["origin"]
	var hidden := _Grid.hash3(cell, 239) % 2 == 0
	return {
		"roof": roof,
		"profile": profile_name,
		"hidden": hidden,
		"quest_hint_id": "upper_relay_hint" if hidden else "",
	}


static func _build_grapple_anchor(node: Node3D, cell: Vector3i, np: Vector3) -> void:
	var spec := grapple_anchor_spec(cell)
	if spec.is_empty():
		return
	var anchor := _GrappleAnchorScene.instantiate() as Node3D
	anchor.name = "GrappleAnchor"
	anchor.position = np + (spec["roof"] as Vector3) + Vector3.UP * 0.35
	anchor.set("landing_offset", Vector3.DOWN * 0.35)
	anchor.set("quest_hint_id", spec["quest_hint_id"])
	anchor.set("revealed", not spec["hidden"])
	node.add_child(anchor)


static func _build_backbone_profile(batch, cell: Vector3i, np: Vector3, profile: Dictionary) -> void:
	if cell.y == _Grid.MAX_BACKBONE_TIER_Y:
		return
	var cdark: Material = _Mats.concrete_dark()
	var steel: Material = _Mats.dark_steel()
	var fac: Material = _Mats.facade()
	var zone: String = String(profile["name"])
	var h := _Grid.hash3(cell, 227)
	var width := 3.0 + float(h % 4) * 0.65
	var depth := 3.0 + float((h >> 3) % 4) * 0.65
	var height := 16.0 + float((h >> 5) % 5) * 3.0
	var profile_name: String = String(profile["mass_profile"])
	var well: bool = _Grid.district(cell) == _Grid.DISTRICT_WELL
	# Every family has a different structural silhouette while preserving the shaft/lane.
	match profile_name:
		"exchange_tower":
			var tower_height := minf(height, 20.0)
			_profile_box(batch, np, Vector3(-5.6, tower_height * 0.5, 5.6), Vector3(width, tower_height, depth), fac, true, well)
			var relay_height := minf(height * 1.3, 20.0)
			_profile_box(batch, np, Vector3(5.6, relay_height * 0.5, -5.6), Vector3(width * 0.7, relay_height, depth * 0.7), cdark, true, well)
			_profile_box(batch, np, Vector3(0.0, 9.0, 0.0), Vector3(15.0, 0.8, 2.4), steel, true, well)
		"truss_tower":
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var truss_height := minf(height, 22.0)
					_profile_box(batch, np, Vector3(sx * 5.8, truss_height * 0.5, sz * 5.8), Vector3(1.1, truss_height, 1.1), cdark, true, well)
			for y: float in [5.0, 11.0, 17.0]:
				_profile_box(batch, np, Vector3(0.0, y, 0.0), Vector3(15.0, 0.65, 1.0), steel, true, well)
		"archive_stack":
			for level in range(3):
				_profile_box(batch, np, Vector3(-5.2, 3.5 + level * 5.0, 5.2), Vector3(6.8 - level * 0.7, 3.0, 6.8 - level * 0.7), fac, true, well)
				_profile_box(batch, np, Vector3(5.2, 4.0 + level * 4.5, -5.2), Vector3(3.0, 0.45, 3.0), cdark, true, well)
		"machine_spine":
			var machine_height := minf(height, 20.0)
			_profile_box(batch, np, Vector3(4.0, machine_height * 0.5, -4.0), Vector3(4.0, machine_height, 4.0), cdark, true, well)
			for side: float in [-1.0, 1.0]:
				_profile_box(batch, np, Vector3(side * 5.8, 7.0, 0.0), Vector3(1.0, 14.0, 1.0), steel, true, well)
				_profile_box(batch, np, Vector3(0.0, 6.5, side * 5.8), Vector3(13.0, 0.6, 1.0), steel, true, well)
		"service_stack":
			_profile_box(batch, np, Vector3(-5.0, height * 0.35, 5.0), Vector3(5.0, height * 0.7, 5.0), fac, true, well)
			var service_height := minf(height * 1.4, 20.0)
			_profile_box(batch, np, Vector3(5.0, service_height * 0.5, -5.0), Vector3(4.0, service_height, 4.0), fac, true, well)
			_profile_box(batch, np, Vector3(0.0, 5.5, 0.0), Vector3(14.0, 0.55, 1.8), steel, true, well)
		"void_bridge":
			_profile_box(batch, np, Vector3(-3.5, 7.0, 4.0), Vector3(1.5, 14.0, 2.5), cdark, true, well)
			_profile_box(batch, np, Vector3(5.8, 11.0, 4.0), Vector3(2.0, 22.0, 3.0), fac, true, well)
			_profile_box(batch, np, Vector3(1.15, 8.0, 4.0), Vector3(10.8, 0.75, 2.5), steel, true, well)
	if zone == "LOWER_TRANSIT":
		_profile_box(batch, np, Vector3(0.0, 1.0, -8.0), Vector3(18.0, 2.0, 1.2), cdark, true, well)
	elif zone == "UPPER_NETWORK":
		_profile_box(batch, np, Vector3(0.0, height + 2.0, 0.0), Vector3(0.35, 4.0, 0.35), steel, true, well)
		_profile_box(batch, np, Vector3(0.0, height + 4.0, 0.0), Vector3(2.5, 0.18, 0.18), _Mats.emissive_cyan(), false, well)


static func _build_terminal_platform(node: Node3D, batch, cell: Vector3i, np: Vector3) -> void:
	var is_upper := cell.y == _Grid.MAX_BACKBONE_TIER_Y
	var platform := Node3D.new()
	platform.name = "UpperObservationDeck" if is_upper else "LowerTransitTerminal"
	platform.set_meta("observation_point", is_upper)
	platform.set_meta("terminal", true)
	if is_upper:
		var spec := observation_point_spec(cell)
		var observation := node.get_node(String(spec["node_name"])) as Node3D
		for key in ["landing_position", "camera_target", "target_path", "outward", "source_cell", "access_entry", "access_exit", "access_ladder"]:
			platform.set_meta(key, observation.get_meta(key))
	node.add_child(platform)
	# The station slab is emitted by _build_full_platform/_build_well_platform; the terminal only adds metadata and markers.
	
	for side: float in [-1.0, 1.0]:
		_parapet_run(batch, np + Vector3(side * 10.7, 0.0, 0.0), false, -10.7, 10.7, [Vector2(-2.0, 2.0)])
		_parapet_run(batch, np + Vector3(0.0, 0.0, side * 10.7), true, -10.7, 10.7, [Vector2(-2.0, 2.0)])
	var marker: Material = _Mats.emissive_cyan() if is_upper else _Mats.emissive_amber()
	batch.box(np + Vector3(0.0, 2.8, 0.0), Vector3(5.0, 0.25, 0.35), marker, false)
	batch.box(np + Vector3(0.0, 1.5, 4.0 if is_upper else -4.0), Vector3(4.0, 3.0, 2.0), _Mats.dark_steel(), true)
	batch.model(MODEL_BOOTH, np + Vector3(-5.0, 0.0, 4.0), 1.2, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.8, 0.82, 0.86))
	var beacon := OmniLight3D.new()
	beacon.light_color = Color(0.25, 0.7, 1.0) if is_upper else Color(1.0, 0.45, 0.1)
	beacon.light_energy = 2.5
	beacon.omni_range = 30.0
	beacon.position = np + Vector3(0.0, 5.0, 0.0)
	platform.add_child(beacon)


static func _build_backbone(node: Node3D, batch, cell: Vector3i, ladders: Array, elevators: Array) -> void:
	for stage in _backbone_stages(node, batch, cell, ladders, elevators):
		stage.call()


static func _backbone_stages(node: Node3D, batch, cell: Vector3i, ladders: Array, elevators: Array) -> Array[Callable]:
	var np: Vector3 = _Grid.node_pos(cell)
	var dist: String = _Grid.district(cell)
	var below := cell - Vector3i(0, _Grid.BACKBONE_STEP.y, 0)
	var shaft_h := _Grid.CELL_SIZE.y * float(_Grid.BACKBONE_STEP.y)
	var stages: Array[Callable] = []
	if dist == _Grid.DISTRICT_WELL:
		stages.append(_build_well_platform.bind(batch, np, _ladder_offset(below), _ladder_offset(cell), shaft_h))
	else:
		var ladder_hole := _ladder_offset(below)
		var elev_on := _has_elevator(below)
		var elev_hole := _elevator_offset(below)
		stages.append(_build_platform_floor.bind(batch, np, ladder_hole, elev_on, elev_hole))
		stages.append(_Fixture.luminaire.bind(node, batch, np + Vector3(0.0, 5.4, 0.0), Vector3.DOWN, Color(1.0, 0.76, 0.44), "station_hub"))
		stages.append(_build_platform_structure.bind(node, batch, cell, np, shaft_h))
		stages.append(_build_platform_deck.bind(batch, cell, np, ladder_hole, elev_on, elev_hole))
	stages.append(_build_backbone_profile.bind(batch, cell, np, _Grid.postal_zone_profile(cell)))
	stages.append(_build_grapple_anchor.bind(node, cell, np))
	stages.append(_build_observation_point.bind(node, batch, cell, np))
	if _Grid.is_vertical_boundary(cell):
		stages.append(_build_terminal_platform.bind(node, batch, cell, np))
	stages.append(_add_sign.bind(node, np, _Grid.address(cell) + "  [" + dist + "]"))
	stages.append(_build_district_boundary_markers.bind(node, batch, cell, np))
	stages.append(_build_horizontal_edge.bind(batch, cell, cell + Vector3i(_Grid.BACKBONE_STEP.x, 0, 0), node))
	stages.append(_build_horizontal_edge.bind(batch, cell, cell + Vector3i(0, 0, _Grid.BACKBONE_STEP.z), node))
	if cell.y < _Grid.MAX_BACKBONE_TIER_Y:
		stages.append(_build_vertical_shaft.bind(node, batch, cell, ladders, elevators))
	return stages


## Узловая станция 22×22 м: мощная ребристая плита с кессонами снизу, 4 непрерывных несущих пилона
## на всю высоту 24-метрового яруса (связывают узлы в единую башню), верхний обвязочный ригель, порталы и тёплый фонарь.
static func _build_full_platform(node: Node3D, batch, cell: Vector3i, np: Vector3, ladder_hole: Vector3, elev_on: bool, elev_hole: Vector3, shaft_h: float) -> void:
	_build_platform_floor(batch, np, ladder_hole, elev_on, elev_hole)
	_Fixture.luminaire(node, batch, np + Vector3(0.0, 5.4, 0.0), Vector3.DOWN, Color(1.0, 0.76, 0.44), "station_hub")
	_build_platform_structure(node, batch, cell, np, shaft_h)
	_build_platform_deck(batch, cell, np, ladder_hole, elev_on, elev_hole)


static func _build_platform_floor(batch, np: Vector3, ladder_hole: Vector3, elev_on: bool, elev_hole: Vector3) -> void:
	var h := PLATFORM_HALF
	var holes: Array[Rect2] = [_centered_rect(ladder_hole.x, ladder_hole.z, LADDER_HOLE)]
	if elev_on:
		holes.append(_centered_rect(elev_hole.x, elev_hole.z, ELEV_HOLE))
	_slab_with_holes(batch, np, Rect2(-h, -h, 2.0 * h, 2.0 * h), holes)


static func _build_platform_structure(node: Node3D, batch, cell: Vector3i, np: Vector3, shaft_h: float) -> void:
	var h := PLATFORM_HALF
	var cdark: Material = _Mats.concrete_dark()
	# Подбалочная юбка и кессонные рёбра под плитой, чтобы снизу плита читалась как капитальное перекрытие.
	for s: float in [-1.0, 1.0]:
		batch.box(np + Vector3(s * (h - 0.55), -1.45, 0.0), Vector3(1.1, 1.1, 2.0 * h), cdark, false)
		batch.box(np + Vector3(0.0, -1.45, s * (h - 0.55)), Vector3(2.0 * h, 1.1, 1.1), cdark, false)
		for sz: float in [-1.0, 1.0]:
			batch.model(MODEL_STRUT, np + Vector3(s * (h - 1.2), -5.8, sz * 6.5), 0.9, Vector3(0, 0, 1), Vector3(s, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.62, 0.68, 0.74))
	var structure := _StationStructure.new()
	structure.set_origin(np)
	var is_upper_terminal := cell.y == _Grid.MAX_BACKBONE_TIER_Y
	var pylon_h := 2.4 if is_upper_terminal else shaft_h + 2.0
	var pylon_y := 0.2 if is_upper_terminal else shaft_h * 0.5 - 1.0
	# Fixed alignment keeps pylon collars outside the shaft edge at 11.5.
	var pylon_offset := 13.2
	var brace_y := -0.8 if is_upper_terminal else -1.45
	var lamp_support_y := 0.8 if is_upper_terminal else 6.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px := sx * pylon_offset
			var pz := sz * pylon_offset
			var center := np + Vector3(px, pylon_y, pz)
			batch.collider(center, Vector3(2.5, pylon_h, 2.5))
			structure.pylon(Vector3(px, pylon_y, pz), pylon_h)
			# Dogleg around the corner holes, starting on the actual platform skirt.
			var skirt := np + Vector3(sx * (h - 0.55), -1.45, sz * 3.0)
			var elbow := np + Vector3(px, brace_y, sz * 3.0)
			_Structure.beam(batch, skirt, elbow, Vector2(0.55, 0.55), cdark, false, "station_brace")
			_Structure.beam(batch, elbow, np + Vector3(px, brace_y, pz), Vector2(0.55, 0.55), cdark, false, "station_brace")
			# Upper terminals rise from inside their short pylons, outside all lanes.
			# Cross-members at z=+/-3.6 avoid incoming observation/relay ladders.
			var shoulder := np + Vector3(px, 6.0, sz * 3.6)
			_Structure.beam(batch, np + Vector3(px, lamp_support_y, pz), shoulder, Vector2(0.32, 0.32), cdark, false, "station_lamp_support")
			_Structure.beam(batch, shoulder, np + Vector3(0, 6.0, sz * 3.6), Vector2(0.32, 0.32), cdark, false, "station_lamp_support")
	for sz: float in [-1.0, 1.0]:
		_Structure.beam(batch, np + Vector3(0, 6.0, sz * 3.6), np + Vector3(0, 6.0, 0), Vector2(0.32, 0.32), cdark, false, "station_lamp_support")
	if not is_upper_terminal:
		for dir: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			var along_x := absf(dir.x) > 0.5
			var p_edge := np + dir * (h - 0.45)
			var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
			for side: float in [-1.0, 1.0]:
				batch.collider(p_edge + perp * (side * (STRIP_W * 0.5 + 0.55)) + Vector3(0, 2.6, 0), _along(along_x, 0.9, 5.2, 1.1))
			structure.portal(dir * (h - 0.45), dir)
	structure.commit(node)


static func _build_platform_deck(batch, cell: Vector3i, np: Vector3, ladder_hole: Vector3, elev_on: bool, elev_hole: Vector3) -> void:
	var h := PLATFORM_HALF
	var cdark: Material = _Mats.concrete_dark()
	# Ограждение с бетонным парапетом по периметру узла.
	var edge := h - RAIL_T * 0.5
	for s: float in [-1.0, 1.0]:
		var along_z: Array[Vector2] = [Vector2(-STRIP_W * 0.5, STRIP_W * 0.5)]
		var along_x: Array[Vector2] = [Vector2(-STRIP_W * 0.5, STRIP_W * 0.5)]
		if elev_on and signf(elev_hole.x) == s:
			along_z.append(Vector2(elev_hole.z - ELEV_HOLE * 0.5, elev_hole.z + ELEV_HOLE * 0.5))
		if elev_on and signf(elev_hole.z) == s:
			along_x.append(Vector2(elev_hole.x - ELEV_HOLE * 0.5, elev_hole.x + ELEV_HOLE * 0.5))
		_parapet_run(batch, np + Vector3(s * edge, 0.0, 0.0), false, -h, h, along_z)
		_parapet_run(batch, np + Vector3(0.0, 0.0, s * edge), true, -h, h, along_x)
	_hole_guard(batch, np, ladder_hole, LADDER_HOLE)
	batch.box(np + Vector3(0.0, 0.08, 0.0), Vector3(2.8, 0.04, 2.0 * h), _Mats.floor_lane(), false)
	# Подложка станции заполняет всю площадку; lane-разметка нужна только как
	# декоративная окантовка, поэтому её край оставляем в пределах платформы.
	var lane_end_length := h - 1.4
	for side: float in [-1.0, 1.0]:
		batch.box(np + Vector3(side * (1.4 + lane_end_length * 0.5), 0.08, 0.0), Vector3(lane_end_length, 0.04, 2.8), _Mats.floor_lane(), false)
	var free_z := -6.2 * signf(ladder_hole.z)
	if not elev_on or signf(elev_hole.z) != signf(free_z):
		batch.model(MODEL_BOOTH, np + Vector3(-6.8, 0.0, free_z), 1.05, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.76, 0.80, 0.85))
	var rib_holes: Array[Rect2] = [
		_centered_rect(_ladder_offset(cell).x, _ladder_offset(cell).z, LADDER_HOLE + 1.2),
		Rect2(-3.5, -3.5, 7.0, 7.0),
	]
	if _has_elevator(cell):
		var eo := _elevator_offset(cell)
		rib_holes.append(_centered_rect(eo.x, eo.z, ELEV_HOLE + 1.0))
	if cell != Vector3i.ZERO:
		_slab_with_holes_mat(batch, np + Vector3(0.0, 15.2, 0.0), Rect2(-h, -h, 2.0 * h, 2.0 * h), rib_holes, cdark, 0.7, false)
		var rib_bounds: AABB = MegaMeshLib.entry(MODEL_RIB)["aabb"]
		var rib_scale := Vector3(2.0 * (h - 0.5), 15.2, 1.3) / rib_bounds.size
		var rib_pivot := rib_bounds.position + rib_bounds.size * Vector3(0.5, 0.0, 0.5)
		for z_arch: float in [-9.5, 9.5]:
			var xf := Transform3D(Basis.from_scale(rib_scale), np + Vector3(0, 0, z_arch)) * Transform3D(Basis.IDENTITY, -rib_pivot)
			batch.model_xf(MODEL_RIB, xf, _Batch.Lod.NEAR)


## КОЛОДЕЦ: узкая ферменная консоль 10×10 м на центральной стальной мачте-решётке, с посадочными пятачками лестниц.
static func _build_well_platform(batch, np: Vector3, in_spot: Vector3, out_spot: Vector3, shaft_h: float) -> void:
	var steel: Material = _Mats.steel()
	var dsteel: Material = _Mats.dark_steel()
	var w := WELL_HALF
	batch.box(np + Vector3(0.0, -0.5, 0.0), Vector3(2.0 * w, 1.0, 2.0 * w), _Mats.concrete_dark(), true)
	batch.box(np + Vector3(0.0, -1.25, 0.0), Vector3(2.0 * w + 0.6, 0.55, 2.0 * w + 0.6), dsteel, false)
	var blocked_side: Array[Vector2] = [Vector2(-STRIP_W * 0.5, STRIP_W * 0.5)]
	for spot: Vector3 in [in_spot, out_spot]:
		var sz := signf(spot.z)
		var holes: Array[Rect2] = []
		if spot == in_spot:
			holes.append(_centered_rect(spot.x, spot.z, LADDER_HOLE))
		var pad_z0 := 5.5 if sz > 0.0 else -10.5
		_slab_with_holes_mat(batch, np, Rect2(5.5, pad_z0, 5.0, 5.0), holes, _Mats.concrete_dark(), 1.0, true)
		batch.box(np + Vector3(5.0, -0.5, sz * 5.25), Vector3(3.0, 1.0, 2.5), _Mats.concrete_dark(), true)
		batch.box(np + Vector3(10.4, 0.55, spot.z), Vector3(0.24, 1.1, 5.0), steel, true)
		batch.box(np + Vector3(8.0, 0.55, sz * 10.4), Vector3(5.0, 1.1, 0.24), steel, true)
		blocked_side.append(Vector2(sz * 5.25 - 1.25, sz * 5.25 + 1.25))
	var edge := w - RAIL_T * 0.5
	var catwalk_x: Array[Vector2] = [Vector2(-STRIP_W * 0.5, 6.5)]
	var open_only: Array[Vector2] = [Vector2(-STRIP_W * 0.5, STRIP_W * 0.5)]
	for s: float in [-1.0, 1.0]:
		var side_z: Array[Vector2] = blocked_side if s > 0.0 else open_only
		_parapet_run(batch, np + Vector3(s * edge, 0.0, 0.0), false, -w, w, side_z)
		_parapet_run(batch, np + Vector3(0.0, 0.0, s * edge), true, -w, w, catwalk_x)
	for sx: float in [-1.8, 1.8]:
		for sz: float in [-1.8, 1.8]:
			batch.box(np + Vector3(sx, -shaft_h * 0.5, sz), Vector3(0.55, shaft_h, 0.55), dsteel, false)
	for k in 4:
		var gy := -float(k) * 6.0 - 2.0
		batch.box(np + Vector3(0.0, gy, 0.0), Vector3(4.1, 0.35, 4.1), steel, false)
	batch.box(np + Vector3(0.0, -1.6, 0.0), Vector3(1.2, 0.16, 1.2), _Mats.emissive_red(), false)


## Тяжёлый бруталистский парапет: монолитная бетонная стенка высотой 0.86 м + верхний стальной поручень на 1.16 м
## на коротких стойках каждые 2.2 м. Читается как капитальный балкон здания, а не трубчатые леса.
static func _parapet_run(batch, origin: Vector3, along_x: bool, lo: float, hi: float, blocked: Array[Vector2]) -> void:
	var spans := _subtract_intervals(lo, hi, blocked)
	var conc: Material = _Mats.concrete()
	var cdark: Material = _Mats.concrete_dark()
	var steel: Material = _Mats.steel()
	for iv in spans:
		var length := iv.y - iv.x
		if length < 0.15:
			continue
		var mid := (iv.x + iv.y) * 0.5
		var base := origin + (Vector3(mid, 0, 0) if along_x else Vector3(0, 0, mid))
		batch.collider(base + Vector3(0, RAIL_H * 0.5, 0), _along(along_x, length, RAIL_H, RAIL_T))
		batch.box(base + Vector3(0, 0.42, 0), _along(along_x, length, 0.84, RAIL_T), conc, false)
		batch.box(base + Vector3(0, 0.86, 0), _along(along_x, length + 0.04, 0.08, RAIL_T + 0.08), cdark, false)
		batch.box(base + Vector3(0, RAIL_H - 0.05, 0), _along(along_x, length, 0.09, 0.14), steel, false)
		var posts := maxi(2, int(floor(length / 2.2)) + 1)
		for i in posts:
			var t := iv.x + 0.12 + (length - 0.24) * (float(i) / float(maxi(1, posts - 1)))
			var ppos := origin + (Vector3(t, 0.98, 0) if along_x else Vector3(0, 0.98, t))
			batch.box(ppos, Vector3(0.14, 0.36, 0.14), steel, false)


static func _hole_guard(batch, np: Vector3, hole: Vector3, size: float) -> void:
	var r := size * 0.5 + 0.12
	var out_z := signf(hole.z) if absf(hole.z) > 0.01 else 1.0
	_parapet_run(batch, np + Vector3(hole.x + r, 0.0, hole.z), false, -size * 0.5 - 0.1, size * 0.5 + 0.1, [])
	_parapet_run(batch, np + Vector3(hole.x - r, 0.0, hole.z), false, -size * 0.5 - 0.1, size * 0.5 + 0.1, [])
	_parapet_run(batch, np + Vector3(hole.x, 0.0, hole.z + out_z * r), true, -size * 0.5 - 0.1, size * 0.5 + 0.1, [])


# ---------------------------------------------------------------- backbone spans (edges)

static func _build_horizontal_edge(batch, a: Vector3i, b: Vector3i, node: Node3D = null, coverage: bool = false) -> void:
	if _CanyonDistrict.blocks_edge(a, b):
		return
	var pa: Vector3 = _Grid.node_pos(a)
	var along_x := b.x != a.x
	var dist_a: String = _Grid.district(a)
	var dist_b: String = _Grid.district(b)
	var span_start := WELL_HALF - 0.2 if dist_a == _Grid.DISTRICT_WELL else PLATFORM_HALF - 1.0
	var span_end := EDGE_LEN - (WELL_HALF if dist_b == _Grid.DISTRICT_WELL else PLATFORM_HALF) + 1.0
	var length := span_end - span_start
	var center_offset := (span_start + span_end) * 0.5
	var dir := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var kind: String = _Grid.edge_kind(a, b)
	if coverage:
		batch.box(pa + dir * center_offset + Vector3(0, -0.51, 0), _along(along_x, length, 1.0, STRIP_W))
		if kind == "gallery" or kind == "tunnel":
			batch.box(pa + dir * center_offset + Vector3(0, 5.2, 0), _along(along_x, length, 0.5, STRIP_W + 1.2))
		return
	var conc: Material = _Mats.concrete()
	var cdark: Material = _Mats.concrete_dark()
	var steel: Material = _Mats.steel()
	var dsteel: Material = _Mats.dark_steel()
	# Несущая плита пролёта + две глубокие продольные стальные двутавровые балки снизу.
	# Полный видимый пролёт принадлежит этой ячейке, даже если соседа нет.
	# Его край на 1 см ниже плиты станции, чтобы при совместной загрузке
	# не было совпадающих верхних граней. Коллизия остаётся без изменений.
	batch.box(pa + dir * center_offset + Vector3(0, -0.51, 0), _along(along_x, length, 1.0, STRIP_W), conc, false)
	batch.collider(pa + dir * center_offset + Vector3(0, -0.5, 0), _along(along_x, length, 1.0, STRIP_W))
	for s: float in [-1.0, 1.0]:
		batch.box(pa + dir * center_offset + perp * (s * (STRIP_W * 0.5 - 0.35)) + Vector3(0, -1.55, 0), _along(along_x, length, 1.15, 0.55), dsteel, false)
	# Поперечные траверсы под пролётом каждые 12 м + подкосы у опор узлов (кроме моста, где работает полная ферма).
	var n_ribs := int(floor(length / 12.0))
	for i in range(n_ribs + 1):
		var d_off := span_start + 3.0 + float(i) * 12.0
		if d_off < span_end - 2.0:
			batch.box(pa + dir * d_off + Vector3(0, -1.35, 0), _along(along_x, 0.55, 0.85, STRIP_W + 0.6), steel, false)
	if kind != "bridge":
		for end_d: float in [span_start + 3.5, span_end - 3.5]:
			var face := dir if end_d < EDGE_LEN * 0.5 else -dir
			batch.model(MODEL_STRUT, pa + dir * end_d + Vector3(0, -6.2, 0), 0.85, Vector3(0, 0, 1), face, _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.62, 0.68, 0.74))
	# Несущая плита перекрывает станцию на метр для прочной коллизии, но видимая
	# полоса полноразмерного узла должна лишь стыковаться с полосой пролёта.
	# На платформе-колодце собственной полосы нет, поэтому заход туда сохраняется.
	var lane_start := span_start if dist_a == _Grid.DISTRICT_WELL else PLATFORM_HALF
	var lane_end := span_end if dist_b == _Grid.DISTRICT_WELL else EDGE_LEN - PLATFORM_HALF
	var lane_length := lane_end - lane_start
	batch.box(pa + dir * ((lane_start + lane_end) * 0.5) + Vector3(0, 0.08, 0), _along(along_x, lane_length, 0.04, 2.2), _Mats.floor_lane(), false)
	var doors: Array[Vector2] = []
	if dist_a != _Grid.DISTRICT_WELL and dist_a != _Grid.DISTRICT_MONOLITH:
		for k in range(1, 4):
			var c := float(k) * _Grid.CELL_SIZE.x
			doors.append(Vector2(c - DOOR_HALF, c + DOOR_HALF))
	if kind != "tunnel":
		for s: float in [-1.0, 1.0]:
			var rail_origin := pa + perp * (s * (STRIP_W * 0.5 - RAIL_T * 0.5))
			_parapet_run(batch, rail_origin, along_x, span_start, span_end, doors)
	var steps: Array[float] = [24.0, 48.0, 72.0]
	if kind == "gallery":
		batch.box(pa + dir * center_offset + Vector3(0, 5.15, 0), _along(along_x, length, 0.45, STRIP_W + 1.4), cdark, false)
		batch.model(MODEL_SPAN_GANTRY, pa + dir * 48.0 + Vector3(0, 5.2, 0), 21.0, Vector3(0, 0, 1), dir, _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false)
		for g_step: float in [18.0, 30.0, 42.0, 54.0, 66.0, 78.0]:
			var gp: Vector3 = pa + dir * g_step
			for s: float in [-1.0, 1.0]:
				batch.box(gp + perp * (s * (STRIP_W * 0.5 - 0.18)) + Vector3(0, 2.6, 0), Vector3(0.36, 5.0, 0.36), dsteel, false)
			batch.box(gp + Vector3(0, 4.82, 0), _along(along_x, 0.7, 0.28, STRIP_W + 0.8), steel, false)
		for step: float in steps:
			batch.box(pa + dir * step + Vector3(0, 4.72, 0), _along(along_x, 0.62, 0.20, 2.3), dsteel, false)
			if node != null:
					_Fixture.luminaire(node, batch, pa + dir * step + Vector3(0, 4.72, 0), Vector3.DOWN, Color(1.0, 0.58, 0.22), "gallery_%d" % int(step))
	elif kind == "bridge":
		var truss_a := pa + dir * span_start
		var truss_b := pa + dir * span_end
		_Structure.truss_span(batch, truss_a, truss_b, truss_a - dir * 1.5 + Vector3.DOWN * 1.2, truss_b + dir * 1.5 + Vector3.DOWN * 1.2, STRIP_W, 4.0, dsteel)
		for seg: float in [24.0, 48.0, 72.0]:
			# Фонарные мачты с плафонами по обоим краям моста.
			for s: float in [-1.0, 1.0]:
				batch.box(pa + dir * seg + perp * (s * 2.85) + Vector3(0, 2.3, 0), Vector3(0.20, 3.2, 0.20), dsteel, false)
				batch.box(pa + dir * seg + perp * (s * 2.65) + Vector3(0, 3.92, 0), _along(along_x, 0.65, 0.16, 0.65), dsteel, false)
				if node != null:
					_Fixture.luminaire(node, batch, pa + dir * seg + perp * (s * 2.65) + Vector3(0, 3.8, 0), Vector3.DOWN, Color(1.0, 0.58, 0.22), "bridge_%s_%d" % ["left" if s < 0.0 else "right", int(seg)])
	elif kind == "tunnel":
		for s: float in [-1.0, 1.0]:
			var wall_origin := pa + perp * (s * (STRIP_W * 0.5 - 0.25)) + Vector3(0, 2.5, 0)
			_run(batch, wall_origin, along_x, span_start, span_end, doors, 5.0, 0.5, conc, true)
		batch.box(pa + dir * center_offset + Vector3(0, 5.3, 0), _along(along_x, length, 0.65, STRIP_W + 1.2), cdark, true)
		for step: float in steps:
			for s: float in [-1.0, 1.0]:
				batch.box(pa + dir * step + perp * (s * (STRIP_W * 0.5 - 0.15)) + Vector3(0, 2.5, 0), _along(along_x, 0.7, 5.0, 0.45), dsteel, false)
			batch.box(pa + dir * step + Vector3(0, 4.92, 0), _along(along_x, 0.8, 0.35, STRIP_W), dsteel, false)
			if node != null:
					_Fixture.luminaire(node, batch, pa + dir * step + Vector3(0, 4.72, 0), Vector3.DOWN, Color(0.25, 0.7, 1.0), "tunnel_%d" % int(step))
	elif kind == "pipe":
		for seg: float in [24.0, 48.0, 72.0]:
			batch.model(MODEL_PIPE, pa + dir * seg + perp * 4.4 + Vector3(0, 1.8, 0), 1.0, Vector3(0, 0, 1), dir, _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.62, 0.66, 0.72))
			batch.model(MODEL_PIPE, pa + dir * seg + perp * 4.4 + Vector3(0, 3.6, 0), 1.0, Vector3(0, 0, 1), dir, _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.52, 0.56, 0.62))
			batch.box(pa + dir * seg + perp * 3.8 + Vector3(0, 1.9, 0), _along(along_x, 0.5, 4.4, 2.2), dsteel, true)
			batch.box(pa + dir * seg + perp * -2.6 + Vector3(0, 3.1, 0), Vector3(0.25, 3.2, 0.25), dsteel, false)
			if node != null:
					_Fixture.luminaire(node, batch, pa + dir * seg + perp * -2.3 + Vector3(0, 4.5, 0), Vector3.DOWN, Color(1.0, 0.58, 0.22), "pipe_%d" % int(seg))


static func _build_vertical_shaft(node: Node3D, batch, cell: Vector3i, ladders: Array, elevators: Array) -> void:
	var np: Vector3 = _Grid.node_pos(cell)
	var off := _ladder_offset(cell)
	var ladder := _LadderScene.instantiate()
	ladder.height = SHAFT_LADDER_H
	ladder.position = np + off
	node.add_child(ladder)
	ladders.append(ladder)
	var dsteel: Material = _Mats.dark_steel()
	var steel: Material = _Mats.steel()
	var shaft_h := _Grid.CELL_SIZE.y * float(_Grid.BACKBONE_STEP.y)
	for dx: float in [-1.65, 1.65]:
		for dz: float in [-1.65, 1.65]:
			batch.box(np + off + Vector3(dx, shaft_h * 0.5, dz), Vector3(0.26, shaft_h, 0.26), dsteel, false)
	for r_i in range(1, 6):
		var ry := float(r_i) * 4.0
		batch.box(np + off + Vector3(0.0, ry, 1.65), Vector3(3.5, 0.16, 0.16), steel, false)
		batch.box(np + off + Vector3(0.0, ry, -1.65), Vector3(3.5, 0.16, 0.16), steel, false)
		batch.box(np + off + Vector3(1.65, ry, 0.0), Vector3(0.16, 0.16, 3.5), steel, false)
	if _has_elevator(cell):
		var eoff := _elevator_offset(cell)
		var elev := _ElevatorScene.instantiate()
		elev.travel_height = shaft_h
		elev.requires_act2 = false
		elev.position = np + eoff
		node.add_child(elev)
		elevators.append(elev)
		for dx: float in [-3.55, 3.55]:
			for dz: float in [-3.55, 3.55]:
				batch.box(np + eoff + Vector3(dx, shaft_h * 0.5, dz), Vector3(0.38, shaft_h, 0.38), dsteel, false)
		for r_i in range(1, 5):
			var ey := float(r_i) * 5.0
			batch.box(np + eoff + Vector3(0.0, ey, -3.55), Vector3(7.4, 0.24, 0.24), steel, false)
			batch.box(np + eoff + Vector3(0.0, ey, 3.55), Vector3(7.4, 0.24, 0.24), steel, false)


# ---------------------------------------------------------------- local building blocks

static func _local_ladder_spot(dy: int) -> Vector2:
	return Vector2(5.5, 5.5) if dy == 1 else Vector2(5.5, -5.5)


static func _build_local(node: Node3D, batch, cell: Vector3i, ladders: Array, residential_plan: Dictionary = {}) -> void:
	for stage in _local_stages(node, batch, cell, ladders, residential_plan):
		stage.call()


static func _local_stages(node: Node3D, batch, cell: Vector3i, ladders: Array, residential_plan: Dictionary) -> Array[Callable]:
	var stages: Array[Callable] = []
	for section: Dictionary in residential_plan.get("sections", []):
		if section.cell == cell:
			stages.append(_build_residential_section.bind(node, batch, cell, ladders, section))
			return stages
	var b := _Grid.snap_backbone(cell)
	if cell.y < _Grid.MIN_BACKBONE_TIER_Y or cell.y >= _Grid.MAX_BACKBONE_TIER_Y:
		return stages
	var d := cell - b
	if d.x == 0 and d.z == 0:
		return stages
	var dist: String = _Grid.district(cell)
	var cp: Vector3 = _Grid.node_pos(cell)
	if dist == _Grid.DISTRICT_WELL:
		stages.append(_build_well_facade.bind(batch, cell, d, cp))
		return stages
	if dist == _Grid.DISTRICT_MONOLITH:
		stages.append(_build_monolith_cell.bind(batch, d, cp))
		return stages
	var on_x_line := d.z == 0
	var on_z_line := d.x == 0
	var lower_section := _ResidentialLayout.section(residential_plan, cell - Vector3i.UP)
	var incoming_ladder: bool = lower_section.is_empty() or lower_section.get("vertical_up", false) or lower_section.get("street_ladder", false)
	var residential_cluster := dist == "ЖИЛОЙ" and cell == Vector3i(1, 0, 1)
	if residential_cluster:
		stages.append(_build_residential_cluster.bind(node, batch, cp))
	else:
		stages.append(_slab_with_holes.bind(batch, cp, Rect2(-PAD_HALF, -PAD_HALF, 2.0 * PAD_HALF, 2.0 * PAD_HALF), _local_floor_holes(d, residential_plan, cell)))
		stages.append(_build_local_structural_frame.bind(batch, cell, d, cp, dist))
		stages.append(_build_local_building_volumes.bind(batch, cell, d, cp, dist, node))
	stages.append(_build_local_access.bind(node, batch, cell, ladders, residential_plan, d, cp, incoming_ladder, residential_cluster))
	if not residential_cluster:
		stages.append(_build_pad_enclosure.bind(batch, cell, d, cp, dist))
	stages.append(_build_local_decor.bind(batch, cell, cp, dist, d.y == 0 and (on_x_line or on_z_line), residential_cluster))
	return stages


static func _local_floor_holes(d: Vector3i, plan: Dictionary, cell: Vector3i) -> Array[Rect2]:
	var holes: Array[Rect2] = []
	if d.y > 0:
		var lower := _ResidentialLayout.section(plan, cell - Vector3i.UP)
		if lower.is_empty() or lower.get("vertical_up", false) or lower.get("street_ladder", false):
			var top := _local_ladder_spot(d.y)
			holes.append(_centered_rect(top.x, top.y, LOCAL_HOLE))
	elif d.z == 0:
		holes.append(Rect2(-PAD_HALF, -STRIP_W * 0.5, 2.0 * PAD_HALF, STRIP_W))
	elif d.x == 0:
		holes.append(Rect2(-STRIP_W * 0.5, -PAD_HALF, STRIP_W, 2.0 * PAD_HALF))
	return holes


static func _build_residential_section(node: Node3D, batch, cell: Vector3i, ladders: Array, section: Dictionary) -> void:
	var cp := _Grid.node_pos(cell)
	_ResidentialCluster.new().build(node, batch, cp, section)
	var orientation := Basis(Vector3.UP, float(section.turns) * PI * 0.5)
	if section.get("vertical_up", false) or section.get("street_ladder", false):
		var ladder := _LadderScene.instantiate()
		ladder.height = 8.5
		ladder.transform = Transform3D(orientation, cp + orientation * Vector3(5.5, 0, 5.5))
		node.add_child(ladder)
		ladders.append(ladder)
	for neighbor: Vector3i in section.get("street_links", []):
		var step := neighbor - cell
		if step.x < 0 or step.z < 0:
			var local := orientation.inverse() * Vector3(step)
			_build_walkway(batch, cp, Vector3(step), 0.65 if local.z < -0.5 else 0.0)


static func _build_local_access(node: Node3D, batch, cell: Vector3i, ladders: Array, residential_plan: Dictionary, d: Vector3i, cp: Vector3, incoming_ladder: bool, residential_cluster: bool) -> void:
	if d.y > 0 and incoming_ladder:
		var in_spot := _local_ladder_spot(d.y)
		_hole_guard(batch, cp, Vector3(in_spot.x, 0.0, in_spot.y), LOCAL_HOLE)
	var upper_section := _ResidentialLayout.section(residential_plan, cell + Vector3i.UP)
	if d.y < _Grid.BACKBONE_STEP.y - 1 and (upper_section.is_empty() or upper_section.get("vertical_down", false)):
		var spot := _local_ladder_spot(d.y + 1)
		var lad := _LadderScene.instantiate()
		lad.height = _Grid.CELL_SIZE.y + 0.5
		lad.position = cp + Vector3(spot.x, 0.0, spot.y)
		node.add_child(lad)
		ladders.append(lad)
	for step: Vector3i in [Vector3i(-1, 0, 0), Vector3i(0, 0, -1)]:
		if _builds_walkway(d, step):
			var neighbor := _ResidentialLayout.section(residential_plan, cell + step)
			var clearance := 0.65 if residential_cluster and step.z < 0 else 0.0
			if not neighbor.is_empty():
				var local := Basis(Vector3.UP, float(neighbor.turns) * PI * 0.5).inverse() * -Vector3(step)
				clearance = -0.65 if local.z < -0.5 else 0.0
			_build_walkway(batch, cp, Vector3(step), clearance)
	for step: Vector3i in [Vector3i.RIGHT, Vector3i.BACK]:
		if _Grid.has_macro_connector(cell, step):
			_build_walkway(batch, cp, Vector3(step))


static func _build_local_decor(batch, cell: Vector3i, cp: Vector3, dist: String, on_lane: bool, residential_cluster: bool) -> void:
	# Через клетки магистрали проходит полоса пролёта: напольное оборудование перекрыло бы путь.
	var biome := _Biome.at_cell(cell, dist)
	if not on_lane and batch.micro_detail and biome in [_Biome.Kind.ARCHIVE, _Biome.Kind.INCIDENT, _Biome.Kind.GHOST, _Biome.Kind.PNEUMATIC]:
		var material := [_Mats.concrete_dark(), _Mats.steel(), _Mats.dark_steel(),
			_PostalGeometry.finish(_PostalGeometry.BIOME_SIGNAL_BASE + biome)]
		var wall := cp + Vector3(-5.55, 0.0, 2.48)
		for piece: Array in _Biome.wall(biome):
			var local: Vector3 = piece[0]
			batch.box(wall + Vector3(-local.x, local.y, -local.z), piece[1], material[piece[2]], false)
	match dist:
		"ЖИЛОЙ":
			if not residential_cluster:
				_decor_residential(batch, cell, cp)
		"СОРТИРОВКА":
			if not on_lane:
				_decor_sorting(batch, cell, cp)
		"АРХИВ":
			if not on_lane:
				_decor_archive(batch, cp)
		"ПНЕВМОМАГИСТРАЛЬ":
			_decor_pneumo(batch, cp)
		"МАШИННЫЙ ЗАЛ":
			if not on_lane:
				_decor_machine(batch, cell, cp)


static func _build_local_structural_frame(batch, cell: Vector3i, d: Vector3i, cp: Vector3, dist: String) -> void:
	var cdark: Material = _Mats.concrete_dark()
	var dsteel: Material = _Mats.dark_steel()
	var tier_h := _Grid.CELL_SIZE.y
	var col_off := PAD_HALF - 0.55
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var center := cp + Vector3(sx * col_off, tier_h * 0.5, sz * col_off)
			batch.box(center, Vector3(1.25, tier_h, 1.25), cdark, false)
			batch.collider(center - Vector3.UP * 0.5, Vector3(1.25, tier_h + 1.0, 1.25))
	if d.y == 0 and _Grid.district(cell - Vector3i(0, 1, 0)) == _Grid.DISTRICT_WELL:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				batch.box(cp + Vector3(sx * col_off, -13.0, sz * col_off), Vector3(1.35, 25.0, 1.35), dsteel, false)
	for s: float in [-1.0, 1.0]:
		batch.box(cp + Vector3(s * (PAD_HALF - 0.35), -1.1, 0.0), Vector3(0.75, 0.75, 2.0 * PAD_HALF), cdark, false)
		batch.box(cp + Vector3(0.0, -1.1, s * (PAD_HALF - 0.35)), Vector3(2.0 * PAD_HALF, 0.75, 0.75), cdark, false)
	if d.y == _Grid.BACKBONE_STEP.y - 1 and dist != "ПНЕВМОМАГИСТРАЛЬ":
		batch.box(cp + Vector3(-5.2, tier_h - 0.35, 0.0), Vector3(6.8, 0.65, 2.0 * PAD_HALF), cdark, false)


static func _local_masses(cell: Vector3i, d: Vector3i) -> Array[AABB]:
	var h := _Grid.hash3(cell, 29)
	var tier_h := _Grid.CELL_SIZE.y
	var aux_h := tier_h - 0.1 if (h % 3 != 0) else 4.4
	var masses: Array[AABB] = [
		AABB(Vector3(-8.6, 0, 2.5), Vector3(6.1, tier_h - 0.1, 6.1)),
		AABB(Vector3(-8.6, 0, -8.6), Vector3(4.0, aux_h, 4.0)),
	]
	if d.y == 0:
		masses.append(AABB(Vector3(3.0, 4.15, -8.0), Vector3(5.2, 3.7, 4.8)))
	return masses


## Строит массивные двухэтажные объёмы зданий на 8-метровом ярусе в ТРЁХ квадрантах площадки
## ((-X,+Z), (-X,-Z) и верхний полуэтаж над (+X,-Z)), чтобы отношение массы к пустоте читалось как
## плотный город-здание (Kowloon / Гигахрущёвка), но при этом все проходы, лестницы и тестовые точки свободны.
static func _build_local_building_volumes(batch, cell: Vector3i, d: Vector3i, cp: Vector3, dist: String, node: Node3D = null) -> void:
	var h := _Grid.hash3(cell, 29)
	var tier_h := _Grid.CELL_SIZE.y
	var body_mat: Material = _Mats.painted_panel_variant((h >> 2) & 3)
	var cdark: Material = _Mats.concrete_dark()
	var masses := _local_masses(cell, d)
	# 1. Главный двухэтажный корпус в квадранте (-X, +Z): x ∈ [-8.6, -2.5], z ∈ [2.5, 8.6] (6.1 × 7.8 × 6.1 м).
	var blk_pos := cp + masses[0].get_center()
	var blk_sz := masses[0].size
	batch.box(blk_pos, blk_sz, body_mat, true)
	batch.box(cp + Vector3(-5.55, 3.95, 5.55), Vector3(blk_sz.x + 0.38, 0.34, blk_sz.z + 0.38), cdark, false)
	batch.box(cp + Vector3(-5.55, tier_h - 0.32, 5.55), Vector3(blk_sz.x + 0.48, 0.46, blk_sz.z + 0.48), cdark, false)
	_facade_bay_on_block(batch, cp + Vector3(-2.5, 0.0, 5.55), Vector3(1, 0, 0), 5.6, tier_h, h, dist == "ЖИЛОЙ")
	_facade_bay_on_block(batch, cp + Vector3(-5.55, 0.0, 2.5), Vector3(0, 0, -1), 5.6, tier_h, h >> 3, false)
	_facade_bay_on_block(batch, cp + Vector3(-8.6, 0.0, 5.55), Vector3(-1, 0, 0), 5.6, tier_h, h >> 9, false)
	_facade_bay_on_block(batch, cp + Vector3(-5.55, 0.0, 8.6), Vector3(0, 0, 1), 5.6, tier_h, h >> 11, false)
	if d.y == 1:
		# The primary roof is occupied by the next tier's solid block.
		var mach_entry := MegaMeshLib.entry(MODEL_MACH_A)
		if mach_entry.get("ok", false):
			var mach_size: Vector3 = (mach_entry["aabb"] as AABB).size
			# Facing +X swaps imported X/Z extents; reserve the access apron.
			var mach_scale := minf(3.6, minf(1.2 / mach_size.z, minf(2.4 / mach_size.x, 2.2 / mach_size.y)))
			batch.box(cp + Vector3(-2.65, 0.1, -6.2), Vector3(2.7, 0.2, 3.6), cdark, true)
			batch.model(MODEL_MACH_A, cp + Vector3(-3.1, 0.2, -6.2), mach_scale, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), true, Color(0.68, 0.72, 0.78))
	# 2. Второй угловой корпус в квадранте (-X, -Z): x ∈ [-8.6, -4.6], z ∈ [-8.6, -4.6] (точка (-3,*,-3) свободна!).
	var aux_h := masses[1].size.y
	batch.box(cp + masses[1].get_center(), masses[1].size, body_mat, true)
	batch.box(cp + Vector3(-6.6, aux_h - 0.18, -6.6), Vector3(4.3, 0.36, 4.3), cdark, false)
	_facade_bay_on_block(batch, cp + Vector3(-4.6, 0.0, -6.6), Vector3(1, 0, 0), 3.6, aux_h, h >> 5, false)
	_facade_bay_on_block(batch, cp + Vector3(-6.6, 0.0, -4.6), Vector3(0, 0, 1), 3.6, aux_h, h >> 7, false)
	_facade_bay_on_block(batch, cp + Vector3(-8.6, 0.0, -6.6), Vector3(-1, 0, 0), 3.6, aux_h, h >> 13, false)
	_facade_bay_on_block(batch, cp + Vector3(-6.6, 0.0, -8.6), Vector3(0, 0, -1), 3.6, aux_h, h >> 15, false)
	# 3. Консольный антресольный блок 2-го этажа (y = 4.2..7.9 м) над квадрантом (+X, -Z) или (-X, 0),
	#    когда там нет люка лестницы dy==2: даёт нависающую массу над головой курьера!
	if d.y == 0:
		var cant_pos := cp + masses[2].get_center()
		batch.box(cant_pos, masses[2].size, cdark, false)
		_Structure.bracket(batch, cp + Vector3(8.45, -1.1, -5.6), cp + Vector3(7.7, 4.15, -5.6), Vector2(0.42, 0.42), _Mats.steel(), "console_x")
		_Structure.bracket(batch, cp + Vector3(5.6, -1.1, -8.45), cp + Vector3(5.6, 4.15, -7.7), Vector2(0.42, 0.42), _Mats.steel(), "console_z")
		_window_3d_unit(batch, cant_pos + Vector3(-2.6, -0.1, 0.0), Vector3(-1, 0, 0), false, 1.4, 1.35, (h & 7) == 0)
	# Стояки, district-пояс и выступающая техническая полка с кровельным оборудованием:
	# полка находится в воздухе галереи за пределами пятна корпуса (x > -2.5), поэтому не
	# пересекается с корпусом верхнего яруса и не задевает проходы (оси X/Z и лестницы свободны).
	_local_service_detail(batch, cell, d, cp, dist, h)
	# Сводчатая перемычка с тёплым светильником над центральной галереей ячейки.
	batch.box(cp + Vector3(-2.45, 3.25, 3.6), Vector3(0.28, 0.24, 0.72), _Mats.dark_steel(), false)
	if node != null:
		var biome := _Biome.at_cell(cell, dist)
		var light_color: Color = _Biome.SIGNALS[biome].lerp(Color.WHITE, 0.30)
		_Fixture.luminaire(node, batch, cp + Vector3(-2.32, 3.16, 3.6), Vector3.DOWN, light_color, "local_gallery")


static func _local_service_detail(batch, cell: Vector3i, d: Vector3i, cp: Vector3, dist: String, h: int) -> void:
	var tier_h := _Grid.CELL_SIZE.y
	var pipe: Material = _Mats.mega_rust_pipe()
	var rust: Material = _Mats.mega_rust_steel()
	var cdark: Material = _Mats.concrete_dark()
	# Вертикальные стояки на углах грани +X главного корпуса.
	for rz: float in [3.0, 8.0]:
		batch.box(cp + Vector3(-2.42, tier_h * 0.5, rz), Vector3(0.22, tier_h, 0.22), pipe, false)
		batch.box(cp + Vector3(-2.42, 1.0, rz), Vector3(0.34, 0.3, 0.34), rust, false)
	# District-пояс с индикатором: материал и акцент меняются по району.
	var band_mat: Material = cdark if dist == "ЖИЛОЙ" or dist == "АРХИВ" else rust
	batch.box(cp + Vector3(-2.46, 4.32, 5.55), Vector3(0.16, 0.42, 5.7), band_mat, false)
	var accent: Material = _Mats.emissive_amber_dim() if dist == "ЖИЛОЙ" else (_Mats.emissive_cyan() if dist == "ПНЕВМОМАГИСТРАЛЬ" or dist == "МАШИННЫЙ ЗАЛ" else _Mats.emissive_amber_dim())
	for bz: float in [3.6, 5.55, 7.5]:
		batch.box(cp + Vector3(-2.36, 4.32, bz), Vector3(0.06, 0.16, 0.5), accent, false)
	# Выступающая техническая полка в воздухе галереи (за пятном корпуса x > -2.5).
	batch.box(cp + Vector3(-1.3, 7.0, 5.5), Vector3(1.6, 0.25, 3.0), cdark, false)
	_Structure.bracket(batch, cp + Vector3(-2.5, 5.4, 5.5), cp + Vector3(-1.4, 6.85, 5.5), Vector2(0.3, 0.3), _Mats.steel(), "plant_shelf")
	# Кровельное оборудование: бак, два вентиля и антенная мачта (нижняя кромка >= 3.5 м).
	batch.box(cp + Vector3(-1.2, 7.95, 6.3), Vector3(1.2, 1.6, 1.2), _Mats.roof_membrane(), false)
	batch.box(cp + Vector3(-1.2, 8.85, 6.3), Vector3(1.3, 0.18, 1.3), rust, false)
	for vx: float in [-1.5, -0.8]:
		batch.box(cp + Vector3(vx, 7.6, 4.6), Vector3(0.7, 0.7, 0.7), rust, false)
		batch.box(cp + Vector3(vx, 8.0, 4.6), Vector3(0.5, 0.12, 0.5), pipe, false)
	batch.box(cp + Vector3(-1.2, 9.0, 5.0), Vector3(0.12, 2.2, 0.12), pipe, false)
	batch.box(cp + Vector3(-1.2, 10.0, 5.0), Vector3(0.5, 0.08, 0.08), rust, false)


static func _build_residential_cluster(node: Node3D, batch, cp: Vector3) -> void:
	_ResidentialCluster.new().build(node, batch, cp, {"reference_apartment": 1})


## Оформляет грань корпусного блока: глубокие оконные ниши с переплётами, подоконниками и козырьками (3D-геометрия, а не плоская картинка!).
static func _facade_bay_on_block(batch, anchor: Vector3, normal: Vector3, width: float, height: float, h: int, with_door: bool) -> void:
	var along_z := absf(normal.x) > 0.5
	var tang := Vector3(0, 0, 1) if along_z else Vector3(1, 0, 0)
	var cdark: Material = _Mats.concrete_dark()
	var service := _Mats.corrugated_grey_variant((h >> 4) & 2)
	# Наружный сервисный пояс разбивает сплошную панель, окна вынесены за плоскость несущей стены.
	var band_y := minf(4.10, height - 0.75)
	var band_size := _along(not along_z, width - 0.55, 0.90, 0.18)
	batch.box(anchor + normal * 0.13 + Vector3(0, band_y, 0), band_size, service, false)
	# Вертикальные пилястры по краям грани блока.
	for edge_s: float in [-0.46, 0.46]:
		batch.box(anchor + tang * (edge_s * width) + Vector3(0, height * 0.5, 0) + normal * 0.14, _along(not along_z, 0.36, height, 0.28), cdark, false)
	var cols: Array = [-0.30, 0.0, 0.30] if width >= 5.0 else [-0.24, 0.24]
	if with_door and width >= 3.2:
		batch.model(MODEL_DELIVERY_DOOR, anchor + normal * 0.04, 0.92, Vector3(0, 0, 1), normal, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false, Color(0.76, 0.80, 0.86))
		batch.box(anchor + Vector3(0, 3.18, 0) + normal * 0.32, _along(not along_z, 2.5, 0.18, 0.65), cdark, false)
	else:
		for s: float in cols:
			var wp := anchor + tang * (s * width) + Vector3(0, 1.90, 0)
			_window_3d_unit(batch, wp, normal, not along_z, 1.10, 1.60, ((h + int(s * 17.0)) & 5) == 0)
	if height >= 6.8:
		for s: float in cols:
			var lit := ((h + int(s * 11.0)) & 3) == 0
			var wp2 := anchor + tang * (s * width) + Vector3(0, 5.70, 0)
			_window_3d_unit(batch, wp2, normal, not along_z, 1.15, 1.65, lit)


## Объёмный оконный блок: откосы, стекло, рама, отлив и фрамуга; жалюзи/сервис — без стекла.
static func _window_3d_unit(batch, center: Vector3, normal: Vector3, along_x: bool, w: float, h: float, lit: bool) -> void:
	var variant := 0 if lit else 1
	if not along_x and not lit:
		variant = 3
	_Detail.window(batch, center, normal, w, h, variant)


static func _builds_walkway(d: Vector3i, step: Vector3i) -> bool:
	var nd := d + step
	if nd.x < 0 or nd.z < 0:
		return false
	if (d.x == 0 and d.z == 0) or (nd.x == 0 and nd.z == 0):
		return false
	if d.y == 0 and ((d.z == 0 and nd.z == 0) or (d.x == 0 and nd.x == 0)):
		return false
	return true


static func _linked(d: Vector3i, e: Vector3i) -> bool:
	if e.x < 0 or e.z < 0:
		return _builds_walkway(d, e)
	var n := d + e
	if n.x >= _Grid.BACKBONE_STEP.x or n.z >= _Grid.BACKBONE_STEP.z:
		return false
	return _builds_walkway(n, -e)


static func _build_pad_enclosure(batch, cell: Vector3i, d: Vector3i, cp: Vector3, _dist: String) -> void:
	var edge := PAD_HALF - RAIL_T * 0.5
	var cdark: Material = _Mats.concrete_dark()
	var tier_h := _Grid.CELL_SIZE.y
	for e: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var gaps: Array[Vector2] = []
		if _linked(d, e) or _Grid.has_macro_connector(cell, e):
			gaps.append(Vector2(-WALK_W * 0.5 - 0.15, WALK_W * 0.5 + 0.15))
		var strip_crosses := d.y == 0 and ((d.z == 0 and e.x != 0) or (d.x == 0 and e.z != 0))
		if strip_crosses:
			gaps.append(Vector2(-STRIP_W * 0.5, STRIP_W * 0.5))
		var side_along_x := e.z != 0
		var origin := cp + Vector3(e.x * edge, 0.0, e.z * edge)
		_parapet_run(batch, origin, side_along_x, -PAD_HALF, PAD_HALF, gaps)
		var is_outer := (e.x == 1 and d.x == 3) or (e.z == 1 and d.z == 3)
		if is_outer and (_Grid.hash3(cell, 41) % 3 != 0):
			batch.box(origin + Vector3(0, tier_h - 0.65, 0), _along(side_along_x, 2.0 * PAD_HALF, 1.3, 0.55), cdark, false)
			for p_off: float in [-4.4, 0.0, 4.4]:
				var ppos := origin + (Vector3(p_off, tier_h * 0.5, 0) if side_along_x else Vector3(0, tier_h * 0.5, p_off))
				batch.box(ppos, Vector3(0.75, tier_h, 0.55) if side_along_x else Vector3(0.55, tier_h, 0.75), cdark, false)


static func _build_walkway(batch, cp: Vector3, dir: Vector3, landing_clearance: float = 0.0, coverage: bool = false) -> void:
	var along_x := dir.x != 0.0
	var gap := _Grid.CELL_SIZE.x - 2.0 * PAD_HALF + 0.3
	var center := cp + dir * (_Grid.CELL_SIZE.x * 0.5)
	if coverage:
		batch.box(center + Vector3(0, -0.55, 0), _along(along_x, gap, 1.1, WALK_W))
		return
	batch.box(center + Vector3(0, -0.55, 0), _along(along_x, gap, 1.1, WALK_W), _Mats.concrete(), true)
	var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	for s: float in [-1.0, 1.0]:
		var r_orig := center + perp * (s * (WALK_W * 0.5 - RAIL_T * 0.5))
		_parapet_run(batch, r_orig, along_x, -gap * 0.5 + maxf(0.0, -landing_clearance), gap * 0.5 - maxf(0.0, landing_clearance), [])
		# Массивная бетонная консольная балка под мостиком вместо тонких палочек.
		batch.box(center + perp * (s * (WALK_W * 0.5 - 0.25)) + Vector3(0, -1.45, 0), _along(along_x, gap + 1.2, 0.85, 0.48), _Mats.concrete_dark(), false)
		# Both ends meet existing beams below the walking surface.
		for end_sign: float in [-1.0, 1.0]:
			var side := perp * (s * (WALK_W * 0.5 - 0.25))
			var anchor := center + dir * (end_sign * (_Grid.CELL_SIZE.x * 0.5 - (PAD_HALF - 0.35))) + side + Vector3(0, -1.1, 0)
			var tip := center + dir * (end_sign * (gap * 0.5 - 0.9)) + side + Vector3(0, -1.65, 0)
			_Structure.bracket(batch, anchor, tip, Vector2(0.26, 0.26), _Mats.dark_steel(), "walkway_brace")


static func _build_well_facade(batch, cell: Vector3i, d: Vector3i, cp: Vector3, coverage: bool = false) -> void:
	var fac: Material = null if coverage else _Mats.facade()
	var cdark: Material = null if coverage else _Mats.concrete_dark()
	var half := _Grid.CELL_SIZE.x * 0.5
	var ch := _Grid.CELL_SIZE.y
	var h := _Grid.hash3(cell, 53)
	var wall_dirs: Array[Vector3i] = []
	for dir: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]:
		if d.y == 0 and ((d.z == 0 and dir.x != 0) or (d.x == 0 and dir.z != 0)):
			continue
		if _Grid.district(cell + dir) != _Grid.DISTRICT_WELL:
			wall_dirs.append(dir)
	var depth := 2.4 + float(h % 3) * 1.4
	for dir in wall_dirs:
		var along_x := dir.z != 0
		var trim_left := depth if along_x and Vector3i.LEFT in wall_dirs else 0.0
		var trim_right := depth if along_x and Vector3i.RIGHT in wall_dirs else 0.0
		var length := 2.0 * half - trim_left - trim_right
		var offset := Vector3((trim_left - trim_right) * 0.5, 0.0, 0.0)
		var normal := Vector3(-dir.x, 0, -dir.z)
		var pos := cp + Vector3(dir.x * (half - depth * 0.5), ch * 0.5, dir.z * (half - depth * 0.5))
		batch.box(pos + offset, _along(along_x, length, ch, depth), fac, false)
		if coverage:
			continue
		var face_base := cp + Vector3(dir.x * (half - depth), 0.0, dir.z * (half - depth))
		var tang := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		for wy: float in [3.85, 7.82]:
			batch.box(face_base + offset + Vector3(0, wy, 0) + normal * 0.22, _along(along_x, length, 0.36, 0.48), cdark, false)
		for rib_t: float in [-8.0, 0.0, 8.0]:
			if rib_t - 0.43 < -half + trim_left or rib_t + 0.43 > half - trim_right:
				continue
			batch.box(face_base + tang * rib_t + Vector3(0, ch * 0.5, 0) + normal * 0.30, _along(along_x, 0.85, ch, 0.65), cdark, false)
		for bay_t: float in [-4.0, 4.0]:
			for floor_y: float in [1.9, 5.8]:
				var lit := ((h + int(bay_t + floor_y * 3.0)) % 7) == 0
				_window_3d_unit(batch, face_base + tang * bay_t + Vector3(0, floor_y, 0), normal, along_x, 2.1, 1.65, lit)


static func _build_monolith_cell(batch, d: Vector3i, cp: Vector3, coverage: bool = false) -> void:
	var cdark: Material = null if coverage else _Mats.concrete_dark()
	var conc: Material = null if coverage else _Mats.concrete()
	var half := _Grid.CELL_SIZE.x * 0.5
	var h := _Grid.CELL_SIZE.y
	var on_line := d.y == 0 and (d.z == 0 or d.x == 0)
	if not on_line:
		var center := cp + Vector3.UP * h * 0.5
		batch.box(center, Vector3(2.0 * half, h, 2.0 * half), cdark, false)
		if not coverage:
			batch.collider(center - Vector3.UP * 0.5, Vector3(2.0 * half, h + 1.0, 2.0 * half))
		batch.box(cp + Vector3(0.0, h - 0.3, 0.0), Vector3(2.0 * half + 0.5, 0.5, 2.0 * half + 0.5), conc, false)
		return
	var along_x := d.z == 0
	var corridor := STRIP_W * 0.5 + 0.5
	var side := half - corridor
	var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	for s: float in [-1.0, 1.0]:
		var pos := cp + perp * (s * (corridor + side * 0.5)) + Vector3(0.0, h * 0.5, 0.0)
		batch.box(pos, _along(along_x, 2.0 * half, h, side), cdark, false)
		if not coverage:
			batch.collider(pos - Vector3.UP * 0.5, _along(along_x, 2.0 * half, h + 1.0, side))
	var roof_y := 5.6
	batch.box(cp + Vector3(0.0, (roof_y + h) * 0.5, 0.0), _along(along_x, 2.0 * half, h - roof_y, 2.0 * corridor), cdark, true)


# ---------------------------------------------------------------- district decor
# Все пропсы стоят в человеческом масштабе вдоль стен корпуса, вне осевых проходов (x=0, z=0) и лестниц!

static func _decor_residential(batch, cell: Vector3i, cp: Vector3) -> void:
	var h := _Grid.hash3(cell, 31)
	_mailbox_wall(batch, cp + Vector3(-2.35, 0.0, 5.6), h)


static func _mailbox_wall(batch, base: Vector3, h: int) -> void:
	batch.box(base + Vector3(0.0, 1.35, 0.0), Vector3(0.28, 2.7, 3.4), _Mats.concrete_dark(), false)
	var dark: Material = _Mats.dark_steel()
	var amber: Material = _Mats.emissive_amber_dim()
	for row in range(4):
		for col in range(5):
			var pos := base + Vector3(0.16, 0.42 + row * 0.54, -1.28 + col * 0.64)
			batch.box(pos, Vector3(0.06, 0.44, 0.54), dark, false)
			if (row * 5 + col + h) % 9 == 0:
				batch.box(pos + Vector3(0.04, 0.10, 0.0), Vector3(0.02, 0.06, 0.20), amber, false)


static func _decor_sorting(batch, cell: Vector3i, cp: Vector3) -> void:
	var h := _Grid.hash3(cell, 32)
	batch.model(MODEL_CONVEYOR, cp + Vector3(-3.8, 0.0, -2.4), 1.0, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.76, 0.80, 0.84))
	var prop := MODEL_CHUTE if h % 3 == 0 else (MODEL_DESK if h % 3 == 1 else MODEL_CART)
	batch.model(prop, cp + Vector3(-2.1, 0.0, 4.8), 0.95, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.78, 0.82, 0.86))
	batch.model(MODEL_RACK_CAGE, cp + Vector3(-5.5, 0.0, 1.9), 2.3, Vector3(0, 0, -1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.72, 0.76, 0.82))


static func _decor_archive(batch, cp: Vector3) -> void:
	# Архивные стеллажные секции из тёмной стали и бетона в единой палитре мира.
	var dsteel: Material = _Mats.dark_steel()
	var cdark: Material = _Mats.concrete_dark()
	var base := cp + Vector3(-5.5, 0.0, 1.95)
	batch.box(base + Vector3(0.0, 1.8, 0.0), Vector3(4.2, 3.6, 0.65), dsteel, true)
	for row in 4:
		batch.box(base + Vector3(0.0, 0.45 + float(row) * 0.88, -0.05), Vector3(4.0, 0.12, 0.72), cdark, false)
	batch.model(MODEL_RACK_ARCH, base + Vector3(0.0, 0.0, -0.45), 2.4, Vector3(0, 0, -1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.74, 0.78, 0.84))


static func _decor_pneumo(batch, cp: Vector3) -> void:
	batch.model(MODEL_PIPE, cp + Vector3(0.0, 5.4, 6.8), 1.0, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.62, 0.66, 0.72))
	batch.box(cp + Vector3(0.0, 5.2, 0.0), Vector3(0.65, 0.55, 2.0 * PAD_HALF), _Mats.dark_steel(), false)


static func _decor_machine(batch, cell: Vector3i, cp: Vector3) -> void:
	var h := _Grid.hash3(cell, 35)
	var dsteel: Material = _Mats.dark_steel()
	var steel: Material = _Mats.steel()
	var base := cp + Vector3(-5.5, 0.0, 1.4)
	batch.box(base + Vector3(0.0, 0.45, 0.0), Vector3(3.8, 0.9, 2.2), _Mats.concrete_dark(), true)
	batch.box(base + Vector3(0.0, 2.0, 0.0), Vector3(3.2, 2.3, 1.7), dsteel, true)
	for i in 4:
		var rx := -1.1 + float(i) * 0.73
		batch.box(base + Vector3(rx, 2.1, 0.0), Vector3(0.20, 2.6, 1.95), steel, false)
	var ind: Material = _Mats.emissive_amber_dim() if h % 2 == 0 else _Mats.emissive_cyan()
	batch.box(base + Vector3(0.0, 1.55, -0.88), Vector3(1.2, 0.14, 0.08), ind, false)
	batch.model(MODEL_WORKBENCH, cp + Vector3(-2.15, 0.0, 4.8), 2.2, Vector3(1, 0, 0), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true, Color(0.74, 0.78, 0.84))


# ---------------------------------------------------------------- helpers

static func _add_sign(node: Node3D, np: Vector3, text: String) -> void:
	var sign_kit = preload("res://world/WorldSign.gd")
	var caption := sign_kit.address(text)
	for district: String in sign_kit.DISTRICTS:
		caption = caption.replace(district, sign_kit.DISTRICTS[district])
	var pose := Transform3D(Basis(Vector3.UP, deg_to_rad(135)), np + Vector3(-9.65, 2.6, 9.65))
	sign_kit.create(node, caption.replace("  [", "\n").replace("]", ""), pose, Vector2(2.2, 0.6), "AddressSign")


static func _centered_rect(x: float, z: float, size: float) -> Rect2:
	return Rect2(x - size * 0.5, z - size * 0.5, size, size)


static func _along(along_x: bool, length: float, height: float, width: float) -> Vector3:
	return Vector3(length, height, width) if along_x else Vector3(width, height, length)


static func _slab_with_holes(batch, np: Vector3, outer: Rect2, holes: Array[Rect2]) -> void:
	_slab_with_holes_mat(batch, np, outer, holes, _Mats.concrete(), 1.0, true)


static func _slab_with_holes_mat(batch, np: Vector3, outer: Rect2, holes: Array[Rect2], mat: Material, thick: float, collide: bool) -> void:
	var rects: Array[Rect2] = [outer]
	for h in holes:
		var next: Array[Rect2] = []
		for r in rects:
			if not r.intersects(h):
				next.append(r)
				continue
			var ix0 := maxf(r.position.x, h.position.x)
			var ix1 := minf(r.end.x, h.end.x)
			var iz0 := maxf(r.position.y, h.position.y)
			var iz1 := minf(r.end.y, h.end.y)
			if ix0 > r.position.x:
				next.append(Rect2(r.position.x, r.position.y, ix0 - r.position.x, r.size.y))
			if ix1 < r.end.x:
				next.append(Rect2(ix1, r.position.y, r.end.x - ix1, r.size.y))
			if iz0 > r.position.y:
				next.append(Rect2(ix0, r.position.y, ix1 - ix0, iz0 - r.position.y))
			if iz1 < r.end.y:
				next.append(Rect2(ix0, iz1, ix1 - ix0, r.end.y - iz1))
		rects = next
	for r in rects:
		if r.size.x > 0.05 and r.size.y > 0.05:
			var c := r.get_center()
			batch.box(np + Vector3(c.x, -thick * 0.5, c.y), Vector3(r.size.x, thick, r.size.y), mat, collide)


static func _subtract_intervals(lo: float, hi: float, blocked: Array[Vector2]) -> Array[Vector2]:
	var spans: Array[Vector2] = [Vector2(lo, hi)]
	for cut in blocked:
		var next: Array[Vector2] = []
		for iv in spans:
			if cut.y <= iv.x or cut.x >= iv.y:
				next.append(iv)
				continue
			if cut.x > iv.x:
				next.append(Vector2(iv.x, cut.x))
			if cut.y < iv.y:
				next.append(Vector2(cut.y, iv.y))
		spans = next
	return spans


static func _run(batch, origin: Vector3, along_x: bool, lo: float, hi: float, blocked: Array[Vector2], height: float, thick: float, mat: Material, collide: bool) -> void:
	for iv in _subtract_intervals(lo, hi, blocked):
		var length := iv.y - iv.x
		if length < 0.1:
			continue
		var mid := (iv.x + iv.y) * 0.5
		var pos := origin + (Vector3(mid, 0, 0) if along_x else Vector3(0, 0, mid))
		batch.box(pos, _along(along_x, length, height, thick), mat, collide)
