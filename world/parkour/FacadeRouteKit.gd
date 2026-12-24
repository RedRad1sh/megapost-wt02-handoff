extends RefCounted
## Линия обслуживания фасада. Локальные оси: X — ход курьера, Y — вверх, Z — от здания.
## Визуал идёт в существующие MultiMesh Walk; его твёрдые опоры — в те же solids, что и пол галереи.
const Parts := preload("res://world/city/CityParts.gd")
const Front := preload("res://world/city/ProcessFront.gd")
const GRAB := Color("#ffc447")
const RUN := Color("#18c7b4")
const PIPE := Color("#5589ff")
const CHALK := Color("#efedcf")
const INK_BACK := Color("#20292b")
const GIRDER := Color("#3d4745")
const STEEL := Color("#68716f")
const TREAD := Color("#77796d")
const RECESS := Color("#343c3c")
const PIPE_RADIUS := 0.135
const CASE := Color("#777e7e")

var parts: Parts
var solids: Array
var base: Vector3
var along: Vector3
var normal: Vector3
var back := 0.55
var training := false

static func emit(batch: Parts, shapes: Array, site: Dictionary, tutorial:=false) -> Dictionary:
	var kit = new()
	kit.parts = batch
	kit.training = tutorial
	kit.solids = shapes
	kit.base = site.base
	kit.along = site.tangent
	kit.normal = site.normal
	kit.back = maxf(0.55, float(site.get("anchor_depth", 0.55)))
	return kit._build(int(site.variant))

func _p(x: float, y: float, z: float) -> Vector3:
	return base + along * x + Vector3.UP * y + normal * z

func _box(c: Vector3, size: Vector3, tint: Color, kind: float, solid := false) -> void:
	var world := _p(c.x,c.y,c.z)
	var ext := along.abs() * size.x + Vector3.UP * size.y + normal.abs() * size.z
	parts.box(world,ext,tint,kind)
	if solid: solids.append([ext,Transform3D(Basis.IDENTITY,world)])

func _ink(x: float, y: float, z: float, sx: float, sy: float, sz: float, color: Color) -> void:
	_box(Vector3(x,y,z),Vector3(sx,sy,sz),color,Parts.ROUTE_PAINT)

func _beam(a: Vector3, b: Vector3, width: float, thick: float, color: Color, kind: float, solid := false) -> void:
	var p := _p(a.x,a.y,a.z); var q := _p(b.x,b.y,b.z)
	parts.beam(p,q,width,thick,color,kind)
	if solid:
		var delta := q-p
		var basis := Basis.looking_at(delta.normalized(), Vector3.RIGHT if absf(delta.normalized().y)>0.99 else Vector3.UP, true)
		solids.append([Vector3(width,thick,delta.length()),Transform3D(basis,(p+q)*0.5)])

func _round(x: float, z: float, y0: float, y1: float, radius: float, color: Color, kind: float, solid := false) -> void:
	var p := _p(x,y0,z); var q := _p(x,y1,z)
	# CityParts.tube skips cables shorter than 10 cm. A 7 cm enamel collar is
	# intentional: emit a vertical cylinder in the same tube batch, not a new node.
	var size := Vector3(2.0*radius,y1-y0,2.0*radius)
	parts.tubes.append([Transform3D(Basis.from_scale(size),(p+q)*0.5),color,Color(kind,0,0,0),solid])
	if solid: solids.append([size, Transform3D(Basis.IDENTITY,(p+q)*0.5),true])

func _front_arrow(x: float, y: float, z: float, width: float, rise: float, color: Color) -> void:
	# Обе половины шеврона остаются на поверхности панели (не в зазоре для ладони).
	var a := _p(x-width,y-rise,z); var b := _p(x,y,z); var c := _p(x-width,y+rise,z)
	_stripe(a,b,0.145,color); _stripe(b,c,0.145,color)

func _stripe(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var delta := b-a
	var axis := delta.normalized()
	var bh := Basis(axis,normal.cross(axis).normalized(),normal)
	parts.beam_xf(Transform3D(bh,(a+b)*0.5),Vector3(delta.length(),width,0.045),color,Parts.ROUTE_PAINT)

func _shelf(x0: float, x1: float, z0: float, z1: float, height: float, paint_back := false, paint_end := false) -> void:
	# 0.82 м фартука: грудной луч цепляет переднюю грань, а луч сверху попадает на настоящий настил.
	var x := (x0+x1)*0.5; var z := (z0+z1)*0.5; var w := x1-x0
	_box(Vector3(x,height-0.41,z),Vector3(w,0.82,z1-z0),TREAD if training else CASE,Parts.DECK if training else Parts.CONCRETE,true)
	if training:
		var front := z0-0.018 if paint_back else z1+0.018
		var rim := z0-0.012 if paint_back else z1+0.012
		_ink(x,height-0.22,rim,w-0.035,0.44,0.018,INK_BACK)
		_ink(x,height-0.155,front,w-0.10,0.27,0.045,GRAB)
		_ink(x,height+0.013,front+(0.12 if paint_back else -0.12),w-0.10,0.026,0.22,GRAB)
		# Тёмная подложка и две белые засечки: хват читается даже без различения цвета.
		for edge in [x0+0.32,x1-0.32]:
			_ink(edge,height-0.15,front+(-0.027 if paint_back else 0.027),0.085,0.24,0.024,CHALK)
		if paint_end:
			_ink(x0-0.018,height-0.155,z,0.045,0.27,z1-z0-0.06,GRAB)
			_ink(x0+0.10,height+0.013,z,0.21,0.026,z1-z0-0.06,GRAB)
	# Анкерные консоли входят в стену. Боковая полка оставляет перед стеной место для волрана.
	for ax in [x0+0.58,x1-0.58]:
		var front_bolt := z1-0.32
		_box(Vector3(ax,height-0.66,(front_bolt-back)*0.5),Vector3(0.26,0.29,front_bolt+back),GIRDER,Parts.METAL,true)
		_beam(Vector3(ax,height-1.78,-back+0.10),Vector3(ax,height-0.74,front_bolt),0.23,0.23,STEEL,Parts.METAL,true)
	if not training and not paint_back:
		# The wall-side slabs cap the intake and a suspended valve housing.
		# Keep the central landing open for the lower gallery.
		var bottom:=-0.06 if height<3 else height-3.45
		var h:=height-0.85-bottom
		var d:=z1-0.58
		_box(Vector3(x,bottom+h*0.5,d*0.5),Vector3(w-1.66,h,d),RECESS,Parts.DARK,true)
		for i in 7:
			_box(Vector3(x,bottom+h*(i+0.5)/7,d+0.07),Vector3(w-1.8,h*0.057,0.14),GIRDER,Parts.METAL)

# The clear span under the air return belongs to the gallery. The fan
# housing and the pressure main share one continuous load-bearing wall.
func _intake(first:float,centre:float,bay:float,upper:float) -> void:
	var shell:=Front.new(parts,base,along.abs(),normal,CASE,true)
	shell.bodies=solids
	shell.structural=true
	var side:=along.dot(along.abs())
	var d:=back-0.072
	_box(Vector3(0,3.42,-d*0.5),Vector3(23.62,7.0,d),CASE,Parts.CONCRETE,true)
	shell.block(0,8.31,-0.31,23.62,1.39,d-0.31,CASE,Parts.CONCRETE,-1)
	shell.grille(0,8.31,-0.19,23.62,1.39,true)
	shell.block(0,8.86,0.19,23.62,0.55,d+0.19,CASE,Parts.CONCRETE,-1)
	# Pressure wall and battered haunch at the blind end.
	shell.block(-side*11.17,6.92,0.82,1.28,6.92-first,0.82,CASE,Parts.CONCRETE,-1)
	shell.rake(-side*11.21,first-0.1,6.95,1.49,0.46,1.15,0.54,CASE)
	for u:float in [-11.0,-3.08]:
		shell.block(u*side,first-0.82,1.55,0.71,first-0.78,1.55,CASE,Parts.CONCRETE,-1)
	# Leave an open space behind the projecting return. Its steel casing
	# has a deep undercut and one concrete foot on the discharge side.
	var w:=6.95-bay
	var x:float=side*(bay+w*0.5)
	shell.block(x,centre-0.82,4.03,w-0.25,0.63,1.62,GIRDER,Parts.METAL,-1)
	shell.grille(x,centre-0.87,4.15,w-0.36,0.50,false)
	shell.block(6.49*side,centre-1.45,3.85,0.61,centre-1.39,1.32,CASE,Parts.CONCRETE,-1)
	shell.block(11.15*side,upper-0.82,2.88,0.73,upper-0.74,2.88,CASE,Parts.CONCRETE,-1)
	shell.rake(11.12*side,0.28,upper-0.85,3.1,2.46,0.64,0.57,CASE)
	shell.block(9.11*side,upper-3.45,2.98,3.35,0.38,2.98,CASE,Parts.CONCRETE,-1)

func _build(variant: int) -> Dictionary:
	var v := posmod(variant,3)
	var first_y := 2.70 + 0.08*v
	var catch_y := first_y + 1.18 + 0.06*v
	var exit_y := catch_y + 2.42 + 0.04*v
	var catch_x := 0.70 + 0.25*v
	var catch_z := 1.82 + 0.10*v
	var px := 10.05 - 0.28*v
	var pz := 3.92
	# Три разных решения: перелезть входную полку, бежать ВДОЛЬ гладкой панели,
	# оттолкнуться на вынесенную консоль; с неё — второй хват и быстрый спуск.
	_shelf(-11.4,-2.65,0.02,1.90,first_y,false,true)
	if training:
		_ink(-8.60, first_y-0.68, 1.929, 5.40, 0.65, 0.040, INK_BACK)
	_shelf(catch_x,6.95,catch_z,4.35,catch_y,true,true)
	_shelf(7.15,11.55,0.04,3.43,exit_y,false,true)
	if not training:
		_intake(first_y,catch_y,catch_x,exit_y)
	else:
		var top := 8.42
		var depth := maxf(0.62,back)
		_box(Vector3(-0.95,(top+1.34)*0.5,-depth*0.5),Vector3(11.5,top-1.34,depth),RECESS,Parts.PANEL,true)
		# Защитная планка ровная и не добавляет рёбер коллизии на побеге ладони.
		_ink(-0.98,first_y+1.42,0.022,10.94,0.23,0.043,RUN)
		for x: float in [-5.70,-3.42,-1.14,1.14,3.42]:
			_front_arrow(x,first_y+2.10,0.03,0.66,0.33,RUN)
	var bottom := 0.055; var tip := exit_y+2.04
	_round(px,pz,bottom,tip,PIPE_RADIUS,PIPE if training else GIRDER,Parts.ROUTE_PAINT if training else Parts.METAL,true)
	for y in [0.42,exit_y*0.47,exit_y+0.56]:
		_round(px,pz,y,y+0.12,0.171,CHALK if training else STEEL,Parts.ROUTE_PAINT if training else Parts.METAL)
		_round(px,pz,y+0.21,y+0.28,0.172,CHALK if training else STEEL,Parts.ROUTE_PAINT if training else Parts.METAL)
	if training:
		# Два шеврона на одной табличке: путь работает в обе стороны.
		var sign_x := px+0.56; var sign_y := exit_y+0.56; var sign_z := pz-0.20
		_box(Vector3(px+0.27,sign_y,sign_z-0.08),Vector3(0.74,0.14,0.18),GIRDER,Parts.METAL,true)
		_ink(sign_x,sign_y,sign_z,0.79,0.88,0.066,PIPE)
		var tip_mark := _p(sign_x,sign_y-0.23,sign_z+0.048)
		_stripe(_p(sign_x-0.23,sign_y+0.015,sign_z+0.048),tip_mark,0.10,CHALK)
		_stripe(tip_mark,_p(sign_x+0.23,sign_y+0.015,sign_z+0.048),0.10,CHALK)
		var up_mark := _p(sign_x,sign_y+0.26,sign_z+0.048)
		_stripe(_p(sign_x-.23,sign_y+.06,sign_z+.048),up_mark,.10,CHALK)
		_stripe(up_mark,_p(sign_x+.23,sign_y+.06,sign_z+.048),.10,CHALK)
	# Узкий борт ВДОЛЬ трубы, не поперёк линии спуска: с верхней полки на неё можно
	# выйти сбоку без прыжка вслепую и без протаскивания капсулы сквозь цилиндр.
	_box(Vector3(px-1.24,exit_y-0.18,3.9425),Vector3(1.34,0.36,1.025),TREAD,Parts.DECK,true)
	if training:
		_ink(px-0.69,exit_y+0.013,4.16,0.21,0.026,0.49,PIPE)
		_ink(px-1.27,exit_y+0.013,3.87,0.56,0.026,0.11,PIPE)
	# Крепления со стороны здания; наружная линия рук и траектория ног свободны.
	for y in [0.51,exit_y-0.26]:
		_box(Vector3(px, y,(pz-back)*0.5), Vector3(0.15,0.14,pz+back),GIRDER,Parts.METAL,true)
	_box(Vector3(px,bottom+0.08,pz),Vector3(0.39,0.16,0.39),STEEL,Parts.METAL,true)
	if training:
		# Короткая пунктирная дорожка ДО первого зацепа, а не на каждой стене города.
		for i in 3:
			_ink(-8.60,0.019,2.35+0.78*i,0.85-0.15*i,0.028,0.16,GRAB)

	return {"entry": _p(-8.60,0.05,3.5), "grab": _p(-8.6,first_y,1.90),
		"launch":_p(-3.15,first_y,0.58),"catch":_p(catch_x+2.0,catch_y,catch_z+0.50),
		"upper":_p(px,exit_y,3.0),"pipe_bottom":_p(px,bottom,pz),"pipe_top":_p(px,tip,pz),
		"pipe_facing":normal,"pipe_landing":_p(px-1.24,exit_y,3.94),
		"normal":normal,"tangent":along,"base":base,"variant":v}
