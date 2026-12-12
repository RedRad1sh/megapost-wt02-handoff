extends RefCounted

static func _append_box(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	# Детерминированная микро-вариация тона каждого блока по его мировой позиции и габариту:
	# благодаря этому соседние блоки, рёбра и кирпичики никогда не сливаются в плоское пятно одного цвета.
	var seed_h := sin(xf.origin.x * 12.9898 + xf.origin.y * 78.233 + xf.origin.z * 37.719 + size.x * 4.13) * 43758.5453
	var block_var := lerpf(0.74, 1.14, seed_h - floorf(seed_h))
	var faces := [
		[Vector3.RIGHT, Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3.LEFT, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z)],
		[Vector3.UP, Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)],
		[Vector3.DOWN, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3.BACK, Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, -h.y, h.z)],
		[Vector3.FORWARD, Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, -h.y, -h.z)],
	]
	for f in faces:
		var local_n: Vector3 = f[0] as Vector3
		var n: Vector3 = (xf.basis * local_n).normalized()
		var p0: Vector3 = xf * (f[1] as Vector3)
		var p1: Vector3 = xf * (f[2] as Vector3)
		var p2: Vector3 = xf * (f[3] as Vector3)
		var p3: Vector3 = xf * (f[4] as Vector3)
		# Направленный контраст граней (чтобы скошенные под углом 15..60° стены и контрфорсы чётко читались по плоскостям):
		var dir_shade := 1.0
		if n.y < -0.45:
			dir_shade = 0.36 # Глубокая тень под нависающими консолями и обломками
		elif n.y > 0.45:
			dir_shade = 0.94 # Верхние грани не должны выгорать в белый лист на слабом GPU
		else:
			dir_shade = clampf(0.84 + n.x * 0.14 + n.z * 0.10, 0.62, 1.12)
		var u_axis := Vector3(1, 0, 0) if absf(n.x) < 0.9 else Vector3(0, 0, 1)
		var v_axis := Vector3(0, 1, 0) if absf(n.y) < 0.9 else Vector3(0, 0, 1)
		var l0: Vector3 = f[1] as Vector3
		var l1: Vector3 = f[2] as Vector3
		var l2: Vector3 = f[3] as Vector3
		var l3: Vector3 = f[4] as Vector3
		var tri_p := [p0, p1, p2, p0, p2, p3]
		var tri_l := [l0, l1, l2, l0, l2, l3]
		if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
			tri_p = [p0, p2, p1, p0, p3, p2]
			tri_l = [l0, l2, l1, l0, l3, l2]
		for vi in 6:
			var p: Vector3 = tri_p[vi]
			var lp: Vector3 = tri_l[vi]
			# Вертикальный градиент копоти/AO на боковых гранях (затемнение к нижнему шву -h.y и лёгкое затемнение у самого верха):
			var v_ao := 1.0
			if absf(local_n.y) < 0.5:
				v_ao = 0.60 if lp.y < 0.0 else 1.03
			var shade := clampf(block_var * dir_shade * v_ao, 0.22, 1.25)
			st.set_color(Color(shade, shade * 0.99, shade * 0.98, 1.0))
			st.set_normal(n)
			st.set_uv(Vector2(p.dot(u_axis), -p.dot(v_axis)) * 0.085)
			st.add_vertex(p)
