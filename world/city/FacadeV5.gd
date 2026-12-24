extends RefCounted
## Стены, внешние залы и входы. Крупные тела и их проёмы одинаковы для обоих LOD.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")
const Front := preload("res://world/city/ProcessFront.gd")
const Ascent := preload("res://world/parkour/FacadeAscent.gd")
const Street := preload("res://world/city/StreetV6.gd")
const A := preload("res://world/city/FacadePlanV5.gd")
const Parts := preload("res://world/city/CityParts.gd")
const CON := Parts.CONCRETE
const PANEL := Parts.PANEL
const METAL := Parts.METAL
const DARK := Parts.DARK
const GLOW := Parts.LAMP
const STEEL := Color("#434b50")
const BLACK := Color("#20282c")
const IRON := Color("#323b3e")
const OXIDE := Color("#51595b")
const PALE := Color("#aaa799")
const AMBER := Color("#c0cece")
const WHITE := Color("#c8d9da")
# Независимый набор мотивов по роли. Первые три позиции определяют характер всей стороны.
# 0 жилые террасы, 1 сортировочные ленты, 2 хранилище, 3 пневматика, 4 жалюзи, 5 устой.
const PATTERNS := [
	[0,0,0,1,5,4], [1,1,1,4,3,5], [2,2,2,5,5,1],
	[3,3,3,5,4,2], [4,4,4,3,1,5], [5,5,5,2,2,3]
]

static func enabled(k: Vector2i) -> bool:
	return C.FACADE_V5 and not C.PINNED_LOTS.has(k) and not P.lot(k).has("giga")

static func plan(k: Vector2i) -> Dictionary:
	return A.plan(k)

class Wall:
	var parts: Parts
	var edge: Vector3
	var n: Vector3
	var a: Vector3
	var near: bool
	var tone: Color
	func _init(p: Parts, s: Vector2i, e: float, is_near: bool, tint: Color):
		parts = p
		n = Vector3(s.x,0,s.y)
		a = Vector3(0,0,1) if s.x != 0 else Vector3(1,0,0)
		edge = Vector3(e,0,0) if s.x != 0 else Vector3(0,0,e)
		near = is_near
		tone = tint

	func pt(u: float,y: float,d: float) -> Vector3:
		return edge+a*u+Vector3.UP*y+n*d

	func box(u: float,y: float,d: float,w: float,h: float,z: float,col: Color,kind:=CON,solid:=true,phase:=0.0,lit:=0.0) -> void:
		if minf(w,minf(h,z))<0.01:
			return
		var old := parts.collide
		parts.collide = solid and near
		parts.box(pt(u,y,d),a*w+Vector3.UP*h+n.abs()*z,col,kind,0.0,lit,phase)
		parts.collide = old

	## Графическая подрезка по местным осям (ширина, высота, глубина).
	## Стойки проходят сквозь обвязку, задние стенки утоплены между щеками.
	func skin(u: float,y: float,d: float,w: float,h: float,z: float,col: Color,kind: float,trim:Vector3,shift:=Vector3.ZERO) -> void:
		if minf(w,minf(h,z))<0.01: return
		box(u,y,d,w,h,z,col,kind)
		var size := a*maxf(0.01,w-trim.x)+Vector3.UP*maxf(0.01,h-trim.y)+n.abs()*maxf(0.01,z-trim.z)
		var visual := Transform3D(Basis.from_scale(size),pt(u+shift.x,y+shift.y,d+shift.z))
		(parts.boxes.back() as Array).append(visual)

	func pipe(a0: Vector3,b: Vector3,r: float,col:=STEEL,solid:=true) -> void:
		var old := parts.collide
		parts.collide = solid and near
		parts.tube(a0,b,r,col)
		parts.collide = old

	func bar(p: Vector3,q: Vector3,w: float,h: float,col:=IRON,solid:=false) -> void:
		var old := parts.collide
		parts.collide = solid and near
		parts.beam(p,q,w,h,col,METAL)
		parts.collide = old

## Вертикальные оси выбираются один раз для всей грани. Вырез под связь затрагивает
## только пересекающиеся с ней пролёты. Лифт резервирует реальный, а не зеркальный ход.
static func face(parts: Parts,k: Vector2i,vi: int,v: Dictionary,s: Vector2i,near: bool,l: Dictionary) -> void:
	var lo := maxf(v.lo,-520.0)
	var hi := float(v.hi)
	if hi-lo < 12.0:
		return
	var e := P._edge(v.rect,s)
	var free := P.free_on_side(k,s,(lo+hi)*0.5)
	if free < 18.0:
		return
	var m := plan(k)
	var role := int(m.role)
	var id := P.SIDES.find(s)
	var ab := A.span(v.rect,s)
	var width := ab.y-ab.x-3.6
	var rng := A.draw(k,id,7600)
	var col: Color = (l.tint as Color).darkened(rng*0.08)
	var wall := Wall.new(parts,s,e,near,col)
	var div := [20.0,35.0,36.0,24.0,28.0,47.0][role] as float
	var n := clampi(roundi(width/div),2,6)
	var mid := (ab.x+ab.y)*0.5
	var cursor := ab.x+1.8
	var depth_limit := minf(10.0,free*0.42-4.0)
	if hi>=float(l.top)-0.01:
		wall.box(mid,hi-1.85,1.06,width,3.5,2.08,col.darkened(0.24),CON,false)
	for j in n:
		var salt := id*32+j
		var end := ab.y-1.8 if j==n-1 else ab.x+1.8+width*(j+1.0+(A.draw(k,salt,7601)-0.5)*0.44)/n
		var w := end-cursor-0.72
		var u := (cursor+end)*0.5
		cursor = end
		if w<4.2:
			continue
		var code := int(PATTERNS[role][P.h5(k.x,k.y,salt,7602)%6])
		if j==P.h5(k.x,k.y,id,7603)%n:
			code = role
		var depth := minf(depth_limit,lerpf(3.2,9.8,A.draw(k,salt,7604)))
		var bands: Array[Vector2] = []
		for q:Dictionary in Ascent.routes(k):
			var mask:=Ascent.reserved(q)
			if q.side==s and mask.x<u+w*0.5 and mask.y>u-w*0.5:
				bands.append(Vector2(q.base.y-1.0,q.base.y+q.h+3.0))
		for b: Rect2 in m.block[s]:
			if b.position.x < u+w*0.5+0.3 and b.end.x > u-w*0.5-0.3:
				bands.append(Vector2(b.position.y,b.end.y))
		for pair in P.subtract_bands(Vector2(lo+0.65,hi-0.7),bands):
			var height := pair.y-pair.x
			if height<7.5:
				continue
			var center := (pair.x+pair.y)*0.5
			var fine := near and pair.y>C.V5_FINE_LO and pair.x<C.V5_FINE_HI
			var rnd := A.draw(k,salt+vi*64+roundi(pair.x)*131,7605)
			var motif := code
			if rnd<0.22:
				motif = int(PATTERNS[role][3+P.h5(k.x,k.y,salt+roundi(pair.y),7606)%3])
			# Длинные пролёты не разворачиваются в тысячи окон вдали по Y.
			_panel(wall,u,center,w,height,depth,motif,rnd,fine)

static func _panel(t: Wall,u: float,y: float,w: float,h: float,d: float,kind: int,r: float,fine: bool) -> void:
	var c := t.tone
	var base := y-h*0.5
	var top := y+h*0.5
	var edge := u-w*0.5
	var dark := c.darkened(0.27)
	var lip := minf(d*0.7,3.0)
	if w<7.0:
		kind = 5
	if w>=12.0 and h>=10.0 and d>=3.1 and ((kind in [1,4] and r<0.66) or (kind==3 and r<0.27)):
		var plant:=Front.new(t.parts,t.pt(u,base,0.0),t.a,t.n,c,fine)
		plant.physics=t.near
		plant.hall(w,h,d,r,kind==1)
		return
	match kind:
		0: # Утопленные галереи квартир с глухими простенками и частичными экранами.
			t.skin(u,y,0.24,w,h,0.6,BLACK,DARK,Vector3(.38,.36,0))
			t.skin(edge+1.0,y,d*0.5,2.0,h,d,dark,CON,Vector3(0,.18,-.32))
			var rows := clampi(roundi(h/8.2),1,12)
			var step := h/rows
			if not fine:
				t.skin(u,base+0.8,d*0.5,w,1.6,d,c,CON,Vector3(.36,0,0))
				return
			for i in rows:
				var at := base+i*step
				t.skin(u,at+0.53,d*0.5,w,1.06,d,c,CON,Vector3(.36,0,0))
				t.box(u,at+1.33,d-0.42,w-0.45,0.55,0.58,dark)
				var off := 0.25 if (i+int(r*11))%3==1 else -0.18
				t.skin(u+off*w,at+step*0.5,lip*0.5,w*0.32,step-0.6,lip,c.darkened(0.1),PANEL,Vector3(0,0,.25),Vector3(0,0,.125))
				if (i+int(r*19))%4==0:
					t.box(u-off*w,at+3.5,0.66,w*0.22,0.63,0.2,AMBER,GLOW,false)
				if i%3==0:
					t.box(u,at+1.91,d-0.38,w-0.55,0.09,0.09,STEEL,METAL,false)
		1: # Выдача: широкая горизонталь, один смещённый проём, подвесные нижние направляющие.
			var band := clampf(h*0.23,3.0,9.2)
			var cap := clampf(h*0.14,1.9,6.0)
			var solid := h-band-cap
			if solid>0.5:
				t.skin(u,top-solid*0.5,d*0.38,w,solid,d*0.8,c,CON,Vector3(.44,0,0))
			t.box(u,base+cap*0.5,d*0.5,w,cap,d,dark)
			t.box(u,base+cap+band*0.5,0.26,w,band,0.6,BLACK,DARK)
			if not fine: return
			var num := clampi(floori(w/6.5),2,9)
			for j in num:
				var x := edge+(j+0.5)*w/num
				t.skin(x,base+cap+band*0.5,lip*0.5,0.48,band,lip,STEEL,METAL,Vector3(0,.27,0))
				if (j+int(r*12))%4==0:
					t.box(x+0.8,base+cap+band-0.56,0.75,1.0,0.24,0.25,WHITE,GLOW,false)
			t.skin(u,base+cap+band+0.34,d*0.48,w,0.7,d,IRON,METAL,Vector3(.52,0,.32),Vector3(0,0,.16))
			t.box(u+w*0.14,base+0.12,d+0.18,w*0.52,0.38,0.66,OXIDE,METAL,false)
		2: # Архив: массивная оболочка и смещённый вертикальный стык.
			var seam := minf(3.4,w*0.14)
			var main := (w-seam)*(0.58+r*0.2)
			t.box(edge+main*0.5,y,d*0.5,main,h,d,c)
			t.box(edge+main+seam*0.5,y,0.19,seam,h,0.44,BLACK,DARK)
			t.box(edge+main+seam+(w-main-seam)*0.5,y,d*0.31,w-main-seam,h,d*0.64,dark)
			if not fine: return
			var num := clampi(floori(h/25.0),1,6)
			for i in num:
				var at := base+h*(i+0.56)/num
				t.box(edge+main*0.5,at,d+0.03,main-0.5,0.21,0.14,IRON,METAL,false)
				t.skin(edge+main+seam*0.5,at,lip*0.5,seam,0.86,lip,OXIDE,METAL,Vector3(.24,0,0))
		3: # Стволы, колена и несущие хомуты.
			var num := 2 if w<20.0 else 3
			var rad := minf(minf(2.7,d*0.33),w/(3.5*num))
			if not fine:
				t.box(u,y,d*0.32,w*0.62,h,d*0.66,IRON,METAL)
				return
			t.box(u,y,0.26,w*0.88,h,0.6,BLACK,DARK)
			for z in num:
				var x := u+(float(z)-(num-1)*0.5)*rad*2.86
				var v := rad+1.0
				t.pipe(t.pt(x,base+rad,v),t.pt(x,top-rad,v),rad,OXIDE if z==1 and r<0.35 else STEEL)
				for yy in [base+rad,top-rad]:
					t.pipe(t.pt(x,yy,0),t.pt(x,yy,v+0.04),rad,IRON)
			var count := clampi(roundi(h/17.0),1,8)
			for z in count:
				var yy := base+h*(z+0.5)/count
				t.box(u,yy,rad+0.65,w-0.1,0.75,rad*2.0+1.55,STEEL,METAL)
				t.box(u,yy,rad*2.0+1.6,w-0.12,0.14,0.22,OXIDE,METAL,false)
		4: # Сменные кассеты вентиляции и два боковых устоя разного сечения.
			t.skin(u,y,0.22,w,h,0.55,IRON,DARK,Vector3(.44,.40,0))
			t.skin(edge+0.84,y,d*0.5,1.68,h,d,dark,CON,Vector3(0,.19,0))
			t.skin(edge+w-0.62,y,d*0.32,1.24,h,d*0.65,c,CON,Vector3(0,.28,0))
			if not fine: return
			var n := clampi(roundi(h/2.45),2,15)
			for i in n:
				var yy := base+(i+0.5)*h/n
				t.box(u,yy,d*0.32,w-2.0,minf(0.7,h/n*0.31),d*0.63,STEEL if i%5!=0 else dark,METAL,false)
			t.skin(u,top-0.72,d*0.51,w,1.44,d*1.02,c,CON,Vector3(.28,0,-.24),Vector3(0,0,-.12))
			if r<0.43:
				t.box(u,top-1.6,d*0.72,w*0.25,0.2,0.18,WHITE,GLOW,false)
		_: # Монолит: широкая спокойная плоскость, одиночный выступ и тёмный шов.
			var rib := maxf(1.8,w*lerpf(0.18,0.44,r))
			t.box(edge+rib*0.5,y,d*0.5,rib,h,d,dark if r<0.4 else c)
			if fine:
				t.box(edge+rib+0.46,y,0.12,0.82,h,0.36,BLACK,DARK,false)
				if w>18.0 and h>26.0:
					t.box(edge+w-3.2,y,d*0.27,2.0,h,d*0.55,c.darkened(0.09))
					t.box(edge+w-3.2,base+4.0,d*0.56,1.2,0.38,0.22,STEEL,METAL,false)


static func structure(p: Parts,k: Vector2i,near: bool,l: Dictionary) -> void:
	var m := plan(k)
	var tint: Color = l.tint
	for q: Dictionary in m.bays:
		_dock(Wall.new(p,q.s,q.edge,near,tint),q,m)
	for q: Dictionary in m.piers:
		_pier(Wall.new(p,q.s,q.edge,near,tint),q)
	for q: Dictionary in m.shafts:
		_slot(Wall.new(p,q.s,q.edge,near,tint),q,int(m.role))
	for q: Dictionary in m.wings:
		_hall(Wall.new(p,q.s,q.edge,near,tint),q)
	for q: Dictionary in m.risers:
		var wall:=Wall.new(p,q.s,q.edge,near,tint)
		var rad:=float(q.rad)
		var pos:=float(q.u)
		wall.pipe(wall.pt(pos,q.lo-0.2,5.4),wall.pt(pos,q.hi,5.4),rad,OXIDE)
		wall.box(pos,q.lo+0.83,5.4,rad*2.73,1.66,rad*2.73,STEEL,METAL)
		if near:
			for yy in [q.lo+2.7,q.hi-3.2]:
				wall.pipe(wall.pt(pos,yy-0.37,5.4),wall.pt(pos,yy+0.37,5.4),rad*1.24,IRON,false)
			wall.box(pos,(float(q.lo)+float(q.hi))*0.5,2.6,1.24,0.72,5.6,STEEL,METAL)
	if not m.drum.is_empty():
		_collector(p,k,m.drum,near)
	_roof(p,k,l,near,m.role)

static func _dock(t: Wall,q: Dictionary,m: Dictionary) -> void:
	var y := float(q.y)
	var u := float(q.u)
	var w := float(q.w)
	var h := float(q.h)
	var d := float(q.depth)
	var phase := float(q.phase)
	var dark := t.tone.darkened(0.32)
	# Пол и задняя стенка образованы carve. Оформление ниши не выступает в проход.
	t.box(u,y+h*0.5,-d+0.10,w-0.12,h-0.12,0.26,BLACK,DARK,false)
	t.skin(u,y+h-0.52,-d*0.45,w-0.1,1.0,d*0.91,dark,METAL,Vector3(.36,0,0))
	t.skin(u,y+h+0.56,0.66,w+3.8,1.12,1.58,dark,CON,Vector3(0,0,.19),Vector3(0,0,.095))
	t.box(u,y+h-1.2,-1.2,w*0.57,0.34,0.4,AMBER,Parts.CYCLE,false,phase)
	for sg: float in [-1.0,1.0]:
		var x := u+sg*(w*0.5-0.76)
		t.skin(x,y+h*0.47,-0.91,1.42,h*0.94,1.76,STEEL,METAL,Vector3(0,.28,0),Vector3(0,.14,0))
		t.box(x,y+h*0.5,-d+0.5,1.5,h-0.18,0.93,dark,PANEL)
		if t.near:
			t.box(x,y+h*0.5,-0.048,0.33,h*0.91,0.12,OXIDE,METAL,false)
			for i in 5:
				t.box(x,y+0.45+i*0.46,0.05,0.5,0.12,0.1,PALE if i%2==0 else BLACK,METAL,false)
			t.box(x-sg*1.1,y+0.024,-d*0.5,0.36,0.048,d-0.22,IRON,METAL,false)
			t.box(x-sg*1.1,y+0.054,-d*0.5,0.10,0.019,d-0.49,PALE,METAL,false)
	if not t.near:
		return
	# Врезанные в откосы рейки, противовесы и ходовые балки видны при подходе снизу.
	for side: float in [-1.0,1.0]:
		var jamb := u+side*(w*0.5-0.38)
		for n0 in 3:
			t.box(jamb,y+h*0.5,-2.1-n0*0.79,0.59,h-0.3,0.22,STEEL,METAL,false)
		var beam_x:=u+side*w*0.31
		t.box(beam_x,y+h-0.71,-d*0.50,0.42,0.75,d-0.25,IRON,METAL)
		t.box(beam_x,y+h-1.1,-d*0.48,0.92,0.2,d-0.31,OXIDE,METAL,false)
		# Индустриальная маркировка над затвором.
		for j in 5:
			t.box(jamb-side*(j*0.58+0.62),y+h+0.54,1.51,0.25,0.76,0.09,PALE if j%2==0 else OXIDE,METAL,false)
	t.box(u,y+h+0.54,1.50,w*0.47,0.88,0.09,IRON,METAL,false)
	t.box(u,y+h+0.54,1.56,w*0.29,0.17,0.09,WHITE,Parts.CYCLE,false,phase)
	var slot_y := y+h*0.60
	var role:=int(m.role)
	# У каждого учреждения своя ширина выдачи. Декор остаётся за границей прохода.
	var ratio: float=[0.57,1.0,0.42,0.62,0.84,0.32][role]
	var slot_w := (w-3.7)*ratio
	var outer := (w-3.7-slot_w)*0.5
	if outer>0.28:
		for sg:float in [-1.0,1.0]:
			var sx:=u+sg*(slot_w+outer)*0.5
			t.box(sx,y+h*0.44+0.09,-d+0.43,outer-0.08,h*0.88-0.18,0.56,dark if role!=5 else t.tone,PANEL,false)
			if role==3:
				t.pipe(t.pt(sx,y+0.1,-d+0.92),t.pt(sx,y+h*0.86,-d+0.92),minf(0.51,outer*0.31),STEEL,false)
				for i in 3:
					t.box(sx,y+1.0+i*2.62,-d+0.95,outer-0.12,0.24,1.12,OXIDE,METAL,false)
			elif role==0:
				t.box(sx,y+1.66,-d+0.77,outer*0.76,2.84,0.18,IRON,METAL,false)
				t.box(sx,y+2.37,-d+0.89,outer*0.59,0.47,0.09,BLACK,DARK,false)
				t.box(sx,y+3.23,-d+0.86,outer*0.82,0.12,0.32,WHITE,GLOW,false)
			elif role==4:
				for i in 9: t.box(sx,y+0.8+i*0.78,-d+0.78,outer,0.23,0.34,IRON,METAL,false)
			elif role==2:
				for i in 3: t.box(sx,y+1.19+i*1.98,-d+0.77,outer-0.03,0.115,0.18,IRON,METAL,false)
	# За смотровой щелью проходит грузовая каретка. Движение ограничено закрытой частью дока.
	t.box(u,slot_y,-d+0.32,slot_w,2.46,0.25,BLACK,DARK,false)
	t.box(u,slot_y-1.31,-d+0.5,slot_w+0.2,0.18,0.68,OXIDE,METAL,false)
	t.box(u,slot_y+1.31,-d+0.5,slot_w+0.2,0.18,0.68,STEEL,METAL,false)
	t.box(u,slot_y,-d+0.54,slot_w,2.15,0.13,Color("#9aa4a4"),Parts.CARRIER,false,phase)
	var braces:=clampi(roundi(slot_w/2.72),2,6)
	for i in range(braces+1):
		var x := u+slot_w*(float(i)/braces-0.5)
		t.box(x,slot_y,-d+0.78,0.13,2.45,0.31,IRON,METAL,false)
		t.box(x,slot_y-1.55,-d+1.04,0.54,0.13,0.14,AMBER,Parts.CYCLE,false,phase,float(i)*0.018)
	var n := 3 if role==1 else (1 if role in [2,5] else 2)
	for i in n:
		var x := u+slot_w*((i+0.5)/n-0.5)
		var hh := h*0.60-1.9
		t.box(x,y+hh*0.5+0.09,-d+0.4,slot_w/n-0.24,hh-0.18,0.32,STEEL,PANEL,false)
		for j in 5:
			t.box(x,y+(j+0.5)*hh/5.0,-d+0.62,slot_w/n-0.25,0.10,0.21,IRON,METAL,false)
		t.box(x,y+0.287,-d+0.72,slot_w/n-0.15,0.44,0.28,OXIDE,METAL,false)
	# Боковой указатель ведёт только к реальному входу за соседним углом.
	var turn := 0
	for sg: int in [-1,1]:
		var side := Vector2i(sg,0) if q.s.x==0 else Vector2i(0,sg)
		for door: Rect2 in m.entries[side]:
			if door.has_point(Vector2(door.get_center().x,y+1.0)):
				turn = sg
				break
		if turn!=0: break
	if turn!=0:
		var start := u+turn*(w*0.5-0.77)
		for i in 2:
			var x := start+turn*(i-0.5)*0.48
			for dir: float in [-1.0,1.0]:
				t.bar(t.pt(x-turn*0.30,y+3.1+dir*0.36,0.11),t.pt(x,y+3.1,0.11),0.13,0.11,PALE)

static func _slot(t: Wall,q: Dictionary,role: int) -> void:
	var u := float(q.u)
	var y := float(q.y)
	var h := float(q.h)
	var w := float(q.w)
	var d := float(q.depth)
	var lo := y-h*0.5
	var hi := y+h*0.5
	t.box(u,y,-d+0.13,w-0.09,h-0.09,0.34,BLACK,DARK,false)
	for sg: float in [-1.0,1.0]:
		t.skin(u+sg*(w*0.5+0.45),y,0.88,1.13,h+1.0,2.1,t.tone.darkened(0.25),CON,Vector3(0,0.30,0))
	if role in [3,4] or not t.near:
		t.box(u,y,-d*0.60,w*0.2,h,d*0.45,STEEL,METAL)
	if not t.near: return
	var n := 3 if role==3 else 2
	for i in n:
		var x := u+(i-(n-1)*0.5)*w*0.23
		t.pipe(t.pt(x,lo,-d*0.48),t.pt(x,hi,-d*0.48),w*0.055,OXIDE if i==0 else STEEL)
	var nr := clampi(roundi(h/28.0),1,7)
	for i in nr:
		var yy := lo+h*(i+0.5)/nr
		t.box(u,yy,-d*0.5,w,0.78,d,IRON,METAL)
		t.box(u,yy+0.97,-0.27,w,0.14,0.18,OXIDE,METAL,false)
		if i%2==0:
			t.box(u-w*0.25,yy-0.62,-1.0,2.5,0.19,0.23,WHITE,GLOW,false)

static func _hall(t: Wall,q: Dictionary) -> void:
	var w := float(q.w)
	var u := float(q.u)
	var lo := float(q.y)
	var h := float(q.h)
	var d := float(q.reach)
	var mid := lo+h*0.5
	var cap := h*0.28
	var tint := t.tone
	# Глубокая консоль с коробчатыми боковыми фермами и непрерывным теневым поясом.
	t.box(u,mid,d*0.39,w-1.8,h-1.0,d*0.79,tint.darkened(0.26))
	t.box(u,lo+cap*0.5,d*0.5,w,cap,d+0.2,tint.darkened(0.14))
	t.box(u,lo+h-cap*0.5,d*0.5,w,cap,d+0.5,tint)
	t.skin(u,mid,d*0.8,w-2.0,h-cap*2.0,d*0.16,BLACK,DARK,Vector3(0,.33,0))
	for sg: float in [-1.0,1.0]:
		var x := u+sg*(w*0.5-1.55)
		t.skin(x,mid,d*0.5,3.1,h,d,tint.darkened(0.16),CON,Vector3(.24,.50,0))
		t.bar(t.pt(x,lo-3.6,0),t.pt(x,lo+1.35,d*0.86),2.4,2.1,STEEL,true)
		t.box(x,mid,d+0.85,2.0,h+0.25,2.0,tint)
		if not t.near: continue
		for j in 2:
			t.box(x,lo+0.45,d*(0.24+0.48*j),3.4,1.8,d*0.4,STEEL,METAL)
		for i in 5:
			t.box(x+sg*1.64,lo+cap*1.4+i*0.86,d*0.56,0.47,0.50,d*0.62,STEEL,METAL,false)
	# One upper relief pipe on the existing service rack. The stream starts
	# beside the hall, well above the bridge. Keep this one pipe in far.
	var outlet_side := 1.0 if q.phase>0.5 else -1.0
	if C.DISTRICT_EVENTS:
		var out_x := u+outlet_side*(w*0.5+0.98)
		var lip := t.pt(out_x,lo+3.39,d*0.91)
		if not t.near: t.pipe(t.pt(out_x,lo+3.39,-0.15),lip,0.69,OXIDE)
		var phase := float(q.phase)
		t.parts.exhaust(lip,t.n*minf(39.0,1.35*d),phase,22.0+14.0*phase,31.0*phase)
	var n := clampi(roundi(w/6.5),3,9)
	if not t.near: return
	for i in n:
		var x := u+(w-6.0)*((i+0.5)/n-0.5)
		t.skin(x,mid,d*0.93,0.68,h-cap*2.0,d*0.13,STEEL,METAL,Vector3(0,.14,0))
		t.box(x,lo-0.55,d*0.47,0.9,1.4,d*0.93,IRON,METAL)
		if i%3!=0:
			t.box(x+0.9,mid+h*0.16,d*0.9,1.56,0.39,0.22,AMBER,Parts.CYCLE,false,q.phase,i*0.012)
	for i in range(1,6):
		t.box(u,lo-1.15,d*i/6.0,w-2.2,1.22,1.15,STEEL,METAL)
		t.box(u,lo-1.84,d*i/6.0,4.3,0.24,0.47,WHITE,Parts.CYCLE,false,q.phase,i*0.018)
	t.box(u,lo+cap-0.46,d+0.2,w-6.1,0.36,0.4,OXIDE,METAL,false)
	# Рельсы и тяги на нижней кромке, горизонтальный коллектор вдоль тыльной стороны.
	for sg: float in [-1.0,1.0]:
		var x:=u+sg*(w*0.5+0.98)
		for i in 2:
			var yy:=lo+1.72+i*1.67
			t.pipe(t.pt(x,yy,-0.15),t.pt(x,yy,d*0.91),0.69,OXIDE if i else STEEL)
			for j in 4:
				var at:=d*(0.1+0.25*j)
				t.pipe(t.pt(x,yy,at),t.pt(x,yy,at+0.52),0.84,IRON,false)
				t.box(x-sg*0.6,yy,at,1.1,0.51,0.42,IRON,METAL,false)
		t.box(u+sg*w*0.30,lo-1.89,d*0.5,0.54,0.64,d*0.91,OXIDE,METAL,false)


## Кровельное ядро смещено к шахте. Центр крыши и внешнее кольцо остаются для движения.
static func _roof(p: Parts,k: Vector2i,l: Dictionary,near: bool,role: int) -> void:
	var top := float(l.top)
	var s: Vector2i = l.lift_side
	var roof: Rect2 = l.vols[-1].rect
	var ab := A.span(roof,s)
	var width := ab.y-ab.x
	var length := roof.size.x if s.x!=0 else roof.size.y
	var phase := A.draw(k,0,7671)
	var draw := A.draw(k,0,7672)
	var sign_u := 1.0 if draw<0.5 else -1.0
	var w := minf(width*0.39,lerpf(11.0,26.0,phase))
	var depth := minf(length*0.31,lerpf(8.0,19.0,draw))
	var h := lerpf(7.5,31.0,phase)
	if role in [3,5]: h *= 1.96
	if role == 2: h *= 0.62
	var limit := C.V5_ROOF_CLEAR
	var u := (ab.x+ab.y)*0.5+sign_u*maxf(0.0,(width-w)*0.5-limit)
	var d := -limit-depth*0.5
	var t := Wall.new(p,s,P._edge(roof,s),near,l.tint)
	var dark := t.tone.darkened(0.18)
	t.box(u,top+h*0.5,d,w,h,depth,dark)
	t.box(u,top+h-0.6,d,w+1.1,1.4,depth+1.1,t.tone)
	var inner := u-sign_u*(w*0.5+0.6)
	var core := u+sign_u*w*0.25
	if role in [0,1,4]:
		t.skin(core,top+h*0.68,d,0.34*w,h*1.36,depth*0.74,t.tone,CON,Vector3(0,.44,0),Vector3(0,.22,0))
		t.box(u,top+h+0.94,d-depth*0.18,w*0.82,1.58,depth*0.2,STEEL,METAL)
	elif role in [3,5]:
		t.skin(core,top+h*0.59,d,0.34*w,h*1.18,depth+1.6,IRON,METAL,Vector3(0,.56,0),Vector3(0,.28,0))
	# Keep the active outlet in the distant silhouette too. No invented
	# rooftop emitters on the lift houses which lack a pair of risers.
	if role not in [1,4]:
		var timing := A.draw(k,0,7688)
		var active := C.DISTRICT_EVENTS and (role==3 or timing<0.53)
		for i in 2:
			if not near and (not active or i==0): continue
			var x := u+sign_u*(i*1.2-w*0.30)
			var lip := t.pt(x,top+h+2.0+i*1.5,d-depth*0.5-0.58)
			t.pipe(t.pt(x,top,d-depth*0.5-0.58),lip,0.68,IRON)
			if active and i==1:
				p.exhaust(lip,Vector3.UP*lerpf(49.0,84.0,phase),draw,23.0+timing*17.0,A.draw(k,0,7689)*31.0)
	if not near: return
	# Дверь обслуживания, проём закрыт. Рельс над проходом выше головы, без опор на маршруте.
	var face_d := d+depth*0.5
	t.box(u,top+1.60,face_d+0.08,2.8,3.04,0.21,IRON,METAL,false)
	t.box(u,top+1.40,face_d+0.19,1.76,2.56,0.12,STEEL,PANEL,false)
	t.box(u,top+3.35,face_d+0.33,3.7,0.42,0.77,BLACK,METAL,false)
	t.box(u,top+3.10,face_d+0.46,1.45,0.12,0.28,WHITE,GLOW,false)
	for i in 3:
		t.box(u+sign_u*w*0.32,top+4.3+i*0.63,face_d+0.15,w*0.24,0.26,0.46,IRON,METAL,false)
	for side: float in [-1.0,1.0]:
		t.skin(u+side*(w*0.5-0.48),top+h*0.50,face_d+0.32,0.8,h,0.78,t.tone,CON,Vector3(0,.26,0))
		t.box(u+side*0.85,top+0.022,face_d+2.2,0.14,0.044,4.2,STEEL,METAL,false)
	if role in [1,4]:
		var out := minf(9.0,width*0.21)
		t.box(inner-sign_u*out*0.42,top+5.3,d,out+1.6,0.8,1.3,STEEL,METAL)
		t.box(inner-sign_u*out*0.8,top+4.88,d,1.6,0.63,1.62,OXIDE,METAL)
	if h > 18.0 and role != 2:
		t.box(core,top+h*(1.18 if role in [3,5] else 1.36)+0.26,d,0.8,0.68,0.8,AMBER,GLOW,false)

static func _collector(p: Parts,k: Vector2i,q: Dictionary,near: bool) -> void:
	var r := float(q.radius)
	var base: Vector3 = q.center
	var s: Vector2i = q.side
	var t := Wall.new(p,s,base.x if s.x!=0 else base.z,near,STEEL)
	var u := base.z if s.x!=0 else base.x
	var bands := maxi(2,floori(float(q.height)/38.0))
	var y := base.y+float(q.height)*float(bands-1)/float(bands+1)
	var old := p.collide
	p.collide = false
	p.drum(Vector3(base.x,y-1.2,base.z),r+1.15,3.1,IRON,METAL)
	p.collide = old
	var z := r+1.45
	t.pipe(t.pt(u,y,z),t.pt(u,y,r-2.0),2.05,OXIDE)
	t.pipe(t.pt(u,y,z+0.3),t.pt(u,y,z-0.2),2.5,STEEL)
	var lip := t.pt(u,y,z+0.6)
	t.pipe(lip,t.pt(u,y,z+0.3),1.74,BLACK)
	var timing := A.draw(k,0,7690)
	p.exhaust(lip,t.n*lerpf(32.0,53.0,timing),timing,34.0+timing*13.0,A.draw(k,0,7691)*40.0)
	var feet := y-4.2
	if not near: return
	for i in 10:
		var angle := i*TAU/10.0
		var x := u+2.11*cos(angle)
		var yy := y+2.11*sin(angle)
		t.pipe(t.pt(x,yy,z+0.22),t.pt(x,yy,z+0.63),0.16,PALE,false)
	var side := 1.0 if A.draw(k,0,7681)<0.5 else -1.0
	var a0 := -0.34*side
	var last := 2.10*side
	for i in 14:
		var a := lerpf(a0,last,float(i)/14.0)
		var b := lerpf(a0,last,float(i+1)/14.0)
		var pt0 := t.pt(u+(r+1.48)*sin(a),feet,(r+1.48)*cos(a))
		var pt1 := t.pt(u+(r+1.48)*sin(b),feet,(r+1.48)*cos(b))
		t.bar(pt0,pt1,3.42,0.52,STEEL,true)
		var post := t.pt(u+(r+3.0)*sin(a),feet,(r+3.0)*cos(a))
		var end := t.pt(u+(r+3.0)*sin(b),feet,(r+3.0)*cos(b))
		t.bar(post,post+Vector3.UP*1.55,0.13,0.13,OXIDE)
		for h: float in [0.85,1.55]:
			t.bar(post+Vector3.UP*h,end+Vector3.UP*h,0.12,0.11,IRON)
		if i%2==0:
			t.bar(t.pt(u+(r-0.5)*sin(a),feet-3.0,(r-0.5)*cos(a)),post,0.34,0.4,IRON)
	# Проход с мостика в технологический короб у стыка со стеной.
	var x := u+side*(r+1.43)*sin(2.04)
	t.box(x,feet+1.94,-r*0.55+0.48,3.35,3.5,1.15,BLACK,METAL)
	t.box(x,feet+1.81,-r*0.55+1.09,2.2,3.04,0.16,STEEL,PANEL,false)
	t.box(x,feet+3.42,-r*0.55+1.2,1.6,0.22,0.26,AMBER,GLOW,false)
	t.box(u,feet-4.5,r+0.04,0.72,12.0,0.11,Color("#40484a"),DARK,false)

## Деталь ближнего яруса создаётся только в Walk. Ни один элемент не меняет физику.
static func gallery(p: Parts,k: Vector2i,tier: int,deck: Dictionary) -> void:
	var m := plan(k)
	var y := float(deck.y)
	var wall: Rect2 = deck.wall
	var depth := float(deck.depth)
	var openings := P.gallery_gaps(k,tier)
	for s in P.SIDES:
		var axis := A.span(wall,s)
		var a := axis.x
		var b := axis.y
		var frame := Wall.new(p,s,P._edge(wall,s),true,IRON)
		var holes:=Ascent.occupied(k,s,tier)
		var placed:=false
		for group: Array in [m.doors[s],m.lift[s]]:
			for mask: Rect2 in group:
				if mask.position.y < y+6.6 and mask.end.y > y-0.25:
					holes.append(Vector2(mask.position.x-0.85,mask.end.x+0.85))
		for iv in P.subtract_bands(Vector2(a+0.9,b-0.9),holes):
			var w := iv.y-iv.x
			if w<2.8: continue
			var mid := (iv.x+iv.y)*0.5
			var busy:=false
			if not placed and depth>=8.5 and tier>=-4 and tier<=6 and s!=P.lot(k).lift_side:
				var clear:=true
				for gap:Vector2 in openings[s]:
					if mid+4.5>gap.x and mid-4.5<gap.y:clear=false
				if clear:
					busy=Street.furnish(frame,k,tier,s,mid,y,w,m.role)>=0
					placed=busy
			frame.box(mid,y+0.16,0.12,w,0.31,0.28,IRON,METAL,false)
			frame.box(mid,y+0.012,0.64,w,0.024,0.52,STEEL,METAL,false)
			frame.box(mid,y+0.029,0.64,w,0.014,0.18,BLACK,DARK,false)
			frame.box(mid,y+4.47,0.115,w,0.25,0.26,IRON,METAL,false)
			var n := maxi(1,roundi(w/16.0))
			for j in n:
				var u := iv.x+(j+0.5)*w/n
				if busy and absf(u-mid)<5.9:continue
				var lum := A.draw(k,tier*37+P.SIDES.find(s)*101+j,7690)
				frame.box(u,y+4.09,0.22,0.12,0.82,0.14,STEEL,METAL,false)
				frame.box(u,y+3.65,0.22,2.47,0.36,0.54,IRON,METAL,false)
				if lum<0.78:
					frame.box(u,y+3.51,0.41,1.98,0.14,0.26,WHITE if lum<0.63 else AMBER,GLOW,false)
				if j%3==0 and w/n>7.0:
					frame.box(u+2.15,y+2.2,0.10,0.13,4.46,0.21,STEEL,METAL,false)
					frame.box(u+2.15,y+1.5,0.14,0.68,1.1,0.36,IRON,METAL,false)
					frame.box(u+2.15,y+1.54,0.338,0.53,0.92,0.064,STEEL,PANEL,false)
					frame.box(u+2.15,y+1.85,0.38,0.21,0.06,0.05,PALE,METAL,false)
		var gaps: Array[Vector2] = []
		gaps.assign(openings[s])
		for cut in P.subtract_bands(Vector2(a,b),gaps):
			if cut.y-cut.x>1.0:
				frame.box((cut.x+cut.y)*0.5,y+0.015,depth-0.79,cut.y-cut.x,0.03,0.38,IRON,METAL,false)
				frame.box((cut.x+cut.y)*0.5,y+0.033,depth-0.79,cut.y-cut.x-0.12,0.02,0.17,BLACK,DARK,false)


static func _pier(t: Wall,q: Dictionary) -> void:
	var u:=float(q.u)
	var y:=(float(q.a)+float(q.b))*0.5
	var h:=float(q.b)-float(q.a)
	var d:=float(q.reach)
	var dir:=float(q.dir)
	t.skin(u,y,1.0,6.25,h,2.15,IRON,METAL,Vector3(0,.63,0))
	t.skin(u+dir*1.81,y,d*0.5,2.51,h,d,t.tone,CON,Vector3(0,.28,0))
	t.skin(u-dir*2.41,y,d*0.42,1.3,h,d*0.86,t.tone.darkened(0.19),CON,Vector3(0,.94,0))
	if not t.near:return
	var x:=u-dir*0.53
	t.pipe(t.pt(x,q.a,3.12),t.pt(x,q.b,3.12),0.96,STEEL)
	for end in [q.a+1.25,q.b-1.25]:
		t.skin(u,end,d*0.5,6.14,2.5,d+0.02,t.tone.darkened(0.18),CON,Vector3(0,0,-.30))
		t.box(u,end,d+0.04,5.6,0.31,0.18,IRON,METAL,false)
	var num:=maxi(1,floori(h/8.0))
	for i in num:
		var at:=float(q.a)+(i+0.5)*h/num
		t.box(u,at,d*0.45,5.8,0.4,d*0.94,OXIDE,METAL,false)
		t.pipe(t.pt(x,at-0.32,3.12),t.pt(x,at+0.32,3.12),1.19,IRON,false)

## Грузовые мосты имеют две заподлицо уложенные направляющие по краям.
static func bridge(p: Parts,b: Dictionary) -> void:
	var s:=P.PX if int(b.axis)==0 else P.PZ
	var t:=Wall.new(p,s,0.0,true,STEEL)
	var length:=float(b.to)-float(b.from)
	var center:=(float(b.to)+float(b.from))*0.5
	var y:=float(b.y)
	var wide:=float(b.width)>=12.5
	var count:=clampi(roundi(length/20.0),1,14)
	for sg: float in [-1.0,1.0]:
		var u:=float(b.lateral)+sg*(float(b.width)*0.5-0.93)
		t.box(u,y+0.013,center,0.45,0.026,length-0.2,BLACK,METAL,false)
		t.box(u,y+0.029,center,0.21,0.019,length-0.21,STEEL,METAL,false)
		if not wide:continue
		t.box(u-sg*0.53,y+0.014,center,0.13,0.025,length-0.2,OXIDE,METAL,false)
		for j in count:
			var at:=float(b.from)+length*(j+0.5)/count
			t.box(u,y+0.049,at,0.38,0.038,2.4,IRON,METAL,false)
			t.box(u,y+0.078,at,0.125,0.032,1.2,WHITE,GLOW,false)
