extends Node3D
## One sparse observation attached to a particular piece of WALK equipment.
const Sound:=preload("res://world/events/FoundSound.gd")
const Worker:=preload("res://world/events/SignalWorker.gd")
const HEAT:=preload("res://world/events/Embers.gdshader")
static var _flame:SphereMesh
var kind:StringName
var phase:float
var _world:Node
var _sound:Sound
var audio:AudioStreamPlayer3D
var light:OmniLight3D
var worker:Worker
var _next:=0.0
var _played:=-100

static func attach(parent:Node3D,origin:Vector3,site:Dictionary) -> void:
	var node:=new()
	node.kind=site.trace
	node.name="Trace_"+String(site.trace)+"_"+str(site.roll)
	node.phase=float(site.roll%5900)*0.01
	node.basis=Basis(Vector3.UP.cross(site.front),Vector3.UP,site.front)
	var anchor:Vector3
	match node.kind:
		&"coals": anchor=Vector3(-0.46,0.42,0.067)
		&"tape": anchor=Vector3(0,0.88,0.69)
		&"lantern": anchor=Vector3(-0.89,0,-1.075)
	node.position=site.origin-origin+node.basis*anchor
	parent.add_child(node)

func _enter_tree() -> void:
	_world=get_parent()
	while _world!=null and not _world.is_in_group("world_streamer"):
		_world=_world.get_parent()

func _ready() -> void:
	if kind==&"lantern":
		worker=Worker.new()
		add_child(worker)
		return
	if kind==&"coals": _fire()
	_sound=Sound.new(kind)
	audio=AudioStreamPlayer3D.new()
	audio.bus=&"Ambience"
	audio.unit_size=4.0 if kind==&"tape" else 2.5
	audio.max_distance=26.0 if kind==&"tape" else 14.0
	audio.volume_db=-13.0 if kind==&"tape" else -8.0
	add_child(audio)

func _physics_process(_dt:float) -> void:
	if not is_instance_valid(_world) or not _world.stream_ready or not is_instance_valid(_world.player): return
	var clock:float=_world.district.seconds
	if clock<_next: return
	var listener:Vector3=_world.player.global_position+Vector3.UP*1.56
	var d:=global_position.distance_to(listener)
	if kind==&"lantern":
		worker.visible=d<256
		if worker.visible: worker.signal_to(_world,clock,listener)
		_next=clock+(0.0 if clock-worker.since<4.2 else 0.33)
		return
	if kind==&"coals":
		visible=d<152
		light.visible=d<54
		if light.visible:
			light.light_energy=(1.12+0.17*sin(clock*7.5+phase)+0.12*sin(clock*17.31)+0.09*sin(clock*23.4))*(1.0-smoothstep(42,54,d))
	if d<68 and not audio.stream:
		audio.stream=_sound.step()
		if not audio.stream: return
	_next=clock+(0.055 if d<54 else 0.37)
	if d>=audio.max_distance:
		if audio.playing: audio.stop()
		_played=-100
		return
	if not audio.stream: return
	if kind==&"coals":
		if not audio.playing: audio.play(fposmod(clock+phase,audio.stream.get_length()))
		return
	var index:=floori((clock+phase)/59.0)
	var at:=fposmod(clock+phase,59.0)
	if at<audio.stream.get_length() and index!=_played:
		_played=index
		audio.play(at)
	elif at>=audio.stream.get_length() and audio.playing:
		audio.stop()

func _fire() -> void:
	if not _flame:
		_flame=SphereMesh.new()
		_flame.radial_segments=16
		_flame.rings=12
		_flame.height=1.0
		_flame.radius=0.5
		var mat:=ShaderMaterial.new()
		mat.shader=HEAT
		_flame.material=mat
	for i in 7:
		var tongue:=MeshInstance3D.new()
		var a:=TAU*i/6.0
		var h:=0.75 if i==6 else 0.28+0.099*((i*7)%4)
		var r:=0.0 if i==6 else 0.147
		tongue.mesh=_flame
		tongue.position=Vector3(sin(a)*r,h*0.5,cos(a)*r)
		tongue.scale=Vector3(0.165,h,0.184)
		tongue.extra_cull_margin=0.3
		tongue.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tongue)
	light=OmniLight3D.new()
	light.light_color=Color("#ffb375")
	light.position.y=0.48
	light.omni_range=4.6
	light.shadow_enabled=false
	add_child(light)
