extends Node
## Инструменты визуальной приемки (только в debug-сборке).
##   U          — указка: луч из центра экрана, ЛКМ выбирает объект (повтор — снять), ПКМ — сброс.
##   Ctrl+U     — баг-репорт по выбранным объектам: описание -> OK -> bugreports/BUG_*.md + скриншот.
##   N          — noclip (полёт сквозь стены; Shift быстрее, Пробел/Ctrl вверх/вниз, колесо — скорость).
##   I          — метки входов в интерьеры (маяки над проёмами + список ближайших).
## Объекты города — экземпляры MultiMesh: выбор сохраняет узел, индекс экземпляра и мировой AABB.

const P := preload("res://world/city/CityPlan.gd")
const Interiors := preload("res://world/city/CityInteriors.gd")
const OUT_DIR := "res://bugreports"

var pointer_on := false
var picks: Array[Dictionary] = []   # {"label","path","aabb":AABB,"point","normal","kind"}
var _player: Node3D
var _cam: Camera3D
var _laser: MeshInstance3D
var _dot: MeshInstance3D
var _outlines: Node3D
var _beacons: Node3D
var _hud: CanvasLayer
var _hint: Label
var _dialog: ConfirmationDialog
var _text: TextEdit
var _pending_shot: Image
var _noclip := false
var _noclip_speed := 30.0
var _beacons_on := false
var _staff_beacons: Dictionary = {}
var _beacon_list: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_outlines = Node3D.new()
	_outlines.name = "QA_Outlines"
	add_child(_outlines)
	_beacons = Node3D.new()
	_beacons.name = "QA_Beacons"
	add_child(_beacons)
	_build_ui()


func _find_player() -> bool:
	if is_instance_valid(_player) and is_instance_valid(_cam):
		return true
	_player = get_tree().get_first_node_in_group("player_courier") as Node3D
	if _player == null:
		return false
	_cam = _player.get_node_or_null("Head/Camera3D") as Camera3D
	return _cam != null


# ---------------------------------------------------------------- ввод

func _input(event: InputEvent) -> void:
	if get_tree().paused:  # меню паузы: дебаг-клавиши не работают
		return
	if _dialog.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		match k.physical_keycode:
			KEY_U:
				if k.ctrl_pressed:
					_open_report()
				else:
					_set_pointer(not pointer_on)
				get_viewport().set_input_as_handled()
			KEY_N:
				if not k.ctrl_pressed:
					_set_noclip(not _noclip)
					get_viewport().set_input_as_handled()
			KEY_I:
				if not k.ctrl_pressed:
					_set_beacons(not _beacons_on)
					get_viewport().set_input_as_handled()
	if pointer_on and event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_pick()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_clear()
			get_viewport().set_input_as_handled()
	if _noclip and event is InputEventMouseButton and event.pressed:
		var wb := event as InputEventMouseButton
		if wb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_noclip_speed = clampf(_noclip_speed * 1.25, 2.0, 600.0)
			_status("NOCLIP скорость %d м/с" % int(_noclip_speed))
		elif wb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_noclip_speed = clampf(_noclip_speed / 1.25, 2.0, 600.0)
			_status("NOCLIP скорость %d м/с" % int(_noclip_speed))


func _process(delta: float) -> void:
	if not _find_player():
		return
	if pointer_on:
		_update_laser()
	if _noclip:
		_fly(delta)
	if _beacons_on:
		_update_beacon_list()
	_hint.visible = pointer_on or _noclip or not picks.is_empty()
	if _hint.visible:
		var lines: PackedStringArray = []
		if pointer_on:
			lines.append("УКАЗКА · ЛКМ выбрать/снять · ПКМ сброс · U выкл · Ctrl+U отчёт")
		if _noclip:
			lines.append("NOCLIP %d м/с · N выкл · Shift x4 · Пробел/Ctrl вверх/вниз · колесо" % int(_noclip_speed))
		if not picks.is_empty():
			lines.append("Выбрано: %d" % picks.size())
			for i in mini(picks.size(), 6):
				lines.append("  %d. %s" % [i + 1, picks[i].label])
		_hint.text = "\n".join(lines)


# ---------------------------------------------------------------- указка

func _set_pointer(on: bool) -> void:
	pointer_on = on
	if on and _laser == null:
		_laser = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.02
		cyl.bottom_radius = 0.02
		cyl.height = 1.0
		cyl.radial_segments = 6
		_laser.mesh = cyl
		_laser.material_override = _unshaded(Color(1.0, 0.25, 0.15, 0.85))
		_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_laser)
		_dot = MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.15
		sph.height = 0.3
		_dot.mesh = sph
		_dot.material_override = _unshaded(Color(1.0, 0.3, 0.2))
		_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_dot)
	if _laser:
		_laser.visible = on
		_dot.visible = on
	_status("УКАЗКА " + ("ВКЛ" if on else "ВЫКЛ"))


func _ray() -> Dictionary:
	var vp := get_viewport()
	var center := vp.get_visible_rect().size * 0.5
	var from := _cam.project_ray_origin(center)
	var dir := _cam.project_ray_normal(center)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0)
	q.exclude = [(_player as CollisionObject3D).get_rid()] if _player is CollisionObject3D else []
	q.collide_with_areas = false
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	var out := {"from": from, "dir": dir, "hit": hit}
	# Визуальный объект: ближайший экземпляр MultiMesh / меш, AABB которого пересекает луч.
	var max_d := 5000.0 if hit.is_empty() else from.distance_to(hit.position) + 1.5
	out["visual"] = _visual_hit(from, dir, max_d, hit)
	return out


func _update_laser() -> void:
	var r := _ray()
	var from: Vector3 = r.from + Vector3.DOWN * 0.25 + (_cam.global_transform.basis.x) * 0.2
	var to: Vector3 = r.from + r.dir * 300.0
	if not (r.hit as Dictionary).is_empty():
		to = r.hit.position
	elif not (r.visual as Dictionary).is_empty():
		to = r.visual.point
	var v := to - from
	_laser.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, v.normalized())).scaled(Vector3(1, v.length(), 1)), from + v * 0.5)
	_dot.global_position = to


func _pick() -> void:
	if not _find_player():
		return
	var r := _ray()
	var info := {}
	var vis: Dictionary = r.visual
	var hit: Dictionary = r.hit
	if not vis.is_empty():
		info = vis
	elif not hit.is_empty():
		var col := hit.collider as Node
		info = {"label": _label_for(col, -1), "path": str(col.get_path()), "aabb": AABB(hit.position - Vector3.ONE * 0.5, Vector3.ONE), "point": hit.position, "normal": hit.normal, "kind": "collider"}
	else:
		_status("Луч ни во что не попал")
		return
	if not hit.is_empty():
		info["point"] = hit.position
		info["normal"] = hit.normal
		info["collider"] = str((hit.collider as Node).get_path())
	# Повторный выбор того же объекта снимает его.
	for i in picks.size():
		if picks[i].path == info.path and (picks[i].aabb as AABB).is_equal_approx(info.aabb):
			picks.remove_at(i)
			_rebuild_outlines()
			_status("Снято: " + info.label)
			return
	info["context"] = _context(info.point)
	picks.append(info)
	_rebuild_outlines()
	_status("Выбрано: " + info.label)


func _clear() -> void:
	picks.clear()
	_rebuild_outlines()
	_status("Выбор сброшен")


## Ближайший визуальный объект на луче: экземпляры MultiMesh (город, интерьеры), MeshInstance3D.
func _visual_hit(from: Vector3, dir: Vector3, max_d: float, phys: Dictionary) -> Dictionary:
	var best := {}
	var best_d := max_d
	var stack: Array[Node] = [get_tree().current_scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == self or n == _player:
			continue
		for c in n.get_children():
			stack.append(c)
		if not (n is GeometryInstance3D) or not (n as GeometryInstance3D).is_visible_in_tree():
			continue
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm == null or mm.mesh == null:
				continue
			var whole: AABB = mmi.global_transform * mm.get_aabb()
			if whole.intersects_ray(from, dir) == null and not whole.has_point(from):
				continue
			var unit := mm.mesh.get_aabb()
			var is_cyl := mm.mesh is CylinderMesh
			for i in mm.instance_count:
				var xf := mmi.global_transform * mm.get_instance_transform(i)
				var inv := xf.affine_inverse()
				var lf: Vector3 = inv * from
				var ld: Vector3 = (inv.basis * dir)
				var lhit = unit.intersects_ray(lf, ld)
				if lhit == null:
					continue
				var wp: Vector3 = xf * (lhit as Vector3)
				var d := from.distance_to(wp)
				if d < best_d:
					best_d = d
					var ab: AABB = xf * unit
					best = {"node": mmi, "index": i, "label": _label_for(mmi, i), "path": "%s#%d" % [mmi.get_path(), i],
						"aabb": ab, "point": wp, "normal": Vector3.ZERO, "kind": "tube" if is_cyl else "box", "xf": xf,
						"color": mm.get_instance_color(i) if mm.use_colors else Color.WHITE,
						"custom": mm.get_instance_custom_data(i) if mm.use_custom_data else Color(0, 0, 0, 0)}
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi == _laser or mi == _dot or mi.mesh == null or _outlines.is_ancestor_of(mi) or _beacons.is_ancestor_of(mi):
				continue
			var inv2 := mi.global_transform.affine_inverse()
			var lh = mi.get_aabb().intersects_ray(inv2 * from, inv2.basis * dir)
			if lh == null:
				continue
			var wp2: Vector3 = mi.global_transform * (lh as Vector3)
			var d2 := from.distance_to(wp2)
			if d2 < best_d:
				best_d = d2
				best = {"node": mi, "index": -1, "label": _label_for(mi, -1), "path": str(mi.get_path()),
					"aabb": mi.global_transform * mi.get_aabb(), "point": wp2, "normal": Vector3.ZERO, "kind": "mesh", "xf": mi.global_transform}
	return best


## Человекочитаемое имя: чанк/интерьер + тип материала экземпляра.
func _label_for(n: Node, index: int) -> String:
	var chain: PackedStringArray = []
	var p := n
	while p != null and p != get_tree().current_scene:
		var s := String(p.name)
		if s.begins_with("Near_") or s.begins_with("Far_") or s.begins_with("Walk_") or s.begins_with("Interior_") or s.begins_with("Lift_") or s.begins_with("FreightLift"):
			chain.insert(0, s)
		p = p.get_parent()
	var kind := ""
	if n is MultiMeshInstance3D and index >= 0:
		var mm := (n as MultiMeshInstance3D).multimesh
		var mesh_name := "труба" if mm.mesh is CylinderMesh else "бокс"
		if mm.use_custom_data:
			var k := int(mm.get_instance_custom_data(index).r + 0.5)
			var kinds := ["бетон", "металл", "тёмная панель", "настил", "панель", "лампа"]
			if String(n.name) in ["ConcreteAndSteel", "DuctsAndCables"]:
				kind = "интерьер:" + String(n.name)
			elif k >= 0 and k < kinds.size():
				kind = kinds[k]
		return "%s %s #%d %s" % ["/".join(chain), mesh_name, index, kind]
	return "%s %s (%s)" % ["/".join(chain), String(n.name), n.get_class()]


func _context(p: Vector3) -> Dictionary:
	var lot := P.lot_of(p)
	var l := P.lot(lot)
	var out := {"lot": lot, "tier": P.tier_of(p.y), "tower_top": float(l.get("top", 0.0)) if not l.is_empty() else 0.0,
		"colossus": bool(l.get("colossus", false)) if not l.is_empty() else false}
	var inside := Interiors.plan(lot)
	if not inside.is_empty():
		out["interior"] = "%s tier=%d side=%s seed=%d" % [inside.id, inside.tier, inside.side, inside.seed]
	return out


# ---------------------------------------------------------------- силуэты

func _rebuild_outlines() -> void:
	for c in _outlines.get_children():
		c.queue_free()
	if picks.is_empty():
		return
	# Контур по рёбрам, без заливки: цвет и фактура объекта не искажаются.
	# Две линии: яркая поверх всего (видна сквозь стены) и та же — с тестом глубины (читается форма).
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for p in picks:
		for seg in _edges(p):
			im.surface_add_vertex(seg[0])
			im.surface_add_vertex(seg[1])
	im.surface_end()
	for through in [true, false]:
		var mi := MeshInstance3D.new()
		mi.mesh = im
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.2, 0.9, 0.6) if through else Color(0.2, 1.0, 1.0, 1.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if through else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.no_depth_test = through
		m.render_priority = 10 if through else 11
		mi.material_override = m
		_outlines.add_child(mi)


## Рёбра выделенного объекта в мировых координатах: бокс — 12 рёбер, труба — 2 кольца и 4 образующие.
func _edges(p: Dictionary) -> Array:
	var out := []
	var xf: Transform3D
	if p.has("xf") and p.kind in ["box", "tube"]:
		xf = p.xf
	else:
		var ab: AABB = p.aabb
		xf = Transform3D(Basis.from_scale(ab.size), ab.get_center())
	if p.get("kind", "") == "tube":
		var n := 16
		for ring in [-0.5, 0.5]:
			for i in n:
				var a0 := TAU * float(i) / n
				var a1 := TAU * float(i + 1) / n
				out.append([xf * Vector3(cos(a0) * 0.5, ring, sin(a0) * 0.5), xf * Vector3(cos(a1) * 0.5, ring, sin(a1) * 0.5)])
		for i in 4:
			var a := TAU * float(i) / 4.0
			out.append([xf * Vector3(cos(a) * 0.5, -0.5, sin(a) * 0.5), xf * Vector3(cos(a) * 0.5, 0.5, sin(a) * 0.5)])
		return out
	var c := [Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, -0.5, 0.5), Vector3(-0.5, -0.5, 0.5),
		Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5)]
	for e in [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
		out.append([xf * c[e[0]], xf * c[e[1]]])
	# Метка точки попадания: маленький крест — видно, куда именно указывали на большой грани.
	var hp: Vector3 = p.point
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		out.append([hp - axis * 1.5, hp + axis * 1.5])
	return out


func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = 11
	return m


# ---------------------------------------------------------------- баг-репорт

func _build_ui() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 90
	add_child(_hud)
	_hint = Label.new()
	_hint.position = Vector2(16, 140)
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.visible = false
	_hud.add_child(_hint)
	_beacon_list = Label.new()
	_beacon_list.anchor_left = 1.0
	_beacon_list.anchor_right = 1.0
	_beacon_list.offset_left = -520
	_beacon_list.offset_top = 140
	_beacon_list.add_theme_font_size_override("font_size", 14)
	_beacon_list.add_theme_color_override("font_color", Color(0.75, 0.95, 1.0))
	_beacon_list.add_theme_color_override("font_outline_color", Color.BLACK)
	_beacon_list.add_theme_constant_override("outline_size", 4)
	_beacon_list.visible = false
	_hud.add_child(_beacon_list)
	_dialog = ConfirmationDialog.new()
	_dialog.title = "Баг-репорт"
	_dialog.ok_button_text = "OK — сохранить"
	_dialog.cancel_button_text = "Отмена"
	_dialog.min_size = Vector2i(640, 360)
	_dialog.wrap_controls = false
	var box := VBoxContainer.new()
	box.name = "Box"
	# Список объектов — в прокрутке фиксированной высоты: при 20+ объектах кнопки остаются на экране.
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 150)
	var head := Label.new()
	head.name = "Head"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(head)
	box.add_child(scroll)
	_text = TextEdit.new()
	_text.placeholder_text = "Опишите дефект…  (Ctrl+Enter — сохранить, Esc — отмена)"
	_text.custom_minimum_size = Vector2(0, 140)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.gui_input.connect(_on_text_input)
	box.add_child(_text)
	_dialog.add_child(box)
	_dialog.confirmed.connect(_save_report)
	_dialog.canceled.connect(_close_report)
	_hud.add_child(_dialog)


func _open_report() -> void:
	if not _find_player():
		return
	# Скриншот — до появления окна, с силуэтами выбранного.
	_hint.visible = false
	if _laser:
		_laser.visible = false
		_dot.visible = false
	await RenderingServer.frame_post_draw
	_pending_shot = get_viewport().get_texture().get_image()
	if _laser:
		_laser.visible = pointer_on
		_dot.visible = pointer_on
	var head := _dialog.find_child("Head", true, false) as Label
	var lines: PackedStringArray = ["Прикреплено объектов: %d" % picks.size()]
	for i in mini(picks.size(), 8):
		lines.append("  %d. %s" % [i + 1, picks[i].label])
	if picks.is_empty():
		lines.append("  (ничего не выбрано — в отчёт попадёт позиция камеры и скриншот)")
	head.text = "\n".join(lines)
	_text.text = ""
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_set_player_frozen(true)
	# Окно не больше 80 % экрана игры — кнопки OK/Отмена всегда видны.
	var vp := get_viewport().get_visible_rect().size
	var size := Vector2i(int(clampf(vp.x * 0.6, 640.0, vp.x * 0.9)), int(clampf(vp.y * 0.7, 360.0, vp.y * 0.85)))
	(_dialog.find_child("Box", true, false) as Control).custom_minimum_size = Vector2(size.x - 40, size.y - 110)
	_dialog.popup_centered(size)
	_text.grab_focus()


func _on_text_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and (e as InputEventKey).ctrl_pressed and (e as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_text.accept_event()
		_dialog.hide()
		_save_report()


func _close_report() -> void:
	_set_player_frozen(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_text.release_focus()


func _save_report() -> void:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dir := _out_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var base := "BUG_%s" % stamp
	var shot_name := base + ".png"
	if _pending_shot:
		_pending_shot.save_png(dir.path_join(shot_name))
	var cam := _cam.global_transform
	var md: PackedStringArray = []
	md.append("# Баг-репорт %s" % stamp)
	md.append("")
	md.append("## Описание")
	md.append("")
	md.append(_text.text.strip_edges() if not _text.text.strip_edges().is_empty() else "(без описания)")
	md.append("")
	md.append("## Камера")
	md.append("")
	md.append("- позиция: `%s`" % _v(cam.origin))
	md.append("- взгляд: `%s`" % _v(-cam.basis.z))
	md.append("- игрок: `%s`, noclip: %s" % [_v(_player.global_position), _noclip])
	var ctx := _context(_player.global_position)
	md.append("- участок: `%s`, ярус: %d, верх башни: %.0f%s" % [ctx.lot, ctx.tier, ctx.tower_top, (", интерьер: " + ctx.interior) if ctx.has("interior") else ""])
	md.append("- скриншот: `%s`" % shot_name)
	md.append("")
	md.append("## Объекты (%d)" % picks.size())
	for i in picks.size():
		var p: Dictionary = picks[i]
		var ab: AABB = p.aabb
		md.append("")
		md.append("### %d. %s" % [i + 1, p.label])
		md.append("")
		md.append("- узел: `%s`" % p.path)
		md.append("- тип: %s" % p.kind)
		md.append("- точка попадания: `%s`%s" % [_v(p.point), (", нормаль `%s`" % _v(p.normal)) if (p.normal as Vector3) != Vector3.ZERO else ""])
		md.append("- AABB: центр `%s`, размер `%s`" % [_v(ab.get_center()), _v(ab.size)])
		if p.has("collider"):
			md.append("- коллизия: `%s`" % p.collider)
		if p.has("color"):
			md.append("- цвет экземпляра: `#%s`, custom: `%s`" % [(p.color as Color).to_html(false), _c(p.custom)])
		var c: Dictionary = p.context
		md.append("- участок: `%s`, ярус: %d, верх башни: %.0f, колосс: %s%s" % [c.lot, c.tier, c.tower_top, c.colossus, (", интерьер: " + c.interior) if c.has("interior") else ""])
	md.append("")
	md.append("## Окружение")
	md.append("")
	md.append("- версия Godot: %s" % Engine.get_version_info().string)
	md.append("- рендер: %s" % ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	md.append("- FPS: %d" % Engine.get_frames_per_second())
	var streamer := get_tree().get_first_node_in_group("world_streamer")
	if streamer and streamer.has_method("debug_stats"):
		md.append("- стриминг: `%s`" % str(streamer.debug_stats()).replace("\n", " "))
	var json := {"stamp": stamp, "description": _text.text, "camera": [_v(cam.origin), _v(-cam.basis.z)], "objects": []}
	for p in picks:
		(json.objects as Array).append({"label": p.label, "path": p.path, "point": _v(p.point), "aabb_center": _v((p.aabb as AABB).get_center()), "aabb_size": _v((p.aabb as AABB).size), "lot": str(p.context.lot), "tier": p.context.tier})
	md.append("")
	md.append("```json")
	md.append(JSON.stringify(json, "  "))
	md.append("```")
	var f := FileAccess.open(dir.path_join(base + ".md"), FileAccess.WRITE)
	f.store_string("\n".join(md))
	f.close()
	_status("Отчёт сохранён: %s" % dir.path_join(base + ".md"))
	print("BUGREPORT ", dir.path_join(base + ".md"))
	picks.clear()
	_rebuild_outlines()
	_close_report()


## Папка рядом с игрой: в редакторе — проект, в сборке — каталог exe.
func _out_dir() -> String:
	if OS.has_feature("editor") or OS.has_feature("debug") and not OS.has_feature("template"):
		return ProjectSettings.globalize_path(OUT_DIR)
	return OS.get_executable_path().get_base_dir().path_join("bugreports")


func _set_player_frozen(on: bool) -> void:
	if not is_instance_valid(_player):
		return
	_player.set_process_unhandled_input(not on)
	if not _noclip:
		_player.set_physics_process(not on)


func _v(v: Vector3) -> String:
	return "%.2f, %.2f, %.2f" % [v.x, v.y, v.z]


func _c(c: Color) -> String:
	return "%.2f, %.2f, %.2f, %.2f" % [c.r, c.g, c.b, c.a]


# ---------------------------------------------------------------- noclip

func _set_noclip(on: bool) -> void:
	if not _find_player():
		return
	_noclip = on
	var body := _player as CharacterBody3D
	if on:
		if body.has_method("set_spectator_mode") and body.get("spectator_mode"):
			body.call("set_spectator_mode", false)
		body.set_meta("qa_layer", body.collision_layer)
		body.set_meta("qa_mask", body.collision_mask)
		body.collision_layer = 0
		body.collision_mask = 0
		body.velocity = Vector3.ZERO
		body.set_physics_process(false)
	else:
		body.collision_layer = int(body.get_meta("qa_layer", 1))
		body.collision_mask = int(body.get_meta("qa_mask", 1))
		body.velocity = Vector3.ZERO
		body.set_physics_process(true)
		if body.has_method("_spectator_position_is_invalid") and body.call("_spectator_position_is_invalid"):
			var streamer := get_tree().get_first_node_in_group("world_streamer")
			if streamer and streamer.has_method("nearest_safe_node"):
				body.global_position = streamer.nearest_safe_node(body.global_position)
	_status("NOCLIP " + ("ВКЛ" if on else "ВЫКЛ"))


func _fly(delta: float) -> void:
	if _dialog.visible:
		return
	var b := _cam.global_transform.basis
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir -= b.z
	if Input.is_physical_key_pressed(KEY_S): dir += b.z
	if Input.is_physical_key_pressed(KEY_A): dir -= b.x
	if Input.is_physical_key_pressed(KEY_D): dir += b.x
	if Input.is_physical_key_pressed(KEY_SPACE): dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL) and not Input.is_physical_key_pressed(KEY_U): dir += Vector3.DOWN
	if dir == Vector3.ZERO:
		return
	var speed := _noclip_speed * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	_player.global_position += dir.normalized() * speed * delta


# ---------------------------------------------------------------- входы в интерьеры

func _set_beacons(on: bool) -> void:
	_beacons_on = on
	_staff_beacons.clear()
	for c in _beacons.get_children():
		c.queue_free()
	_beacon_list.visible = on
	if on and _find_player():
		var here := P.lot_of(_player.global_position)
		# Actual streamed jobs only: the marker is outside the entrance, not behind solid walls.
		_sync_staff_beacons()
		for z in range(here.y - 6, here.y + 7):
			for x in range(here.x - 6, here.x + 7):
				var info := Interiors.plan(Vector2i(x, z))
				if info.is_empty():
					continue
				_beacons.add_child(_beacon(info))
		# Жилые ряды: столб у лестницы/середины ряда.
		var Res = load("res://world/city/CityResidential.gd")
		for z in range(here.y - 4, here.y + 5):
			for x in range(here.x - 4, here.x + 5):
				var k := Vector2i(x, z)
				for m in Res.markers(k):
					_beacons.add_child(_beacon({"id": m[1], "tier": 0, "wall_pt": m[0], "side": Vector2i.ZERO, "_color": Color(1.0, 0.75, 0.4, 0.5)}))
		# Гигаструктуры — всегда, где бы ни стоял курьер.
		var Giga = load("res://world/city/CityGiga.gd")
		for key in Giga.SITES:
			var c := Vector3(float(key.x) * P.C.LOT, 900.0, float(key.y) * P.C.LOT)
			_beacons.add_child(_beacon({"id": "ГИГАСТРУКТУРА %s" % Giga.SITES[key], "tier": 0, "wall_pt": c, "side": Vector2i.ZERO, "_color": Color(1.0, 0.35, 0.3, 0.5)}))
	_status("МЕТКИ ВХОДОВ " + ("ВКЛ · I выкл" if on else "ВЫКЛ"))


func _sync_staff_beacons() -> void:
	var streamer := get_tree().get_first_node_in_group(&"world_streamer")
	var seen := {}
	if streamer != null and streamer.has_method(&"streamed_interior_staff_sites"):
		for site: Dictionary in streamer.call(&"streamed_interior_staff_sites"):
			seen[site.id] = true
			if _staff_beacons.has(site.id):
				continue
			var label := "КУРЬЕР · ЗАЛ ВЫДАЧИ" if site.role == &"courier" else "МЕХАНИК · МАСТЕРСКАЯ"
			var mark := _beacon({"id": label, "tier": site.tier, "wall_pt": site.entry,
				"side": site.side, "_color": Color(0.92, 0.72, 0.49, 0.6)})
			_beacons.add_child(mark)
			_staff_beacons[site.id] = mark
	for key: String in _staff_beacons.keys():
		if not seen.has(key):
			(_staff_beacons[key] as Node3D).queue_free()
			_staff_beacons.erase(key)


func _beacon(info: Dictionary) -> Node3D:
	var root := Node3D.new()
	var at: Vector3 = info.wall_pt + Vector3((info.side as Vector2i).x, 0, (info.side as Vector2i).y) * 2.0
	root.position = at
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.6
	cyl.bottom_radius = 0.6
	cyl.height = 160.0
	cyl.radial_segments = 8
	pillar.mesh = cyl
	pillar.position = Vector3.UP * 80.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = info.get("_color", Color(0.3, 0.9, 1.0, 0.55))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	pillar.material_override = m
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pillar)
	var lab := Label3D.new()
	lab.text = ("%s" % info.id) if info.has("_color") else ("ВХОД · %s · ярус %d" % [info.id, info.tier])
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.no_depth_test = true
	lab.fixed_size = true
	lab.pixel_size = 0.0012
	lab.font_size = 28
	lab.outline_size = 8
	lab.modulate = Color(0.6, 0.95, 1.0)
	lab.position = Vector3.UP * 6.0
	root.add_child(lab)
	root.set_meta("info", info)
	return root


func _update_beacon_list() -> void:
	if Engine.get_process_frames() % 15 != 0:
		return
	if Engine.get_process_frames() % 60 == 0:
		_sync_staff_beacons()
	var p := _player.global_position
	var rows := []
	for b in _beacons.get_children():
		var info: Dictionary = b.get_meta("info")
		var w: Vector3 = info.wall_pt
		rows.append([p.distance_to(w), info, w])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	var lines: PackedStringArray = ["ВХОДЫ, ЖИЛЫЕ РЯДЫ, ГИГАСТРУКТУРЫ (I — скрыть)"]
	for r in rows.slice(0, 8):
		var w: Vector3 = r[2]
		var dy := w.y - p.y
		lines.append("%-8s %4d м  %s%d м по высоте  (%d, %d, %d)" % [r[1].id, int(r[0]), "+" if dy >= 0 else "", int(dy), int(w.x), int(w.y), int(w.z)])
	_beacon_list.text = "\n".join(lines)


func _status(msg: String) -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm:
		gm.status_message.emit(msg)
