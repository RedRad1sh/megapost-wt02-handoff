extends RefCounted
## One simulation clock per WorldStreamer. No timers on individual towers.
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Parts := preload("res://world/city/CityParts.gd")
const PERIOD := 180.0
const SPAN := 3.0*C.LOT
const LEAD := 18.0
const WAKE_PERIOD := 1800.0
const WAKE_DURATION := 17.0
var seconds := 0.0
var wake := Vector3.ZERO
var _sound := {}
var _reply_time := -1.0
var _reply_pos := Vector3.ZERO

static func zone(at:Vector3) -> Vector2i:
	return Vector2i(floori(at.x/SPAN+0.5),floori(at.z/SPAN+0.5))

# Match district_phase in Megastructure. All floors use the same substation.
static func phase(at:Vector3,clock:float) -> float:
	var cell := zone(at)
	return fposmod(clock-LEAD+cell.x*37+cell.y*71,PERIOD)

func advance(host:Node3D,at:Vector3,delta:float) -> void:
	var prev := seconds
	seconds += delta
	var t := phase(at,seconds)
	if t<phase(at,prev):
		# The tone comes from the nearest transformer level, never the camera.
		var k := P.lot_of(at)
		_play(host,Vector3(k.x*C.LOT,at.y-28.0,k.y*C.LOT),0)
	if floori((seconds+600.0)/WAKE_PERIOD)!=floori((prev+600.0)/WAKE_PERIOD):
		wake = _choose_tower(at,floori(seconds/WAKE_PERIOD))
	elif wake.z>0.0:
		wake.z = maxf(0.0,wake.z-delta)
	# Two different shafts. Keep the answering position fixed if the courier moves.
	if floori((prev+371.0)/540.0)!=floori((seconds+371.0)/540.0):
		var shaft := Vector3(P.lot_of(at).x*C.LOT,at.y-55.0,P.lot_of(at).y*C.LOT)
		_play(host,shaft+Vector3.RIGHT*112,1)
		_reply_pos = shaft+Vector3.BACK*116
		_reply_time = seconds+3.45
	if _reply_time>=0.0 and seconds>=_reply_time:
		_play(host,_reply_pos,2)
		_reply_time = -1.0
	var mat := Parts.material()
	mat.set_shader_parameter("district_clock",Vector4(seconds,SPAN,PERIOD,LEAD))
	mat.set_shader_parameter("wake_tower",wake)

static func _choose_tower(at:Vector3,index:int) -> Vector3:
	var k := P.lot_of(at)
	var start := P.h5(k.x,k.y,index,11603)%4
	for i in 4:
		var candidate:Vector2i = k+P.SIDES[(start+i)%4]
		var lot := P.lot(candidate)
		if lot.is_empty() or lot.get("colossus",false): continue
		return Vector3(candidate.x*C.LOT,candidate.y*C.LOT,WAKE_DURATION)
	return Vector3.ZERO

func release() -> void:
	# The building material is cached across scenes.
	var mat := Parts.material()
	mat.set_shader_parameter("district_clock",null)
	mat.set_shader_parameter("wake_tower",null)

func _play(host:Node3D,at:Vector3,kind:int) -> void:
	if not _sound.has(kind): _sound[kind] = _recording(kind)
	var audio := AudioStreamPlayer3D.new()
	audio.stream = _sound[kind]
	audio.bus = &"Ambience"
	audio.unit_size = 95.0
	audio.max_distance = 450.0
	audio.volume_db = -8.0 if kind==0 else -5.0
	audio.finished.connect(audio.queue_free)
	host.add_child(audio)
	audio.global_position = at
	audio.play()

# Mono, so the two replies have distinct spatial directions.
static func _recording(kind:int) -> AudioStreamWAV:
	const RATE := 11025
	var pcm := PackedByteArray()
	var duration := 3.7 if kind==0 else 2.4
	pcm.resize(2*int(RATE*duration))
	for i in pcm.size()/2:
		var t := float(i)/RATE
		var value := 0.0
		if kind==0:
			var env := smoothstep(0.0,0.42,t)*(1.0-smoothstep(1.37,3.7,t))
			value = env*(0.39*sin(TAU*74*t)+0.23*sin(TAU*110.7*t)+0.17*sin(TAU*149.1*t))
		else:
			for j in (3 if kind==1 else 2):
				var u := t-j*0.52
				if u<0: continue
				var a := u*TAU*(93.0 if kind==1 else 78.0)
				value += smoothstep(0.0,0.003,u)*(0.57*exp(-9*u)*sin(a)+0.26*exp(-4*u)*sin(a*2.83)+0.12*exp(-45*u)*sin(a*9.3))
		pcm.encode_s16(i*2,clampi(roundi(value*32000),-32767,32767))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = pcm
	return sound
