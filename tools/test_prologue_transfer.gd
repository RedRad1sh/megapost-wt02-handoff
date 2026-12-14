extends SceneTree
## Exercise the same cassette, not an independent animation of a second box.
var failures := 0
const Line := preload("res://world/prologue_v3/FreightLine.gd")

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ",message)
	if not ok:
		failures += 1

func cycle(mirror: bool, rig: bool) -> void:
	var room: Node3D = load("res://world/prologue_v3/Kit.gd").new()
	root.add_child(room)
	room.mirrored = mirror
	room.basis = Basis(Vector3.UP,PI/2)*(Basis.FLIP_X if mirror else Basis.IDENTITY)
	room.position = Vector3(203,431,378)
	room.section("SortingLine")
	var drone := Node3D.new()
	drone.position = Vector3(7.5,-35.95,61.5)
	room.group.add_child(drone)
	var line := Line.new()
	line.build(room,drone,rig)
	line.update_for_courier(Vector3(-10,-42,48),10.0)
	check(line.clock==0 and not line.scanned,"intake waits for arrival")
	line.update_for_courier(Vector3(-10,-42,53),1.0/60)
	check(line.clock>0,"vestibule cues line")
	var seen := {}
	var jump := 0.0
	var last := Vector3.ZERO
	var was_visible := false
	var mounted := false
	var correct := true
	for frame in 7100:
		line.update_for_courier(Vector3(-10,-42,48),1.0/60)
		var p := room.to_local(line.cassette.global_position)
		if line.cassette.visible and was_visible:
			jump = maxf(jump,last.distance_to(p))
		was_visible = line.cassette.visible
		last = p
		if not seen.has(line.stage):
			seen[line.stage] = true
			print("  ",Line.Stage.keys()[line.stage]," ",p)
		if line.stage==Line.Stage.CROSSING and line.native:
			mounted = line.porter.held_cargo==line.cassette
		if line.stage==Line.Stage.DISPATCH:
			var seat := line.upper.position+Vector3(1.033199,Line.DOCK.y,0)
			correct = correct and p.distance_to(seat)<0.035
		if line.cycles==2:
			break
	print("mirror=",mirror," rig=",line.native," cycles=",line.cycles," max step=",jump)
	check(line.cycles==2 and seen.size()==8,"two full cycles")
	check(line.scanned and (mounted or not line.native),"scan and magnetic hold")
	check(correct and jump<0.24,"release on platform and no visible reset")
	check(line.cassette.global_basis.determinant()>0.99,"unreflected lettering")
	room.queue_free()
	await process_frame

func run() -> void:
	for mirror in [false,true]:
		await cycle(mirror,false)
		if ResourceLoader.exists(Line.PORTER):
			await cycle(mirror,true)
	print("TRANSFER failures=",failures)
	quit(int(failures>0))
