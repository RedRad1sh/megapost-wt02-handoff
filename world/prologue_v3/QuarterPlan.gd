extends RefCounted
## The bypass and both service rooms are indivisible. Claim an empty lot on
## the clear side of an existing long span before either walk job starts.
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const G := preload("res://world/city/CityGiga.gd")
const RESERVED := AABB(Vector3(-25, -97, -4), Vector3(150, 122, 134.5))
const START := Vector3(-7.55,0,11.02)
# Local centres and half widths. Only the owner of the city walkway cuts its parapet.
const PORTS := [Vector2(40,4),Vector2(80,4.5),Vector2(107,5)]
const DOCK := Vector3(40, 0, -4)

static func select_site(index := 0, mirror := false) -> Dictionary:
	var remaining := maxi(index, 0)
	var backup := {}
	for radius in range(1, 13):
		for x in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				if maxi(absi(x), absi(z)) != radius:
					continue
				var lot := Vector2i(x, z)
				if not P.lot(lot).is_empty():
					continue
				for tier in [0, -1, 1, -2, 2, -3]:
					for along in [P.PX, P.PZ]:
						var b := P.bridge(lot - along, along, tier)
						if b.is_empty() or not b.long or not _clear(lot, tier):
							continue
						for sign_z in [-1, 1]:
							var site := _fit(lot, b, sign_z, mirror)
							if site.is_empty():
								continue
							if remaining == 0:
								return _supports(site)
							if backup.is_empty():
								backup = site
							remaining -= 1
	return _supports(backup)

static func _clear(lot: Vector2i, t: int) -> bool:
	# The envelope extends two tiers down. Include the span's support beams.
	for tier in [t - 2, t - 1, t + 1]:
		for axis in [P.PX, P.PZ]:
			if not P.bridge(lot - axis, axis, tier).is_empty():
				return false
	return true

static func _fit(lot: Vector2i, b: Dictionary, sign_z: int, mirror: bool) -> Dictionary:
	var axis: int = b.axis
	var side := Vector2i(0, sign_z) if axis == 0 else Vector2i(sign_z, 0)
	var outward := Vector3(side.x, 0, side.y)
	var tangent := Vector3.UP.cross(outward) * (-1 if mirror else 1)
	var center := Vector3(lot.x * C.LOT, b.y, lot.y * C.LOT)
	var xf := Transform3D(Basis(tangent, Vector3.UP, outward), center - tangent * 50.0)
	xf.origin[2 - 2 * axis] = float(b.lateral) + sign_z * (float(b.width) * 0.5 - DOCK.z)
	var bounds := xf * RESERVED
	var footprint := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
	if not Rect2(Vector2(lot) * C.LOT - Vector2.ONE * 127.0, Vector2.ONE * 254.0).encloses(footprint) or G.blocks(footprint):
		return {}
	var at := (xf * DOCK)[axis * 2]
	if at < b.from + 8.0 or at > b.to - 8.0:
		return {}
	var gates: Array[Vector2] = []
	for port in PORTS:
		var u: float = (xf*Vector3(port.x,0,DOCK.z))[axis*2]
		if u-port.y < b.from+1 or u+port.y > b.to-1:
			return {}
		gates.append(Vector2(u-port.y,u+port.y))
	var id := "v3/%d/%d,%d/%d/%d/%d/%d" % [C.SEED, lot.x, lot.y, b.t, axis, sign_z, int(mirror)]
	return {"id":id, "seed":C.SEED, "lot":lot, "pose":xf, "bounds":bounds, "mirror":mirror,
		"a":b.a, "t":b.t, "axis":axis, "side":side, "at":at, "gates":gates, "spawn":xf * (START+Vector3.UP*0.06)}

# Only the middle storeys of the quarter are reserved. Keep the sky and
# basement extensions clear of through bridges at every other elevation.
static func _project(rect: Rect2, xf: Transform3D) -> Rect2:
	var span := xf*AABB(Vector3(rect.position.x,0,rect.position.y),Vector3(rect.size.x,1,rect.size.y))
	return Rect2(span.position.x,span.position.z,span.size.x,span.size.z)

static func _supports(site: Dictionary) -> Dictionary:
	if site.is_empty(): return site
	var pose: Transform3D = site.pose
	var below: Array[Rect2] = []
	var above := []
	for tier in range(C.TIER_MIN,C.TIER_MAX+1):
		if tier==site.t: continue
		for dir in [P.PX,P.PZ]:
			var span := P.bridge(site.lot-dir,dir,tier)
			if span.is_empty(): continue
			var rect := _project(P.bridge_rect(span).grow(6),pose.affine_inverse())
			if tier<site.t:
				below.append(rect)
			else:
				above.append([rect,span.y-pose.origin.y-12])
	site.feet = []
	site.stems = []
	site.crowns = []
	for base in [Rect2(-15,3,24,18),Rect2(-16,54,36,39),Rect2(23,58,33,12),
			Rect2(64.4,14,23,30),Rect2(96,2,18,23),Rect2(94,47,21,17),Rect2(46.6,13,12.6,24),
			Rect2(2.6,98,6.45,26),Rect2(87,91,11,33)]:
		var pieces: Array[Rect2] = [base]
		for exclusion in below:
			var kept: Array[Rect2] = []
			for piece in pieces:
				kept.append_array(P.subtract(piece,exclusion))
			pieces = kept
		var largest := Rect2()
		for piece in pieces:
			if minf(piece.size.x,piece.size.y)>5 and piece.get_area()>largest.get_area():
				largest = piece
		if largest.has_area():
			site.stems.append(largest)
			site.feet.append(_project(largest.grow(2.4),pose))
	# Roof lines step back from the skylights. Leave the switchyard open.
	for pair in [[Rect2(-14,2,20,19),24.8],[Rect2(-14,55,33,31),21.5],
			[Rect2(90,45.5,23,20.5),20.62],[Rect2(98.6,15,16,10),22.94]]:
		var cap := lerpf(105,278,P.r(site.lot.x,site.lot.y,site.t,14591+int(pair[0].position.x)))
		for span in above:
			if span[0].intersects(pair[0]): cap = minf(cap,span[1])
		if cap>pair[1]+24:
			site.crowns.append([pair[0],pair[1],cap])
	site.courier_route = preload("res://world/city/CourierLinks.gd").dock_route(site)
	return site
