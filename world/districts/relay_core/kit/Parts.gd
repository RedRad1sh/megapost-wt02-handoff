extends RefCounted

const Geometry := preload("Geometry.gd")
const CEMENT := Color("#4d4e49")
const SHELL := Color("#363a37")
const DARK := Color("#292d2e")
const IRON := Color("#545951")
const EDGE := Color("#7e7a68")
const WORN := Color("#77705e")
const MARK := Color("#9f885b")
const LIGHT := Color("#c2cbb1")
## true — входная площадка маршрута без ограждения: вход стыкуется с туннелем города.
static var open_entry := false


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
	var overlap := .0 if solid else .27
	g.beam(a - axis * overlap - Vector3.UP * .225, b + axis * overlap - Vector3.UP * .225,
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


static func generator(seed_value: int, salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value,salt])
	return rng


static func route(root: Node3D, points: Array[Vector3], width: float, solids: bool,
		finish := Color("#69695e")) -> void:
	var g := Geometry.new()
	for i in points.size()-1:
		var a := points[i]
		var b := points[i+1]
		if absf(a.y-b.y) < .001:
			bridge(g,a,b,width,true,true,minf(width*.68,a.distance_to(b)*.20),finish)
		else:
			# The staircase helper always builds from the lower landing.
			stair(g,a,b,width) if a.y < b.y else stair(g,b,a,width)
	for i in points.size():
		var p := points[i]
		if i == 0 or i == points.size()-1:
			landing(g,p,width,width,true,finish)
			var neighbor := points[1] if i == 0 else points[-2]
			var away := (p-neighbor).slide(Vector3.UP).normalized()
			var across := away.cross(Vector3.UP)*width*.48
			var edge := p+away*width*.46
			if not (i == 0 and open_entry):
				railing(g,edge-across,edge+across,true,.02)
		else:
			var back := (points[i-1]-p).slide(Vector3.UP).normalized()
			var next := (points[i+1]-p).slide(Vector3.UP).normalized()
			if absf(back.dot(next)) < .16:
				landing(g,p,width,width,true,finish)
				var edge := p-(back+next)*width*.464
				railing(g,edge,edge+back*width*.94,true,.02)
				railing(g,edge,edge+next*width*.94,true,.02)
	batch(root,"CourierRoute",g,solids)
	marker(root,"Entry",points[0],points[1])
	marker(root,"Exit",points[-1],points[-1]+(points[-1]-points[-2])*0.40)
	root.set_meta("route",PackedVector3Array(points))


static func arc(g: Geometry, center: Vector3, opening_half: float, rise: float, thick: float,
		depth: float, turn: float, tint: Color, count := 24) -> void:
	# These voussoirs follow two elliptic profiles. Their openings are real.
	var axes := Basis(Vector3.UP,turn)
	for i in count:
		var start := i*PI/count + .0007
		var end := (i+1)*PI/count - .0007
		var outer := Vector2(opening_half+thick,rise+thick)
		var inner := Vector2(opening_half,rise)
		var normal := axes.z*depth*.5
		var a := center+axes.x*(cos(start)*outer.x)+Vector3.UP*(sin(start)*outer.y)
		var b := center+axes.x*(cos(end)*outer.x)+Vector3.UP*(sin(end)*outer.y)
		var c := center+axes.x*(cos(end)*inner.x)+Vector3.UP*(sin(end)*inner.y)
		var d := center+axes.x*(cos(start)*inner.x)+Vector3.UP*(sin(start)*inner.y)
		var stone := tint.darkened(.08 if i%5==2 else float(i%3)*.014)
		g.wedge(PackedVector3Array([a-normal,b-normal,c-normal,d-normal,a+normal,b+normal,c+normal,d+normal]),stone)
	# Stone springer blocks carry the curve.
	for side: float in [-1,1]:
		g.box(center+axes.x*(side*(opening_half+thick*.48))-Vector3.UP*thick*.49,
			Vector3(thick*1.35,thick,depth*1.15),tint,axes)


static func curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in count+1:
		var t := float(i)/count
		var m := 1.0-t
		out.append(a*(m*m*m)+b*(3*t*m*m)+c*(3*t*t*m)+d*(t*t*t))
	return out


static func corrugated(g: Geometry, points: Array[Vector3], radius: float, tint: Color,
		spacing: float, collar_scale := 1.10) -> void:
	var step_distance := .0
	for i in points.size()-1:
		var a := points[i]
		var b := points[i+1]
		var heading := (b-a).normalized()
		var span := (b-a).length()
		g.tube(a-heading*radius*.10,b+heading*radius*.10,radius,tint)
		while step_distance <= span:
			var at := a+heading*step_distance
			g.tube(at-heading*spacing*.15,at+heading*spacing*.15,radius*collar_scale,tint.lightened(.110))
			step_distance += spacing
		step_distance -= span


static func buried_window(g: Geometry, at: Vector3, size: Vector2, turn: float, glow: float,
		finish := Color("#c6cec5")) -> void:
	var facing := Basis(Vector3.UP,turn)
	var fwd := facing.z
	g.box(at,Vector3(size.x+.23,size.y+.27,.18),DARK,facing,false,.58)
	g.box(at+fwd*.106,Vector3(size.x,size.y,.042),finish,facing,false,.54,glow)
	for column in range(1,ceili(size.x/.62)):
		var u := float(column)/ceili(size.x/.62)-.5
		g.box(at+fwd*.14+facing.x*(u*size.x),Vector3(.055,size.y,.045),DARK,facing,false,.60)


static func stripe(g: Geometry, from: Vector3, to: Vector3, tint: Color,
		width: float, energy: float) -> void:
	var line := to-from
	var axis := line.normalized()
	var up := Vector3.RIGHT if absf(axis.y)>.995 else Vector3.UP
	var facing := Basis.looking_at(axis,up,true)
	g.box(from.lerp(to,.5),Vector3(width,width,line.length()),tint,facing,false,.55,energy)


static func end_sign(room: Node3D, at: Vector3, link: String, turn := 0.0) -> void:
	if open_entry:
		return
	var marks := Geometry.new()
	hatch(marks,at,1.5,2.45,turn)
	batch(room,"ExitBulkhead",marks,false)
	var normal := Basis(Vector3.UP,turn).z
	label(room,at+Vector3.UP*2.90+normal*.24,link,.22,turn)
