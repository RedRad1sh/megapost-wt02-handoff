extends RefCounted
## Local routes over the actual walk slabs around one post. Nothing is baked or
## rebuilt while the city streams. Physics still handles scenery and moving cargo.
const Sites := preload("res://world/warden/WardenSites.gd")
const MARGIN := 0.62
const LEASH := 70.0
const START := 0
const END := 1

var _floor: Array[Rect2] = []
var _links := AStar2D.new()
var _home: Vector2


func setup(site: Dictionary) -> void:
	var home: Vector3 = site.origin
	_home = Vector2(home.x, home.z)
	_floor.clear()
	_links.clear()
	var slab: Rect2 = site.platform
	var raw: Array[Rect2] = [slab]
	if site.has("id") and Sites.Plan != null:
		var id: Vector3i = site.id
		var lot := Vector2i(id.x, id.z)
		raw.append_array(Sites.Plan.gallery_rects(lot, id.y))
		for pair: Array in Sites.Plan.bridges_at(lot, id.y):
			raw.append(Sites.Plan.bridge_rect(pair[1]))
	var limit := Rect2(_home - Vector2.ONE * LEASH, Vector2.ONE * LEASH * 2.0)
	var regions: Array[Rect2] = []
	for r: Rect2 in raw:
		r = r.intersection(limit)
		if r.size.x > MARGIN * 2.0 and r.size.y > MARGIN * 2.0:
			regions.append(r)
	if regions.is_empty():
		return
	var reached: Array[int] = [0]
	var portals: Array[Rect2] = []
	var visited := {}
	var i := 0
	while i < reached.size():
		var a := reached[i]
		for b in regions.size():
			if a == b:
				continue
			var key := Vector2i(mini(a,b), maxi(a,b))
			if visited.has(key):
				continue
			visited[key] = true
			var portal := _join(regions[a], regions[b])
			if not portal.has_area():
				continue
			portals.append(portal)
			if not reached.has(b):
				reached.append(b)
		i += 1
	for j in reached:
		_floor.append(regions[j].grow(-MARGIN))
	_floor.append_array(portals)
	for j in portals.size():
		_links.add_point(j + 2, portals[j].get_center())
	for a in range(2, portals.size() + 2):
		for b in range(a + 1, portals.size() + 2):
			if can_traverse(_links.get_point_position(a), _links.get_point_position(b)):
				_links.connect_points(a, b)


static func _join(a: Rect2, b: Rect2) -> Rect2:
	# Connect shrunk floor rectangles through a shared seam, never through a gap.
	var lo := a.position.max(b.position)
	var hi := a.end.min(b.end)
	var span := hi - lo
	if span.x < -0.005 or span.y < -0.005:
		return Rect2()
	if span.x >= span.y:
		if span.x < 2.0 * MARGIN + 0.30:
			return Rect2()
		return Rect2(lo.x + MARGIN, lo.y - MARGIN - 0.02, span.x - 2.0 * MARGIN, span.y + 2.0 * MARGIN + 0.04)
	if span.y < 2.0 * MARGIN + 0.30:
		return Rect2()
	return Rect2(lo.x - MARGIN - 0.02, lo.y + MARGIN, span.x + 2.0 * MARGIN + 0.04, span.y - 2.0 * MARGIN)


func contains(p: Vector2) -> bool:
	if p.distance_squared_to(_home) > LEASH * LEASH:
		return false
	for r in _floor:
		if r.grow(0.002).has_point(p):
			return true
	return false


func project(p: Vector2) -> Vector2:
	p = _home + (p - _home).limit_length(LEASH - 0.20)
	var nearest := _home
	var best := INF
	for r in _floor:
		var q := p.clamp(r.position, r.end)
		var d := p.distance_squared_to(q)
		if d < best and contains(q):
			nearest = q
			best = d
	return nearest


func next_point(from: Vector2, to: Vector2) -> Vector2:
	if can_traverse(from, to):
		return to
	var ids := _links.get_point_ids()
	_links.add_point(START, from)
	_links.add_point(END, to)
	for id in ids:
		var p := _links.get_point_position(id)
		if can_traverse(from, p):
			_links.connect_points(START, id)
		if can_traverse(p, to):
			_links.connect_points(id, END)
	var path := _links.get_point_path(START, END)
	_links.remove_point(START)
	_links.remove_point(END)
	return path[1] if path.size() > 1 else from


func constrain_step(from: Vector2, to: Vector2) -> Vector2:
	if contains(to):
		return to
	var x := Vector2(to.x, from.y)
	var y := Vector2(from.x, to.y)
	if contains(x) and (not contains(y) or absf(to.x-from.x) >= absf(to.y-from.y)):
		return x
	if contains(y):
		return y
	return from


func can_traverse(a: Vector2, b: Vector2) -> bool:
	if a.distance_squared_to(_home) > LEASH * LEASH or b.distance_squared_to(_home) > LEASH * LEASH:
		return false
	var delta := b - a
	var through := 0.0
	# Merge intervals in ray order; their count is bounded by the local slabs.
	for _i in _floor.size():
		var best := through
		for rect in _floor:
			var r := rect.grow(0.003)
			var t := Vector2(0.0, 1.0)
			for axis in 2:
				if absf(delta[axis]) < 0.0001:
					if a[axis] < r.position[axis] or a[axis] > r.end[axis]:
						t = Vector2(2.0, -1.0)
						break
				else:
					var x := (r.position[axis]-a[axis])/delta[axis]
					var y := (r.end[axis]-a[axis])/delta[axis]
					t = Vector2(maxf(t.x,minf(x,y)), minf(t.y,maxf(x,y)))
			if t.x <= through + 0.0001 and t.y > best:
				best = t.y
		if best >= 0.9999:
			return true
		if best == through:
			return false
		through = best
	return false
