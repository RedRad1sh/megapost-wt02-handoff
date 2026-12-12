extends RefCounted
## Rare, stable placements on walkable platforms only. No random roll on each reload.

const PLAN_PATH := "res://world/city/CityPlan.gd"
static var Plan: Script = load(PLAN_PATH) as Script if ResourceLoader.exists(PLAN_PATH) else null
const TRIAL := Vector3i(1, 0, 1)  # same tier as the start, reached via the bridges


static func at(lot: Vector2i, tier: int) -> Dictionary:
	return from_platform(lot, tier, Plan.platform(lot, tier)) if Plan != null and _selected(lot, tier) else {}


static func from_platform(lot: Vector2i, tier: int, platform: Dictionary) -> Dictionary:
	var id := Vector3i(lot.x, tier, lot.y)
	if platform.is_empty() or not _selected(lot, tier):
		return {}
	var rect: Rect2 = platform.rect
	var side: Vector2i = platform.side
	var depth := rect.size.x if side.x != 0 else rect.size.y
	var length := rect.size.y if side.x != 0 else rect.size.x
	if depth < 17.0 or length < 27.0:
		return {}
	# Inner strip: the porter uses the outer half of the deck. The Warden's combat
	# boundary ends before that lane, leaving the entrance and its steps clear.
	var strip := rect.grow(-1.4)
	var limit := rect.get_center() - Vector2(side) * 2.0
	if side.x > 0:
		strip.end.x = limit.x
	elif side.x < 0:
		var east := strip.end.x
		strip.position.x = limit.x
		strip.end.x = east
	elif side.y > 0:
		strip.end.y = limit.y
	else:
		var south := strip.end.y
		strip.position.y = limit.y
		strip.end.y = south
	var p := strip.get_center()
	var along := Vector3.BACK if side.x != 0 else Vector3.RIGHT
	return {"id": id, "origin": Vector3(p.x, float(platform.y), p.y), "arena": strip,
		"platform": rect, "axis": along, "half_patrol": minf(length * 0.23, 6.0)}


static func _selected(lot: Vector2i, tier: int) -> bool:
	return Vector3i(lot.x, tier, lot.y) == TRIAL or (Plan != null and Plan.h(lot.x, lot.y, tier, 709) % 10 == 0)
