extends Node3D
## Axis runs along local X. The blades park with a clear sector pointing
## downwards. The two physical grilles open only after the rotor has stopped.
const Cycle:=preload("res://world/events/DistrictCycle.gd")
const Metal:=preload("res://world/events/MachineMetal.gd")
const Parts:=preload("res://world/city/CityParts.gd")
const HUB:=5.46
const GATE:=2.91
const SLIDE:=1.59
const PERIOD:=60.0
var wheel:MeshInstance3D
var gates:Array[AnimatableBody3D]=[]
var lights:=Node3D.new()
var motor:=AudioStreamPlayer3D.new()
var _host:Node
var _delay:=0.0
var _held:=false
var _open:=0.0
static var _hum:AudioStreamWAV
static var _rim:ConcavePolygonShape3D
static var _blades:ConcavePolygonShape3D
static var _envelope:CylinderShape3D
var _sweep:=CollisionShape3D.new()
var _parked:=CollisionShape3D.new()

static func attach(parent:Node3D,origin:Vector3,q:Dictionary) -> void:
	var a:=new()
	a.position=q.origin-origin
	a.basis=Basis(q.x,Vector3.UP,q.z)
	a.name="AirIntake_%d_%d_%d_%d"%[q.a.x,q.a.y,q.t,q.s.x]
	a._assemble()
	parent.add_child(a)

func _assemble() -> void:
	var mat:=Parts.material()
	var housing:=Metal.part(&"IntakeRings",_housing,self,mat)
	housing.position.y=HUB
	wheel=Metal.part(&"Impeller",_rotor,self,mat)
	wheel.position.y=HUB
	_collision()
	var bars:=Parts.new()
	for s:float in [-1,1]:
		# Split doors retract sideways into the cheeks, below the drive shaft.
		for side:float in [-1,1]:
			var gate:=AnimatableBody3D.new()
			var shape:=CollisionShape3D.new()
			shape.shape=BoxShape3D.new()
			shape.shape.size=Vector3(0.218,3.12,1.57)
			shape.position.y=1.56
			gate.add_child(shape)
			Metal.part(&"InletGrid",_grille,gate,mat)
			gate.position=Vector3(GATE*s,0,side*0.79)
			gates.append(gate)
			add_child(gate)
	indicators(bars)
	add_child(lights)
	bars.commit(lights,Vector3.ZERO)
	motor.position.y=HUB
	motor.bus=&"Ambience"
	motor.unit_size=11.0
	motor.max_distance=87
	add_child(motor)
	_pose(55)

# Only cast profiles and vanes contribute triangles. All intakes share
# these shapes. At speed a single smooth swept volume protects the opening.
static func _surface(m:Metal,start:int) -> ConcavePolygonShape3D:
	var points:=PackedVector3Array()
	for i in range(start,m.near.size()): points.append(m.verts[m.near[i]])
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(points)
	shape.backface_collision=true
	return shape

func _collision() -> void:
	var frame:=StaticBody3D.new()
	frame.position.y=HUB
	add_child(frame)
	var shell:=CollisionShape3D.new()
	shell.shape=_rim
	frame.add_child(shell)
	var bearing:=CollisionShape3D.new()
	var hub:=CylinderShape3D.new()
	hub.height=7.44
	hub.radius=0.87
	bearing.shape=hub
	bearing.rotation.z=PI*0.5
	frame.add_child(bearing)
	if not _envelope:
		_envelope=CylinderShape3D.new()
		_envelope.height=1.2
		_envelope.radius=5.37
	_sweep.shape=_envelope
	_sweep.rotation.z=PI*0.5
	_parked.shape=_blades
	frame.add_child(_sweep)
	frame.add_child(_parked)

static func indicators(bars:Parts) -> void:
	for s:float in [-1,1]:
		bars.box(Vector3(4.293*s,3.31,0),Vector3(0.106,0.119,2.97),Color("#b8d7d4"),Parts.LAMP)

static func _grille(m:Metal) -> void:
	for y:float in [0.095,1.56,3.025]:
		m.panel(Vector3(0,y,0),Vector3(0.22,0.167,1.57),Metal.IRON)
	for i in 8:
		m.panel(Vector3(0,1.56,(i-3.5)*0.204),Vector3(0.133,3.044,0.076),Metal.PLATE)
	for s:float in [-1,1]:
		for y:float in [0.095,1.56]:
			for i in 4:
				m.panel(Vector3(s*0.116,y,(i-1.5)*0.382),Vector3(0.012,0.093,0.218),Metal.ZINC,0.003)

static func _housing(m:Metal) -> void:
	# Open cylinder with rolled edges. No caps across the player passage.
	var rim:=[[-1.44,5.86],[-1.44,6.41],[-1.385,6.47],[-1.245,6.47],[-1.19,6.41],
		[-1.19,6.23],[1.19,6.23],[1.19,6.41],[1.245,6.47],[1.385,6.47],[1.44,6.41],
		[1.44,5.86],[1.39,5.81],[-1.39,5.81]]
	for i in 72:
		var u:=Vector3.UP.rotated(Vector3.RIGHT,TAU*i/72.0)
		var v:=Vector3.UP.rotated(Vector3.RIGHT,TAU*(i+1)/72.0)
		for j in rim.size():
			var p:Array=rim[j]
			var q:Array=rim[(j+1)%rim.size()]
			var col:=Metal.IRON if j>=11 or j==5 else Metal.PLATE
			_face(m,[Vector3.RIGHT*p[0]+u*p[1],Vector3.RIGHT*p[0]+v*p[1],
				Vector3.RIGHT*q[0]+v*q[1],Vector3.RIGHT*q[0]+u*q[1]],col)
	_rim=_surface(m,0)
	for s:float in [-1,1]:
		for i in 36:
			var at:=Vector3.UP.rotated(Vector3.RIGHT,TAU*i/36.0)*6.155
			m.rod(at+Vector3.RIGHT*1.44*s,at+Vector3.RIGHT*1.57*s,0.106,Metal.INK,12)
		m.turned(Vector3.ZERO,Vector3.RIGHT*s,[[1.09,0.59],[1.33,0.59],[1.37,0.85,0.62],[1.63,0.85],
			[1.69,0.73],[3.22,0.73],[3.24,0.96],[3.54,0.96],[3.59,0.83]],Metal.IRON,48)
		m.turned(Vector3.ZERO,Vector3.RIGHT*s,[[3.59,0.71],[3.66,0.69],[3.69,0.49,0.7],
			[3.79,0.43],[3.82,0.39]],Metal.ENAMEL,40)
		m.rod(Vector3(s*3.82,0,0),Vector3(s*3.86,0,0),0.23,Metal.INK,24)
		for j in 12:
			var bolt:=Vector3.UP.rotated(Vector3.RIGHT,TAU*j/12)*0.773
			m.rod(bolt+Vector3.RIGHT*s*3.58,bolt+Vector3.RIGHT*s*3.684,0.067,Metal.ZINC,6)
		for k:float in [-1,1]:
			m.rod(Vector3(3.44*s,-1.53,1.4*k),Vector3(3.44*s,-0.52,0.65*k),0.092,Metal.PALE)
			var last:=Vector3(2.67*s,-0.35,0.67*k)
			for j in range(1,11):
				var t:=j/10.0
				var p:=Vector3(s*(2.67+0.61*sin(t*PI)), -0.35-0.89*t-0.54*sin(t*PI), k*(0.67+3.1*t))
				m.rod(last,p,0.087,Metal.INK,12)
				last=p
		for j in 24:
			var rot:=Basis(Vector3.RIGHT,TAU*j/24)
			m.panel(Vector3(s*2.48,0,0)+rot.y*0.797,Vector3(1.42,0.158,0.093),Metal.PLATE,0.016,rot)
		# Fixed stator forks outside the swept volume.
		for k:float in [-1,1]:
			m.rod(Vector3(s*1.77,0.38,0.36*k),Vector3(s*1.48,4.93,3.08*k),0.152,Metal.IRON)
			m.rod(Vector3(s*1.89,0.41,0.32*k),Vector3(s*1.6,4.85,3.16*k),0.064,Metal.PALE)

static func _face(m:Metal,pts:Array,col:Color) -> void:
	var start:=m.near.size()
	m._face(pts,col,Metal.Finish.PAINT)
	for i in range(start,m.near.size()): m.far.append(m.near[i])

static func _rotor(m:Metal) -> void:
	m.turned(Vector3.ZERO,Vector3.RIGHT,[[-1.075,0.66],[-1.04,0.95],[-0.88,1.19,0.42],
		[-0.72,1.24],[-0.64,1.32,0.7],[0.64,1.32],[0.72,1.24],[0.88,1.19,0.54],[1.04,0.95],[1.075,0.66]],Metal.ENAMEL,64)
	for s:float in [-1,1]:
		for i in 12:
			var at:=Vector3.UP.rotated(Vector3.RIGHT,TAU*i/12.0)*0.813
			m.rod(at+Vector3.RIGHT*s*1.023,at+Vector3.RIGHT*s*1.108,0.078,Metal.ZINC,8)
	var start:=m.near.size()
	for blade in 6:
		var ray:=Vector3.DOWN.rotated(Vector3.RIGHT,TAU*(blade+0.5)/6.0)
		var tangent:=Vector3.RIGHT.cross(ray)
		# Ten radial stations, variable pitch, swept tip and a folded leading edge.
		var last:=[]
		for i in 11:
			var v:=i/10.0
			var centre:=ray*(1.20+4.04*v)+tangent*(0.49*v*v-0.24*v)
			var pitch:=0.88-0.54*v
			var chord:=(0.45+v*0.42)*tangent.rotated(ray,pitch)
			var axis:=Vector3.RIGHT.rotated(ray,pitch)
			var loop:=[]
			for p:Vector2 in [Vector2(-1,-0.029),Vector2(-0.86,-0.088),Vector2(0.21,-0.059),Vector2(1,0.024),
				Vector2(0.98,0.069),Vector2(0.2,0.109),Vector2(-0.73,0.072),Vector2(-1,0.044)]:
				loop.append(centre+chord*p.x+axis*p.y)
			if i>0:
				for j in 8:
					var k:=(j+1)%8
					var col:=Metal.ZINC if j==7 or i==9 else (Metal.PLATE if j==5 or j==1 else Metal.IRON)
					_face(m,[last[j],last[k],loop[k],loop[j]],col)
			if i==10:
				for j in range(1,7): _face(m,[loop[0],loop[j],loop[j+1]],Metal.INK)
			last=loop
	_blades=_surface(m,start)

static func inside(at:Vector3) -> bool:
	return (absf(at.x)<GATE-0.26 and occupied(at)) or (absf(at.x)<1.22 and Vector2(at.y-HUB,at.z).length_squared()<33.64)

func _enter_tree() -> void:
	_host=get_parent()
	while _host!=null and not _host.is_in_group(&"world_streamer"): _host=_host.get_parent()
	if _host!=null:
		var player:Node3D=_host.player
		var at:=to_local(player.global_position) if is_instance_valid(player) else Vector3.INF
		_held=inside(at) or (absf(at.x)<GATE+0.26 and occupied(at))
		_delay=0.0
		_pose(55 if _held else phase(_host.district.seconds))

func phase(clock:float) -> float:
	return fposmod(Cycle.phase(global_position,clock),PERIOD)

static func occupied(at:Vector3) -> bool:
	return absf(at.x)<GATE+1.16 and absf(at.z)<2.27 and at.y> -1.5 and at.y<3.55

static func _ramp(t:float) -> float:
	var d:=clampf(t,0,4)
	return d*d/8.0+maxf(t-4,0.0)

func _pose(t:float,delay:=0.0) -> void:
	# Exactly fourteen turns between stops, with four-second ramps.
	var revolutions:=(_ramp(t-2-delay)-_ramp(t-44))/3.0
	wheel.rotation.x=TAU*fposmod(revolutions,1.0)
	_open=smoothstep(48.0,49.3,t) if t>=48 else 1.0-smoothstep(0.0,1.3,t)
	for gate in gates: gate.position.z=signf(gate.position.z)*(0.79+SLIDE*_open)
	lights.visible=_open>0.97
	var parked:=t>=48 or t<=delay+2
	if _sweep.disabled!=parked: _sweep.disabled=parked
	if _parked.disabled==parked: _parked.disabled=not parked
	var rpm:=clampf((t-2-delay)/4.0,0,1)-clampf((t-44)/4.0,0,1)
	motor.volume_db=lerpf(-48,-7,rpm)
	motor.pitch_scale=lerpf(0.51,1.0,rpm)

func _physics_process(_dt:float) -> void:
	if not is_instance_valid(_host) or not _host.stream_ready or not is_instance_valid(_host.player): return
	var at:=to_local(_host.player.global_position)
	var t:=phase(_host.district.seconds)
	if inside(at) or (occupied(at) and (_open>=0.97 or (_open>0.01 and t<1.3))):
		_held=true
		_pose(55)
		if motor.playing: motor.stop()
		return
	if _held:
		# Drop whole three-second turns to leave time to close both doors,
		# without snapping to the district angle at the next stop.
		_delay=ceilf(t/3.0)*3.0 if t<48 else 0.0
		_held=false
	if t>=48 and _delay>36 and t<49.3: return
	if t>=48: _delay=0.0
	if _delay>36 or t<_delay:
		_pose(55)
		return
	_pose(t,_delay)
	var audible:=at.length_squared()<87*87 and t>2+_delay and t<48
	if audible and not motor.playing:
		if not _hum: _hum=_sound()
		motor.stream=_hum
		motor.play()
	elif not audible and motor.playing: motor.stop()

static func _sound() -> AudioStreamWAV:
	var data:=PackedByteArray()
	data.resize(16000)
	var noise:=RandomNumberGenerator.new()
	noise.seed=11613
	var low:=0.0
	for i in 8000:
		var t:=TAU*i/8000.0
		low=0.82*low+0.18*noise.randf_range(-1,1)
		var v:=(0.71+0.22*sin(2*t))*(0.33*sin(49*t)+0.16*sin(99*t)+0.42*low)
		data.encode_s16(i*2,roundi(32000*v))
	var sample:=AudioStreamWAV.new()
	sample.format=AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate=8000
	sample.data=data
	sample.loop_mode=AudioStreamWAV.LOOP_FORWARD
	sample.loop_end=8000
	return sample
