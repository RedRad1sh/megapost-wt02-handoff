extends SceneTree
## Радиальный профиль модели: для каждой высотной корзины — макс. радиус геометрии и площадь граней «вверх»
## по кольцам радиуса. Запуск: --headless --script res://tools/probe_radial.gd -- res://a.glb
func _initialize() -> void:
	for path in OS.get_cmdline_user_args():
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(inst)
		var tris: Array = []
		var box := AABB(); var first := true
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var xf := Transform3D.IDENTITY
			var n: Node = m
			while n != null and n != inst:
				if n is Node3D: xf = (n as Node3D).transform * xf
				n = n.get_parent()
			for s in m.mesh.get_surface_count():
				var arr := m.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx = arr[Mesh.ARRAY_INDEX]
				var count: int = (idx as PackedInt32Array).size() if idx != null else v.size()
				for t in range(0, count, 3):
					var a: Vector3 = xf * v[idx[t] if idx != null else t]
					var b: Vector3 = xf * v[idx[t + 1] if idx != null else t + 1]
					var c: Vector3 = xf * v[idx[t + 2] if idx != null else t + 2]
					tris.append([a, b, c])
					for p in [a, b, c]:
						box = AABB(p, Vector3.ZERO) if first else box.expand(p)
						first = false
		print("MODEL ", path.get_file(), " aabb pos=", box.position, " size=", box.size)
		var cx := box.position.x + box.size.x * 0.5
		var cz := box.position.z + box.size.z * 0.5
		var rmax := maxf(box.size.x, box.size.z) * 0.5
		var HB := 20
		var RB := 6
		for hb in HB:
			var y0 := box.position.y + box.size.y * float(hb) / HB
			var y1 := box.position.y + box.size.y * float(hb + 1) / HB
			var maxr := 0.0
			var up := PackedFloat32Array(); up.resize(RB)
			var tot := 0.0
			var cnt := 0
			for tri in tris:
				var a: Vector3 = tri[0]; var b: Vector3 = tri[1]; var c: Vector3 = tri[2]
				var cy := (a.y + b.y + c.y) / 3.0
				if cy < y0 or cy >= y1: continue
				cnt += 1
				var ctr := (a + b + c) / 3.0
				var r := Vector2(ctr.x - cx, ctr.z - cz).length()
				maxr = maxf(maxr, r)
				var cr := (b - a).cross(c - a)
				var ar := cr.length() * 0.5
				if ar > 0.0 and absf(cr.normalized().y) > 0.9:
					up[clampi(int(r / rmax * RB), 0, RB - 1)] += ar
					tot += ar
			var s := ""
			for i in RB:
				s += "%3d " % int(100.0 * up[i] / maxf(tot, 0.0001))
			print("H %.2f tris=%4d maxR=%.2f upfaces%%byRing(inner->outer)=[%s]" % [float(hb) / HB, cnt, maxr / rmax, s])
		inst.free()
	quit(0)
