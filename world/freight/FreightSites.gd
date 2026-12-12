extends RefCounted
## Грузовые посты занимают существующие площадки, не меняя план города.

const P := preload("res://world/city/CityPlan.gd")
const MIN_DEPTH := 20.0
const MIN_LENGTH := 34.0


static func at(lot: Vector2i, tier: int) -> Dictionary:
	return from_platform(lot, tier, P.platform(lot, tier))


static func from_platform(lot: Vector2i, tier: int, p: Dictionary) -> Dictionary:
	if p.is_empty():
		return {}
	# Два поста на том же ярусе, что и старт, доступны по мостам.
	var first_routes := tier == 0 and (lot == Vector2i(-1, -1) or lot == Vector2i(1, 1))
	if not first_routes and P.h(lot.x, lot.y, tier, 187) % 3 != 0:
		return {}
	var r: Rect2 = p.rect
	var side: Vector2i = p.side
	var depth := r.size.x if side.x != 0 else r.size.y
	var length := r.size.y if side.x != 0 else r.size.x
	if depth < MIN_DEPTH or length < MIN_LENGTH:
		return {}
	var outward := Vector3(side.x, 0.0, side.y)
	var forward := Vector3.BACK if side.x != 0 else Vector3.LEFT
	var center := r.get_center()
	# Полоса идёт вдоль платформы. Со стороны галереи остаётся свободный проход.
	var origin := Vector3(center.x, float(p.y), center.y) + outward * depth * 0.12
	var id := Vector3i(lot.x, tier, lot.y)
	return {"id": id, "rect": r, "side": side, "length": length, "origin": origin,
		"yaw": Vector3.RIGHT.signed_angle_to(forward, Vector3.UP)}
