extends Node3D
## Self-contained training line; never starts story, streaming or delivery progress.
const Layout := preload("res://world/parkour/course/CourseGeometry.gd")
const Courier := preload("res://player/PlayerCourier.tscn")
const Style := preload("res://addons/megapost_menu/MenuStyle.gd")
const SKY := preload("res://world/city/AbyssSky.gdshader")

@onready var courier: CharacterBody3D = $PlayerCourier
var layout := Layout.new()
var sector := 0
var elapsed := 0.0
var retries := 0
var splits: Array[float] = []
var finished := false
var _running := false
var _reset_queued := false
var _pipe_high := -INF
var _pipe_drop := 0.0
var _hud: Label
var _hint: Label
var _display_tick := 0.0

func _ready() -> void:
	process_physics_priority = 90
	layout.build($CourseStructure)
	_lighting()
	_build_hud()
	# SceneTree assigns current_scene after _ready on a menu transition.
	GameSettings.apply_session.call_deferred(get_tree())
	_refresh_hud()
	GameSettings.bindings_changed.connect(_refresh_hud)

func _physics_process(dt: float) -> void:
	if not is_instance_valid(courier) or _reset_queued: return
	var at := courier.global_position - Layout.O
	if not finished:
		# The capsule settles a few centimetres at spawn; gravity alone must not start the clock.
		if not _running and (courier.velocity.slide(Vector3.UP).length_squared() > 0.3 or Input.is_action_pressed(&"jump")):
			_running = true
		if _running: elapsed += dt
		if courier.call(&"is_riding_downpipe"):
			_pipe_high = maxf(_pipe_high, at.y)
			_pipe_drop = maxf(_pipe_drop, _pipe_high - at.y)
		var motor: ParkourMotor = courier.get(&"parkour")
		if courier.is_on_floor() and motor.state == motor.S.GROUND and Layout.GATES[sector].has_point(at):
			# The standing zone is accessible after the pipe's lower dismount.
			if sector != 2 or _pipe_drop >= 4.0:
				splits.append(elapsed)
				sector += 1
				finished = sector == Layout.GATES.size()
				AudioDirector.play_tone_burst(870.0 if finished else 560.0, 0.085)
				_refresh_hud()
	if at.y < -14.0:
		retry_checkpoint()
	_display_tick += dt
	if _display_tick >= 0.10:
		_display_tick = 0.0
		_refresh_hud()

func retry_checkpoint() -> void:
	if not _reset_queued:
		_reset_queued = true
		_reposition.call_deferred(false)

func restart_course() -> void:
	if not _reset_queued:
		_reset_queued = true
		_reposition.call_deferred(true)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_BACKSPACE:
		if finished or event.shift_pressed: restart_course()
		else: retry_checkpoint()
		get_viewport().set_input_as_handled()

func _reposition(restart: bool) -> void:
	if restart:
		sector = 0
		elapsed = 0.0
		retries = 0
		splits.clear()
		finished = false
		_running = false
	else:
		retries += 1
	if sector <= 2:
		_pipe_high = -INF
		_pipe_drop = 0.0
	var spawn := mini(sector, Layout.SPAWNS.size() - 1)
	var facing := Layout.DIRECTIONS[spawn]
	# The only teleport is a failed attempt / explicit restart. Re-instancing also
	# clears all contact IK, velocity, fall and pipe state in the ordinary player.
	var old := courier
	remove_child(old)
	old.queue_free()
	courier = Courier.instantiate() as CharacterBody3D
	courier.name = "PlayerCourier"
	courier.position = Layout.O + Layout.SPAWNS[spawn]
	courier.rotation.y = atan2(-facing.x, -facing.z)
	add_child(courier)
	GameSettings.apply_session(get_tree())
	_reset_queued = false
	_refresh_hud()

func _lighting() -> void:
	var env := Environment.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a0adba")
	env.ambient_light_energy = 0.74
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-49, 31, 0)
	lamp.light_color = Color("#f5e3c4")
	lamp.light_energy = 0.87
	add_child(lamp)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	var card := PanelContainer.new()
	card.name = "CourseCard"
	card.position = Vector2(24,24)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05,0.07,0.08,0.88)
	bg.border_color = Color("#73888b")
	bg.border_width_left = 2
	for side in [SIDE_TOP,SIDE_BOTTOM,SIDE_LEFT,SIDE_RIGHT]: bg.set_content_margin(side,9.0 if side % 2 else 14.0)
	card.add_theme_stylebox_override(&"panel",bg)
	layer.add_child(card)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(text)
	_hud = Style.mono("",23,Layout.GOLD)
	_hint = Style.label("",23,Style.TEXT)
	text.add_child(_hud)
	text.add_child(_hint)

func _refresh_hud() -> void:
	if _hud == null: return
	if finished:
		_hud.text = "СЕКТОР 884    /    ФИНИШ    %s" % _time(elapsed)
		_hint.text = "Все отметки пройдены · возвратов: %d\nBackspace — с начала" % retries
		return
	_hud.text = "884  /  %02d–%02d   %s" % [sector+1, Layout.SECTORS.size(), _time(elapsed)]
	var jump := GameSettings.binding_label("jump")
	var back := GameSettings.binding_label("move_back")
	var detail := ""
	match sector:
		0: detail = "Вольты, разрыв, низкая балка — подкат"
		1: detail = "Вверх на жёлтый уступ → по бирюзовой стене → отскок"
		2: detail = "К синей трубе по меткам. %s — держать" % GameSettings.binding_label("interact")
		3: detail = "%s + %s/%s — прыжок вбок\n%s — к нижней кромке" % [jump,GameSettings.binding_label("move_left"),GameSettings.binding_label("move_right"),back]
		4: detail = "Лицом к стене у края: %s + %s\n%s — ниже · %s — отпустить" % [back,jump,back,GameSettings.binding_label("crouch")]
		5: detail = "Два разрыва с разбега. Внизу — кувырок"
	_hint.text = "%s\n%s\nBackspace — к контрольной отметке" % [Layout.SECTORS[sector],detail]

func _time(seconds: float) -> String:
	return "%02d:%05.2f" % [floori(seconds/60.0), fposmod(seconds,60.0)]
