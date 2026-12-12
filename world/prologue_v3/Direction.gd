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
	title = _label(hud,0.07,17)
	title.text = "12-С   /   Загрузка квартала"
	hint = _label(hud,0.65,17)
	caption = _label(hud,0.86,21)
	_label(hud,0.5,16).text = "·"
	order.changed.connect(_on_change)
	sound.play(q,Vector3(99,-26,59),"pump",-9.0,29)
	sound.play(q,Vector3(3,-40.6,68.4),"rail",-15.0,11)
	rail = sound.play(q,Vector3(46,-35,114),"rail",-5,63)
	session.receiver.get_node("SndTape").stream = sound.sound("tape")
	session.receiver.get_node("SndThunk").stream = sound.sound("crush")

func _on_change() -> void:
	if order.state=="ready":
		pickup_time = clock
		caption.text = ""
		sound.play(q,Vector3(11,1.2,5),"tape")
	if order.state=="intake":
		sound.play(q,TRAY,"thud",0)
		previous = 0.0

func _say(row: Array) -> void:
	caption.text = "%s   ·   %s" % [row[1],row[2]]
	clear_at = clock + clampf(String(row[2]).length()*0.068+1,1.8,6.5)

func advance(p: Vector3,dt: float) -> void:
	var old := clock
	clock += dt
	title.text = order.address()
	hint.text = session.player.get_interaction_prompt()
	if clock >= clear_at:
		caption.text = ""
	if order.state=="counter":
		if old==0 or (old<7.75 and clock>=7.75):
			sound.play(q,VENT,"key",-2)
		if old<8.25 and clock>=8.25:
			sound.play(q,VENT,"tape")
		for line in WINDOW:
			if old < line[0] and clock >= line[0] and p.z<14:
				_say(line)
	elif order.state=="ready":
		if p.z>9.2 and p.z<22 and p.y>-2 and order.mark("boots"):
			_say([0,"Корнелий","Слышь! На обратном пути переобуемся!"])
			sound.play(q,VENT,"key",0,24)
		if pickup_time>=0 and clock-pickup_time>2 and p.distance_to(Vector3(6,0,2.0))<4.0:
			linger += dt
			if linger>0.6 and order.mark("vitka"):
				_say([0,"Галя","А Витькины куда?"])
			if linger>2.9 and order.mark("bench"):
				_say([0,"Корнелий","Под лавкой оставь. Его за тот заказ только ночью отпустят.\nПридёт ночью, опять в мокрые влезет."])
		if q.lift.moving and not is_instance_valid(lift_sound):
			lift_sound = sound.play(q.lift.cabin,Vector3.UP,"rail",-15,7)
		elif not q.lift.moving and is_instance_valid(lift_sound):
			lift_sound.queue_free()
		if p.x>44 and p.x<49 and p.y < -38 and p.z>66 and order.mark("slit"):
			print("[V3] sight / active ",order.active_seconds)
		if p.z<27 and p.z>12 and p.x>23 and p.x<29 and order.mark("return"):
			sound.play(q,Vector3(24.2,2,14),"key",-8,19)
	else:
		if previous < 8.1 and order.elapsed>=8.1:
			sound.play(q,VENT,"wheel",0)
			sound.play(q,TRAY,"crush",-8)
		for line in ENDING:
			if previous<line[0] and order.elapsed>=line[0] and p.distance_to(VENT)<15:
				_say(line)
		previous = order.elapsed
		if p.x>36 and p.x<42 and absf(p.z-5)<2.2 and absf(p.y)<1 and order.mark("exit"):
			print("[V3] side exit / active ",order.active_seconds)
	rail.position.x = q.carriage.position.x
	q.animate_quarter(p,clock,dt,order)
