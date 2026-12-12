extends SceneTree
const P := preload("res://world/city/CityPlan.gd")
const R := preload("res://world/city/CityResidential.gd")

func _initialize() -> void:
	for ns in R.nests(Vector2i(-1, 0), 7):
		print("NESTP huts=%d" % (ns.huts as Array).size())
		for h in ns.huts:
			print("  hut lvl=%d u=%.1f w=%.1f d=%.1f h=%.1f yaw=%.1f° c=%s plinth=%.2f" % [h.level, h.u, h.w, h.d, h.h, rad_to_deg(float(h.yaw)), (h.c as Vector3).snapped(Vector3.ONE * 0.1), float(h.get("plinth", 0.0))])
	quit(0)
