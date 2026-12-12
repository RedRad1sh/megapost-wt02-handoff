extends SceneTree
## Почему у жилых сот нет квартир: печатает раскладку коридора по сторонам.
const W := preload("res://world/city/CityWarren.gd")
const WB := preload("res://world/city/WarrenBuild.gd")
const Parts := preload("res://world/city/CityParts.gd")


func _initialize() -> void:
	var none := 0
	var tot := 0
	for z in range(-8, 9):
		for x in range(-8, 9):
			for wr in W.plan(Vector2i(x, z)):
				if not wr.res:
					continue
				tot += 1
				var parts := Parts.new()
				WB.build(parts, [], wr)
				var n := parts.door_specs.size()
				if n == 0:
					none += 1
					if none <= 6:
						var cu := float(wr.cu)
						var ru0 := float(wr.ru0)
						var rw := float(wr.rw)
						print("NOAPT lot=%s t=%d cu-ru0=%.2f ru1-cu=%.2f rw=%.1f rd=%.1f need=%.2f" % [wr.key, wr.t, cu - ru0, ru0 + rw - cu, rw, float(wr.rd), WB.CORR + WB.CW * 2.0 + WB.AD + 0.3])
	print("NOAPT total res=%d without=%d" % [tot, none])
	quit(0)
