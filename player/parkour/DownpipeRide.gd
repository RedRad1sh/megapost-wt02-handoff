extends RefCounted
## Движение по внешней образующей стояка настоящей капсулой, без телепорта или выключения коллизий.
const REACH := 1.29
const AXIS_CLEARANCE := 0.73
const DESCENT_SPEED := 10.0
const ASCENT_SPEED := 1.45
const CLIMB_CYCLE := 0.84 # two hand changes per cycle, measured in world metres
const STEP_ACROSS := 2.15
const ACCEL := 22.0
var nearby: Dictionary = {} # id -> WeakRef; сигналы только от соседних Area3D
var active: Node3D
var engaged := false
var held_lock := false
var blocked_time := 0.0
var speed := 0.0
var ascending := false # climb mode, also true in a planted hold
var climb_distance := 0.0 # increases only for actual upward travel on the pipe
var exiting_top := false
var top_exit_progress := 0.0
var finished_top := false
var _upper_floor := Vector3.INF
var _exit_from := Vector3.ZERO
var _upper_support: WeakRef
var _retry_top := 0.0
var saved_snap := 0.0
var landed_on: WeakRef
var last_pos := Vector3.ZERO

func contact(node:Node3D,entered:bool) -> void:
	if entered: nearby[node.get_instance_id()] = weakref(node)
	else: nearby.erase(node.get_instance_id())

func candidate(p:CharacterBody3D) -> Node3D:
	if nearby.is_empty(): return null
	var best:Node3D; var best_d := REACH*REACH
	for id in nearby.keys():
		var pipe:Node3D = (nearby[id] as WeakRef).get_ref()
		if not is_instance_valid(pipe) or pipe.is_queued_for_deletion() or not pipe.is_inside_tree():
			nearby.erase(id); continue
		var low:Vector3=pipe.call(&"bottom_point"); var high:Vector3=pipe.call(&"top_point")
		var off:=p.global_position-low
		if off.y < -0.32 or p.global_position.y>high.y+0.45: continue
		off.y=0.0
		if off.dot(pipe.call(&"outward")) < -0.12: continue
		var d:=off.length_squared()
		if d<best_d:
			best=pipe; best_d=d
	return best

func _ray(p:CharacterBody3D,a:Vector3,b:Vector3)->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(a,b,p.collision_mask,[p.get_rid()]); q.hit_from_inside=true
	return p.get_world_3d().direct_space_state.intersect_ray(q)

func _try_start(p,pipe:Node3D)->bool:
	var m=p.parkour
	if m.state not in [m.S.GROUND,m.S.AIR,m.S.LEDGE_HANG,m.S.WALLRUN] or p.crouching or p.collision_mask==0: return false
	var a:Vector3=pipe.call(&"bottom_point"); var b:Vector3=pipe.call(&"top_point"); var f:Vector3=pipe.call(&"outward")
	if f.length_squared()<.90 or b.y-a.y<1.: return false
	var pos:Vector3=p.global_position; var dist:=Vector3(pos.x-a.x,0.,pos.z-a.z)
	if dist.length_squared()<0.16: return false
	# Don't take a grip through an intervening wall or across a gap with no published landing.
	var shoulder:=pos+Vector3.UP*.75
	var grip_point:=Vector3(a.x,clampf(shoulder.y,a.y+.2,b.y-.03),a.z)+dist.normalized()*.24
	if not _ray(p,shoulder,grip_point).is_empty(): return false
	var exit:=a+f*AXIS_CLEARANCE
	var support:=_ray(p,exit+Vector3.UP*.65,exit-Vector3.UP*1.35)
	if support.is_empty() or (support.normal as Vector3).y<.7 or not support.collider is StaticBody3D: return false
	var landing:Vector3=pipe.upper_landing()
	var at_bottom:=pos.y-a.y < .42
	if at_bottom and not landing.is_finite(): return false
	landed_on=weakref(support.collider); active=pipe; engaged=true
	ascending=landing.is_finite() and (at_bottom or Input.is_action_pressed(&"move_forward"))
	climb_distance=0.; exiting_top=false; finished_top=false; top_exit_progress=0.; _retry_top=0.; _upper_floor=landing; _upper_support=null
	saved_snap=p.floor_snap_length; p.floor_snap_length=0.0; speed=0.0 if ascending else 2.0; blocked_time=0.; last_pos=pos
	p.velocity=Vector3.ZERO; m.is_coiling=false; m.was_jump_grounded=false; m.setState(m.S.AIR)
	p._air_peak_y=pos.y; m.air_peak_y=pos.y; return true

func cancel(p,lock:bool=true) -> void:
	if not engaged: return
	engaged=false; active=null; landed_on=null; speed=0.; blocked_time=0.; held_lock=lock
	ascending=false; exiting_top=false; _upper_support=null
	p.floor_snap_length=saved_snap; p._air_peak_y=p.global_position.y; p.parkour.air_peak_y=p.global_position.y
	p.previous_vertical_velocity=p.velocity.y; p.last_grounded=p.is_on_floor()
	p.parkour.setState(p.parkour.S.GROUND if p.is_on_floor() else p.parkour.S.AIR)

func _supported(ref:WeakRef)->bool:
	if ref == null: return false
	var node := ref.get_ref() as Node3D
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion()

func _begin_exit(p:CharacterBody3D) -> void:
	# A plan is not collision: require the actual walkable floor, plus clearance
	# for the whole capsule on the diagonal from the pipe to the side pocket.
	var hit:=_ray(p,_upper_floor+Vector3.UP*.35,_upper_floor-Vector3.UP*.24)
	if hit.is_empty() or not hit.collider is StaticBody3D or (hit.normal as Vector3).y<.72: return
	var floor_y:float=hit.position.y
	if absf(floor_y-_upper_floor.y)>.12: return
	var horizontal:=_upper_floor-p.global_position; horizontal.y=0.0
	if horizontal.length() > 2.4 or p.test_move(p.global_transform,horizontal): return
	_exit_from=p.global_position; _upper_support=weakref(hit.collider); exiting_top=true; top_exit_progress=0.0

func _step_out(p,dt:float)->void:
	if not _supported(_upper_support):
		cancel(p); p.velocity=Vector3.ZERO; return
	var delta:Vector3=_upper_floor-p.global_position; delta.y=0.0
	var across:=delta.limit_length(STEP_ACROSS*dt)
	# Cross above the lip before putting weight on it. No capsule teleport,
	# disabled shape, synthetic floor flag or ignored obstruction.
	p.velocity=across/maxf(dt,.001) if delta.length()>.025 else Vector3.DOWN*1.8
	p.move_and_slide(); p.parkour.apply_only(dt)
	var d:Vector3=_upper_floor-p.global_position; d.y=0.0
	var initial:=_upper_floor-_exit_from; initial.y=0.0
	top_exit_progress=clampf(1.-d.length()/maxf(.01,initial.length()),0.0,1.0)
	blocked_time=blocked_time+dt if p.global_position.distance_to(last_pos)<.002 else 0.0
	last_pos=p.global_position; p._air_peak_y=last_pos.y; p.parkour.air_peak_y=last_pos.y; p.previous_vertical_velocity=0.
	if d.length()<.07 and p.is_on_floor() and absf(last_pos.y-_upper_floor.y)<.14:
		finished_top=true; top_exit_progress=1.; cancel(p); p.velocity=Vector3.ZERO; p._track_fall(true)
	elif blocked_time>.35 or last_pos.y<_upper_floor.y-.23:
		cancel(p); p.velocity=Vector3.ZERO

func tick(p,dt:float)->bool:
	var held:=Input.is_action_pressed(&"interact")
	if not held: held_lock=false
	if not engaged:
		if not held or held_lock: return false
		var near:=candidate(p)
		if near==null or not _try_start(p,near): return false
	if not is_instance_valid(active) or not active.is_inside_tree() or active.is_queued_for_deletion() or not _supported(landed_on):
		cancel(p); return false
	var at:Vector3=p.global_position
	if at.distance_to(last_pos)>2.40: # teleport/respawn from outside this move
		cancel(p); return false
	var f:Vector3=active.call(&"outward"); var low:Vector3=active.call(&"bottom_point")
	if not held or Input.is_action_just_pressed(&"jump"):
		var jumped:=Input.is_action_just_pressed(&"jump")
		cancel(p,held)
		if jumped:
			p.velocity=f*3.4+Vector3.UP*4.45; p.parkour.setState(p.parkour.S.AIR)
		else: p.velocity=Vector3.DOWN*minf(5.0,maxf(0.0,-p.velocity.y))
		p.move_and_slide(); p.parkour.apply_only(dt); return true
	if exiting_top:
		_step_out(p,dt); return true
	var up:=Input.is_action_pressed(&"move_forward")
	var down:=Input.is_action_pressed(&"move_back")
	if down and ascending:
		ascending=false; speed=0.
	elif up and not down and not ascending and _upper_floor.is_finite():
		ascending=true; speed=0.
	var off:=Vector3(at.x-low.x,0.0,at.z-low.z)
	var target:=f*AXIS_CLEARANCE
	if off.length_squared()>.03:
		# Side boarding follows an arc around the solid pipe instead of cutting the cylinder's chord.
		var unit:=off.normalized(); var angle:=unit.signed_angle_to(f,Vector3.UP)
		var turn:=clampf(angle,-4.5*dt,4.5*dt)
		target=unit.rotated(Vector3.UP,turn)*move_toward(off.length(),AXIS_CLEARANCE,3.8*dt)
	var horizontal:Vector3=((target-off)/maxf(dt,.001)).limit_length(5.0)
	var aligned:=off.distance_to(f*AXIS_CLEARANCE)<.16
	if ascending:
		var remaining:=_upper_floor.y+.085-at.y
		speed=minf(move_toward(speed,ASCENT_SPEED,6.5*dt),maxf(0.,remaining)/maxf(dt,.001)) if up and aligned else 0.0
		p.velocity=horizontal + Vector3.UP*speed
	else:
		speed=move_toward(speed,DESCENT_SPEED,ACCEL*dt) if aligned else 2.0
		p.velocity=horizontal + Vector3.DOWN*(speed if aligned else .05)
	p.move_and_slide(); p.parkour.apply_only(dt)
	var now:Vector3=p.global_position
	p._air_peak_y=now.y; p.parkour.air_peak_y=now.y; p.previous_vertical_velocity=0.0
	if now.distance_to(at)<.004: blocked_time+=dt
	else: blocked_time=0.0
	last_pos=now
	if ascending:
		climb_distance+=maxf(0.,now.y-at.y)
		_retry_top=maxf(0.,_retry_top-dt)
		if aligned and up and now.y>=_upper_floor.y+.075 and _retry_top<=0.:
			_retry_top=.22; _begin_exit(p)
		# A pause, blocked ceiling or unloaded upper floor is a hold, not a fall.
		blocked_time=0.0
	elif (aligned and p.is_on_floor()) or now.y<low.y-.24 or blocked_time>.45:
		cancel(p); p.velocity=Vector3.ZERO
		if p.is_on_floor(): p._track_fall(true)
	return true
