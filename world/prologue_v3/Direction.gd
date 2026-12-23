extends Node
## Dialogue never owns focus, camera, movement or the intake clock.
const Sound := preload("res://world/prologue_v3/Sound.gd")
const VENT := Vector3(13,2,5)
const TRAY := Vector3(14.9,1.1,5)
const WINDOW := [
	[0.6, "Галя", "Корнелий! У тебя на десять есть?"],
	[3.5, "Корнелий", "Галь, у меня от него верёвочка осталась.\nА сам-то ключ ты у меня в среду взяла."],
	[9.0, "Галя", "Ой. А я тебе, слушай, чуть новый не купила."],
	[12.6,"Корнелий", "Чего ж ты поторопилась, нашла…"],
	[15.8,"Корнелий", "А, живой. Скажи-ка, ты вчера после бани в чьих ботинках ушёл?"],
	[20.6,"Корнелий", "Погоди-ка. Так это ж мои на тебе. А я с утра мучаюсь…"],
	[25.0,"Корнелий", "Забирай. Шестая, «Б». Я тебе угол подклеил,\nа то опять всю дорогу будешь под мышкой держать."]
]
const ENDING := [
	[9.4,"Галя","Корнелий, ну-ка послушай."],
	[12.6,"Корнелий","Чего?"],
	[14.6,"Галя","Вот и я говорю."],
	[17.7,"Корнелий","Галь! Ключ!"]
]
var sound := Sound.new()
var q: Node3D
var session: Node
var order: Node
var title: Label
var caption: Label
var hint: Label
var clock := 0.0
var previous := 0.0
var pickup_time := -1.0
var linger := 0.0
var clear_at := 0.0
var rail: AudioStreamPlayer3D
var lift_sound: AudioStreamPlayer3D
var voice: AudioStreamPlayer3D
var next_drop := 2.0
var lift_running := false
var next_window_line := 0
var short_line := false
var departure := false
var meter: Label
var lift_level: Label
var reticle: Label
var moves := {}

func _label(parent: CanvasLayer,y: float,size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_top = y
	label.anchor_bottom = y
	label.offset_top = -34
	label.offset_bottom = 34
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",Color("e1ebec"))
	label.add_theme_color_override("font_outline_color",Color(0.025,0.04,0.05,0.85))
	label.add_theme_constant_override("outline_size",5)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func setup(root: Node) -> void:
	session = root
	q = session.q
	order = session.order
	previous = order.elapsed
	var hud := CanvasLayer.new()
	hud.name = "Shift884"
	add_child(hud)
	var strip := PanelContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.position = Vector2(24,24)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.03,0.064,0.078,0.57)
	plate.border_width_left = 2
	plate.border_color = Color("b8d1d3")
	plate.set_content_margin_all(9.0)
	plate.content_margin_left = 15.0
	plate.content_margin_right = 18.0
	strip.add_theme_stylebox_override("panel",plate)
	hud.add_child(strip)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation",1)
	strip.add_child(rows)
	meter = Label.new()
	meter.add_theme_color_override("font_color",Color("adcccf"))
	rows.add_child(meter)
	title = Label.new()
	title.add_theme_color_override("font_color",Color("edf2f1"))
	rows.add_child(title)
	title.text = "Загрузка квартала"
	lift_level = _label(hud,0.72,15)
	hint = _label(hud,0.65,17)
	caption = _label(hud,0.86,21)
	reticle = _label(hud,0.5,16)
	reticle.text = "·"
	_resize()
	GameSettings.changed.connect(_setting_changed)
	GameSettings.bindings_changed.connect(_movement_labels)
	_movement_labels()
	order.changed.connect(_on_change)
	sound.play(q,Vector3(99,-26,59),"pump",-9.0,29)
	sound.play(q,Vector3(3,-40.6,68.4),"rail",-15.0,11)
	rail = sound.play(q,Vector3(46,-35,114),"rail",-5,63)
	session.receiver.get_node("SndTape").stream = sound.sound("tape")
	session.receiver.get_node("SndThunk").stream = sound.sound("crush")

	for id in ["SndTape","SndThunk"]:
		session.receiver.get_node(id).bus = &"SFX"

# Text only. No input capture, automatic turn, time dilation or quest gate.
func _movement_labels() -> void:
	var j := GameSettings.binding_label("jump")
	var sprint := GameSettings.binding_label("sprint")
	var forward := GameSettings.binding_label("move_forward")
	var duck := GameSettings.binding_label("crouch")
	var turn := GameSettings.binding_label("parkour_turn_180")
	var wall := "правой" if q.mirrored else "левой"
	var out := "влево" if q.mirrored else "вправо"
	moves = {
		"low": "[%s]  Пригнись или проскользни под лентой" % duck,
		"vault": "[%s]  Перемахни через борт" % j,
		"gap": "[%s]  Разбег     [%s]  Прыгни с белой полосы на кожух" % [sprint,j],
		"under": "[%s]  Под трубу" % duck,
		"lift": "Лицом к светлой кромке   ·   [%s] + [%s]  Вверх" % [forward,j],
		"wall": "Разбег вдоль %s стены  [%s]   ·   У края зажми [%s]\nУ двух полос поверни %s и снова нажми [%s]" % [wall,sprint,j,out,j],
		"run": "У двух полос поверни %s к огням   ·   [%s]  Оттолкнись" % [out,j],
		"drain": "Вдоль лотка к уклону   ·   Вернись к разбегу",
		"grip": "К светлой кромке   ·   Держи [%s] и [%s] до зацепа" % [forward,j],
		"hang": "[%s]  Подтянись" % forward,
		"face": "Забеги на стену между огнями  [%s] + [%s]\nДержи [%s] и нажми [%s] на стене" % [forward,j,j,turn],
		"turn": "[%s] + [%s]  Разворот и отскок" % [turn,j],
		"push": "[%s]  Оттолкнись" % j,
		"gap_roof": "[%s]  Разбег     [%s]  На крышу напротив" % [sprint,j],
		"truss": "[%s]  Разбег     [%s]  Через шов или по крышам во двор" % [sprint,j]
	}

func _movement_hint(p: Vector3) -> String:
	var motor: ParkourMotor = session.player.parkour
	if motor.state==ParkourMotor.S.LEDGE_HANG: return moves.hang
	if motor.state==ParkourMotor.S.LEDGE_PULLUP: return ""
	if p.x>108 and p.x<116 and p.z>53 and p.z<65 and p.y < -20.45:
		if motor.state==ParkourMotor.S.WALLCLIMB:
			if motor.walls.kick_queued: return ""
			return moves.push if motor.walls.turn_180_active or motor.walls.has_turned else moves.turn
		if session.player.is_on_floor(): return moves.face
	var roof := p.z>20 and p.z<39 and absf(p.y+10.4)<0.2
	var feed := p.z>7.44 and p.z<14 and absf(p.y+5.33)<0.2
	if p.x>64 and p.x<73 and (roof or feed):
		return moves.gap_roof
	if p.z>58 and p.z<65 and p.y > -14 and p.y < -9 and p.x>64 and p.x<77:
		return moves.truss
	if p.z>82 and p.z<86 and p.x>75.5 and p.x<85.5 and p.y < -31.7:
		return moves.grip
	if p.y > -37: return ""
	if p.z>=66 and p.z<=71 and p.x<43:
		if p.x>-6 and p.x<5.6: return moves.low
		if p.x>16 and p.x<23.1: return moves.vault
		if p.x>=23.1 and p.x<32.3: return moves.lift if p.y < -43 else moves.gap
		if p.x>=32.3 and p.x<37.5: return moves.under
	if p.x>48 and p.x<76 and p.z>=66:
		if motor.state==ParkourMotor.S.WALLRUN: return moves.run
		if p.y < -43.6 or (p.z>73.6 and p.x<61): return moves.drain
		if p.z<71.1 and p.x<=60 and session.player.is_on_floor(): return moves.wall
		if p.x>71.3 and p.z<68.3 and session.player.is_on_floor(): return moves.lift
		if p.x>=69.5 and p.x<75.3 and p.z>=68.3: return moves.under
	return ""

func _setting_changed(key: String, _value: Variant) -> void:
	if key == "interface/ui_scale":
		_resize()

func _resize() -> void:
	var factor := float(GameSettings.get_value("interface/ui_scale"))
	for pair in [[meter,11],[title,17],[hint,17],[caption,21],[lift_level,15]]:
		pair[0].add_theme_font_size_override("font_size",roundi(pair[1]*factor))

func _on_change() -> void:
	title.text = order.address()
	if order.state=="ready":
		pickup_time = clock
		short_line = next_window_line < WINDOW.size()
		sound.play(q,Vector3(10.7,1.2,5),"paper")
	if order.state=="intake":
		sound.play(q,TRAY,"thud",0)
		sound.play(q,Vector3(29,2,5),"shutter",0,23)
		previous = 0.0

# Optional recorded mono takes. Captions and world sounds always work independently.
func _say(row: Array, take: String) -> void:
	caption.text = "%s   ·   %s" % [row[1],row[2]]
	clear_at = clock + clampf(String(row[2]).length()*0.068+1,1.8,6.5)
	if is_instance_valid(voice):
		voice.queue_free()
	var path := "res://assets/audio/prologue_v3/%s.ogg" % take
	if not ResourceLoader.exists(path):
		return
	voice = AudioStreamPlayer3D.new()
	voice.stream = load(path)
	voice.bus = &"Voice"
	if take in ["vitka","bench"]:
		voice.volume_db = -5.0
	voice.unit_size = 9.0 if take.begins_with("window") else 6.0
	voice.max_distance = 29.0 if take.begins_with("window") else 21.0
	voice.position = VENT if take.begins_with("end") else (Vector3(10.3,1,8.25) if row[1]=="Галя" else Vector3(11.65,1.5,5.15))
	q.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()
	clear_at = maxf(clear_at,clock+voice.stream.get_length())

func _at_window(p: Vector3, old: float) -> void:
	# Cue the repair at the wheel, not at the shared vent on the far wall.
	var axle: Vector3 = q.wheel.position
	if old==0 or (old<7.18 and clock>=7.18):
		sound.play(q,axle,"key",-2,22)
	if old<8.25 and clock>=8.25:
		sound.play(q,Vector3(11.45,1.2,4.62),"tape",-6,23)
	if next_window_line >= WINDOW.size() or clock < clear_at:
		return
	var line: Array = WINDOW[next_window_line]
	if clock < line[0] or p.distance_to(VENT)>24.5:
		return
	# A long recorded take shifts the next cue. Never truncate a line or
	# skip the address if the player takes the parcel during that delay.
	_say(line,"window_%02d" % (next_window_line+1))
	next_window_line += 1

func _departure(p: Vector3, dt: float) -> void:
	var by_heater := p.y>-0.2 and p.y<1.2 and p.x>4.45 and p.x<7.55 and p.z<2.6 and p.z>0
	if not by_heater:
		linger = 0.0
	# The actual threshold is at z=12. The cart and the outgoing side of
	# the counter are inside the room, even at its southern edge.
	if p.z>=12 and p.z<22 and p.y>-2 and p.y<3.31 and p.x>3 and p.x<7 and not order.events.has("boots"):
		departure = true
		short_line = false
	elif p.z<12:
		departure = false
	if clock < clear_at:
		return
	if departure:
		departure = false
		if p.distance_to(VENT)<23 and order.mark("boots"):
			_say([0,"Корнелий","Слышь! На обратном пути переобуемся!"],"boots")
			sound.play(q,q.wheel.position,"key",0,24)
		return
	if p.distance_to(VENT)>12:
		return
	if short_line:
		short_line = false
		_say([0,"Корнелий","Шестая, «Б». Я тебе угол подклеил."],"corner")
		return
	if by_heater and (pickup_time<0 or clock-pickup_time>2):
		linger += dt
		if linger>0.6 and order.mark("vitka"):
			_say([0,"Галя","А Витькины куда?"],"vitka")
		elif linger>1.0 and order.mark("bench"):
			_say([0,"Корнелий","Под лавкой оставь. Его за тот заказ только ночью отпустят.\nПридёт ночью, опять в мокрые влезет."],"bench")

func _lift(p: Vector3) -> void:
	if q.lift.moving != lift_running:
		lift_running = q.lift.moving
		sound.play(q.lift.cabin,Vector3(2.4,1,0),"clamp",-3,15)
		if lift_running:
			lift_sound = sound.play(q.lift.cabin,Vector3.UP,"rail",-15,7)
		elif is_instance_valid(lift_sound):
			lift_sound.queue_free()
	lift_level.text = ""
	if lift_running and absf(p.x+10)<3 and absf(p.z-43)<3:
		lift_level.text = "%s    %02d м" % ["↑" if q.lift.at_bottom else "↓",roundi(absf(q.lift.cabin.position.y))]
	if clock >= next_drop:
		next_drop = clock+3.8+sin(clock)*1.2
		if p.distance_to(Vector3(-10,0,40))<13:
			sound.play(q,Vector3(-9,3.1,41),"drop",-6,14)

func _city_hint() -> String:
	var qlink:Dictionary = session.site.courier_route
	var actor:Node3D = session.player
	var offset:Vector3 = actor.global_position-qlink.origin
	var x:float = offset.dot(qlink.x)
	var z:float = offset.dot(qlink.z)
	var mid:float = qlink.mid
	var dz:float = offset.y-qlink.low
	if absf(x-mid)<17 and absf(z)<8 and absf(dz)<9:
		if qlink.cut==0: return moves.gap_roof
		if qlink.cut==1: return "Вдоль бирюзовых меток — бег по стене   ·   Сбоку — обход"
		if dz<6.8:
			return "Между рёбрами   ·   %s + %s, затем %s у каждой стены" % [
				GameSettings.binding_label("parkour_turn_180"), GameSettings.binding_label("jump"), GameSettings.binding_label("jump")]
	if absf(x)<20 and absf(z)<24 and absf(offset.y)<4:
		return "Зона 9   ·   По внешней ферме" if qlink.has("flank") else "Зона 9   ·   Поперечная галерея на ярус %+d" % qlink.dest.y
	return ""

func advance(p: Vector3,dt: float) -> void:
	var old := clock
	clock += dt
	title.text = order.address()
	meter.text = "КУРЬЕР   /   884" if order.state!="done" else "884   /   СЛЕДУЮЩИЙ АДРЕС"
	var prompt: String = session.player.get_interaction_prompt()
	if order.state=="done" and session.next_point!=Vector3.INF:
		var delta:Vector3=session.next_point-session.player.global_position
		var target:Vector3=delta.slide(Vector3.UP)
		var axis:Basis=session.player.global_basis
		var arrow:="↑"
		if absf(target.dot(axis.x))>absf(target.dot(axis.z)):
			arrow="→" if target.dot(axis.x)>0 else "←"
		elif target.dot(axis.z)>0: arrow="↓"
		title.text="Зона 9   ·   На месте" if delta.length()<5 else "Зона 9   %s   %d м" % [arrow,roundi(delta.length())]
		if prompt.is_empty() and session.on_city_network and not session.player._recovering:
			prompt=_city_hint()
	if prompt.is_empty() and order.state=="ready" and not session.player._recovering:
		prompt = _movement_hint(p)
	if prompt.is_empty() and order.state=="counter" and p.z>10.7 and p.y>-2 and p.y<3.31 and p.x>3 and p.x<7:
		prompt = "Посылка осталась у окна 12-С"
	hint.text = prompt
	reticle.visible = not session.player._recovering
	if clock >= clear_at:
		caption.text = ""
	_lift(p)
	if order.state=="counter":
		_at_window(p,old)
	elif order.state=="ready":
		_departure(p,dt)
		if p.x>44 and p.x<49 and p.y < -38 and p.z>66 and order.mark("slit"):
			print("[V3] sight / active ",order.active_seconds)
		if p.z<27 and p.z>12 and p.x>23 and p.x<29 and order.mark("return"):
			sound.play(q,Vector3(24.2,2,14),"key",-8,19)
	else:
		if previous<1.2 and order.elapsed>=1.2:
			sound.play(q,TRAY,"rubber",-7,5)
		if previous<6.65 and order.elapsed>=6.65:
			sound.play(q,TRAY,"crush",-3,7)
		if previous < 8.1 and order.elapsed>=8.1:
			sound.play(q,VENT,"wheel",0)
			sound.play(q,TRAY,"crush",-8)
		for i in ENDING.size():
			var line: Array = ENDING[i]
			if previous<line[0] and order.elapsed>=line[0] and p.distance_to(VENT)<15:
				_say(line,"end_%02d" % (i+1))
		previous = order.elapsed
		if p.z < -4 and p.x>36 and p.x<44 and absf(p.y)<1 and order.mark("exit"):
			print("[V3] side exit / active ",order.active_seconds)
	if order.state in ["counter","ready"] and old<15.27 and clock>=15.27 and p.distance_to(VENT)<13:
		sound.play(q,q.mug.position,"cup",-5,8)
	rail.position.x = q.carriage.position.x
	q.animate_quarter(p,clock,dt,order)
