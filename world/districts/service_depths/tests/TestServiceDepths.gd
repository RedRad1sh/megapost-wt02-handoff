extends SceneTree

const Depths := preload("res://world/districts/service_depths/PostServiceDepths.gd")
var failures := 0
var tested_segments := 0
var tested_poses := 0
var capsule := CapsuleShape3D.new()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	capsule.radius = .34
	capsule.height = 1.76
	for kind: Depths.Kind in [Depths.Kind.PUMP_HALL,Depths.Kind.FREIGHT_VOID]:
		var signatures := {}
		for seed_value: int in [51484,51485,7,-175]:
			var room := Depths.generate(kind,seed_value)
			var duplicate := Depths.generate(kind,seed_value,false)
			var signature: int = room.get_meta("layout_signature")
			expect(signature == duplicate.get_meta("layout_signature"),"Seed mismatch")
			expect(room.get_meta("route") == duplicate.get_meta("route"),"Route mismatch")
			expect(duplicate.get_meta("colliders") == 0,"Collision opt-out")
			expect(room.get_meta("boxes") == duplicate.get_meta("boxes"),"Draw-only geometry mismatch")
			expect(not signatures.has(signature),"Seed did not vary the layout")
			signatures[signature] = true
			duplicate.free()
			root.add_child(room)
			await physics_frame
			await process_frame
			var route: PackedVector3Array = room.get_meta("route")
			var space := root.world_3d.direct_space_state
			for index in range(route.size()-1):
				var steps := ceili(route[index].distance_to(route[index+1])/.55)
				for step in steps+1:
					var at := route[index].lerp(route[index+1],float(step)/steps)
					check_pose(space,at,room.name)
					tested_poses += 1
				tested_segments += 1
			if room.has_meta("access_deck"):
				var access: PackedVector3Array = room.get_meta("access_deck")
				for step in 14:
					check_pose(space,access[0].lerp(access[1],step/13.0), "Inspection balcony")
					tested_poses += 1
				tested_segments += 1
			for marker: String in (["ViewService","ViewTanks"] if kind == Depths.Kind.PUMP_HALL else ["ViewLedge","ViewSpan"]):
				var point := room.get_node(marker) as Marker3D
				check_pose(space,point.global_position-Vector3.UP*1.68,marker)
			print(room.name," seed ",seed_value," · ",room.get_meta("boxes")," boxes, ",
				room.get_meta("pipes")," pipe sections, ",room.get_meta("colliders")," colliders")
			root.remove_child(room)
			room.free()
			await physics_frame
	print("Route segments: ",tested_segments," · player poses: ",tested_poses," · failures: ",failures)
	quit(0 if failures==0 else 1)


func check_pose(space: PhysicsDirectSpaceState3D, at: Vector3, label: String) -> void:
	var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.59,at-Vector3.UP*1.40)
	var floor_hit := space.intersect_ray(ray)
	expect(not floor_hit.is_empty(),"%s floor missing at %s"%[label,at])
	if floor_hit.is_empty():
		return
	var hit: Vector3 = floor_hit.position
	expect(absf(hit.y-at.y)<.14,"%s floor step at %s -> %s"%[label,at,hit])
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform.origin = hit+Vector3.UP*.95
	expect(space.intersect_shape(query,1).is_empty(),"%s route clearance at %s"%[label,at])


func expect(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		printerr(note)
