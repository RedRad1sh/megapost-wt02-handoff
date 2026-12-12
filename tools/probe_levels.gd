extends SceneTree
## Замер «ходибельных» уровней модели: гистограмма высот треугольников с нормалью вверх (площадь),
## по нормированной высоте 0..1 от низа AABB. Плюс доля площади кровли и центр масс верхних граней.
## Запуск: --headless --script res://tools/probe_levels.gd -- res://a.glb,res://b.glb

const BINS := 40


func _initialize() -> void:
	var paths: Array = []
	for a in OS.get_cmdline_user_args():
		for p in a.split(","):
			paths.append(p)
	for path in paths:
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(inst)
		var hist := PackedFloat32Array()
		hist.resize(BINS)
		var box := AABB()
		var first := true
		var tris: Array = []
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var xf := Transform3D.IDENTITY
			var n: Node = m
			while n != null and n != inst:
				if n is Node3D:
					xf = (n as Node3D).transform * xf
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
		var total := 0.0
		for tri in tris:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			var cr := (b - a).cross(c - a)
			var area := cr.length() * 0.5
			if area <= 0.0:
				continue
			var nrm := cr.normalized()
			# Godot: лицевая грань по часовой -> cross смотрит внутрь; берём |ny| и проверяем, что грань не под чем-то, позже.
			if absf(nrm.y) < 0.92:
				continue
			var hy := ((a.y + b.y + c.y) / 3.0 - box.position.y) / maxf(box.size.y, 0.0001)
			var bin := clampi(int(hy * BINS), 0, BINS - 1)
			hist[bin] += area
			total += area
		var parts: PackedStringArray = []
		for i in BINS:
			var frac := hist[i] / maxf(total, 0.0001)
			if frac > 0.02:
				parts.append("%.3f:%d%%" % [(i + 0.5) / BINS, int(frac * 100.0)])
		print("LEVELS %s size=%s levels=[%s]" % [path.get_file(), box.size.snapped(Vector3.ONE * 0.001), ", ".join(parts)])
		inst.free()
	quit(0)
