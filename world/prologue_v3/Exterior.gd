extends "res://world/prologue_v3/Precast.gd"
## Continue the same V5 facade bays around the cut-through buildings.
## Distances here are in quarter space, including for mirrored sites.
const F := preload("res://world/city/FacadeV5.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Build := preload("res://world/city/CityBuild.gd")
const Plan := preload("res://world/prologue_v3/QuarterPlan.gd")
const N := Vector2i.UP
const W := Vector2i.LEFT
const E := Vector2i.RIGHT
const S := Vector2i.DOWN
var parts := Parts.new()
var key: Vector2i
var tier: int

func build(room: Node3D,site: Dictionary) -> void:
	_begin(room)
	key = site.lot
	tier = site.t
	q.section("Foundations")
	_at("Foundations")
	# Common footings below the individual cellars transfer the loads
	# around lower-level bridges. The lift and light slots remain open.
	_solid("Basement",-16.3,10,-94.5,-0.52,0.07,23.54)
	_solid("Magazine",-17,21.99,-4.86,16.5,53.01,94.08)
	_solid("ArchiveBed",-16.98,22.03,-94,-42.68,53.08,70.99)
	_solid("PitBed",-16.98,22.03,-94,-45.03,70.99,93.94)
	_solid("Raft",-16,28,-95.7,-90.1,2.4,21)
	_solid("Raft",-15,58,-96.61,-89.3,58.4,69.5)
	_solid("Raft",46,115,-96.66,-89.62,16,24)
	_solid("Raft",67,115,-96.67,-90.06,54.46,63.4)
	_solid("Web",77,85,-94.21,-90.07,19,59)
	# Tie the outfall and the two independent freight bridge piers
	# back to the plant and archive, below the visible overflow well.
	_solid("Foundation",2.5,9.12,-94.5,-86.5,84.6,125.94)
	_solid("Foundation",86.62,98.33,-95.6,-86.45,62.5,125.26)
	_solid("Foundation",53.68,90.23,-93.5,-88.23,97.3,101.91)
	_solid("Foundation",71.06,82.52,-95.6,-90.32,61.03,85.62)
	_solid("Foundation",6.33,12.68,-95.4,-89.65,19.41,59.74)
	_solid("Foundation",25.42,30.68,-96.08,-89.12,18.42,61.5)
	_solid("Foundation",35.27,49.92,-95.6,-89.8,3.8,21.5)
	_solid("Foundation",43.92,50.98,-95.46,-90,18.9,63.15)
	for rect: Rect2 in site.stems:
		_pier(rect,Plan.C.TOWER_BOTTOM-site.pose.origin.y,-91.5)
	for cap in site.crowns:
		_crown(cap[0],cap[1],cap[2])
	parts.commit(q.group,Vector3.ZERO,false)
	parts = Parts.new()
	q.section("StreetFront")
	_at("StreetFront")
	_street()
	_yard()
	parts.commit(q.group,Vector3.ZERO,false)
	_contacts()
	_flush()

func _face(dir: Vector2i,edge: float,a: float,b: float,lo: float,hi: float,d: float,bays: Array,near := true) -> void:
	var pitch := (b-a)/bays.size()
	var salt := roundi(edge*31+a*41+lo*7)+dir.x*345+dir.y*71
	for j in bays.size():
		var roll := Plan.P.r(key.x,key.y,tier,salt+j)
		var tone := Color("80888a").lerp(Color("acaca5"),roll)
		var wall := F.Wall.new(parts,dir,edge,near,tone)
		F._panel(wall,a+(j+0.5)*pitch,(lo+hi)*0.5,pitch-0.18,hi-lo-0.17,d,bays[j],roll,true)

func _pier(rect: Rect2,lo: float,hi: float) -> void:
	var a := rect.position
	var b := rect.end
	_solid("Pier",a.x,b.x,lo,hi,a.y,b.y)
	for dir in [N,E,S,W]:
		var north: bool = dir.x==0
		var edge := (a.y if dir==N else b.y) if north else (a.x if dir==W else b.x)
		var u := a.x if north else a.y
		var v := b.x if north else b.y
		_face(dir,edge,u,v,lo+8,hi,1.56,[2,5] if v-u>20 else [2],false)
		var wall := F.Wall.new(parts,dir,edge,false,Color("71787a"))
		for i in range(1,9):
			var y := lerpf(lo,hi,i/9.0)
			wall.box((u+v)*0.5,y,0.85,v-u+0.44,2.9,1.93,wall.tone)
			wall.box((u+v)*0.5,y-2,0.87,v-u,1,1.82,F.BLACK,F.DARK)

func _crown(rect: Rect2,lo: float,hi: float) -> void:
	# A split collector, recessed plant floor and stepped top. Keep the
	# long axes uninterrupted on two sides of each vertical shaft.
	var a := rect.position
	var b := rect.end
	var split := lerpf(lo,hi,0.44)
	_solid("Stack",a.x,b.x,lo,hi,a.y,b.y)
	_solid("Penthouse",a.x+1.31,b.x-2,hi,hi+3.1,a.y+2.35,b.y-0.8,"reveal")
	for dir in [N,E,S,W]:
		var north: bool = dir.x==0
		var edge := (a.y if dir==N else b.y) if north else (a.x if dir==W else b.x)
		var u := a.x if north else a.y
		var v := b.x if north else b.y
		var r := Plan.P.r(key.x,key.y,tier,14420+int(a.x)*7+dir.x+dir.y*2)
		if north:
			var bays := [0,5] if r<0.44 else [2,4]
			_face(dir,edge,u,v,lo,split,2.47,bays,false)
			_face(dir,edge,u,v,split,split+9,3.54,[1],false)
			_face(dir,edge,u,v,split+9,hi,1.98,[5,3] if r<0.57 else [4,2],false)
		else:
			_face(dir,edge,u,v,lo,hi,2.25,[2,3,5] if v-u>24 else [3 if r<0.4 else 2],false)

func _street() -> void:
	_face(N,-0.4,-16.32,11.98,0,23.94,2.36,[0,2,0])
	_face(N,0.07,-16.29,9.96,-89.6,-0.56,2.61,[5,3,4])
	_face(W,-17.1,0,23.6,0,23.94,2.9,[2,0])
	_face(W,-16.3,0.12,23.43,-89.7,-0.68,2.86,[3,2])
	_face(N,0.11,14.06,29.24,5.01,16.51,2.08,[1])
	_face(N,-0.4,14.06,28.92,0.12,4.52,1.59,[5,5])
	_face(N,0.16,14.03,28.89,-89.9,-0.54,2.55,[4,2])
	_face(N,2.99,43.39,59.45,-88.9,-7.12,3.5,[3,5])
	_face(N,0.92,75.81,89.76,-90.9,-7.14,2.64,[4])
	_face(N,1.16,95.07,115.43,-90.68,-7.19,2.56,[3,2])
	_face(N,14.18,98,115.4,12.41,22.91,2.87,[1])
	_face(E,115.44,14.18,25.61,0.22,22.9,2.65,[2])
	_face(E,115.5,1.4,25.63,-89.48,-1.89,2.86,[4,3])
	_face(E,117.82,44.41,74.77,-93.89,16.48,3.48,[5,3,4])
	_face(S,88,95.42,117.68,-93.87,16.52,3.22,[3,2])
	_face(W,-17.7,53.08,93.87,-44.3,-6.02,3.14,[0,4,0])
	_face(W,-17,53.08,93.87,-4.83,16.49,2.8,[1,5])
	_face(W,-16.98,53.08,93.87,-93.94,-45.16,3.55,[3,2,5])
	_face(S,94.72,-16.98,21.92,-44.28,-6.07,3.68,[4,0,2])
	_face(S,94.08,-16.98,21.92,-4.83,16.49,2.6,[1,5])
	_face(S,93.94,-16.95,21.96,-93.89,-45.13,3.19,[2,3,4])

func _yard() -> void:
	# Both openings are real cut-throughs. Clearance is measured from the
	# lip, never from a backing panel the player cannot see.
	_face(N,12.06,29.35,52.4,2.76,20.18,2.48,[2,1,4])
	_face(E,52.43,12.17,45.21,2.57,20.21,2.52,[1,0,4])
	_face(E,52.43,12.17,19.86,-5.27,2.45,0.98,[4])
	_face(E,52.43,30.54,45.21,-10.31,2.52,1.54,[2,4])
	_face(E,59.57,3.06,37.88,-89.51,-12.1,0.92,[2,5,4])
	_face(N,45.34,52.53,59.79,-20.47,16.52,2.4,[3])
	_face(E,59.98,45.4,58.79,-20.73,16.57,1.54,[4])
	_face(W,74.48,45.23,58.67,-10.39,16.47,2.62,[2])
	_face(N,45.18,74.56,87.49,-5.82,16.54,2.16,[4])
	_face(N,44.13,96.2,115.33,-93.9,16.51,2.94,[3,0])
	_face(W,64.09,12.78,44.91,-89.55,-12.23,0.98,[5,2,4])
	# Steel lintel and deeply set jambs visible from the transformer roof.
	for z in [19.86,30.49]:
		_solid("Jamb",52.4,53.25,-5.3,2.56,z-0.22,z+0.22,"ashlar")
	_solid("SillHead",52.41,53.97,1.77,2.54,19.38,30.94,"ashlar")
	slab("cold",Vector3(53.66,1.74,24.95),Vector3(0.23,0.08,5.77))
	q.lamp(Vector3(52.86,0.88,24.93),Color("bed9e6"),1,9.6)
	q.sign_at("6-Б",Vector3(53.99,2.15,25.14),PI*0.5,0.008)

func _contacts() -> void:
	# Reuse the city's physical dimensions. Mirror each shape in a
	# right-handed body so the physics server never receives a negative scale.
	var flip := Basis.FLIP_X if q.mirrored else Basis.IDENTITY
	var shapes := []
	for spec in parts.solid_specs():
		var xf: Transform3D = spec[0]
		var size := xf.basis.get_scale()
		var local := Transform3D(flip*xf.basis.orthonormalized()*flip,flip*xf.origin)
		shapes.append([size,local,spec[1]])
	if shapes.is_empty(): return
	var body := Build.solids_body(shapes,Vector3.ZERO)
	body.basis = flip
	q.group.add_child(body)
