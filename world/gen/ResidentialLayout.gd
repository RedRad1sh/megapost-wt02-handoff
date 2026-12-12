class_name ResidentialLayout
extends RefCounted
## Coordinate-only composition descriptors; geometry belongs to ResidentialCluster.

const Grid = preload("res://world/gen/WorldGrid.gd")
const NAMES := ["terrace", "longbar", "corner", "Ucourt", "facing twins", "stepped chain"]
# Entries encode relative x, relative z, and quarter turns (not XYZ positions).
const TEMPLATES := [
	[Vector3i(0, 0, 0)],
	[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)],
	[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 1, 1)],
	[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(0, 1, 1), Vector3i(2, 1, 3)],
	[Vector3i(0, 0, 0), Vector3i(0, 1, 2)],
	[Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0)],
]


static func plan(anchor: Vector3i, kind: int = -1) -> Dictionary:
	if kind == -1:
		kind = Grid.hash3(anchor, 701) % 6
	assert(kind >= 0 and kind < 6, "Residential layout kind must be -1 or 0..5")
	var sections: Array[Dictionary] = []
	var appearance_seed: int = Grid.hash3(anchor, 709 + kind)
	for entry: Vector3i in TEMPLATES[kind]:
		var cell := anchor + Vector3i(entry.x, 0, entry.y)
		var links: Array[Vector3i] = []
		var owned_links: Array[Vector3i] = []
		var upper_links: Array[Vector3i] = []
		var owned_upper_links: Array[Vector3i] = []
		for neighbor: Vector3i in TEMPLATES[kind]:
			var dst := anchor + Vector3i(neighbor.x, 0, neighbor.y)
			if absi(dst.x - cell.x) + absi(dst.z - cell.z) != 1:
				continue
			links.append(dst)
			if cell < dst:
				owned_links.append(dst)
			if kind == 4 or (kind == 1 and cell.z == dst.z):
				upper_links.append(dst)
				if cell < dst:
					owned_upper_links.append(dst)
		# Canonical ordering does not depend on eventual cell construction order.
		links.sort()
		owned_links.sort()
		upper_links.sort()
		owned_upper_links.sort()
		sections.append({
			"cell": cell,
			"postal_infill": kind == 1 or kind == 3,
			"turns": entry.z,
			# 0 right-offset reference, 1 full long, 2 split wings,
			# 3 compact center, 4 left-offset.
			"profile": 0 if kind == 0 else Grid.hash3(cell, appearance_seed + 719) % 5,
			"palette": 0 if kind == 0 else Grid.hash3(cell, appearance_seed + 727) % 4,
			"lower_doors": 2 if kind == 0 else 2 + Grid.hash3(cell, appearance_seed + 733) % 2,
			"links": links,
			"owned_links": owned_links,
			"upper_links": upper_links,
			"owned_upper_links": owned_upper_links,
		})
	if kind == 3:
		for offset: Vector3i in [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 1)]:
			var lower := section({"sections": sections}, anchor + offset)
			lower["vertical_up"] = true
			lower["support_top"] = 15.0 if offset.x == 0 else 11.6
			var upper: Dictionary = lower.duplicate(true)
			upper.cell += Vector3i.UP
			upper["vertical_up"] = false
			upper["vertical_down"] = true
			upper["floors"] = 2 if offset.x == 0 else 1
			upper["postal_infill"] = false
			upper["profile"] = 3 if offset.z == 0 else 4
			upper["lower_doors"] = 2
			upper.upper_links.clear()
			upper.owned_upper_links.clear()
			upper.links.clear()
			upper.owned_links.clear()
			sections.append(upper)
		for current: Dictionary in sections:
			if current.cell.y == anchor.y:
				continue
			for neighbor: Dictionary in sections:
				var delta: Vector3i = neighbor.cell - current.cell
				if delta.y == 0 and absi(delta.x) + absi(delta.z) == 1:
					current.links.append(neighbor.cell)
					if current.cell < neighbor.cell:
						current.owned_links.append(neighbor.cell)
	return {"kind": kind, "name": NAMES[kind], "anchor": anchor, "sections": sections}


static func world_plan(block: Vector3i) -> Dictionary:
	if block.y < Grid.MIN_BACKBONE_TIER_Y or block.y >= Grid.MAX_BACKBONE_TIER_Y or Grid.district(block) != Grid.DISTRICT_HOME:
		return {}
	var anchor := block + Vector3i(1, 0, 1)
	var macro: Vector3i = Grid.macroblock(block)
	var kind: int = 1 if macro == Vector3i.ZERO else Grid.hash3(macro, 701) % 6
	if kind == 2:
		anchor.x += 1
	elif kind == 5:
		# Put the staggered wing above the perimeter street, outside the central tower.
		anchor += Vector3i(0, 1, -1)
	var data := plan(anchor, kind)
	for descriptor: Dictionary in data.sections:
		var cell: Vector3i = descriptor.cell
		if kind == 5:
			descriptor["vertical_down"] = true
		var street_links: Array[Vector3i] = []
		var base: Vector3i = Grid.snap_backbone(cell)
		for step: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			var neighbor := cell + step
			if descriptor.links.has(neighbor):
				continue
			if Grid.snap_backbone(neighbor) == base and not (neighbor.x == base.x and neighbor.z == base.z):
				street_links.append(neighbor)
		descriptor["street_links"] = street_links
		descriptor["street_ladder"] = cell.y == block.y and descriptor.turns == 0 and not descriptor.get("vertical_up", false)
		if not descriptor.get("vertical_up", false):
			descriptor["support_top"] = 7.3
		descriptor["support_bottom"] = -1.1
		descriptor["pipe_top"] = 8.0 if descriptor.get("vertical_up", false) else 6.4
		if cell == Vector3i(1, 0, 1):
			descriptor["profile"] = 0
			descriptor["palette"] = 0
			descriptor["lower_doors"] = 2
			descriptor["reference_apartment"] = 1
	return data


static func section(plan_data: Dictionary, cell: Vector3i) -> Dictionary:
	for descriptor: Dictionary in plan_data.get("sections", []):
		if descriptor.cell == cell:
			return descriptor
	return {}
