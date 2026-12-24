extends RefCounted
## Walk owns the route's batches, its physical supports and its local guidance.
const Sites := preload("res://world/parkour/FacadeRouteSites.gd")
const Kit := preload("res://world/parkour/FacadeRouteKit.gd")
const Grip := preload("res://world/parkour/DownpipeGrip.gd")
const Parts := preload("res://world/city/CityParts.gd")

static func build_for_tier(parts: Parts, solids: Array, parent: Node3D, lot: Vector2i, tier: int) -> void:
	var site := Sites.at(lot,tier)
	if site.is_empty(): return
	install(parts,solids,parent,site)

static func install(parts:Parts, solids:Array, parent:Node3D, site:Dictionary) -> Dictionary:
	var route := Kit.emit(parts,solids,site)
	route.id = site.id
	var pipe := Grip.new()
	pipe.name = "CourierPipe_%d_%d_%d" % [site.id.x,site.id.y,site.id.z]
	var bottom: Vector3 = route.pipe_bottom; var top: Vector3 = route.pipe_top
	pipe.position = bottom-parent.position
	pipe.configure(Vector3.ZERO,top-bottom,route.pipe_facing,route.pipe_landing-bottom)
	parent.add_child(pipe)
	var routes: Array = parent.get_meta(&"parkour_routes",[])
	routes.append(route)
	parent.set_meta(&"parkour_routes",routes)
	return route
