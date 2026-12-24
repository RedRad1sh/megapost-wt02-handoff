extends RefCounted
## Sector 884 uses physical obstacles. Checkpoint volumes are never drawn.
const Parts := preload("res://world/city/CityParts.gd")
const Build := preload("res://world/city/CityBuild.gd")
const Facade := preload("res://world/parkour/FacadeRouteKit.gd")
const Pipe := preload("res://world/parkour/DownpipeGrip.gd")
const Guard := preload("res://player/parkour/LedgeGeometry.gd")
const O := Vector3(0, 494, 0)
const START := Vector3(-8.60, 0.045, 35.0)
const DECK := Color("#69716d")
const CONCRETE := Color("#808585")
const STEEL := Color("#3d4547")
const SECTORS := ["Сортировочная линия", "Обход фасада", "Спуск по стояку", "Разорванные зацепы", "Спуск по кромкам", "Деформационные швы"]
const GATES: Array[AABB] = [
	AABB(Vector3(-10.15, -0.15, 6.15), Vector3(3.10, 0.48, 1.5)),
	AABB(Vector3(7.42, 6.21, 0.35), Vector3(3.74, 0.42, 3.38)),
	AABB(Vector3(10.9, -0.15, 3.68), Vector3(3.1, 0.48, 2.64)),
	AABB(Vector3(27.95, 3.48, 2.02), Vector3(3.04, 0.40, 1.13)),
	AABB(Vector3(27.55, -0.15, 3.34), Vector3(5.85, 0.48, 3.26)),
	# Include the full reception deck up to its stop wall: a fast roll can
	# finish well past the edge before returning to GROUND.
	AABB(Vector3(55.1, -3.62, 2.95), Vector3(6.70, 0.48, 4.35)),
]
# Reset is on a supported approach, never in the air or inside a barrier.
const SPAWNS: Array[Vector3] = [START, Vector3(-8.60,.05,4.58), Vector3(8.62,6.35,2.62),
	Vector3(12.5,.05,4.88),Vector3(29.25,3.62,2.68),Vector3(30.05,.05,5.29)]
const DIRECTIONS: Array[Vector3] = [Vector3.FORWARD,Vector3.FORWARD,Vector3.BACK,Vector3.RIGHT,Vector3.FORWARD,Vector3.RIGHT]

var batch := Parts.new()
var solids: Array = []
var parent: Node3D
var facade: Dictionary

func build(host: Node3D) -> void:
	parent = host
	_sorting()
	_landing(-12.2,-6.30,1.64,5.80,0.0)
	_landing(8.52,14.0,2.96,6.66,0.0)
	facade = Facade.emit(batch,solids,{"base": O,"tangent": Vector3.RIGHT,"normal": Vector3.BACK,
		"id":Vector3i.ZERO,"variant":0,"anchor_depth":0.88},true)
	var pipe := Pipe.new()
	pipe.name = "TrainingDownpipe"
	pipe.position = facade.pipe_bottom
	pipe.configure(Vector3.ZERO,facade.pipe_top-facade.pipe_bottom,Vector3.BACK,facade.pipe_landing-facade.pipe_bottom)
	parent.add_child(pipe)
	_transfer_wall()
	_expansion_joints()
	_architecture()
	batch.commit(host,Vector3.ZERO,false)
	var support := Build.solids_body(solids,Vector3.ZERO)
	support.name = "Sector884SolidStructure"
	host.add_child(support)

func _box(at: Vector3, size: Vector3, tint: Color, kind: float, solid := true, grip := 0) -> void:
	batch.box(O+at,size,tint,kind)
	if solid: solids.append([size,Transform3D(Basis.IDENTITY,O+at),false,grip])

func _landing(x0: float, x1: float, z0: float, z1: float, y: float, thickness := 0.68) -> void:
	_box(Vector3((x0+x1)*.5,y-thickness*.5,(z0+z1)*.5),Vector3(x1-x0,thickness,z1-z0),DECK,Parts.DECK)

func _sorting() -> void:
	_landing(-10.68,-6.52,21.90,38.6,0.0)
	_landing(-10.68,-6.52,5.80,18.55,0.0)
	# Closed narrow channel; at the split there is nothing to land on below.
	for x: float in [-10.77,-6.43]:
		for zone: Vector2 in [Vector2(21.90,38.6),Vector2(6.10,18.55)]:
			_box(Vector3(x,.55,(zone.x+zone.y)*.5),Vector3(.22,1.1,zone.y-zone.x),STEEL,Parts.METAL,true,Guard.NO_GRIP)
	_box(Vector3(-8.60,.51,26.6),Vector3(4.12,1.02,.36),STEEL,Parts.METAL)
	_box(Vector3(-8.60,.38,15.35),Vector3(4.12,.76,.40),STEEL,Parts.METAL)
	_box(Vector3(-8.60,1.64,10.7),Vector3(4.26,.55,2.00),STEEL,Parts.METAL,true,Guard.NO_GRIP)

func _hold(x: float, y: float, width: float, standable := false) -> void:
	var z := 3.25
	var h := .30 if standable else .265
	var depth := 1.42 if standable else 1.15
	_box(Vector3(x,y-h*.5,z-depth*.5),Vector3(width,h,depth),STEEL,Parts.METAL,true,2 if standable else 1)
	_box(Vector3(x,y-.66,z-.64),Vector3(width-.26,.81,.95),STEEL,Parts.METAL,true,Guard.NO_GRIP)

func _transfer_wall() -> void:
	_landing(14.0,19.60,3.62,6.66,0.0)
	# Full support under the usable width of the descent holds, including a
	# catch at the left end of the landing lip after the last lateral leap.
	_landing(27.46,35.90,3.34,6.66,0.0)
	_box(Vector3(24,5.0,.80),Vector3(19.8,13.0,2.20),CONCRETE,Parts.PANEL,true,Guard.NO_GRIP)
	for x: float in [15.6,19.6,23.6,27.6,31.6]:
		_box(Vector3(x,3.5,1.90),Vector3(.15,14.0,.12),STEEL,Parts.METAL,false)
	_hold(17.80,2.40,1.96)
	_hold(17.80,3.15,1.96)
	_hold(21.35,2.72,1.90)
	_hold(21.35,3.47,1.90)
	_hold(25.25,2.54,1.92)
	_hold(25.25,3.29,1.92)
	_hold(29.40,2.07,3.40)
	_hold(29.40,2.82,3.40)
	_hold(29.40,3.57,3.40,true)

func _expansion_joints() -> void:
	_landing(39.04,44.37,4.17,6.65,0.0)
	_landing(47.96,51.80,3.46,5.83,-.34)
	_landing(51.80,61.80,2.95,7.30,-3.48)
	_box(Vector3(61.94,-2.12,5.12),Vector3(.28,3.05,4.44),STEEL,Parts.METAL,true,Guard.NO_GRIP)

func _architecture() -> void:
	_box(Vector3(.8,7.2,-3.83),Vector3(32.4,28.0,5.92),CONCRETE,Parts.PANEL,true,Guard.NO_GRIP)
	for x: float in [-14.0,-7.0,0.0,7.0,14.0,31.6]:
		_box(Vector3(x,-9.0,-6.3),Vector3(.82,61,3.6),STEEL,Parts.METAL,true,Guard.NO_GRIP)
	for row: Vector3 in [Vector3(-20,34,-24),Vector3(15,39,-29),Vector3(45,26,-32),Vector3(69,31,-14),Vector3(88,21,-57)]:
		var width := 9.0+fposmod(row.y,7.0)
		_box(Vector3(row.x,row.y-38.0,row.z),Vector3(width,76,12.4),CONCRETE.darkened(.10),Parts.PANEL,true,Guard.NO_GRIP)
		_box(Vector3(row.x,row.y+.18,row.z),Vector3(width+1.45,.44,13.8),STEEL,Parts.METAL,true,Guard.NO_GRIP)
		for y: float in [-28.0,-14.0,1.0,14.0]:
			_box(Vector3(row.x,y,row.z+6.28),Vector3(width-.4,.17,.13),Color("#9a8666"),Parts.LAMP,false)
