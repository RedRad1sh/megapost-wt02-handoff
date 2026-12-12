extends RefCounted

const Geometry := preload("res://world/districts/service_depths/DepthGeometry.gd")
const CEMENT := Color("#4d4e49")
const SHELL := Color("#363a37")
const DARK := Color("#292d2e")
const IRON := Color("#545951")
const EDGE := Color("#7e7a68")
const WORN := Color("#77705e")
const MARK := Color("#9f885b")
const LIGHT := Color("#c2cbb1")


static func landing(g: Geometry, center: Vector3, width: float, length: float,
		solid: bool, tint := IRON) -> void:
	g.box(center - Vector3.UP * .21, Vector3(width, .42, length), tint,
		Basis.IDENTITY, solid, .55)
	for side: int in [-1, 1]:
		g.box(center + Vector3(side * (width * .5 - .10), .046, 0),
			Vector3(.18, .09, length), WORN, Basis.IDENTITY, false, .58)


static func railing(g: Geometry, a: Vector3, b: Vector3, solid: bool, gap := .16, height := 1.11) -> void:
	var delta := b - a
	var length := delta.length()
	if length < .1:
		return
	var direction := delta / length
	var head := a + direction * minf(gap, length * .2)
	var tail := b - direction * minf(gap, length * .2)
	g.beam(head + Vector3.UP * height, tail + Vector3.UP * height, .072, .086, EDGE)
	g.beam(head + Vector3.UP * (height*.515), tail + Vector3.UP * (height*.515), .039, .052, IRON)
	var bays := maxi(1, ceili((tail - head).length() / 2.48))
	for index in bays + 1:
		var base := head.lerp(tail, float(index) / bays)
		g.box(base + Vector3.UP * (height*.5), Vector3(.062, height, .062), IRON,
			Basis.IDENTITY, false, .58)
		g.box(base + Vector3.UP * .026, Vector3(.17, .052, .17), DARK)
	if solid:
		var basis := Basis.looking_at(direction, Vector3.UP, true)
		g.collider((head + tail) * .5 + Vector3.UP * (height*.53),
			Vector3(.105, height*1.06, (tail - head).length()), basis)


static func bridge(g: Geometry, a: Vector3, b: Vector3, width: float, solid: bool,
		rails: bool, trim := 1.4, chord := IRON) -> void:
	var v := b - a
	var span := v.length()
	var side := v.normalized().cross(Vector3.UP) * width * .5
	var axis := v.normalized()
	g.beam(a - axis * .27 - Vector3.UP * .225, b + axis * .27 - Vector3.UP * .225,
		width, .45, chord, solid)
	for sign_value: int in [-1, 1]:
		var edge := side * sign_value
		var start := a + edge * .91
		var end := b + edge * .91
		g.beam(start - Vector3.UP * .46, end - Vector3.UP * .46, .24, .31, DARK)
		if rails:
			railing(g, start + axis * trim, end - axis * trim, solid)
		if span > 11:
			var depth := minf(4.2, span * .090)
			g.beam(start - Vector3.UP * depth, end - Vector3.UP * depth, .36, .48, chord)
			var bays := ceili(span / 6.5)
			for i in bays:
				var p := start.lerp(end, float(i) / bays)
				var q := start.lerp(end, float(i + 1) / bays)
				g.beam(p - Vector3.UP * .47, q - Vector3.UP * depth, .18, .24, chord)
				g.beam(q - Vector3.UP * .46, q - Vector3.UP * depth, .14, .19, IRON)
	for i in maxi(1, ceili(span / 3.10)):
		var at := a.lerp(b, float(i) * 3.1 / span)
		g.beam(at - side + Vector3.UP * .015, at + side + Vector3.UP * .015,
			.035, .035, DARK)


static func stair(g: Geometry, a: Vector3, b: Vector3, width: float) -> void:
	var delta := b - a
	var flat := Vector3(delta.x, 0, delta.z)
	var forward := flat.normalized()
	var basis := Basis.looking_at(delta.normalized(), Vector3.UP, true)
	var up := basis.y
	var run := delta.length()
	g.collider((a + b) * .5 - up * .15, Vector3(width, .30, run + .18), basis)
	var count := ceili(delta.y / .173)
	var tread := flat.length() / count
	var tread_basis := Basis.looking_at(forward, Vector3.UP, true)
	for i in count:
		var at := a.lerp(b, (i + .5) / count)
		g.box(at - Vector3.UP * .092, Vector3(width, .18, tread + .012),
			IRON, tread_basis, false, .57)
		g.beam(at - tread_basis.x * width * .45 - forward * tread * .40,
			at + tread_basis.x * width * .45 - forward * tread * .40, .044, .025, WORN)
	for sign_value: int in [-1, 1]:
		var edge := tread_basis.x * sign_value * width * .47
		railing(g, a + edge, b + edge, true)
		g.beam(a + edge - Vector3.UP * .36, b + edge - Vector3.UP * .36, .24, .39, DARK)


static func hatch(g: Geometry, center: Vector3, width: float, height: float, turn := 0.0) -> void:
	var basis := Basis(Vector3.UP, turn)
	var across := basis.x
	var out := basis.z
	g.box(center + Vector3.UP * (height * .5), Vector3(width + .35, height + .25, .28),
		DARK, basis)
	g.box(center + Vector3.UP * (height * .49) + out * .16,
		Vector3(width, height * .96, .15), IRON, basis, false, .54)
	for k: int in [-1, 1]:
		var edge := center + across * k * (width * .50 + .07) + out * .23
		g.box(edge + Vector3.UP * (height * .5), Vector3(.17, height + .18, .19),
			WORN, basis, false, .62)
		for y: float in [.39, height - .41]:
			g.box(edge + Vector3.UP * y + out * .12, Vector3(.19, .17, .19), DARK, basis)
	g.box(center + out * .30 + across * width * .32 + Vector3.UP * 1.06,
		Vector3(.12,.27,.055), WORN, basis)
	g.box(center + out * .31 + Vector3.UP * (height + .20), Vector3(width * .56,.082,.088),
		LIGHT, basis, false, .58, .60)


static func duct(g: Geometry, path: Array[Vector3], radius: float, tint: Color, seam_step := 3.6) -> void:
	for index in range(path.size() - 1):
		var a := path[index]
		var b := path[index + 1]
		var axis := (b - a).normalized()
		var span := a.distance_to(b)
		g.tube(a - axis * radius * .085, b + axis * radius * .085, radius, tint)
		if span < 1.0:
			continue
		var sections := maxi(1, ceili(span / seam_step))
		for section in range(sections):
			var at := a.lerp(b, float(section) / sections)
			g.tube(at - axis * .052, at + axis * .052, radius * 1.035, DARK)
			if section == 0 or section % 3 == 2:
				g.tube(at - axis * .105, at + axis * .105, radius * 1.048, WORN)


static func elbow(g: Geometry, from: Vector3, corner: Vector3, to: Vector3,
		radius: float, bend: float, tint: Color) -> void:
	var start := corner.move_toward(from, bend)
	var end := corner.move_toward(to, bend)
	var path: Array[Vector3] = [from, start]
	for index in range(1, 10):
		var t := index / 10.0
		path.append(start.lerp(corner, t).lerp(corner.lerp(end, t), t))
	path.append(end)
	path.append(to)
	duct(g, path, radius, tint)


static func light(parent: Node3D, at: Vector3, tint: Color, range_m: float,
		energy: float, shadow := false) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = range_m
	lamp.omni_attenuation = .94
	lamp.shadow_enabled = shadow
	parent.add_child(lamp)


static func label(parent: Node3D, at: Vector3, words: String, size: float, turn := 0.0) -> void:
	var decal := Label3D.new()
	decal.position = at
	decal.rotation.y = turn
	decal.text = words
	decal.font_size = 64
	decal.pixel_size = size / 64.0
	decal.outline_size = 2
	decal.modulate = Color("#9e9b83")
	parent.add_child(decal)


static func batch(parent: Node3D, name: String, g: Geometry, solids: bool, shadows := true) -> void:
	var set := Node3D.new()
	set.name = name
	parent.add_child(set)
	var counts := g.commit(set, solids, shadows)
	for key: String in ["boxes", "pipes", "colliders"]:
		parent.set_meta(key, int(parent.get_meta(key, 0)) + int(counts[key]))


static func marker(parent: Node3D, id: String, at: Vector3, toward: Vector3) -> void:
	var mark := Marker3D.new()
	mark.name = id
	mark.transform = Transform3D(Basis.looking_at(toward-at),at)
	parent.add_child(mark)


static func catenary(g: Geometry, a: Vector3, b: Vector3, sag: float, width: float, tint: Color) -> void:
	var last := a
	for index in range(1,13):
		var t := index / 12.0
		var at := a.lerp(b,t)-Vector3.UP*(4.0*t*(1.0-t)*sag)
		g.tube(last,at,width,tint)
		last = at
