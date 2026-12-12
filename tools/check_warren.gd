extends SceneTree
## Числовая проверка сот без рендера: квартиры, мебель, лампы, пересечения мебели со стенами, плотность дна.
const P := preload("res://world/city/CityPlan.gd")
const W := preload("res://world/city/CityWarren.gd")
const WB := preload("res://world/city/WarrenBuild.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Slums := preload("res://world/city/CitySlums.gd")
const C := preload("res://world/city/CityConfig.gd")
const Lib := preload("res://world/city/PropLib.gd")


func _initialize() -> void:
	var warrens := 0
	var res_w := 0
	var apts := 0
	var props := 0
	var lights := 0
	var rooms_cells := 0
	var overlaps := 0
	var sample := ""
	for z in range(-8, 9):
		for x in range(-8, 9):
			for wr in W.plan(Vector2i(x, z)):
				warrens += 1
				res_w += int(wr.res)
				rooms_cells += int(wr.wc) * int(wr.dc)
				var parts := Parts.new()
				var solids := []
				WB.build(parts, solids, wr)
				apts += parts.door_specs.size()
				var ip: Parts = parts.inner()
				lights += ip.lights.size()
				var n := 0
				for id in ip.props:
					n += (ip.props[id] as Array).size()
				props += n
				# Мебель (центр основания + 0.5 м) не должна быть внутри стен/перегородок (тонкие боксы solids).
				for id in ip.props:
					for xf in ip.props[id]:
						var pnt: Vector3 = (xf as Transform3D).origin + Vector3.UP * 0.5
						for s in solids:
							var sz: Vector3 = s[0]
							if minf(sz.x, sz.z) > 0.5 or sz.y < 2.0:
								continue
							var ab := AABB((s[1] as Transform3D).origin - sz * 0.5, sz)
							if ab.has_point(pnt):
								overlaps += 1
								if overlaps <= 40:
									print("WOV %s res=%s h=%.2f wall=%.1fx%.1fx%.1f" % [id, wr.res, pnt.y - float(wr.y), sz.x, sz.y, sz.z])
				if sample == "" and wr.res and parts.door_specs.size() > 0:
					sample = "lot=%s t=%d %dx%d apts=%d props=%d lights=%d door0=%s" % [wr.key, wr.t, wr.wc, wr.dc, parts.door_specs.size(), n, ip.lights.size(), (parts.door_specs[0][0] as Transform3D).origin]
	print("WCHK warrens=%d res=%d cells=%d apts=%d props=%d (%.1f/ячейку) lights=%d overlaps=%d" % [warrens, res_w, rooms_cells, apts, props, float(props) / maxf(1.0, float(rooms_cells)), lights, overlaps])
	print("WCHK sample ", sample)
	# Дно: хибар на участок.
	var huts := 0
	var lots := 0
	for z in range(-6, 7):
		for x in range(-6, 7):
			lots += 1
			for row in C.SLUM_ROWS:
				var parts := Parts.new()
				var solids := []
				Slums.slums(parts, solids, Vector2i(x, z), row)
				huts += solids.size()
	print("WCHK bottom solids/lot=%.1f" % (float(huts) / float(lots)))
	quit(0)
