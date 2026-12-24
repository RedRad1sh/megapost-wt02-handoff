extends RefCounted
## Указатель только по запросу, без непрерывного обхода сцены и без постоянного HUD.
const City := preload("res://world/city/CityPlan.gd")
const Span := preload("res://world/city/CourierSpan.gd")
const KIT := preload("res://world/parkour/FacadeRouteKit.gd")

static func place_legend(parent: Node3D, route: Dictionary, origin: Vector3) -> void:
	if not route.starter: return
	var normal: Vector3 = route.normal
	var basis := Basis.looking_at(normal,Vector3.UP,true)
	var label := Label3D.new()
	label.name = "DepotRouteKey"
	label.text = "КУРЬЕРСКИЙ ХОД   /   01\n▬ ХВАТ     » ОТСКОК     ↕ ТРУБА [E]"
	label.font_size = 46
	label.pixel_size = 0.00525
	label.outline_size = 4
	label.modulate = Color("#f7f6e9")
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 28.0
	label.transform = Transform3D(basis,(route.legend_at as Vector3)-origin)
	parent.add_child(label)

# Query only on L. Prefer entrances on the player's gallery. Keep a small
# margin at lot boundaries for players approaching from a bridge.
static func nearest(at:Vector3,chunks:Array,facade_only:=false) -> Dictionary:
	var best:={}
	var near:=INF
	for data:Dictionary in chunks:
		var holder:Node3D=data.node
		var options:=[]
		for key:StringName in [&"climb_bays",&"parkour_routes",&"facade_grip_routes",&"pipe_landings",&"bypass_entries"]:
			if facade_only and key!=&"climb_bays":continue
			for r:Dictionary in holder.get_meta(key,[]):
				options.append({"entry":r.entry,"kind":key,"rise":r.get("rise",0),"tall":r.get("tall",false)})
		for route:Dictionary in ([] if facade_only else holder.get_meta(&"courier_spans",[])):
			for sign_x:int in [1,-1]:
				var p:Vector3=route.origin+route.x*2.0
				if sign_x<0:p=route.origin+route.x*(route.length-2)+Vector3.UP*route.rise
				if route.has("flank"):p+=route.z*8.0
				options.append({"entry":p,"kind":&"courier_spans","rise":route.rise*sign_x,"cut":route.cut,"forward":sign_x>0})
		for opt:Dictionary in options:
			var p:Vector3=opt.entry
			var distance:=p.distance_to(at)
			if absf(at.y-p.y)>8:continue
			var cost:=distance
			if facade_only and not opt.tall:cost+=City.C.LOT
			if cost>=near:continue
			if distance>28 and City.lot_of(p)!=City.lot_of(at):continue
			near=cost
			best=opt
			best.owner=holder
			best.distance=distance
	return best

static func legend(opt:Dictionary) -> String:
	var climb:=roundi(opt.rise)
	var end:="   %+d м" % climb if climb!=0 else ""
	match opt.kind:
		&"climb_bays":return ("ВЕРХНЯЯ ГАЛЕРЕЯ" if opt.tall else "КРЫША КОНСОЛИ")+end+"\nW ВВЕРХ   ·   A / D ВБОК   ·   + ПРОБЕЛ ЧЕРЕЗ РАЗРЫВ"
		&"pipe_landings":return "СТОЯК"+end+"\nE   ·   W / S"
		&"bypass_entries":return "КАБЕЛЬНАЯ ТРАССА\nПРЫЖОК   ·   СТЕНА   ·   ХВАТ"
		&"courier_spans":
			var move:="ПРЫЖОК"
			if opt.cut==Span.Cut.WALL:move="БЕГ ПО СТЕНЕ"
			if opt.cut==Span.Cut.SHAFT:move="СЕРИЯ ОТСКОКОВ" if opt.forward else "СПУСК"
			return "ГАЛЕРЕЯ"+end+"\n"+move+"   /   ОБХОД"
		&"facade_grip_routes":return "ФАСАДНЫЕ ЗАЦЕПЫ\nПРОБЕЛ / W — ВЫШЕ"
	return "КУРЬЕРСКИЙ ХОД\n▬  ХВАТ   »  ОТСКОК   ↕  ТРУБА"

static func toggle(streamer: Node3D,facade_only:=false) -> void:
	var existing := streamer.get_node_or_null("CourierRouteBeacon")
	if existing != null:
		var same:bool=existing.get_meta(&"facade_only",false)==facade_only
		streamer.remove_child(existing)
		existing.queue_free()
		if same:return
	var player := streamer.get("player") as Node3D
	if not is_instance_valid(player): return
	var best:=nearest(player.global_position,streamer.get("walk").current.values(),facade_only)
	var gm := streamer.get_node_or_null("/root/GameManager")
	if best.is_empty():
		if gm: gm.emit_signal(&"status_message","На этой галерее поблизости нет размеченных ходов")
		return
	var label := Label3D.new()
	label.name="CourierRouteBeacon"
	label.set_meta(&"facade_only",facade_only)
	label.text=legend(best)
	label.modulate=KIT.GRAB
	label.outline_size=8
	label.font_size=32
	label.pixel_size=0.0011
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size=true
	label.no_depth_test=true
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streamer.add_child(label)
	label.global_position=(best.entry as Vector3)+Vector3.UP*1.8
	best.owner.tree_exiting.connect(label.queue_free,CONNECT_ONE_SHOT)
	if gm:
		var hint:String=label.text.replace("\n","   ·   ")
		var settings:=streamer.get_node_or_null("/root/GameSettings")
		if best.kind==&"climb_bays":
			hint="W — вверх. По перемычке — A или D. У разрыва — направление и пробел."
		elif settings and best.kind==&"courier_spans" and best.cut==Span.Cut.SHAFT and best.forward:
			hint="Шахта   ·   %s + %s, затем %s у каждой стены   ·   Сбоку обход" % [
				settings.binding_label("parkour_turn_180"),settings.binding_label("jump"),settings.binding_label("jump")]
		elif best.kind==&"facade_grip_routes":
			hint="Прыгни к нижней кромке. W или пробел — выше, Ctrl — отпустить."
		elif best.kind==&"parkour_routes":
			hint="Жёлтая кромка — хват, бирюзовые шевроны — отскок. Синяя труба — держать E, W — вверх, S — вниз."
		gm.emit_signal(&"status_message","%d м   ·   %s" % [roundi(best.distance),hint])
