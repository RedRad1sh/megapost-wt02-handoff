class_name WorldStreamer
extends Node3D
## Стример города v4 (world/city/). Три слоя чанков:
##   far   — силуэт массы, до MASS_FAR_ENTER
##   near  — масса с деталями и коллизиями стен, до MASS_NEAR_ENTER (заменяет far в том же чанке)
##   walk  — проходимые галереи/мосты/лифты полосы ярусов вокруг игрока
## Чанк массы на уровне near/far существует ровно в одном экземпляре — ничего не перекрывается.
## «Ячейка» для игрового кода = Vector3i(участок.x, ярус, участок.y).

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Layer := preload("res://world/city/ChunkLayer.gd")
const Job := preload("res://world/city/ChunkJob.gd")
const Detail := preload("res://world/city/DetailCollision.gd")
const Doors := preload("res://world/city/DoorField.gd")
const NearAssets := preload("res://world/city/CityNearAssets.gd")
const Giga := preload("res://world/city/CityGiga.gd")
const CityLook := preload("res://core/CityLook.gd")
const Cycle := preload("res://world/events/DistrictCycle.gd")
const _ReceivingScene := preload("res://world/interactables/ReceivingCell.tscn")

const FAR := 0
const NEAR := 1
const SAFE_LIFT := 1.2

@export var player: Node3D
@export var world_environment: WorldEnvironment
@export var directional_light: DirectionalLight3D
@export var vertical_capture_enabled := false

## Optional scenario dock. Owned by this streamer only, set before _ready.
var scenario_dock: Dictionary = {}
var district := Cycle.new()
var freight_trains := {}
var stream_ready := false
var high_gpu_mode := false
var low_graphics := true
var _draw_distance := -1
var mass: Layer
var walk: Layer
var detail: Detail
var doors: Doors
var _near_assets := NearAssets.new()
var protected_cells: Dictionary = {}
var _has_delivery := false
var _delivery_cell := Vector3i.ZERO
var _receivers: Dictionary = {}
var _plan_pos := Vector3(INF, INF, INF)
var _resume_physics := false
var _resume_input := false
var _load_total := 0
var last_work_ms := 0.0
var slowest_work_ms := 0.0


func _ready() -> void:
	add_to_group("world_streamer")
	add_to_group("chunk_manager")
	add_to_group("dynamic_lights")
	mass = Layer.new(self, "Mass", func(k: Vector3i, level: int) -> Job:
		return Job.new(Job.Kind.MASS_NEAR if level == NEAR else Job.Kind.MASS_FAR, k))
	walk = Layer.new(self, "Walk", func(k: Vector3i, _level: int) -> Job:
		return Job.new(Job.Kind.WALK, k, scenario_dock))
	detail = Detail.new(mass)
	doors = Doors.new([mass, walk])
	call_deferred("_initialise")


func _initialise() -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player_courier") as Node3D
	startup_trace.append([Time.get_ticks_msec(), "init"])
	_apply_atmosphere()
	if C.DISTRICT_EVENTS:
		district.prepare()
		Job.Train.prepare_audio()
	GameSettings.apply_graphics(get_tree())
	Giga.build_landmarks(self)
	startup_trace.append([Time.get_ticks_msec(), "giga"])
	if player == null:
		return
	_resume_physics = player.is_physics_processing()
	_resume_input = player.is_processing_unhandled_input()
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.global_position = scenario_dock.get("spawn", spawn_point())
	_replan(true)
	startup_trace.append([Time.get_ticks_msec(), "replan"])
	_ensure_support(player.global_position)
	startup_trace.append([Time.get_ticks_msec(), "support"])


## Точка появления: галерея яруса 0 участка (0,0), сторона без лифта.
func spawn_point() -> Vector3:
	var key := Vector2i.ZERO
	var d := P.deck(key, 0)
	var side := Vector2i(1, 0) if P.lot(key).lift_side != Vector2i(1, 0) else Vector2i(-1, 0)
	var w: Rect2 = d.wall
	var x := P._edge(w, side) + float(side.x) * float(d.depth) * 0.5
	return Vector3(x, float(d.y) + SAFE_LIFT, w.get_center().y + 6.0)


# ---------------------------------------------------------------- кадр

func _physics_process(delta:float) -> void:
	if C.DISTRICT_EVENTS and stream_ready and is_instance_valid(player):
		district.advance(self,player.global_position,delta)


func _process(delta: float) -> void:
	if mass == null or player == null:
		return
	var t0 := Time.get_ticks_usec()
	var deadline := t0 + (C.FRAME_BUDGET_USEC if stream_ready else C.STARTUP_BUDGET_USEC)
	var pos := player.global_position
	if pos.distance_to(_plan_pos) >= C.REPLAN_DISTANCE:
		_replan(false)
	_ensure_support(pos)
	mass.requeue_deferred()
	walk.requeue_deferred()
	# Коллизия деталей рядом с курьером — до трети бюджета, первой (в неё можно упереться сразу).
	detail.step(pos, mini(deadline, Time.get_ticks_usec() + (deadline - Time.get_ticks_usec()) / 3))
	doors.step(pos)
	# Проходимый слой первым: опора под ногами важнее силуэтов.
	walk.step(mini(deadline, Time.get_ticks_usec() + (deadline - Time.get_ticks_usec()) / 2))
	mass.step(deadline)
	walk.step(deadline)
	last_work_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if stream_ready:
		_near_assets.step(delta, pos, walk.current)
		slowest_work_ms = maxf(slowest_work_ms, last_work_ms)
		if scenario_dock.is_empty():
			JournalManager.record_visit(cell_for_position(pos))
	else:
		_try_finish_startup()


func _chunk_rect(cx: int, cz: int) -> Rect2:
	var size := C.LOT * C.CHUNK_LOTS
	return Rect2(Vector2(float(cx) * size - C.LOT * 0.5, float(cz) * size - C.LOT * 0.5), Vector2(size, size))


func _dist(rect: Rect2, p: Vector2) -> float:
	var q := p.clamp(rect.position, rect.end)
	return q.distance_to(p)


func _replan(_force: bool) -> void:
	var pos := player.global_position
	_plan_pos = pos
	var p2 := Vector2(pos.x, pos.z)
	var size := C.LOT * C.CHUNK_LOTS
	var cc := Vector2i(floori((pos.x + C.LOT * 0.5) / size), floori((pos.z + C.LOT * 0.5) / size))
	var near_radius := C.MASS_NEAR_LOW if low_graphics else C.MASS_NEAR_ENTER
	var far_radius := C.MASS_FAR_LOW if low_graphics else C.MASS_FAR_ENTER
	if _draw_distance >= 0:
		far_radius = [1500.0, C.MASS_FAR_LOW, C.MASS_FAR_ENTER][_draw_distance]
	var reach := ceili((far_radius + C.HYSTERESIS) / size) + 1
	var fwd3 := -player.global_transform.basis.z
	var forward := Vector2(fwd3.x, fwd3.z).normalized()
	var want := {}
	var prio := {}
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var key := Vector3i(cc.x + dx, 0, cc.y + dz)
			var rect := _chunk_rect(key.x, key.z)
			var d := _dist(rect, p2)
			var have := mass.level_of(key)
			var near_limit := near_radius + (C.HYSTERESIS if have == NEAR else 0.0)
			var far_limit := far_radius + (C.HYSTERESIS if have != Layer.NONE else 0.0)
			if d < near_limit:
				want[key] = NEAR
			elif d < far_limit:
				want[key] = FAR
			else:
				continue
			var to := rect.get_center() - p2
			var view := 0.0 if to.length() < 1.0 else forward.dot(to.normalized())
			prio[key] = d - 200.0 * maxf(view, 0.0)
	mass.plan(want, prio)
	var band := floori(float(P.tier_of(pos.y)) / float(C.BAND_TIERS))
	var wwant := {}
	var wprio := {}
	var wreach := ceili((C.WALK_ENTER + C.HYSTERESIS) / size) + 1
	for dz in range(-wreach, wreach + 1):
		for dx in range(-wreach, wreach + 1):
			for db in range(-C.WALK_BANDS, C.WALK_BANDS + 1):
				var key := Vector3i(cc.x + dx, band + db, cc.y + dz)
				if key.y * C.BAND_TIERS > C.TIER_MAX or (key.y + 1) * C.BAND_TIERS <= C.TIER_MIN:
					continue
				var d := _dist(_chunk_rect(key.x, key.z), p2)
				if d < C.WALK_ENTER + (C.HYSTERESIS if walk.level_of(key) != Layer.NONE else 0.0):
					wwant[key] = 1
					wprio[key] = d + absf(float(db)) * 300.0
	# A cradle belongs to the lower landing. A long uninterrupted shaft can
	# cross more than one WALK band, leaving the upper landing without its car.
	var focus:=P.lot_of(pos)
	for low in P.deck_tiers(focus):
		if low>=(band-C.WALK_BANDS)*C.BAND_TIERS: break
		var lift:=P.lift(focus,low)
		if lift.is_empty() or lift.high<band*C.BAND_TIERS: continue
		var owner:=_walk_key(focus,low)
		wwant[owner]=1
		wprio[owner]=0.0
	if pos.y < -700.0 + 350.0:
		for dz in range(-wreach, wreach + 1):
			for dx in range(-wreach, wreach + 1):
				var sk := Vector3i(cc.x + dx, C.SLUM_BAND, cc.y + dz)
				var sd := _dist(_chunk_rect(sk.x, sk.z), p2)
				if sd < C.WALK_ENTER * 0.6 + (C.HYSTERESIS if walk.level_of(sk) != Layer.NONE else 0.0):
					wwant[sk] = 1
					wprio[sk] = sd
	for cell: Vector3i in protected_cells:
		var k := _walk_key(Vector2i(cell.x, cell.z), cell.y)
		wwant[k] = 1
		if not wprio.has(k):
			wprio[k] = 5000.0
	if C.DISTRICT_EVENTS: _express(pos,wwant,wprio)
	walk.plan(wwant, wprio)
	_load_total = maxi(_load_total, pending_count())


# One moving consist across many WALK chunks and tier bands. Only the
# nearby station needs its approach geometry loaded. Re-entering from
# the far end, or in mid-flight, recovers the same district clock.
func _express(pos:Vector3,want:Dictionary,prio:Dictionary) -> void:
	var nearby:={}
	var first:=Job.Train.Plan.sector(P.lot_of(pos-Vector3(540,0,540)))
	var last:=Job.Train.Plan.sector(P.lot_of(pos+Vector3(540,0,540)))
	for x in range(first.x,last.x+1):
		for z in range(first.y,last.y+1):
			var key:=Vector2i(x,z)
			var q:=Job.Train.Plan.route(key,scenario_dock)
			if q.is_empty(): continue
			var from:Vector3=q.terminals[0].stop
			var corner:Vector3=from+q.terminals[0].x*(q.turn+Job.Train.Plan.RADIUS)
			var to:Vector3=q.terminals[1].stop
			var flat:=Vector3(1,0,1)
			var a:=Geometry3D.get_closest_point_to_segment(pos*flat,from*flat,corner*flat)
			var b:=Geometry3D.get_closest_point_to_segment(pos*flat,corner*flat,to*flat)
			var dist:=minf(a.distance_to(pos*flat),b.distance_to(pos*flat))
			if dist>510 or not q.bounds.grow(510).has_point(pos): continue
			nearby[key]=true
			if not freight_trains.has(key): freight_trains[key]=Job.Train.attach(self,q)
			for stop:Dictionary in q.terminals:
				if pos.distance_to(stop.stop)>410: continue
				var owner:=_walk_key(stop.a,stop.t)
				want[owner]=1
				prio[owner]=-410.0
	for key:Vector2i in freight_trains.keys():
		if nearby.has(key): continue
		var train:Node3D=freight_trains[key]
		remove_child(train)
		train.queue_free()
		freight_trains.erase(key)


func _walk_key(lot: Vector2i, tier: int) -> Vector3i:
	return Vector3i(floori(float(lot.x) / C.CHUNK_LOTS), floori(float(tier) / float(C.BAND_TIERS)), floori(float(lot.y) / C.CHUNK_LOTS))


## Опора под игроком строится синхронно, если её ещё нет (старт, телепорт, падение).
func _ensure_support(pos: Vector3) -> void:
	if pos.y < -700.0 + 60.0:
		var lot := P.lot_of(pos)
		walk.build_now(Vector3i(floori(float(lot.x) / C.CHUNK_LOTS), C.SLUM_BAND, floori(float(lot.y) / C.CHUNK_LOTS)), 1)
		return
	walk.build_now(_walk_key(P.lot_of(pos), P.tier_of(pos.y)), 1)


# ---------------------------------------------------------------- старт

func _startup_keys() -> Array:
	var keys := []
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	for key in mass.wanted:
		# Старт ждёт ближнее кольцо (400 м); дальше near догружается в игре поверх far — без дыр.
		if _dist(_chunk_rect(key.x, key.z), p2) < 400.0:
			keys.append(key)
	return keys


static var startup_trace: Array = []


func _try_finish_startup() -> void:
	# Проходимый слой: на старте нужен только ближний (участок курьера и соседи, его полоса).
	var near_walk := []
	var p2 := Vector2(player.global_position.x, player.global_position.z)
	var band := _walk_key(P.lot_of(player.global_position), P.tier_of(player.global_position.y)).y
	for key in walk.wanted:
		if key.y == band and _dist(_chunk_rect(key.x, key.z), p2) < 160.0:
			near_walk.append(key)
	var wp := walk.has_pending(near_walk)
	var mp := mass.has_pending(_startup_keys())
	var dp := detail.busy_near(player.global_position)
	var tag := "%d%d%d" % [int(wp), int(mp), int(dp)]
	if startup_trace.is_empty() or startup_trace[-1][1] != tag:
		startup_trace.append([Time.get_ticks_msec(), tag, mass.pending(), walk.pending()])
	if wp or mp or dp:
		return
	stream_ready = true
	if is_instance_valid(player):
		player.set_physics_process(_resume_physics)
		player.set_process_unhandled_input(_resume_input)


# ---------------------------------------------------------------- публичный API

func pending_count() -> int:
	return mass.pending() + walk.pending()


func is_settled() -> bool:
	return stream_ready and pending_count() == 0


## Посты публикуются из проходимого чанка, когда есть и плита, и коллизия.
func streamed_freight_sites() -> Array[Dictionary]:
	return _streamed_platform_sites(&"freight_sites")


func streamed_warden_sites() -> Array[Dictionary]:
	return _streamed_platform_sites(&"warden_sites")


func streamed_interior_staff_sites() -> Array[Dictionary]:
	# Staff and its furniture are mounted by CityNearAssets from walk.current. The mass
	# chunk may still be changing LOD while an occupied interior is already traversable.
	var sites: Array[Dictionary] = []
	if not stream_ready:
		return sites
	for entry: Dictionary in walk.current.values():
		var chunk: Node3D = entry.node
		if is_instance_valid(chunk) and not chunk.is_queued_for_deletion():
			sites.append_array(chunk.get_meta(&"interior_staff_sites", []))
	return sites


func _streamed_platform_sites(kind: StringName) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	if not stream_ready:
		return sites
	for key: Vector3i in walk.current:
		if mass.current.has(Vector3i(key.x, 0, key.z)):
			var node: Node3D = walk.current[key].node
			sites.append_array(node.get_meta(kind, []))
	return sites


func loading_snapshot() -> Dictionary:
	var pending := pending_count() + int(not stream_ready)
	var total := maxi(maxi(_load_total, pending), 1)
	var complete := pending == 0
	if complete:
		_load_total = 0
	var phase := "ГОТОВО" if complete else ("ЯРУС" if not stream_ready else "ГОРОД")
	return {"pending": pending, "total": total, "progress": 1.0 if complete else clampf(1.0 - float(pending) / float(total), 0.0, 0.99), "phase": phase, "complete": complete}


func debug_stats() -> Dictionary:
	var lv := {}
	for k in mass.current:
		var n := "NEAR" if mass.level_of(k) == NEAR else "FAR"
		lv[n] = int(lv.get(n, 0)) + 1
	return {"mass": lv, "walk": walk.current.size(), "detail": detail.stats, "pending": pending_count(), "work_ms": last_work_ms,
		"slowest_ms": slowest_work_ms, "mass_stats": mass.stats, "walk_stats": walk.stats, "near_assets": _near_assets.stats()}


func cell_for_position(pos: Vector3) -> Vector3i:
	var lot := P.lot_of(pos)
	return Vector3i(lot.x, P.tier_of(pos.y), lot.y)


func get_player_cell() -> Vector3i:
	return cell_for_position(player.global_position) if player != null else Vector3i.ZERO


func get_delivery_cell() -> Vector3i:
	return _delivery_cell if _has_delivery else Vector3i.ZERO


## Ближайшая точка на галерее (ярус с полом), не ниже упавшего игрока больше чем на 3 яруса.
func nearest_safe_node(pos: Vector3) -> Vector3:
	var lot := P.lot_of(pos)
	var tier := clampi(P.tier_of(pos.y), C.TIER_MIN, C.TIER_MAX)
	var best := Vector3.INF
	for radius in 3:
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				for t in range(tier + 3, tier - 4, -1):
					var p := _deck_point(lot + Vector2i(dx, dz), t)
					if p != Vector3.INF and (best == Vector3.INF or p.distance_to(pos) < best.distance_to(pos)):
						best = p
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		best = spawn_point()
	_ensure_support(best)
	return best


## Середина галереи на стороне без лифта (или Vector3.INF, если яруса нет).
func _deck_point(lot: Vector2i, t: int) -> Vector3:
	var d := P.deck(lot, t)
	if d.is_empty():
		return Vector3.INF
	var side: Vector2i = -P.lot(lot).lift_side
	var w: Rect2 = d.wall
	var c := w.get_center()
	var edge := P._edge(w, side) + float(side.x + side.y) * float(d.depth) * 0.5
	var p := Vector3(edge, float(d.y) + SAFE_LIFT, c.y) if side.x != 0 else Vector3(c.x, float(d.y) + SAFE_LIFT, edge)
	return p


## Ближайший к cell участок с галереей на ярусе cell.y (или ближайшем ярусе).
func _resolve_deck(cell: Vector3i) -> Array:
	var lot := Vector2i(cell.x, cell.z)
	for radius in 6:
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				for dt in [0, 1, -1, 2, -2]:
					var k := lot + Vector2i(dx, dz)
					if not P.deck(k, cell.y + dt).is_empty():
						return [k, cell.y + dt]
	return [Vector2i.ZERO, 0]


func ensure_destination(cell: Vector3i) -> Vector3:
	_delivery_cell = cell
	_has_delivery = true
	register_receiving_cell(cell)
	var r: Array = _receivers[cell]
	return r[1]


## Приёмный автомат на галерее назначения; проходимый чанк под ним не выгружается.
func register_receiving_cell(cell: Vector3i) -> void:
	if _receivers.has(cell):
		return
	var res := _resolve_deck(cell)
	var lot: Vector2i = res[0]
	var t: int = res[1]
	protected_cells[Vector3i(lot.x, t, lot.y)] = true
	var point := _deck_point(lot, t)
	walk.build_now(_walk_key(lot, t), 1)
	var node := _ReceivingScene.instantiate() as Node3D
	_receivers[cell] = [node, point]
	add_child(node)
	node.global_position = point - Vector3.UP * SAFE_LIFT
	node.call("configure", cell)
	_plan_pos = Vector3.INF


func set_vertical_capture_enabled(enabled: bool) -> void:
	vertical_capture_enabled = enabled


func signature() -> String:
	var parts: PackedStringArray = []
	for layer in [mass, walk]:
		var keys: Array = layer.current.keys()
		keys.sort()
		for k in keys:
			parts.append("%s:%d:%d" % [k, layer.level_of(k), int((layer.current[k].node as Node).get_meta("parts", 0))])
	return ";".join(parts)


func get_lowest_active_y() -> float:
	return C.TOWER_BOTTOM


## Мегаструктура: свет только сверху, внизу плотная темнота, неба почти нет.
func _apply_atmosphere() -> void:
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://world/city/AbyssSky.gdshader")
	env.sky = Sky.new()
	env.sky.sky_material = sky
	# Небо — редкая плоская подсветка, не HDRI-источник. Экономим sky updates и запрещаем
	# амбиенту собираться из яркого купола — иначе LUT CityLook уходит в светло-серый.
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.set_meta(&"base_exposure", 1.0)
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Амбиент берётся из CityLook.apply_lighting (AMBIENT_SOURCE_COLOR), не из купола:
	# небо тёмное, но прорехи локально ярче — не хочу их размазывать на все тени сцены.
	env.ambient_light_sky_contribution = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Туман считает материал мегаструктуры (светлая даль, чёрный низ); туман окружения выключен.
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("#262b31")
	env.fog_light_energy = 1.0
	env.fog_density = C.FOG_DENSITY
	env.fog_sky_affect = 0.85
	env.fog_height = C.FOG_HEIGHT
	env.fog_height_density = C.FOG_HEIGHT_DENSITY
	if directional_light:
		directional_light.light_cull_mask = 0xFFFFF & ~2
	var fill := get_parent().get_node_or_null("FillLight3D") as DirectionalLight3D
	CityLook.apply_lighting(env, directional_light, fill)
	var cam := player.get_node_or_null("Head/Camera3D") as Camera3D if player else null
	if cam:
		# В Compatibility сохраняем точность глубины на средних планах.
		# Значение с большим отступом, выбранное автором камеры, не уменьшаем.
		CityLook.apply_projection(cam)
		CityLook.apply_courier_fill(cam.get_node_or_null("SpotLight3D") as SpotLight3D)


func set_graphics_low(enabled: bool) -> void:
	apply_graphics_options(GraphicsProfile.resolve("low" if enabled else "high"))


func apply_graphics_options(options: Dictionary) -> void:
	if low_graphics != options.low_geometry or _draw_distance != options.draw_distance:
		_plan_pos = Vector3.INF
	low_graphics = options.low_geometry
	high_gpu_mode = not low_graphics
	_draw_distance = options.draw_distance
	# Материал отвечает за туман. На короткой дальности край подгрузки отступает в дымку.
	var radius := C.MASS_FAR_LOW if low_graphics else C.MASS_FAR_ENTER
	if _draw_distance>=0: radius = [1500.0,C.MASS_FAR_LOW,C.MASS_FAR_ENTER][_draw_distance]
	var city_material := preload("res://world/city/CityParts.gd").material()
	city_material.set_shader_parameter("horizon_end",radius)
	if C.DISTRICT_EVENTS: Cycle.Exhaust.material().set_shader_parameter("horizon_end",radius)
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		env.ssao_enabled = not low_graphics and RenderingServer.get_current_rendering_method() == "forward_plus"
		CityLook.apply_grade(env, options.color_grade)
		CityLook.apply_glow(env, options.glow)
	if directional_light:
		CityLook.apply_shadows(directional_light, GraphicsProfile.SHADOW_DISTANCE[options.shadows])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L:
		if stream_ready and walk != null and not GameManager.is_modal_open():
			preload("res://world/parkour/RouteWayfinding.gd").toggle(self,event.shift_pressed)
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("toggle_gpu_quality"):
		GameSettings.cycle_graphics_profile()
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if C.DISTRICT_EVENTS and stream_ready: district.release()
	if mass != null:
		mass.clear()
		walk.clear()
