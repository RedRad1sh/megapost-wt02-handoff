extends RefCounted
## Генератор города v4. Всё строится из CityPlan, поэтому дальний и ближний вид совпадают.
##   mass(..., near=false) — силуэт: корпуса, галереи, мосты, площадки, распорки.
##   mass(..., near=true)  — то же + детали (рёбра, трубы, навесные модули, кабели, кронштейны) + коллизии стен.
##   walk(...)             — проходимый слой полосы ярусов: коллизии полов, парапеты, лифты.

const Overcity := preload("res://world/city/OvercityV6.gd")
const Facade := preload("res://world/city/FacadeV5.gd")
const Dispatch := preload("res://world/events/DispatchDock.gd")
const Line := preload("res://world/events/FreightLine.gd")
const Vent := preload("res://world/events/VentLink.gd")
const Exchange := preload("res://world/events/ExchangeSite.gd")
const Links := preload("res://world/city/CourierLinks.gd")
const Viaduct := preload("res://world/city/Viaduct.gd")
const Works := preload("res://world/city/CivilWorks.gd")
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Lift := preload("res://world/gen/PostalFreightLift.gd")
const Cradle := preload("res://world/events/MaintenanceCradle.gd")
const Tower := preload("res://world/city/CityTower.gd")
const Interiors := preload("res://world/city/CityInteriors.gd")
const Giga := preload("res://world/city/CityGiga.gd")
const Res := preload("res://world/city/CityResidential.gd")
const ResBuild := preload("res://world/city/ShackBuild.gd")
const Slums := preload("res://world/city/CitySlums.gd")
const Warren := preload("res://world/city/CityWarren.gd")
const WarrenBuild := preload("res://world/city/WarrenBuild.gd")
const HubBuild := preload("res://world/city/HubBuild.gd")
const Postal := preload("res://world/city/CityPostal.gd")
const Freight := preload("res://world/freight/FreightSites.gd")
const Wardens := preload("res://world/warden/WardenSites.gd")
const CourierRoutes := preload("res://world/parkour/FacadeRoutes.gd")
const TransferPipe := preload("res://world/parkour/TierTransferPipe.gd")
const Ascent := preload("res://world/parkour/FacadeAscent.gd")
const FacadeGrips := preload("res://world/parkour/FacadeGrips.gd")

const Street := preload("res://world/city/StreetPlan.gd")
const Bypass = preload("res://world/city/BypassV7.gd")
const SLAB := 1.4
const PARAPET_H := 1.15
const PARAPET_T := 0.45
const METAL := Color("#4a4d52")
const RUST := Color("#51585b")
const DECK_TINT := Color("#77776f")


# ---------------------------------------------------------------- масса

# Resume between the shell, ascent and individual storeys. The immediate
# builder used by tools and the streamer emit parts in the same order.
class MassCursor:
	var tiers: Array[int]
	var next := -2  # -2 core, -1 vertical routes, then indices into tiers


static func mass(parts: Parts, solids: Array, key: Vector2i, near: bool) -> void:
	mass_until(parts, solids, key, near, MassCursor.new(), 0x7FFFFFFFFFFFFFFF)


static func mass_until(parts: Parts, solids: Array, key: Vector2i, near: bool, cursor: MassCursor, deadline: int) -> bool:
	if cursor.next == -2:
		if not _mass_core(parts, solids, key, near):
			return true
		cursor.tiers = P.deck_tiers(key)
		cursor.next = -1
	if cursor.next == -1:
		if Time.get_ticks_usec() >= deadline: return false
		var l := P.lot(key)
		Ascent.mass(key, parts, solids, near)
		_high_links(parts, key, l.tint, near)
		_beacons(parts, key, l)
		cursor.next = 0
	while cursor.next < cursor.tiers.size():
		if Time.get_ticks_usec() >= deadline: return false
		_mass_deck(parts, solids, key, near, cursor.tiers[cursor.next])
		cursor.next += 1
	if Time.get_ticks_usec() >= deadline: return false
	_mass_frame(parts, solids, key, near)
	return true


static func _mass_core(parts: Parts, solids: Array, key: Vector2i, near: bool) -> bool:
	Overcity.build(parts,key,near)
	ceiling(parts, key, near)
	vault(parts, key)
	Slums.ground(parts, solids, key, near)
	var l := P.lot(key)
	if l.is_empty():
		return false
	if Giga.is_site(key):
		# Визуал — ориентир WorldStreamer (виден отовсюду); здесь только коллизия.
		if near:
			Giga.solids(key, solids)
		return false
	var tint: Color = l.tint
	var phase := P.r(key.x, key.y, 0, 30)
	var windows := lerpf(0.04, 0.22, P.r(key.x, key.y, 0, 31))
	# Интерьер: полость в теле башни и проём к галерее (только near — вблизи нужен проход).
	var holes: Array[AABB] = []
	var inside := Interiors.plan(key) if near else {}
	if not inside.is_empty():
		holes = [inside.cavity, inside.door]
	if near:
		holes.append_array(Res.cavities(key))
	holes.append_array(Warren.cavities(key, near))
	if near:
		holes.append_array(Postal.cavities(key))
	if Facade.enabled(key):
		holes.append_array(Facade.plan(key).cuts)
	for v: Dictionary in l.vols:
		var rect: Rect2 = v.rect
		var lo := float(v.lo)
		var hi := float(v.hi)
		var whole := AABB(Vector3(rect.position.x, lo, rect.position.y), Vector3(rect.size.x, hi - lo, rect.size.y))
		for piece in carve(whole, holes):
			var c := piece.get_center()
			parts.box(c, piece.size, tint, Parts.CONCRETE, windows, 0.12, phase)
			if near:
				solids.append([piece.size, Transform3D(Basis.IDENTITY, c)])
	if not inside.is_empty():
		_interior_mouth(parts, solids, inside, tint)
	# Жилые ряды — вместе с вырезанной под них полостью, в том же чанке (без дыр между слоями).
	if near:
		# Самострой: явные боксы-коллизии в solids, деталям DetailCollision не дублируем.
		parts.collide = false
		for t in P.deck_tiers(key):
			for nest in Res.nests(key, t):
				ResBuild.build(parts, solids, nest)
		parts.collide = true
	return true


static func _mass_deck(parts: Parts, solids: Array, key: Vector2i, near: bool, t: int) -> void:
	_gallery_slab(parts, key, t)
	Bypass.mass(parts,key,t,near)
	var link:=Links.at(key,t)
	if not link.is_empty():
		Links.Span.new(parts,solids,link,near).build()
	var p := P.platform(key, t)
	if not p.is_empty():
		_platform_slab(parts, p, near)
	for s: Vector2i in [P.PX, P.PZ]:
		var b := P.bridge(key, s, t)
		if not b.is_empty():
			_bridge_slab(parts, b, near)
			var roof:=Viaduct.plan(b)
			if not roof.is_empty():
				Viaduct.new(parts,solids,roof,near).build()


static func _mass_frame(parts: Parts, solids: Array, key: Vector2i, near: bool) -> void:
	var l := P.lot(key)
	var tint: Color = l.tint
	var phase := P.r(key.x, key.y, 0, 30)
	for t in range(C.TIER_MIN - 1, C.TIER_MAX + 1):
		for s: Vector2i in [P.PX, P.PZ]:
			var st := P.strut(key, s, t)
			if st.is_empty():
				continue
			if float(st.get("rise", 0.0)) != 0.0:
				_diagonal(parts, solids, st, tint, phase, near)
				continue
			var rect := _span_rect(st)
			var c := Vector3(rect.get_center().x, float(st.y), rect.get_center().y)
			var size := Vector3(rect.size.x, float(st.thick), rect.size.y)
			parts.box(c, size, tint.darkened(0.12), Parts.CONCRETE, 0.0, 0.0, phase)
			if near:
				solids.append([size, Transform3D(Basis.IDENTITY, c)])
				_strut_detail(parts, st, rect)
	_drum(parts, solids, key, near)
	if Facade.enabled(key):
		Facade.structure(parts, key, near, l)
		for court:Dictionary in Facade.plan(key).courts:
			Works.new(parts,solids,court,near).court()
	for t in range(C.TIER_MIN - 1, C.TIER_MAX + 1):
		for s: Vector2i in [P.PX, P.PZ]:
			var tr := P.trunk(key, s, t)
			if not tr.is_empty():
				_trunk(parts, tr, near)
	if near:
		_tower_detail(parts, key, l)
		_cables(parts, key)


## Модульный рельеф одной грани (vi — номер объёма с 1, side — индекс в P.SIDES).
static func face(parts: Parts, key: Vector2i, vi: int, side: int, near: bool) -> void:
	var l := P.lot(key)
	if l.is_empty() or vi < 1 or vi > l.vols.size() or Giga.is_site(key):
		return
	Tower.face(parts, key, vi, l.vols[vi - 1], P.SIDES[side], near, l)


## Верхнее перекрытие: монолитная плита (бетон, не панели). Кессонные балки идут непрерывно
## через участки по мировой сетке 130 м, поэтому соседние плиты читаются как одно перекрытие.
## По краю световой шахты — тяжёлая обвязка, снизу — подвешенные короба и лампы.
static func ceiling(parts: Parts, key: Vector2i, near: bool) -> void:
	var rect := P.ceiling(key)
	if rect.size == Vector2.ZERO:
		return
	var c := rect.get_center()
	var tint := Color("#56585a")
	parts.box(Vector3(c.x, C.CEIL_Y + C.CEIL_T * 0.5, c.y), Vector3(rect.size.x, C.CEIL_T, rect.size.y), tint, Parts.CONCRETE)
	var pitch := C.LOT * 0.5
	for i in 2:
		var f := float(i) * pitch + pitch * 0.5
		parts.box(Vector3(rect.position.x + f, C.CEIL_Y - 9.0, c.y), Vector3(8.0, 18.0, rect.size.y), tint.darkened(0.2), Parts.CONCRETE)
		parts.box(Vector3(c.x, C.CEIL_Y - 9.0, rect.position.y + f), Vector3(rect.size.x, 18.0, 8.0), tint.darkened(0.2), Parts.CONCRETE)
	for s in P.SIDES:
		if P.ceiling(key + s).size != Vector2.ZERO:
			continue
		var edge := P._edge(rect, s) - float(s.x + s.y) * 6.0
		var size := Vector3(12.0, 34.0, rect.size.y) if s.x != 0 else Vector3(rect.size.x, 34.0, 12.0)
		var p := Vector3(edge, C.CEIL_Y - 17.0 + C.CEIL_T * 0.5, c.y) if s.x != 0 else Vector3(c.x, C.CEIL_Y - 17.0 + C.CEIL_T * 0.5, edge)
		parts.box(p, size, tint.darkened(0.3), Parts.CONCRETE)
	if not near:
		return
	for i in 3:
		if P.r(key.x, key.y, i, 330) > 0.5:
			continue
		var x := rect.position.x + rect.size.x * lerpf(0.15, 0.85, P.r(key.x, key.y, i, 331))
		var z := rect.position.y + rect.size.y * lerpf(0.15, 0.85, P.r(key.x, key.y, i, 332))
		var h := lerpf(12.0, 40.0, P.r(key.x, key.y, i, 333))
		parts.box(Vector3(x, C.CEIL_Y - h * 0.5, z), Vector3(lerpf(14.0, 30.0, P.r(key.x, key.y, i, 334)), h, lerpf(14.0, 30.0, P.r(key.x, key.y, i, 335))), tint.darkened(0.35), Parts.PANEL, 0.2, 0.3, 0.7)
		parts.box(Vector3(x, C.CEIL_Y - h - 0.4, z), Vector3(3.0, 0.6, 3.0), Tower.LAMP, Parts.LAMP)


## Высотная связь: балка с рёбрами снизу, пучок труб под ней, башмаки у стен.
static func _high_links(parts: Parts, key: Vector2i, tint: Color, near: bool) -> void:
	var spans:=P.high_links(key)
	# Соседние балки одной опоры утапливаются в фасад на разную глубину.
	for index in spans.size():
		var lk: Dictionary = spans[index]
		var inset := 0.64 * float(index)
		if Overcity.on(): Overcity.spine(parts,key,lk,spans,near)
		var axis := Vector3(1, 0, 0) if int(lk.axis) == 0 else Vector3(0, 0, 1)
		var side := Vector3(0, 0, 1) if int(lk.axis) == 0 else Vector3(1, 0, 0)
		var a: float = lk.from
		var b: float = lk.to
		var w: float = lk.w
		var d: float = lk.d
		var y: float = lk.y
		var lat := side * float(lk.lat)
		var length := absf(b - a) + 4.0
		parts.box(axis * (a + b) * 0.5 + lat + Vector3.UP * y, axis * length + side * w + Vector3.UP * d, tint.darkened(0.08), Parts.CONCRETE, 0.0, 0.0, 0.3)
		if index>0:
			var span_skin := axis*(length+inset)+side*w+Vector3.UP*d
			(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(span_skin),axis*(a+b)*0.5+lat+Vector3.UP*y))
		for e in [a, b]:
			parts.box(axis * e + lat + Vector3.UP * (y - d * 0.15), axis * 18.0 + side * (w * 1.5) + Vector3.UP * (d * 1.4), tint.darkened(0.25), Parts.CONCRETE)
			if index>0:
				var collar := axis*(18.0+inset)+side*(w*1.5)+Vector3.UP*(d*1.4)
				(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(collar),axis*e+lat+Vector3.UP*(y-d*0.15)))
		var n := floori(length / 40.0)
		for i in range(1, n):
			var p := axis * lerpf(a, b, float(i) / float(n)) + lat + Vector3.UP * (y - d * 0.5 - 2.0)
			parts.box(p, axis * 3.0 + side * (w + 2.0) + Vector3.UP * 4.0, tint.darkened(0.3), Parts.CONCRETE)
			parts.box(p + Vector3.DOWN * 2.5, Vector3(1.5, 0.6, 1.5), Tower.LAMP, Parts.LAMP)
		for k in 2:
			var off := lat + side * (w * 0.25 * (float(k) * 2.0 - 1.0)) + Vector3.UP * (y - d * 0.5 - 6.0)
			parts.tube(axis * a + off, axis * b + off, 2.2, METAL if k == 0 else RUST)


## Огни на гранях высоких башен через 90 м: видны издалека, дают масштаб в дымке.
static func _beacons(parts: Parts, key: Vector2i, l: Dictionary) -> void:
	if float(l.top) < 1300.0:
		return
	var col := Color("#c89060") if P.r(key.x, key.y, 0, 410) < 0.07 else Color("#afbfbd")
	var yy := 1150.0
	while yy < float(l.top) - 40.0:
		var rect := P.rect_at(l, yy)
		if rect.size != Vector2.ZERO:
			for s in P.SIDES:
				if P.r(key.x, key.y, int(yy) + P.SIDES.find(s), 411) < 0.4:
					continue
				var span := rect.size.y if s.x != 0 else rect.size.x
				var face := P._edge(rect, s) + float(s.x + s.y) * 0.51
				var c := Vector3(face, yy, rect.get_center().y) if s.x != 0 else Vector3(rect.get_center().x, yy, face)
				var n := 3 + P.h(key.x, key.y, int(yy), 412) % 4
				for i in n:
					var u := (float(i) + 0.5) / float(n) - 0.5
					var p := c + (Vector3(0, 0, span * 0.8 * u) if s.x != 0 else Vector3(span * 0.8 * u, 0, 0))
					parts.box(p, Vector3(0.6, 3.0, 4.81) if s.x != 0 else Vector3(4.81, 3.0, 0.6), col, Parts.LAMP)
		yy += 90.0


## Свод: сегменты рёбер через участок (непрерывны между соседями) и капитель в узле.
## Поперечные рёбра мельче главных — их грани не совпадают (без z-fighting).
static func vault(parts: Parts, key: Vector2i) -> void:
	if not C.VAULT_ENABLED:
		return
	var n := C.VAULT_EVERY
	var on_x := posmod(key.x, n) == 0
	var on_z := posmod(key.y, n) == 0
	if not on_x and not on_z:
		return
	var c := Vector3(float(key.x) * C.LOT, 0.0, float(key.y) * C.LOT)
	var tint := Color("#3a3c3f")
	var d := C.VAULT_RIB_D
	var w := C.VAULT_RIB_W
	if on_x:
		parts.box(c + Vector3(0, C.VAULT_Y - d * 0.5, 0), Vector3(w, d, C.LOT), tint, Parts.CONCRETE)
	if on_z:
		parts.box(c + Vector3(0, C.VAULT_Y - 10.0 - d * 0.35, 0), Vector3(C.LOT, d * 0.7, w * 0.8), tint.darkened(0.08), Parts.CONCRETE)
	if on_x and on_z:
		parts.box(c + Vector3(0, C.VAULT_Y - d - 30.0, 0), Vector3(170.0, 60.0, 170.0), tint.darkened(0.15), Parts.CONCRETE)


## Барабан-резервуар: цилиндр, пояса-бандажи, купол-крышка, хомуты к стене.
static func _drum(parts: Parts, solids: Array, key: Vector2i, near: bool) -> void:
	var d := P.drum(key)
	if d.is_empty():
		return
	var base: Vector3 = d.center
	var radius := float(d.radius)
	var height := float(d.height)
	var tint := Color("#6f6c66")
	parts.drum(base, radius, height, tint, Parts.CONCRETE, 0.03)
	parts.drum(base + Vector3.UP * height, radius * 0.82, 6.0, tint.darkened(0.3), Parts.DARK)
	if near:
		solids.append([Vector3(radius * 1.6, height, radius * 1.6), Transform3D(Basis.IDENTITY, base + Vector3.UP * height * 0.5)])
	var bands := floori(height / 38.0)
	for i in range(1, bands + 1 if near else 2):
		var y := base.y + height * float(i) / float(bands + 1)
		parts.collide = false
		parts.drum(Vector3(base.x, y - 1.2, base.z), radius + 0.35, 2.4, METAL.darkened(0.2), Parts.METAL)
		parts.collide = true
	if not near:
		return
	var s: Vector2i = d.side
	var inward := -Vector3(s.x, 0, s.y)
	for i in 3:
		var y := base.y + height * (0.2 + 0.3 * float(i))
		var p := Vector3(base.x, y, base.z)
		parts.beam(p + inward * radius * 0.7, p + inward * (radius * 0.55 + 6.0), 3.0, 4.0, METAL, Parts.METAL)


## Магистраль поперёк каньона: трубы с фланцами, опорные хомуты у стен, тёплая лампа.
static func _trunk(parts: Parts, tr: Dictionary, near: bool) -> void:
	var axis := Vector3(1, 0, 0) if int(tr.axis) == 0 else Vector3(0, 0, 1)
	var side := Vector3(0, 0, 1) if int(tr.axis) == 0 else Vector3(1, 0, 0)
	var rad := float(tr.radius)
	var y := float(tr.y)
	for i in int(tr.count):
		var lat := float(tr.lateral) + rad * (1.3 + 2.6 * float(i))
		var a := axis * float(tr.from) + side * lat + Vector3(0, y, 0)
		var b := axis * float(tr.to) + side * lat + Vector3(0, y, 0)
		var col := METAL if i % 2 == 0 else RUST
		parts.tube(a, b, rad, col)
		if not near:
			continue
		var length := (b - a).length()
		var n := floori(length / 12.0)
		for k in range(1, n):
			var p := a.lerp(b, float(k) / float(n))
			parts.collide = false
			parts.tube(p - axis * 0.4, p + axis * 0.4, rad * 1.18, METAL.darkened(0.3))
			parts.collide = true
		for p in [a, b]:
			var inward := (b - a).normalized() * (0.9 if p == a else -0.9)
			parts.box(p + inward, Vector3(3.0, rad * 2.8, rad * 2.8) if int(tr.axis) == 0 else Vector3(rad * 2.8, rad * 2.8, 3.0), METAL.darkened(0.2), Parts.METAL)
			# Межосевое расстояние соседних башмаков 2.6 R, оставляем шов между ними.
			var casing := axis*3.0 + side*(rad*2.52) + Vector3.UP*(rad*2.8)
			(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(casing),p+inward))
	if near:
		var mid := axis * (float(tr.from) + float(tr.to)) * 0.5 + side * float(tr.lateral) + Vector3(0, y - rad - 0.6, 0)
		parts.box(mid, Vector3(1.2, 0.4, 1.2), Tower.LAMP, Parts.LAMP)


## Наклонная подпорка между башнями: тяжёлая балка с башмаками на обоих концах.
static func _diagonal(parts: Parts, solids: Array, st: Dictionary, tint: Color, phase: float, near: bool) -> void:
	var axis := Vector3(1, 0, 0) if int(st.axis) == 0 else Vector3(0, 0, 1)
	var lat := float(st.lateral)
	var y := float(st.y)
	var rise := float(st.rise)
	var p0 := axis * float(st.from) + Vector3(0, y, 0) + (Vector3(0, 0, lat) if int(st.axis) == 0 else Vector3(lat, 0, 0))
	var p1 := p0 + axis * (float(st.to) - float(st.from)) + Vector3(0, rise, 0)
	var w := float(st.width)
	var thick := float(st.thick)
	parts.beam(p0, p1, w, thick, tint.darkened(0.15), Parts.CONCRETE)
	for p in [p0, p1]:
		parts.box(p, Vector3(thick * 1.6, thick * 1.8, w + 3.0) if int(st.axis) == 0 else Vector3(w + 3.0, thick * 1.8, thick * 1.6), tint.darkened(0.25), Parts.CONCRETE)
	if not near:
		return
	var d := p1 - p0
	var basis := Basis.looking_at(d.normalized(), Vector3.UP, true)
	solids.append([Vector3(w, thick, d.length()), Transform3D(basis, (p0 + p1) * 0.5)])
	parts.tube(p0 + Vector3.UP * (thick * 0.5 + 1.0), p1 + Vector3.UP * (thick * 0.5 + 1.0), 1.1, RUST)


static func _span_rect(b: Dictionary) -> Rect2:
	var w := float(b.width)
	if int(b.axis) == 0:
		return Rect2(float(b.from), float(b.lateral) - w * 0.5, float(b.to) - float(b.from), w)
	return Rect2(float(b.lateral) - w * 0.5, float(b.from), w, float(b.to) - float(b.from))


static func _gallery_slab(parts: Parts, key: Vector2i, t: int) -> void:
	var d := P.deck(key, t)
	var y := float(d.y)
	for rect in Ascent.floors(key, t):
		parts.box(Vector3(rect.get_center().x, y - SLAB * 0.5, rect.get_center().y), Vector3(rect.size.x, SLAB, rect.size.y), DECK_TINT, Parts.DECK)


static func _platform_slab(parts: Parts, p: Dictionary, near: bool) -> void:
	var rect: Rect2 = p.rect
	var y := float(p.y)
	parts.box(Vector3(rect.get_center().x, y - SLAB, rect.get_center().y), Vector3(rect.size.x, SLAB * 2.0, rect.size.y), DECK_TINT, Parts.DECK)
	if not near:
		return
	# Подкосы от стены башни к внешнему краю консоли.
	var s: Vector2i = p.side
	var out := Vector3(s.x, 0, s.y)
	var along := Vector3(0, 0, 1) if s.x != 0 else Vector3(1, 0, 0)
	var length := rect.size.y if s.x != 0 else rect.size.x
	var depth := rect.size.x if s.x != 0 else rect.size.y
	var inner := Vector3(rect.get_center().x, y, rect.get_center().y) - out * depth * 0.5
	var n := maxi(2, floori(length / 14.0))
	for i in n:
		var a := inner + along * lerpf(-length * 0.5 + 3.0, length * 0.5 - 3.0, float(i) / float(n - 1))
		parts.beam(a + Vector3.DOWN * 18.0 - out * 0.5, a + out * depth * 0.92 + Vector3.DOWN * 2.6, 1.6, 2.2, METAL, Parts.METAL)


static func _bridge_slab(parts: Parts, b: Dictionary, near: bool) -> void:
	var rect := P.bridge_rect(b)
	if near and Facade.enabled(b.a):
		Facade.bridge(parts,b)
	var y := float(b.y)
	var heavy := float(b.width) > 12.5 or bool(b.long)
	var depth := 4.0 if heavy else 2.2
	parts.box(Vector3(rect.get_center().x, y - depth * 0.5, rect.get_center().y), Vector3(rect.size.x, depth, rect.size.y), DECK_TINT.darkened(0.08), Parts.DECK)
	if not near:
		return
	var axis := Vector3(1, 0, 0) if int(b.axis) == 0 else Vector3(0, 0, 1)
	var side := Vector3(0, 0, 1) if int(b.axis) == 0 else Vector3(1, 0, 0)
	var a := Vector3(rect.get_center().x, y, rect.get_center().y) - axis * (float(b.to) - float(b.from)) * 0.5
	var length := float(b.to) - float(b.from)
	var w := float(b.width)
	# Ферма под настилом: два пояса и раскосы.
	for k: float in [-0.42, 0.42]:
		var off := side * w * k
		parts.beam(a + off + Vector3.DOWN * (depth + 0.6), a + off + axis * length + Vector3.DOWN * (depth + 0.6), 0.9, 1.2, METAL, Parts.METAL)
		parts.beam(a + off + Vector3.DOWN * (depth + 4.8), a + off + axis * length + Vector3.DOWN * (depth + 4.8), 0.8, 1.0, METAL, Parts.METAL)
		var bays := maxi(2, floori(length / 9.0))
		for i in bays:
			var p0 := a + off + axis * (length * float(i) / bays) + Vector3.DOWN * (depth + 0.6)
			var p1 := a + off + axis * (length * float(i + 1) / bays) + Vector3.DOWN * (depth + 4.8)
			parts.beam(p0, p1, 0.5, 0.5, METAL, Parts.METAL)
	if heavy:
		parts.tube(a + side * w * 0.3 + Vector3.DOWN * (depth + 2.6), a + side * w * 0.3 + axis * length + Vector3.DOWN * (depth + 2.6), 1.3, RUST)


static func _strut_detail(parts: Parts, st: Dictionary, rect: Rect2) -> void:
	var y := float(st.y)
	var axis := Vector3(1, 0, 0) if int(st.axis) == 0 else Vector3(0, 0, 1)
	var side := Vector3(0, 0, 1) if int(st.axis) == 0 else Vector3(1, 0, 0)
	var length := rect.size.x if int(st.axis) == 0 else rect.size.y
	var w := float(st.width)
	var a := Vector3(rect.get_center().x, y, rect.get_center().y) - axis * length * 0.5
	var thick := float(st.thick)
	# Рёбра по нижней грани и поперечные пояса — масса читается как инженерная, а не как кирпич.
	var bays := maxi(2, floori(length / 11.0))
	for i in range(1, bays):
		var p := a + axis * (length * float(i) / bays) + Vector3.DOWN * thick * 0.5
		parts.box(p + Vector3.DOWN * 0.8, Vector3(1.4 if int(st.axis) == 0 else w + 1.0, 1.6, w + 1.0 if int(st.axis) == 0 else 1.4), METAL.lightened(0.1), Parts.METAL)
	parts.tube(a + side * (w * 0.5 + 1.2) + Vector3.UP * thick * 0.2, a + side * (w * 0.5 + 1.2) + axis * length + Vector3.UP * thick * 0.2, 0.9, RUST)


static func _near_lift(l: Dictionary, s: Vector2i, span: float, u: float, clearance: float) -> bool:
	if l.lift_side != s:
		return false
	var m := lerpf(0.3, 0.6, float(l.lift_shift) * 0.5 + 0.5) * (span * 0.5 - 6.0)
	return absf(absf(u) - m) < clearance


## Карнизы уступов и кронштейны под галереями. Рельеф граней — в CityTower.face().
static func _tower_detail(parts: Parts, key: Vector2i, l: Dictionary) -> void:
	var tint: Color = l.tint
	for v: Dictionary in l.vols:
		var rect: Rect2 = v.rect
		var hi := float(v.hi)
		# Пояс-карниз на уступе: тяжёлая плита по периметру.
		if hi < float(l.top) - 1.0:
			parts.box(Vector3(rect.get_center().x, hi + 1.0, rect.get_center().y), Vector3(rect.size.x + 3.0, 2.0, rect.size.y + 3.0), tint.darkened(0.2), Parts.CONCRETE)
			# Нижняя грань карниза заходит за стык соседних секций.
			var soffit := Vector3(rect.size.x+3.0,2.24,rect.size.y+3.0)
			(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(soffit),Vector3(rect.get_center().x,hi+0.88,rect.get_center().y)))
	# Кронштейны под галереями.
	for t in P.deck_tiers(key):
		var d := P.deck(key, t)
		var w: Rect2 = d.wall
		var dep := float(d.depth)
		for s in P.SIDES:
			var span := w.size.y if s.x != 0 else w.size.x
			var face := P._edge(w, s)
			var normal := Vector3(s.x, 0, s.y)
			var along := Vector3(0, 0, 1) if s.x != 0 else Vector3(1, 0, 0)
			var origin := Vector3(face, float(d.y), w.get_center().y) if s.x != 0 else Vector3(w.get_center().x, float(d.y), face)
			var n := maxi(2, floori(span / 10.0))
			for i in n + 1:
				var u := lerpf(-span * 0.5, span * 0.5, float(i) / n)
				if _near_lift(l, s, span, u, 5.0):
					continue
				var p := origin + along * u
				parts.beam(p + Vector3.DOWN * 7.0, p + normal * (dep - 0.6) + Vector3.DOWN * SLAB, 0.9, 1.1, tint.darkened(0.3), Parts.CONCRETE)


static func _cables(parts: Parts, key: Vector2i) -> void:
	_cables_body(parts, key)
	parts.collide = true


static func _cables_body(parts: Parts, key: Vector2i) -> void:
	for s: Vector2i in [P.PX, P.PZ]:
		var b := P.lot(key + s)
		if b.is_empty():
			continue
		for t in range(C.TIER_MIN, C.TIER_MAX + 1):
			if P.r(key.x, key.y, t * 2 + (0 if s.x != 0 else 1), 60) > 0.18:
				continue
			var y := P.tier_y(t) + 40.0
			if P._drum_blocks(key, s, y) or P._drum_blocks(key + s, -s, y):
				continue
			var ra := P.rect_at(P.lot(key), y)
			var rb := P.rect_at(b, y)
			if ra.size == Vector2.ZERO or rb.size == Vector2.ZERO:
				continue
			var lo := maxf(ra.position.y, rb.position.y) if s.x != 0 else maxf(ra.position.x, rb.position.x)
			var hi := minf(ra.end.y, rb.end.y) if s.x != 0 else minf(ra.end.x, rb.end.x)
			if hi - lo < 6.0:
				continue
			var lat := lerpf(lo + 2.0, hi - 2.0, P.r(key.x, key.y, t, 61))
			var x0 := P._edge(ra, s)
			var x1 := P._edge(rb, -s)
			var bundle := 1 + P.h(key.x, key.y, t, 62) % 3
			for k in bundle:
				var radius := lerpf(0.35, 1.1, P.r(key.x, key.y, t * 3 + k, 63))
				var sag := lerpf(2.5, 4.5, P.r(key.x, key.y, t * 3 + k, 64))
				var off := float(k) * 2.4
				var pts: Array[Vector3] = []
				for i in 7:
					var f := float(i) / 6.0
					var along := lerpf(x0, x1, f)
					var yy := y - sag * 4.0 * f * (1.0 - f) - off * 0.3
					pts.append(Vector3(along, yy, lat + off) if s.x != 0 else Vector3(lat + off, yy, along))
				# Толстые кабели (от 1 м в диаметре) — твёрдые, тонкие — только визуал.
				parts.collide = radius >= 0.5
				for i in 6:
					parts.tube(pts[i], pts[i + 1], radius, Color("#2f3135"))
				parts.collide = true
				for p in [pts[0], pts[6]]:
					parts.box(p, Vector3.ONE * (radius * 3.0 + 0.8), METAL.darkened(0.3), Parts.METAL)


# ---------------------------------------------------------------- проходимый слой

static func walk(parts: Parts, solids: Array, parent: Node3D, key: Vector2i, t: int, dock: Dictionary = {}) -> void:
	var d := P.deck(key, t)
	if d.is_empty():
		return
	var y := float(d.y)
	for rect in Ascent.floors(key, t):
		solids.append([Vector3(rect.size.x, SLAB, rect.size.y), Transform3D(Basis.IDENTITY, Vector3(rect.get_center().x, y - SLAB * 0.5, rect.get_center().y))])
	# Парапет по внешнему краю галереи с разрывами под мосты и площадку.
	var o: Rect2 = (d.wall as Rect2).grow(float(d.depth))
	CourierRoutes.build_for_tier(parts,solids,parent,key,t)
	TransferPipe.build_for_tier(parts,solids,parent,key,t)
	Ascent.mount(parent,key,t)
	FacadeGrips.build_for_tier(parts,solids,parent,key,t,d)
	if Facade.enabled(key):
		Facade.gallery(parts,key,t,d)
	else:
		_gallery_lights(parts, key, t, d)
	var inside := Interiors.plan(key)
	var J = load("res://world/city/ChunkJob.gd")
	var t1 := Time.get_ticks_usec()
	if not inside.is_empty() and int(inside.tier) == t:
		_interior_room(parent, inside, key)
	var t2 := Time.get_ticks_usec()
	var pw := Postal.at(key, t)
	if not pw.is_empty():
		_postal_room(parts, solids, parent, pw, key)
	for wr in Warren.at(key, t):
		if String(wr.get("kind", "")) == "hub":
			HubBuild.build(parts, solids, wr)
		else:
			WarrenBuild.build(parts, solids, wr)
	var t3 := Time.get_ticks_usec()
	J.prof["w_interior"] = float(J.prof.get("w_interior", 0.0)) + float(t2 - t1) / 1000.0
	J.prof["w_warren"] = float(J.prof.get("w_warren", 0.0)) + float(t3 - t2) / 1000.0

	var gaps := P.gallery_gaps(key, t)
	var next:Dictionary=dock.get("courier_route",{})
	if next.has("gate") and next.dest==Vector3i(key.x,t,key.y):
		gaps[-next.side].append(next.gate)
	Bypass.walk(key,t,solids,gaps,parent)
	# Extend a local copy only. Each opening already has a solid return landing.
	var service_gaps := TransferPipe.parapet_gaps(key,t)
	if not service_gaps.is_empty():
		gaps = gaps.duplicate(true)
		for side: Vector2i in service_gaps:
			(gaps[side] as Array).append_array(service_gaps[side])
	Vent.walk(key,t,gaps,parts,solids,parent)
	Exchange.walk(key,t,gaps,parts,solids,parent)
	Links.walk(key,t,gaps,parent)
	Street.emit(parts,solids,Street.deck(key,t,d,gaps))
	for s in P.SIDES:
		var fixed := P._edge(o, s) - float(s.x + s.y) * PARAPET_T * 0.5
		var from := o.position.y if s.x != 0 else o.position.x
		var to := o.end.y if s.x != 0 else o.end.x
		for seg in _cut(from, to, gaps[s]):
			_parapet(parts, solids, s.x != 0, fixed, seg.x, seg.y, y)
	# Боковые ограждения сохраняют открытый заход на люльку с галереи.
	for hole in P.lift_holes(key, t):
		var inward: Vector3 = Vector3(P.lot(key).lift_side.x, 0, P.lot(key).lift_side.y)
		if absf(inward.x) > 0.5:
			_parapet(parts, solids, false, hole.position.y - PARAPET_T * 0.5, hole.position.x, hole.end.x, y)
			_parapet(parts, solids, false, hole.end.y + PARAPET_T * 0.5, hole.position.x, hole.end.x, y)
		else:
			_parapet(parts, solids, true, hole.position.x - PARAPET_T * 0.5, hole.position.y, hole.end.y, y)
			_parapet(parts, solids, true, hole.end.x + PARAPET_T * 0.5, hole.position.y, hole.end.y, y)
	var p := P.platform(key, t)
	if not p.is_empty():
		var rect: Rect2 = p.rect
		var s: Vector2i = p.side
		solids.append([Vector3(rect.size.x, SLAB * 2.0, rect.size.y), Transform3D(Basis.IDENTITY, Vector3(rect.get_center().x, y - SLAB, rect.get_center().y))])
		var freight_site := Freight.from_platform(key, t, p)
		if not freight_site.is_empty():
			var freight_sites: Array = parent.get_meta(&"freight_sites", [])
			freight_sites.append(freight_site)
			parent.set_meta(&"freight_sites", freight_sites)
		var warden_site := Wardens.from_platform(key, t, p)
		if not warden_site.is_empty():
			var warden_sites: Array = parent.get_meta(&"warden_sites", [])
			warden_sites.append(warden_site)
			parent.set_meta(&"warden_sites", warden_sites)
		var reserved := not freight_site.is_empty() or not warden_site.is_empty()
		Street.emit(parts,solids,Street.platform(key,t,p,reserved))
		for side in P.SIDES:
			if side == -s:
				continue
			var fixed := P._edge(rect, side) - float(side.x + side.y) * PARAPET_T * 0.5
			var from := rect.position.y if side.x != 0 else rect.position.x
			var to := rect.end.y if side.x != 0 else rect.end.x
			_parapet(parts, solids, side.x != 0, fixed, from, to, y)
	for s: Vector2i in [P.PX, P.PZ]:
		var b := P.bridge(key, s, t)
		if b.is_empty():
			continue
		var rect := P.bridge_rect(b)
		var depth := 4.0 if float(b.width) > 12.5 or bool(b.long) else 2.2
		solids.append([Vector3(rect.size.x, depth, rect.size.y), Transform3D(Basis.IDENTITY, Vector3(rect.get_center().x, y - depth * 0.5, rect.get_center().y))])
		var roof:=Viaduct.plan(b)
		var dispatch:=Dispatch.plan(b,roof,dock)
		# A viaduct and a loading line have disjoint ownership. Street equipment
		# takes the opposite side and the main slab always stays intact.
		var flank:=roof if dispatch.is_empty() else dispatch
		if not dispatch.is_empty():
			Dispatch.new(parts,solids,dispatch,true).build()
			var routes:Array=parent.get_meta(&"dispatch_routes",[])
			routes.append(dispatch)
			parent.set_meta(&"dispatch_routes",routes)
		if not next.is_empty() and dock.a==key and dock.t==t and dock.axis==b.axis:
			flank=next
			Links.Span.new(parts,solids,next,true).build(parent)
		var line:=Line.plan(b,flank,dock)
		if not line.is_empty():
			flank=line
			Line.new(parts,solids,line,true).build()
		Street.emit(parts,solids,Street.bridge(b,flank,dock))
		for side: Vector2i in ([Vector2i(0, 1), Vector2i(0, -1)] if int(b.axis) == 0 else [Vector2i(1, 0), Vector2i(-1, 0)]):
			var fixed := P._edge(rect, side) - float(side.x + side.y) * PARAPET_T * 0.5
			var from := rect.position.y if side.x != 0 else rect.position.x
			var to := rect.end.y if side.x != 0 else rect.end.x
			# The owner of a long span also owns both ends of the walkway opening.
			if not dock.is_empty() and dock.a == key and dock.t == t and dock.axis == b.axis and dock.side == side:
				var gates: Array = dock.get("gates",[Vector2(dock.at-1.9,dock.at+1.9)])
				for edge in _cut(from,to,gates):
					_parapet(parts, solids, side.x != 0, fixed, edge.x, edge.y, y, false)
			elif not flank.is_empty() and flank.side==side:
				for edge in _cut(from,to,flank.gates):
					_parapet(parts, solids, side.x != 0, fixed, edge.x, edge.y, y)
			else:
				_parapet(parts, solids, side.x != 0, fixed, from, to, y, not bool(b.long))
	var lift := P.lift(key, t)
	if not lift.is_empty():
		var node:Node3D
		if C.DISTRICT_EVENTS:
			node = Cradle.build(parent,lift,P.h5(key.x,key.y,t,11606))
		else:
			node = Lift.build(parent, lift.origin, lift.inward, float(lift.travel))
		node.name = "Lift_%d_%d_%d" % [key.x, t, key.y]


static func _cut(from: float, to: float, gaps: Array) -> Array[Vector2]:
	var out: Array[Vector2] = [Vector2(from, to)]
	for g: Vector2 in gaps:
		var next: Array[Vector2] = []
		for seg in out:
			if g.y <= seg.x or g.x >= seg.y:
				next.append(seg)
				continue
			if g.x > seg.x:
				next.append(Vector2(seg.x, g.x))
			if g.y < seg.y:
				next.append(Vector2(g.y, seg.y))
		out = next
	return out


## Светильники галереи: на стене через 14 м (часть не горит), сигнальная полоса района под потолком.
## Только эмиссия — без источников света, чтобы не нагружать рендер.
static func _gallery_lights(parts: Parts, key: Vector2i, t: int, d: Dictionary) -> void:
	var w: Rect2 = d.wall
	var y := float(d.y)
	var signal_col: Color = Tower.BIOMES[Tower.biome(key)][1]
	var l := P.lot(key)
	for s in P.SIDES:
		var span := w.size.y if s.x != 0 else w.size.x
		var face := P._edge(w, s) + float(s.x + s.y) * 0.25
		var along := Vector3(0, 0, 1) if s.x != 0 else Vector3(1, 0, 0)
		var origin := Vector3(face, y, w.get_center().y) if s.x != 0 else Vector3(w.get_center().x, y, face)
		var n := floori(span / 14.0)
		if Res.has_row(key, t, s):
			continue
		var mid := w.get_center().y if s.x != 0 else w.get_center().x
		var holes: Array[Vector2] = []
		for wr in Warren.at(key, t):
			if wr.s == s:
				holes.append(Vector2(float(wr.cu) - float(wr.nw) * 0.5 - 1.2 - mid, float(wr.cu) + float(wr.nw) * 0.5 + 1.2 - mid))
		for i in n:
			var u := -span * 0.5 + 7.0 + float(i) * 14.0
			var in_hole := false
			for hb in holes:
				in_hole = in_hole or (u > hb.x - 0.8 and u < hb.y + 0.8)
			if in_hole or Tower._near_lift(l, s, span, u, 6.0) or P.r(key.x, key.y, t * 97 + i * 4 + P.SIDES.find(s), 340) < 0.25:
				continue
			parts.box(origin + along * u + Vector3.UP * 3.1, Vector3(0.3, 0.25, 1.4) if s.x != 0 else Vector3(1.4, 0.25, 0.3), Tower.LAMP, Parts.LAMP)
		if P.r(key.x, key.y, t * 4 + P.SIDES.find(s), 341) < 0.5:
			for seg in P.subtract_bands(Vector2(-span * 0.4, span * 0.4), holes):
				if seg.y - seg.x < 2.0:
					continue
				var sc := origin + along * (seg.x + seg.y) * 0.5 + Vector3.UP * 5.4
				parts.box(sc, Vector3(0.15, 0.35, seg.y - seg.x) if s.x != 0 else Vector3(seg.y - seg.x, 0.35, 0.15), signal_col, Parts.LAMP)


## У грани башни intersection() может оставить субмиллиметровый лист.
## Не создаём из него отдельный меш и коллизию поперёк открытого двора.
const CUT_EPS := 0.001

## Вычесть из бокса набор AABB-дыр: результат — непересекающиеся боксы (разрез по осям).
static func carve(box: AABB, holes: Array[AABB]) -> Array[AABB]:
	var out: Array[AABB] = [box]
	for hole in holes:
		var next: Array[AABB] = []
		for b in out:
			var i := b.intersection(hole)
			if i.size.x <= 0.01 or i.size.y <= 0.01 or i.size.z <= 0.01:
				next.append(b)
				continue
			# Слои по Y (под/над дырой), затем по X, затем по Z.
			if i.position.y > b.position.y + CUT_EPS:
				next.append(AABB(b.position, Vector3(b.size.x, i.position.y - b.position.y, b.size.z)))
			if i.end.y < b.end.y - CUT_EPS:
				next.append(AABB(Vector3(b.position.x, i.end.y, b.position.z), Vector3(b.size.x, b.end.y - i.end.y, b.size.z)))
			var y0 := i.position.y
			var hy := i.size.y
			if i.position.x > b.position.x + CUT_EPS:
				next.append(AABB(Vector3(b.position.x, y0, b.position.z), Vector3(i.position.x - b.position.x, hy, b.size.z)))
			if i.end.x < b.end.x - CUT_EPS:
				next.append(AABB(Vector3(i.end.x, y0, b.position.z), Vector3(b.end.x - i.end.x, hy, b.size.z)))
			if i.position.z > b.position.z + CUT_EPS:
				next.append(AABB(Vector3(i.position.x, y0, b.position.z), Vector3(i.size.x, hy, i.position.z - b.position.z)))
			if i.end.z < b.end.z - CUT_EPS:
				next.append(AABB(Vector3(i.position.x, y0, i.end.z), Vector3(i.size.x, hy, b.end.z - i.end.z)))
		out = next
	return out


## Проём интерьера: пол-туннель от галереи до точки входа комнаты, тяжёлая перемычка и откосы.
static func _interior_mouth(parts: Parts, solids: Array, info: Dictionary, tint: Color) -> void:
	var door: AABB = info.door
	var y := float(info.y)
	# Пол туннеля вровень с галереей (верх плиты = y), продлён на метр наружу под стык.
	var floor_box := AABB(Vector3(door.position.x, y - SLAB, door.position.z), Vector3(door.size.x, SLAB, door.size.z))
	parts.box(floor_box.get_center(), floor_box.size, DECK_TINT, Parts.DECK)
	(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(floor_box.size),floor_box.get_center()+Vector3.UP*0.016))
	solids.append([floor_box.size, Transform3D(Basis.IDENTITY, floor_box.get_center())])
	var s: Vector2i = info.side
	var n := Vector3(s.x, 0, s.y)
	var across := Vector3(absf(n.z), 0, absf(n.x))
	var wall_pt: Vector3 = info.wall_pt
	var half_w := Interiors.DOOR_W * 0.5
	# Перемычка-архитрав: массивная балка над проёмом, выступает из фасада.
	parts.box(wall_pt + Vector3.UP * (Interiors.DOOR_H + 1.2) + n * 0.6, across * (Interiors.DOOR_W + 4.0) + Vector3.UP * 2.4 + n.abs() * 2.4, tint.darkened(0.2), Parts.CONCRETE)
	(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(across*(Interiors.DOOR_W+4.0)+Vector3.UP*2.27+n.abs()*2.4),wall_pt+Vector3.UP*(Interiors.DOOR_H+1.265)+n*0.6))
	# Откосы-пилоны по бокам.
	for sg in [-1.0, 1.0]:
		parts.box(wall_pt + across * sg * (half_w + 0.8) + Vector3.UP * (Interiors.DOOR_H * 0.5) + n * 0.4, across * 1.6 + Vector3.UP * Interiors.DOOR_H + n.abs() * 1.6, tint.darkened(0.28), Parts.CONCRETE)
		(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(across*1.44+Vector3.UP*(Interiors.DOOR_H+0.32)+n.abs()*1.6),wall_pt+across*sg*(half_w+0.8)+Vector3.UP*(Interiors.DOOR_H*0.5)+n*0.4))
	# Тусклая лампа над проёмом и полоса-маркер на полу туннеля.
	parts.box(wall_pt + Vector3.UP * (Interiors.DOOR_H - 0.3) - n * 0.6, across * 2.4 + Vector3(0, 0.2, 0) + n.abs() * 0.3, Tower.LAMP, Parts.LAMP)
	# Внутренний портал: стальная рама и порог там, где туннель выходит в зал.
	var inner: Vector3 = info.entry_w + n * 1.0
	parts.box(inner + Vector3.UP * 0.05, across * Interiors.DOOR_W + Vector3.UP * 0.1 + n.abs() * 0.8, METAL, Parts.METAL)
	(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(across*(Interiors.DOOR_W-0.12)+Vector3.UP*0.1+n.abs()*0.8),inner+Vector3.UP*0.05))
	parts.box(inner + Vector3.UP * (Interiors.DOOR_H + 0.4), across * (Interiors.DOOR_W + 1.6) + Vector3.UP * 0.8 + n.abs() * 1.2, METAL.darkened(0.2), Parts.METAL)
	for sg in [-1.0, 1.0]:
		parts.box(inner + across * sg * (half_w + 0.4) + Vector3.UP * (Interiors.DOOR_H * 0.5), across * 0.8 + Vector3.UP * Interiors.DOOR_H + n.abs() * 1.2, METAL.darkened(0.2), Parts.METAL)
	# Свет в глубине туннеля — переход читается как вход, не как обрыв.
	parts.box(inner + Vector3.UP * (Interiors.DOOR_H - 0.2) + n * 2.0, across * 3.0 + Vector3(0, 0.15, 0) + n.abs() * 0.4, Tower.LAMP, Parts.LAMP)


## Служебная локация почты (MegaPost Game V3) в теле башни: сцена + пол и обрамление проёма с галереи.
static func _postal_room(parts: Parts, solids: Array, parent: Node3D, pw: Dictionary, key: Vector2i) -> void:
	var m: AABB = pw.mouth
	var fl := AABB(Vector3(m.position.x, float(pw.y) - SLAB, m.position.z), Vector3(m.size.x, SLAB, m.size.z))
	parts.box(fl.get_center(), fl.size, DECK_TINT, Parts.DECK)
	solids.append([fl.size, Transform3D(Basis.IDENTITY, fl.get_center())])
	var n: Vector3 = pw.n
	var across := Vector3(absf(n.z), 0, absf(n.x))
	var e: Vector3 = pw.entry
	parts.box(e + Vector3.UP * 3.3 + n * 0.3, across * 3.6 + Vector3.UP * 0.8 + n.abs() * 1.0, Color("#55575a"), Parts.CONCRETE)
	parts.box(e + Vector3.UP * 3.05 - n * 0.2, across * 1.6 + Vector3(0, 0.12, 0) + n.abs() * 0.2, Tower.LAMP, Parts.LAMP)
	var room := Node3D.new()
	room.name = "Postal_%s_%d_%d" % [pw.id, key.x, key.y]
	room.transform = pw.xf
	room.set_meta("interior", "postal_" + String(pw.id))
	room.set_meta("city_postal", true)
	# Пока тяжёлая сцена не готова, физическая створка не даёт шагнуть в пустую полость.
	var guard := StaticBody3D.new()
	guard.name = "StreamingBulkhead"
	guard.collision_mask = 0
	guard.transform = (pw.xf as Transform3D).affine_inverse() * Transform3D(Basis.IDENTITY, e - n * 0.9 + Vector3.UP * 1.5)
	var block := BoxShape3D.new()
	block.size = across * 2.9 + Vector3.UP * 3.0 + n.abs() * 0.24
	var shape := CollisionShape3D.new()
	shape.shape = block
	guard.add_child(shape)
	var panel := BoxMesh.new()
	panel.size = block.size
	panel.material = WorldMaterials.dark_steel()
	var visual := MeshInstance3D.new()
	visual.mesh = panel
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guard.add_child(visual)
	room.add_child(guard)
	parent.add_child(room)
	var rooms: Array = parent.get_meta(&"near_postal_mounts", [])
	rooms.append({"holder": room, "path": "res://world/postal_interiors/%s.tscn" % pw.id,
		"bounds": (pw.cavity as AABB).merge(m)})
	parent.set_meta(&"near_postal_mounts", rooms)


## Комната интерьера в проходимом слое: ставится в чанк яруса info.tier.
static func _interior_room(parent: Node3D, info: Dictionary, key: Vector2i) -> void:
	var room := Interiors.generate(info)
	if room == null:
		return
	room.name = "Interior_%s_%d_%d" % [info.id, key.x, key.y]
	room.transform = info.xf
	room.set_meta("interior", info.id)
	Parts.set_layer(room, Parts.INTERIOR_LAYER)
	parent.add_child(room)


## Ограждение вдоль x = fixed (along_z) или z = fixed. Глухой бетон или открытые перила (вид в бездну).
static func _parapet(parts: Parts, solids: Array, along_z: bool, fixed: float, from: float, to: float, y: float, open := true) -> void:
	var length := to - from
	if length < 0.3:
		return
	var mid := (from + to) * 0.5
	var c := Vector3(fixed, y + PARAPET_H * 0.5, mid) if along_z else Vector3(mid, y + PARAPET_H * 0.5, fixed)
	var size := Vector3(PARAPET_T, PARAPET_H, length) if along_z else Vector3(length, PARAPET_H, PARAPET_T)
	solids.append([size, Transform3D(Basis.IDENTITY, c)])
	if not open:
		parts.box(c, size, Color("#6e6f6b"), Parts.CONCRETE)
		return
	var a := Vector3(fixed, y, from) if along_z else Vector3(from, y, fixed)
	var b := Vector3(fixed, y, to) if along_z else Vector3(to, y, fixed)
	parts.box((a + b) * 0.5 + Vector3.UP * 0.12, Vector3(PARAPET_T, 0.24, length) if along_z else Vector3(length, 0.24, PARAPET_T), Color("#55565a"), Parts.CONCRETE)
	parts.beam(a + Vector3.UP * PARAPET_H, b + Vector3.UP * PARAPET_H, 0.12, 0.12, RUST, Parts.METAL)
	parts.beam(a + Vector3.UP * 0.6, b + Vector3.UP * 0.6, 0.07, 0.07, METAL, Parts.METAL)
	var n := maxi(1, ceili(length / 3.0))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		parts.box(p + Vector3.UP * ((PARAPET_H + 0.24) * 0.5), Vector3(0.14, PARAPET_H - 0.24, 0.14), RUST, Parts.METAL)


static func solids_body(solids: Array, origin: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	append_solids(body, solids, origin, 0, solids.size())
	return body


static func append_solids(body: StaticBody3D, solids: Array, origin: Vector3, first: int, end: int) -> void:
	for index in range(first, end):
		var s: Array = solids[index]
		var node := CollisionShape3D.new()
		if s.size() > 2 and bool(s[2]):
			var cyl := CylinderShape3D.new()
			cyl.radius = (s[0] as Vector3).x * 0.5
			cyl.height = (s[0] as Vector3).y
			node.shape = cyl
		else:
			var shape := BoxShape3D.new()
			shape.size = s[0]
			node.shape = shape
		var xf: Transform3D = s[1]
		xf.origin -= origin
		node.transform = xf
		if s.size() > 3: node.set_meta(&"facade_grip", int(s[3]))
		body.add_child(node)
