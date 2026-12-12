extends SceneTree
## Хабы ASSIGNMENT HUB в городе: сколько, где, собирается ли зал (без ошибок), сколько моделей/декалей/ламп.
const W := preload("res://world/city/CityWarren.gd")
const HB := preload("res://world/city/HubBuild.gd")
const Parts := preload("res://world/city/CityParts.gd")


func _initialize() -> void:
	var hubs := []
	for z in range(-10, 11):
		for x in range(-10, 11):
			for wr in W.plan(Vector2i(x, z)):
				if String(wr.get("kind", "")) == "hub":
					hubs.append(wr)
	print("HUBS count=%d" % hubs.size())
	hubs.sort_custom(func(a, b): return Vector2(a.key).length() < Vector2(b.key).length())
	for wr in hubs.slice(0, 4):
		var parts := Parts.new()
		var solids := []
		HB.build(parts, solids, wr)
		var ip: Parts = parts.inner()
		var n := 0
		for id in ip.props:
			n += (ip.props[id] as Array).size()
		print("HUB lot=%s t=%d %.0fx%.0fx%.1f bridge=%s props=%d kinds=%d decals=%d lights=%d solids=%d entry=%s" % [wr.key, wr.t, wr.rw, wr.rd, wr.hh, wr.bridge, n, ip.props.size(), ip.decals.size(), ip.lights.size(), solids.size(), W.pt(wr, float(wr.cu), 0.0, 0.0)])
	quit(0)
