extends SceneTree
## Check the actual solid boxes. A bounding-box overlap is insufficient on
## inclined sections. A decorative MultiMesh cannot count as a support.
const Plan := preload("res://world/prologue_v3/QuarterPlan.gd")
const STRUCTURE := ["TransformerYard","Exchange","Concourse","Spillway","PressureShaft","Overflow","MachineHall","Aqueduct","MailShaft","AddressBlock"]
const ROUTE := ["ReturnBranch","ServiceLine","FirstAperture","Compensator","ExpansionJoint","PumpHall","TrussBelts","Overlook","ReturnDuct","Receiver","ExitGallery","BridgeDock"]
const EPS := 0.025
var errors := 0

class Part:
	var id: String
	var p: Vector3
	var axes: Array[Vector3]
	var bounds: AABB
	var reached := false

	func _init(body: StaticBody3D) -> void:
		id = str(body.get_parent().name)+"/"+str(body.name)
		p = body.position
		var size: Vector3 = body.get_child(0).shape.size
		var b := body.basis
		axes = [b.x*size.x*0.5,b.y*size.y*0.5,b.z*size.z*0.5]
		bounds = body.transform*AABB(-size*0.5,size)
		reached = bounds.position.y < -86.0

	func radius(axis: Vector3) -> float:
		return absf(axes[0].dot(axis))+absf(axes[1].dot(axis))+absf(axes[2].dot(axis))

	func split(other: Part,axis: Vector3) -> bool:
		if axis.length_squared()<1e-10: return false
		return absf((p-other.p).dot(axis))>radius(axis)+other.radius(axis)+EPS*axis.length()

	func touches(other: Part) -> bool:
		if not bounds.grow(EPS).intersects(other.bounds): return false
		for i in 3:
			if split(other,axes[i]) or split(other,other.axes[i]): return false
			for j in 3:
				if split(other,axes[i].cross(other.axes[j])): return false
		return true

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	if not ok: errors += 1
	print("PASS " if ok else "FAIL ",label)

func inspect(q: Node3D) -> void:
	var all: Array[Part] = []
	var stack: Array[Part] = []
	for section in STRUCTURE+ROUTE:
		for body in q.get_node(section).get_children():
			if body is StaticBody3D:
				# BypassHeader belongs to the residential street before the lift.
				if section=="ServiceLine" and body.position.y>0: continue
				var part := Part.new(body)
				all.append(part)
				if part.reached: stack.append(part)
				if section in STRUCTURE and not Plan.RESERVED.grow(0.001).encloses(part.bounds):
					check(false,"outside site "+part.id)
	while not stack.is_empty():
		var a: Part = stack.pop_back()
		for b in all:
			if not b.reached and a.touches(b):
				b.reached = true
				stack.append(b)
	var loose := []
	for part in all:
		if not part.reached:
			loose.append(part.id)
	check(loose.is_empty(),"foundation contact chains (%d solids) unattached=%s" % [all.size(),loose])
	var space: PhysicsDirectSpaceState3D = q.get_world_3d().direct_space_state
	for z in [97.71,98.0,98.29]:
		var blocked := false
		for y in [-36.78,-35.92,-34.9]:
			var ray := PhysicsRayQueryParameters3D.create(q.to_global(Vector3(58.36,y,z)),q.to_global(Vector3(85.77,y,z)))
			if not space.intersect_ray(ray).is_empty(): blocked = true
		check(not blocked,"far courier clear z="+str(z))
	for x in [60.89,62.12,63.85]:
		var clear := true
		for z in [59.24,61.5,63.77]:
			var ray := PhysicsRayQueryParameters3D.create(q.to_global(Vector3(x,-8,z)),q.to_global(Vector3(x,-15.1,z)))
			if not space.intersect_ray(ray).is_empty(): clear = false
		check(clear,"open expansion joint x="+str(x))

func run() -> void:
	for mirror in [false,true]:
		print("mirror=",mirror)
		var q: Node3D = load("res://world/prologue_v3/Quarter.gd").new()
		q.build(Plan.select_site(int(mirror),mirror))
		root.add_child(q)
		await physics_frame
		await physics_frame
		inspect(q)
		q.free()
	await process_frame
	print("SUPPORTS failures=",errors)
	quit(1 if errors else 0)
