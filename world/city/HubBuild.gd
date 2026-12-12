extends RefCounted
## Зал ASSIGNMENT HUB в теле башни (план — CityWarren._try_hub, правила — locations/assignment_hub/scripts/hub_layout.py).
## Система координат выемки (u — вдоль грани, v — вглубь, h — от пола галереи), как у сот.
## Зал: v от nd до nd+rd, u от cu-rw/2 до cu+rw/2. Офис — на одной половине, очередь к стойке и туннель — на другой.

const W := preload("res://world/city/CityWarren.gd")
const WB := preload("res://world/city/WarrenBuild.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Staff := preload("res://world/interior_staff/StaffSites.gd")

const CONC := Color("#6c6d6e")
const DARK := Color("#4a4b4c")
const LAMP := Color("#d8f4ff")
const WARM := Color("#ff9933")


static func build(parts: Parts, solids: Array, w: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(w.seed)
	var ip: Parts = parts.inner()
	var cu := float(w.cu)
	var nd := float(w.nd)
	var hw := float(w.rw)
	var hd := float(w.rd)
	var hh := float(w.hh)
	var u0 := cu - hw * 0.5
	var u1 := cu + hw * 0.5
	var v0 := nd
	var v1 := nd + hd
	var right := bool(w.t_right)            # туннель справа (+u) или слева — из плана
	var sg := 1.0 if right else -1.0
	# --- проём с галереи: короткий коридор шириной 6 м, рама, лампа
	WB._b(ip, solids, w, cu - 3.0, cu + 3.0, 0.0, nd, -0.3, 0.0, Color("#55534e"), Parts.DECK, true)
	for s in [-1.0, 1.0]:
		WB._b(ip, solids, w, cu + s * 3.0 - 0.6 * maxf(s, 0.0), cu + s * 3.0 + 0.6 * maxf(-s, 0.0), 0.0, nd, 0.0, float(w.nh), CONC, Parts.CONCRETE, true)
	WB._b(ip, solids, w, cu - 1.2, cu + 1.2, 0.4, 0.6, 4.6, 4.7, LAMP, Parts.LAMP, false)
	# --- оболочка зала: пол, потолок, стены (передняя — с проёмом 4 м), опалубочные швы
	WB._b(ip, solids, w, u0, u1, v0, v1, -0.3, 0.0, Color("#5c5b58"), Parts.CONCRETE, true)
	WB._b(ip, solids, w, u0, u1, v0, v1, hh, hh + 0.3, DARK, Parts.CONCRETE, false)
	WB._b(ip, solids, w, u0, u1, v1 - 0.4, v1, 0.0, hh, CONC, Parts.CONCRETE, true)
	WB._wall_u(ip, solids, w, u0, u1, v0, v0 + 0.4, [cu], 4.0, 4.5, CONC, Parts.CONCRETE)
	WB._b(ip, solids, w, u0, u1, v0, v0 + 0.4, W.H, hh, CONC, Parts.CONCRETE, true)
	var ty := float(w.t_v)                  # ось туннеля по глубине
	var tw := float(w.t_w)
	var side_u := u1 if right else u0
	var other_u := u0 if right else u1
	WB._b(ip, solids, w, other_u - 0.4 * maxf(-sg, 0.0) - 0.0, other_u + 0.4 * maxf(sg, 0.0), v0, v1, 0.0, hh, CONC, Parts.CONCRETE, true)
	# стена с порталом: сплошная до/после проёма туннеля, над проёмом — перемычка
	var tu0 := side_u - 0.4 * maxf(sg, 0.0)
	var tu1 := side_u + 0.4 * maxf(-sg, 0.0)
	var ph := minf(tw * 1.05, hh - 0.6)
	WB._b(ip, solids, w, tu0, tu1, v0, ty - tw * 0.5, 0.0, hh, CONC, Parts.CONCRETE, true)
	WB._b(ip, solids, w, tu0, tu1, ty + tw * 0.5, v1, 0.0, hh, CONC, Parts.CONCRETE, true)
	WB._b(ip, solids, w, tu0, tu1, ty - tw * 0.5, ty + tw * 0.5, ph, hh, CONC, Parts.CONCRETE, true)
	var z := 1.2
	while z < hh - 0.4:
		WB._b(ip, solids, w, u0 + 0.4, u1 - 0.4, v1 - 0.43, v1 - 0.4, z, z + 0.03, Color("#3a3b3c"), Parts.DARK, false)
		z += 1.2
	# --- пилястры, балки, контрфорсы
	var np := maxi(2, int(hw / rng.randf_range(7.0, 10.0)))
	for i in range(1, np):
		var u := u0 + hw * float(i) / float(np)
		WB._b(ip, solids, w, u - 0.7, u + 0.7, v1 - 1.1, v1 - 0.4, 0.0, hh, CONC, Parts.CONCRETE, true)
	var nb := maxi(2, int(hd / rng.randf_range(4.0, 5.0)))
	for i in range(1, nb):
		var v := v0 + hd * float(i) / float(nb)
		WB._b(ip, solids, w, u0, u1, v - 0.4, v + 0.4, hh - 1.1, hh, DARK, Parts.CONCRETE, false)
	_portal(ip, solids, w, side_u, ty, tw, sg)
	_tunnel(ip, solids, w, side_u, ty, tw, sg, rng)
	_furnish(ip, solids, w, u0, u1, v0, v1, hh, sg, ty, rng)


## Шестиугольный портал: откосы, перемычка, тёплые ниши по бокам, вывеска EXIT.
static func _portal(ip: Parts, solids: Array, w: Dictionary, su: float, ty: float, tw: float, sg: float) -> void:
	var inner := su - sg * 0.4
	var outer := su - sg * 1.0
	var a := minf(inner, outer)
	var b := maxf(inner, outer)
	for s in [-1.0, 1.0]:
		WB._b(ip, solids, w, a, b, ty + s * tw * 0.5 - 0.5 * maxf(-s, 0.0), ty + s * tw * 0.5 + 0.5 * maxf(s, 0.0), 0.0, tw * 1.05, DARK, Parts.CONCRETE, true)
		var nv: float = ty + s * (tw * 0.5 + 1.6)
		WB._b(ip, solids, w, minf(inner, inner - sg * 0.25), maxf(inner, inner - sg * 0.25), nv - 0.45, nv + 0.45, 1.6, 3.2, WARM, Parts.LAMP, false)
		WB._light(ip, w, Vector2(inner - sg * 0.8, nv), 2.6, WARM, 7.0, 1.2)
	WB._b(ip, solids, w, a, b, ty - tw * 0.28, ty + tw * 0.28, tw * 1.05, tw * 1.05 + 0.9, DARK, Parts.CONCRETE, true)
	WB._decal(ip, w, "sign_exit", Vector2(inner - sg * 0.05, ty), tw * 1.05 + 1.5, Vector2(-sg, 0), 4.2, 0.6)


## Скальный туннель из кита (rock_tunnel.glb, 16 м, спуск 2.5 м): сегменты вглубь башни вдоль грани.
static func _tunnel(ip: Parts, solids: Array, w: Dictionary, su: float, ty: float, tw: float, sg: float, rng: RandomNumberGenerator) -> void:
	var dirv := WB._dir(w, Vector2(sg, 0.0))
	var origin := W.pt(w, su + sg * 0.5, ty, 0.0)
	var basis := Basis.looking_at(-dirv, Vector3.UP) * Basis(Vector3.UP, -PI * 0.5)
	var sc := tw / 6.0
	ip.prop("hub_rock_tunnel", Transform3D(basis.scaled(Vector3(1.0, sc, sc)), origin))
	# Пол-пандус и стены туннеля — коллизия (меш скалы без неё).
	var length := 16.0
	var drop := 2.5
	for i in 8:
		var f0 := float(i) / 8.0
		var f1 := float(i + 1) / 8.0
		var mid := origin + dirv * (length * (f0 + f1) * 0.5)
		var zc := -drop * (f0 + f1) * 0.5
		var seg_basis := Basis.looking_at(-dirv, Vector3.UP).rotated(Basis.looking_at(-dirv, Vector3.UP).x, -atan2(drop, length))
		solids.append([Vector3(tw * 0.9, 0.3, length / 8.0 + 0.1), Transform3D(seg_basis, mid + Vector3.UP * (zc - 0.15))])
		for s in [-1.0, 1.0]:
			var side: Vector3 = Basis.looking_at(-dirv, Vector3.UP).x * s * (tw * 0.5 + 0.2)
			solids.append([Vector3(0.4, tw, length / 8.0 + 0.1), Transform3D(seg_basis, mid + side + Vector3.UP * (zc + tw * 0.5))])
		# Тёплые лампы на стенах туннеля через ~2 м, затухают вглубь.
		var lp := origin + dirv * (length * f0 + 1.0) + Basis.looking_at(-dirv, Vector3.UP).x * (tw * 0.4 * (1.0 if i % 2 else -1.0)) + Vector3.UP * (-drop * f0 + tw * 0.62)
		if i % 2 == 0:
			ip.lights.append([lp, WARM, 5.0, 0.55 * (1.0 - 0.5 * f0)])
		ip.collide = false
		ip.box(lp, Vector3(0.14, 0.22, 0.14), WARM, Parts.LAMP)
		ip.collide = true
	var a := su + sg * 0.4
	var b := su + sg * (length + 1.0)
	var lo := minf(a, b)
	var hi := maxf(a, b)
	var rock := Color("#3b3733")
	WB._b(ip, solids, w, lo, hi, ty - tw * 0.5 - 0.6, ty + tw * 0.5 + 0.6, -3.2, -drop - 0.2, rock, Parts.CONCRETE, false)
	WB._b(ip, solids, w, lo, hi, ty - tw * 0.5 - 0.6, ty + tw * 0.5 + 0.6, tw * 1.05, tw * 1.1, rock, Parts.CONCRETE, false)
	for s in [-1.0, 1.0]:
		var e0: float = ty + s * (tw * 0.5 + 0.3)
		WB._b(ip, solids, w, lo, hi, minf(e0, e0 + s * 0.3), maxf(e0, e0 + s * 0.3), -3.2, tw * 1.1, rock, Parts.CONCRETE, false)
	# Торец туннеля: глухая скала (дальше — темнота).
	var endp := origin + dirv * (length + 0.3) + Vector3.UP * (-drop + tw * 0.5)
	solids.append([Vector3(tw, tw, 0.6), Transform3D(Basis.looking_at(-dirv, Vector3.UP), endp)])


## Расстановка по правилам hub_layout.py: ряды столов с ЭЛТ и клерками, стеллажи, стойка выдачи, очередь
## рабочих с рюкзаками вдоль ограждения, лампы, кабели, схемы и вывески.
static func _furnish(ip: Parts, solids: Array, w: Dictionary, u0: float, u1: float, v0: float, v1: float, hh: float, sg: float, ty: float, rng: RandomNumberGenerator) -> void:
	var hw := u1 - u0
	var hd := v1 - v0
	var right := sg > 0.0
	var off0 := u0 + 1.5 if right else u0 + hw * 0.45
	var off1 := u0 + hw * 0.55 if right else u1 - 1.5
	var dp := rng.randf_range(2.2, 2.6)
	var rp := rng.randf_range(2.8, 3.4)
	var per := clampi(rng.randi_range(3, 6), 2, int((off1 - off0) / dp))
	var rows := clampi(rng.randi_range(2, 4), 1, int((hd - 6.0) / rp))
	var face := Vector2(0, -1)         # экраны к входу
	for r in rows:
		var v := v0 + 4.5 + float(r) * rp
		for k in per:
			var u := off0 + 0.8 + float(k) * dp
			_put(ip, solids, w, "hub_office_desk", Vector2(u, v), face, 0.0, true)
			_put(ip, solids, w, "hub_crt_computer", Vector2(u - 0.25, v + 0.05), face, 0.76, false)
			_put(ip, solids, w, "hub_keyboard", Vector2(u - 0.22, v - 0.25), face, 0.76, false)
			_put(ip, solids, w, "hub_office_chair", Vector2(u - 0.2, v - 0.75), -face, 0.0, true)
			if rng.randf() < 0.85:
				_put(ip, solids, w, "hub_clerk_sitting", Vector2(u - 0.2, v - 0.62), -face, 0.02, false)
			for p in rng.randi_range(0, 3):
				_put(ip, solids, w, "hub_paper_stack", Vector2(u + rng.randf_range(0.2, 0.6), v + rng.randf_range(-0.2, 0.2)), face, 0.76 + 0.1 * float(p), false)
			if rng.randf() < 0.18:
				_put(ip, solids, w, "hub_dot_printer", Vector2(u + 0.55, v + 0.15), face, 0.76, false)
	for i in rng.randi_range(3, 5):
		_put(ip, solids, w, "hub_file_cabinet", Vector2(off0 + 0.5 + float(i) * 1.1, v1 - 1.65), Vector2(0, -1), 0.0, true)
	# Стойка выдачи у прохода к туннелю, очередь тянется от входа.
	var cu_ := off1 + 1.2 if right else off0 - 1.2
	var cv := ty - 2.5
	_put(ip, solids, w, "hub_service_counter", Vector2(cu_, cv), Vector2(sg, 0), 0.0, true)
	_put(ip, solids, w, "hub_service_counter", Vector2(cu_, ty + 1.5), Vector2(sg, 0), 0.0, true)
	_put(ip, solids, w, "hub_clerk_standing", Vector2(cu_ - sg * 0.75, cv), Vector2(sg, 0), 0.0, false)
	var qu := cu_ + sg * 1.6
	var qn := rng.randi_range(5, 10)
	var placed := 0
	for i in qn:
		var v := cv - 0.7 - float(i) * 1.15
		if v < v0 + 1.2:
			break
		var jit := Vector2.from_angle(PI * 0.5 + rng.randf_range(-0.15, 0.15))
		var id := "hub_worker_carry" if rng.randf() < 0.4 else "hub_worker_standing"
		var slot := Vector2(qu + rng.randf_range(-0.12, 0.12), v)
		if placed == 0:
			# Replace only the first baked figure AND its separate rucksack/collider.
			var feet := W.pt(w, slot.x, slot.y, 0.0)
			var desk := W.pt(w, cu_, cv, 0.0)
			var face_desk := WB._dir(w, Vector2(sg, 0))
			Staff.add(ip, w, &"courier", feet, feet.direction_to(desk), &"hub_service_counter", Transform3D(Basis.looking_at(face_desk, Vector3.UP, true), desk))
		else:
			_put(ip, solids, w, id, slot, jit, 0.0, true)
			_put(ip, solids, w, "hub_worker_backpack", Vector2(qu, v), jit, 0.0, false)
		placed += 1
	var bv := cv - 0.5
	while bv > cv - 0.7 - float(placed) * 1.15:
		for s in [-1.0, 1.0]:
			_put(ip, solids, w, "hub_barrier_post", Vector2(qu + s * 1.25, bv), Vector2(0, 1), 0.0, false)
		bv -= 1.7
	for s in [-1.0, 1.0]:
		WB._b(ip, solids, w, qu + s * 1.25 - 0.02, qu + s * 1.25 + 0.02, bv + 1.7, cv - 0.5, 0.96, 1.0, Color("#6a6b6c"), Parts.METAL, true)
	for i in rng.randi_range(4, 8):
		var bp := Vector2(rng.randf_range(off0, off1), v0 + rng.randf_range(1.0, 3.0))
		for st in rng.randi_range(1, 3):
			_put(ip, solids, w, "hub_cardboard_box", bp, Vector2.from_angle(rng.randf() * TAU), 0.36 * float(st), st == 0)
	# Лампы: решётка по залу, у каждой — холодный источник.
	var nx := maxi(2, int(hw / 8.0))
	var ny := maxi(2, int(hd / 6.0))
	for iy in ny:
		for ix in nx:
			var lp := Vector2(u0 + (float(ix) + 0.5) * hw / float(nx), v0 + (float(iy) + 0.5) * hd / float(ny))
			_put(ip, solids, w, "hub_fluoro_lamp", lp, Vector2(0, 1), hh - 1.6, false)
			WB._light(ip, w, lp, hh - 1.8, LAMP, 11.0, 1.6)
	# Кабели вдоль проходов между рядами (плоские низкие трубы без коллизии).
	ip.collide = false
	for r in rows:
		var lv := v0 + 4.5 + (float(r) + 0.5) * rp
		ip.tube(W.pt(w, off0 + 0.3, lv, 0.04), W.pt(w, off1 - 0.3, lv + rng.randf_range(-0.2, 0.2), 0.04), 0.035, Color("#101010"))
	ip.collide = true
	# Схемы и вывески (декали из locations/assignment_hub/decals).
	var smid := (off0 + off1) * 0.5
	WB._decal(ip, w, "wall_schematic_1", Vector2(smid, v1 - 0.42), hh * 0.45, Vector2(0, -1), minf(9.0, off1 - off0 - 1.0), minf(9.0, off1 - off0 - 1.0) * 0.42)
	WB._decal(ip, w, "sign_station", Vector2(off0 + (off1 - off0) * 0.62, v1 - 0.42), hh * 0.8, Vector2(0, -1), 2.4, 0.6)
	WB._decal(ip, w, "sign_hub", Vector2(cu_ + sg * 2.2, v1 - 0.42), hh * 0.62, Vector2(0, -1), 3.2, 0.55)
	WB._decal(ip, w, "sign_hub_arrow", Vector2(qu, cv - 3.0), hh - 2.2, Vector2(0, -1), 2.6, 0.5)
	WB._decal(ip, w, "floor_arrow", Vector2(qu - sg * 0.2, v0 + 1.6), 0.02, Vector2(0, 0), 1.2, 0.6)


## Модель кита хаба (PropLib, ид hub_*): p — (u, v), m — «лицо» в (u, v), h — высота основания.
static func _put(ip: Parts, solids: Array, w: Dictionary, id: String, p: Vector2, m: Vector2, h: float, solid: bool) -> void:
	WB._prop(ip, solids, w, id, p, m, solid, h)
