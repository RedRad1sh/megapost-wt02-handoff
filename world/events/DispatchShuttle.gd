extends Node3D
## A WALK-owned ride. Only the platform and the two steel shutters move.
const Dock := preload("res://world/events/DispatchDock.gd")
const Cycle := preload("res://world/events/DistrictCycle.gd")
const Parts := preload("res://world/city/CityParts.gd")
const TOP := 0.32
const LENGTH := 10.4
const METAL := Color("#48555a")
const DEEP := Color("#273138")
const WHITE := Color("#b5d8d8")
var q:Dictionary
var deck:AnimatableBody3D
var shutters:Array[AnimatableBody3D]=[]
var signals:Array[Node3D]=[]
var _world:Node
var _open := Vector2.ZERO
var _previous_phase:float

# Four express legs then six quieter legs. Each interval ends at rest.
# X is the rail fraction, Y and Z are the two shutter openings.
static func schedule(t:float) -> Vector3:
	var express:=t<60.0
	var leg:=15.0 if express else 20.0
	var dwell:=6.5 if express else 9.0
	var age:=fposmod(t,leg)
	var returning:=floori(t/leg)%2==1 if express else floori((t-60.0)/leg)%2==1
	var u:=clampf((age-dwell)/(leg-dwell),0.0,1.0)
	# Trapezoidal velocity, no dislocation at the turnaround.
	var v:=clampf(u,0.0,0.13)
	var tail:=maxf(u-0.87,0.0)
	var pos:=(v*v/0.26+maxf(u-0.13,0.0)-tail*tail/0.26)/0.87
	var here:=1.0-smoothstep(dwell+0.25,dwell+1.65,age)
	var there:=smoothstep(leg-2.0,leg-0.5,age)
	return Vector3(1.0-pos,there,here) if returning else Vector3(pos,here,there)

func configure(plan:Dictionary,chunk_origin:Vector3) -> void:
	q=plan
	position=q.origin-chunk_origin
	deck=_body(Vector3(LENGTH,1.08,Dock.WIDTH),-0.54)
	deck.name="FreightDeck"
	var m:=Parts.new()
	m.box(Vector3(0,-0.36,0),Vector3(LENGTH,0.72,Dock.WIDTH),Color("#657273"),Parts.DECK)
	m.box(Vector3(0,-0.92,0),Vector3(9.8,0.4,4.84),DEEP,Parts.METAL)
	for s:float in [-1,1]:
		for z:float in [-1.52,1.52]:
			m.box(Vector3(3.2*s,-1.365,z),Vector3(2.4,0.49,0.72),METAL,Parts.METAL)
		m.box(Vector3(4.53*s,-0.3,-2.62),Vector3(0.94,0.21,0.07),WHITE,Parts.LAMP)
		m.box(Vector3(s*5.22,-0.42,0),Vector3(0.08,0.26,4.84),METAL,Parts.METAL)
	# Retaining lip and machine housings on the far edge. The transfer side is open.
	m.box(Vector3(0,0.24,2.38),Vector3(10.21,0.48,0.34),METAL,Parts.METAL)
	_shape(deck,Vector3(10.21,0.48,0.34),Vector3(0,0.24,2.38))
	for s:float in [-1,1]:
		m.box(Vector3(3.94*s,0.75,2.38),Vector3(1.68,0.54,0.32),DEEP,Parts.METAL)
		_shape(deck,Vector3(1.68,0.54,0.32),Vector3(3.94*s,0.75,2.38))
		m.box(Vector3(3.94*s,0.865,2.194),Vector3(1.14,0.08,0.052),WHITE,Parts.LAMP)
	m.commit(deck,Vector3.ZERO)
	for a:float in q.stops:
		var shutter:=_body(Vector3(5.15,Dock.OPEN,0.39),Dock.OPEN*0.5)
		var skin:=Parts.new()
		skin.box(Vector3(0,Dock.OPEN*0.5,0),Vector3(5.15,Dock.OPEN,0.39),METAL,Parts.METAL)
		for s:float in [-1,1]:
			for j in 6:
				skin.box(Vector3(0,0.43+j*0.557,s*0.225),Vector3(5.04,0.132,0.06),DEEP,Parts.METAL)
			skin.box(Vector3(0,0.181,s*0.222),Vector3(4.96,0.079,0.054),WHITE,Parts.LAMP)
		skin.commit(shutter,Vector3.ZERO)
		shutter.position=q.x*a+q.z*0.812
		shutters.append(shutter)
		var light:=Node3D.new()
		light.position=q.x*a+q.z*(-0.066)+Vector3.UP*4.054
		light.basis=deck.basis
		var bar:=Parts.new()
		bar.box(Vector3.ZERO,Vector3(4.8,0.16,0.132),WHITE,Parts.LAMP)
		bar.commit(light,Vector3.ZERO)
		add_child(light)
		signals.append(light)
	_apply(0.0,Vector3.INF,0,true)

func _shape(body:AnimatableBody3D,size:Vector3,centre:Vector3) -> void:
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	shape.shape=box
	shape.position=centre
	body.add_child(shape)

func _body(size:Vector3,y:float) -> AnimatableBody3D:
	var body:=AnimatableBody3D.new()
	body.basis=Basis(Vector3.UP.cross(q.z),Vector3.UP,q.z)
	_shape(body,size,Vector3.UP*y)
	add_child(body)
	return body

func _enter_tree() -> void:
	_world=get_parent()
	while _world!=null and not _world.is_in_group("world_streamer"):
		_world=_world.get_parent()
	if _world!=null:
		_apply(_world.district.seconds,Vector3.INF,0,true)
	set_physics_process(_world!=null)

func _physics_process(delta:float) -> void:
	if not is_instance_valid(_world) or not _world.stream_ready or not is_instance_valid(_world.player): return
	_apply(_world.district.seconds,_world.player.global_position,delta,false)

func _apply(clock:float,player:Vector3,delta:float,initial:bool) -> void:
	var t:=Cycle.phase(q.centre,clock)
	# Bleed each end once per shift before its first express departure.
	# An arriving chunk never replays an earlier warning.
	if not initial and t<21.0:
		var i:=0 if t<15.0 else 1
		var release_at:=5.0+15.0*i
		if _previous_phase<release_at and t>=release_at:
			var vent:Vector3=q.origin+q.x*(q.stops[i]+Dock.VENT.x)+Vector3.UP*Dock.VENT.y+q.z*Dock.VENT.z
			if vent.distance_squared_to(player)<95.0*95.0:
				_world.district.vent(self,vent,q.z)
	_previous_phase=t
	var state:=schedule(t)
	deck.position=q.x*lerpf(q.stops[0],q.stops[1],state.x)+q.z*Dock.AXLE+Vector3.UP*TOP
	for i in 2:
		var desired:=state[i+1]
		if not initial:
			var rel:Vector3=player-q.origin-q.x*q.stops[i]
			var z:=rel.dot(q.z)
			if absf(rel.dot(q.x))<3.32 and rel.y>-2.0 and rel.y<4.2:
				# Always allow a return from the apron, even after missing a car.
				if z>1.0 and z<Dock.EDGE+0.65:
					desired=1.0
				elif z>=-1.1 and z<=1.0:
					desired=maxf(desired,_open[i])
		_open[i]=desired if initial else move_toward(_open[i],desired,delta*1.35)
		shutters[i].position.y=_open[i]*Dock.OPEN
		signals[i].visible=state[i+1]>0.94
