extends RefCounted
## One simulation clock per WorldStreamer. No timers on individual towers.
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Exhaust := preload("res://world/events/ExhaustField.gd")
const PERIOD := 180.0
const SPAN := 3.0*C.LOT
const LEAD := 18.0
const WAKE_PERIOD := 1800.0
const WAKE_DURATION := 17.0
var seconds := 0.0
var next_lantern := 0.0
var wake := Vector3.ZERO
var _sound := {}
var _reply_time := -1.0
var _reply_pos := Vector3.ZERO
var _mist:QuadMesh
var _fade:Gradient
var _growth:Curve
const HISS := 3

# Cache the four short mono samples during loading, outside parkour frames.
func prepare() -> void:
	for i in 4:
		if not _sound.has(i): _sound[i]=_recording(i)
	if _mist: return
	var tex:=GradientTexture2D.new()
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(0.5,0.5)
	tex.fill_to=Vector2(1.0,0.5)
	tex.gradient=Gradient.new()
	tex.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	tex.gradient.add_point(0.64,Color(1,1,1,0.16))
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale=true
	mat.vertex_color_use_as_albedo=true
	mat.albedo_texture=tex
	_mist=QuadMesh.new()
	_mist.material=mat
	_fade=Gradient.new()
	_fade.colors=PackedColorArray([Color(0.63,0.73,0.76,0.39),Color(0.54,0.62,0.67,0)])
	_growth=Curve.new()
	_growth.add_point(Vector2(0,0.15))
	_growth.add_point(Vector2(1,1))

func vent(host:Node3D,at:Vector3,out:Vector3) -> void:
	if not _mist: prepare()
	var jet:=CPUParticles3D.new()
	jet.name="PressureRelease"
	jet.emitting=false
	jet.one_shot=true
	jet.mesh=_mist
	jet.amount=26
	jet.lifetime=2.2
	jet.explosiveness=0.76
	jet.direction=(out+Vector3.UP*0.16).normalized()
	jet.spread=14.0
	jet.initial_velocity_min=4.8
	jet.initial_velocity_max=8.5
	jet.gravity=Vector3.UP*1.35
	jet.scale_amount_min=3.0
	jet.scale_amount_max=5.0
	jet.scale_amount_curve=_growth
	jet.color_ramp=_fade
	jet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.finished.connect(jet.queue_free)
	host.add_child(jet)
	jet.global_position=at
	jet.emitting=true
	_play(host,at,HISS)

static func zone(at:Vector3) -> Vector2i:
	return Vector2i(floori(at.x/SPAN+0.5),floori(at.z/SPAN+0.5))

# Match district_phase in Megastructure. All floors use the same substation.
static func phase(at:Vector3,clock:float) -> float:
	var cell := zone(at)
	return fposmod(clock-LEAD+cell.x*37+cell.y*71,PERIOD)

func advance(host:Node3D,at:Vector3,delta:float) -> void:
	var prev := seconds
	seconds += delta
	Exhaust.material().set_shader_parameter("seconds",seconds)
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
	Exhaust.material().set_shader_parameter("seconds",0.0)
	mat.set_shader_parameter("wake_tower",null)

func _play(host:Node3D,at:Vector3,kind:int) -> void:
	if not _sound.has(kind): _sound[kind] = _recording(kind)
	var audio := AudioStreamPlayer3D.new()
	audio.stream = _sound[kind]
	audio.bus = &"Ambience"
	audio.unit_size = 14.0 if kind==HISS else 95.0
	audio.max_distance = 95.0 if kind==HISS else 450.0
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
	var noise:=RandomNumberGenerator.new()
	noise.seed=11605
	var last:=0.0
	if kind==HISS: duration=1.35
	pcm.resize(2*int(RATE*duration))
	for i in pcm.size()/2:
		var t := float(i)/RATE
		var value := 0.0
		if kind==0:
			var env := smoothstep(0.0,0.42,t)*(1.0-smoothstep(1.37,3.7,t))
			value = env*(0.39*sin(TAU*74*t)+0.23*sin(TAU*110.7*t)+0.17*sin(TAU*149.1*t))
		elif kind==HISS:
			var air:=noise.randf_range(-1,1)
			var env:=smoothstep(0.0,0.028,t)*(1.0-smoothstep(0.12,duration,t))
			value=env*(0.25*air-0.18*last+0.09*sin(TAU*(522.0-60.0*t)*t))
			last=air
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
