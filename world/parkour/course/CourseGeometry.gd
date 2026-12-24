extends RefCounted
## Sector 884. All distances are in local metres above the gallery; collisions and paint
## are emitted together. There is no continuous safety floor under the course.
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
const GOLD := Color("#efbb60")
const MINT := Color("#45bfa7")
const WARNING := Color("#b26d54")
const TEXT := Color("#e7e0c9")
const SECTORS := ["Сортировочная линия", "Обход фасада", "Спуск по стояку", "Разорванные зацепы", "Спуск по кромкам", "Деформационные швы"]
const GATES: Array[AABB] = [
	AABB(Vector3(-10.15, -0.15, 6.15), Vector3(3.10, 0.48, 1.5)),
	AABB(Vector3(7.42, 6.21, 0.35), Vector3(3.74, 0.42, 3.38)),
	AABB(Vector3(10.9, -0.15, 3.68), Vector3(3.1, 0.48, 2.64)),
	AABB(Vector3(27.95, 3.48, 2.02), Vector3(3.04, 0.40, 1.13)),
	AABB(Vector3(27.55, -0.15, 3.34), Vector3(5.85, 0.48, 3.26)),
	# Include the full reception deck up to its stop wall: a fast roll can
	# finish beyond the first painted stripe before returning to GROUND.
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
	# Mark the approach over the existing dock without adding a bridge or smoothing the jump.
	for z: float in [2.4,2.8,3.2,3.62,4.02]: _line(9.01,6.30,z,.095,.22,MINT)
	for x: float in [10.63,11.28,11.95,12.58,13.46,14.32,15.10,15.92,16.76,17.58]:
		_line(x,0.0,5.03,.32,.085,MINT)
	_line(17.80,0.0,4.48,.095,.35,MINT)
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

func _paint(at: Vector3, size: Vector3, tint: Color) -> void:
	_box(at,size,tint,Parts.ROUTE_PAINT,false)

func _landing(x0: float, x1: float, z0: float, z1: float, y: float, thickness := 0.68) -> void:
	_box(Vector3((x0+x1)*.5,y-thickness*.5,(z0+z1)*.5),Vector3(x1-x0,thickness,z1-z0),DECK,Parts.DECK)

func _line(x: float, y: float, z: float, dx: float, dz: float, tint := GOLD) -> void:
	_paint(Vector3(x,y+.012,z),Vector3(dx,.024,dz),tint)

func _sign(text: String, at: Vector3, outward: Vector3, tint := TEXT, size := 28) -> void:
	var l := Label3D.new()
	l.text=text; l.font_size=size; l.pixel_size=.006; l.outline_size=8; l.modulate=tint
	l.double_sided=false; l.no_depth_test=false; l.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.visibility_range_end=38.0
	l.transform=Transform3D(Basis.looking_at(outward,Vector3.UP,true),O+at)
	parent.add_child(l)

func _sorting() -> void:
	_landing(-10.68,-6.52,21.90,38.6,0.0)
	_landing(-10.68,-6.52,5.80,18.55,0.0)
	# Closed narrow channel; at the split there is nothing to land on below.
	for x: float in [-10.77,-6.43]:
		for zone: Vector2 in [Vector2(21.90,38.6),Vector2(6.10,18.55)]:
			_box(Vector3(x,.55,(zone.x+zone.y)*.5),Vector3(.22,1.1,zone.y-zone.x),STEEL,Parts.METAL,true,Guard.NO_GRIP)
	for z: float in [34.0,31.0,28.0,23.15,17.8,14.0,8.6]:
		_line(-8.60,0,z,.09,.58,MINT)
	_box(Vector3(-8.60,.51,26.6),Vector3(4.12,1.02,.36),STEEL,Parts.METAL)
	_paint(Vector3(-8.60,.91,26.795),Vector3(3.91,.13,.022),GOLD)
	_box(Vector3(-8.60,.38,15.35),Vector3(4.12,.76,.40),STEEL,Parts.METAL)
	_paint(Vector3(-8.60,.67,15.568),Vector3(3.91,.12,.024),GOLD)
	for z: float in [22.03,18.41]: _line(-8.60,0,z,3.95,.23,WARNING)
	_box(Vector3(-8.60,1.64,10.7),Vector3(4.26,.55,2.00),STEEL,Parts.METAL,true,Guard.NO_GRIP)
	_paint(Vector3(-8.6,1.51,11.716),Vector3(4.05,.19,.024),WARNING)
	_sign("884  /  ПОЛОСА ПРЕПЯТСТВИЙ\n01  СОРТИРОВОЧНАЯ ЛИНИЯ",Vector3(-8.60,3.0,30.12),Vector3.BACK,GOLD,34)
	_sign("ПОДКАТ",Vector3(-8.60,1.70,11.736),Vector3.BACK,TEXT,22)
	_sign("02  ОБХОД ФАСАДА",Vector3(-8.60,2.13,1.965),Vector3.BACK,TEXT,23)

func _hold(x: float, y: float, width: float, standable := false) -> void:
	var z := 3.25
	var h := .30 if standable else .265
	var depth := 1.42 if standable else 1.15
	_box(Vector3(x,y-h*.5,z-depth*.5),Vector3(width,h,depth),STEEL,Parts.METAL,true,2 if standable else 1)
	_box(Vector3(x,y-.66,z-.64),Vector3(width-.26,.81,.95),STEEL,Parts.METAL,true,Guard.NO_GRIP)
	_paint(Vector3(x,y-.084,z+.016),Vector3(width-.055,.14,.025),GOLD)
	_line(x,y,z-.095,width-.12,.16,GOLD)
	for edge: float in [x-width*.5+.22,x+width*.5-.22]:
		_paint(Vector3(edge,y-.09,z+.032),Vector3(.052,.12,.018),TEXT)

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
	_sign("04  РАЗОРВАННЫЕ ЗАЦЕПЫ",Vector3(17.80,4.14,1.985),Vector3.BACK,GOLD,25)
	_sign("05  СПУСК ПО КРОМКАМ",Vector3(29.4,4.75,1.985),Vector3.BACK,GOLD,25)
	_line(17.8,0.0,4.91,.68,.075,GOLD)
	_line(29.4,0.0,4.91,1.60,.10,MINT)

func _expansion_joints() -> void:
	_landing(39.04,44.37,4.17,6.65,0.0)
	_landing(47.96,51.80,3.46,5.83,-.34)
	_landing(51.80,61.80,2.95,7.30,-3.48)
	for pair: Vector3 in [Vector3(35.77,0,5.0),Vector3(39.16,0,5.41),Vector3(44.24,0,5.41),Vector3(48.09,-.34,4.65),Vector3(51.65,-.34,4.65)]:
		_line(pair.x,pair.y,pair.z,.19,1.95,WARNING)
	for x: float in [54.0,55.35,57.6,60.0]: _line(x,-3.48,5.0,.14,2.76,MINT)
	_box(Vector3(61.94,-2.12,5.12),Vector3(.28,3.05,4.44),STEEL,Parts.METAL,true,Guard.NO_GRIP)
	_sign("06   ШВЫ  /  РАЗБЕГ",Vector3(37.10,1.54,7.14),Vector3.LEFT,GOLD,22)
	_sign("884  /  ФИНИШ",Vector3(61.77,-1.35,5.12),Vector3.LEFT,MINT,37)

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
