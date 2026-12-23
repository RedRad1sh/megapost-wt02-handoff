extends RefCounted
## Эксплуатационный карниз на боковой стенке кабельной магистрали.
## Независимая от порядка загрузки пара. Геометрия имеет одного владельца,
## сосед вырезает только свою калитку. Никаких общих изменяемых кэшей.
const C = preload("res://world/city/CityConfig.gd")
const P = preload("res://world/city/CityPlan.gd")
const Parts = preload("res://world/city/CityParts.gd")
const BASALT := Color("#515b5f")
const ZINC := Color("#939a99")
const CAST := Color("#787e7e")
const GUNMETAL := Color("#303a40")
const SEAL := Color("#20272c")
const EDGE := Color("#b7c3c1")

static func plan(k: Vector2i, s: Vector2i, t: int) -> Dictionary:
	if not C.V7_ROUTES or (s != P.PX and s != P.PZ): return {}
	var b := k+s
	var ax := 0 if s.x != 0 else 1
	var seed := P.h5(k.x,k.y,t*2+ax,9142)
	if t != 0 and seed%100 >= C.V7_UPPER_PERCENT: return {}
	if k in C.PINNED_LOTS or b in C.PINNED_LOTS: return {}
	var a0 := P.deck(k,t)
	var b0 := P.deck(b,t)
	if a0.is_empty() or b0.is_empty() or not P.bridge(k,s,t).is_empty(): return {}
	for pair in [[k,s],[b,-s]]:
		var key: Vector2i = pair[0]
		var side: Vector2i = pair[1]
		var lot := P.lot(key)
		if lot.get("colossus",false) or lot.lift_side == side: return {}
		if P._drum_blocks(key,side,a0.y): return {}
		if P.platform(key,t).get("side",Vector2i.ZERO) == side: return {}
	var ra: Rect2 = a0.wall
	var rb: Rect2 = b0.wall
	var umin := maxf(ra.position[1-ax],rb.position[1-ax])+4.5
	var umax := minf(ra.end[1-ax],rb.end[1-ax])-4.5
	var start := P._edge(ra,s)+float(a0.depth)
	var finish := P._edge(rb,-s)-float(b0.depth)
	var length := finish-start
	if umax < umin or length < 74.0 or length > 212.0: return {}
	var u := lerpf(umin,umax,0.23+0.54*float((seed>>4)%101)/100.0)
	var axis := Vector3(s.x,0,s.y)
	var lateral := Vector3(s.y,0,s.x)
	var sign_u := 1.0 if seed&1 else -1.0
	var origin := axis*start+lateral*u+Vector3.UP*float(a0.y)
	var flip := (seed&2) != 0
	var first := length*(0.16 + float((seed>>13)%6)*0.01)
	var last := length*(0.72 + float((seed>>9)%8)*0.01)
	var jump := last if flip else first
	var climb := first if flip else last
	var mid := length*(0.43+float((seed>>18)%9)*0.01)
	# Vary the dimensions without borrowing the next take-off.
	var gap := Vector2(jump,jump+C.V7_JUMP+0.22*((seed>>8)%6))
	var step := Vector2(climb,climb+minf(length*0.11,12.5))
	var wall := C.V7_WALL+0.16*((seed>>12)%5)
	var run := Vector2(mid-wall*0.5,mid+wall*0.5)
	if not flip: gap.y=minf(gap.y,run.x-5.2)
	var cuts := [step,run,gap] if flip else [gap,run,step]
	# Обвод на длинном свободном участке, только при достаточном разбеге с обеих сторон.
	var bend := Vector2.ZERO
	if seed%4==0 and run.x-gap.y>=39.0:
		bend=Vector2(gap.y+14.0,run.x-15.0)
	var gates := Vector2(u-2.58,u+0.6) if sign_u>0 else Vector2(u-0.6,u+2.58)
	return {"a":k,"b":b,"s":s,"t":t,"u":u,"origin":origin,"dir":axis,"side":lateral*sign_u,
		"length":length,"gate":gates,"jump":gap,"climb":step,"run":run,"cuts":cuts,"seed":seed,"bend":bend,
		"ledge":C.V7_LEDGE+0.085*((seed>>16)%5)}

## Локальные координаты: вдоль пролёта, по вертикали, поперёк.
static func block(q: Dictionary, mesh: Parts, solids: Array, a: float, b: float, y0: float, y1: float, u0: float, u1: float, col: Color, kind: float, hard := false) -> void:
	var center: Vector3 = q.origin + q.dir*((a+b)*0.5)+Vector3.UP*((y0+y1)*0.5)+q.side*((u0+u1)*0.5)
	var size: Vector3 = q.dir*(b-a)+Vector3.UP*(y1-y0)+q.side.abs()*(u1-u0)
	if mesh != null:
		mesh.box(center,size,col,kind,0.0,0.0,float(int(q.seed)%997)/997.0)
	elif hard:
		solids.append([size,Transform3D(Basis.IDENTITY,center)])

static func build(q: Dictionary, m: Parts, solids: Array, near: bool) -> void:
	var end: float = q.length
	var run: Vector2 = q.run
	var high: Vector2 = q.climb
	var saved := m.collide if m != null else false
	if m != null: m.collide = false
	# Монолитная консоль. Верх стены сильно выше рук, обе стороны разбега гладкие.
	block(q,m,solids,-0.35,end+0.35,-4.25,-1.82,0.61,3.46,BASALT,Parts.CONCRETE,true)
	block(q,m,solids,run.x-6.8,run.y+6.8,-1.82,4.85,0.61,3.16,CAST,Parts.CONCRETE,true)
	block(q,m,solids,high.x,high.y,-1.82,q.ledge,-2.27,2.12,BASALT,Parts.METAL,true)
	# На части связей карниз огибает закрытый короб. Остаётся наружная полка 1.57 м.
	if q.seed%3==1:
		block(q,m,solids,high.x+2.35,high.y-2.35,q.ledge,5.48,-0.70,2.38,CAST,Parts.CONCRETE,true)
	var bend:Vector2=q.bend
	if bend!=Vector2.ZERO:
		# На повороте полоса уходит за распределительный шкаф. Ось смещается на 4 м.
		block(q,m,solids,bend.x-6.7,bend.y+6.7,-0.61,0.0,-5.12,-1.38,CAST,Parts.DECK,true)
		block(q,m,solids,bend.x,bend.y,0,4.91,-3.14,2.02,BASALT,Parts.CONCRETE,true)
		block(q,m,solids,bend.x,bend.y,-3.1,-0.61,-3.14,0.74,GUNMETAL,Parts.METAL,true)
		if m!=null:
			# Облицовка шкафа заканчивается у продольной балки. Коллизия сохраняется.
			var skin: Transform3D = m.boxes.back()[0]
			skin.origin -= q.side*0.18
			skin.basis = Basis.from_scale(skin.basis.get_scale()-q.side.abs()*0.36)
			(m.boxes.back() as Array).append(skin)
		if m!=null and near:
			for i in 5:
				var a:=lerpf(bend.x,bend.y,(i+0.5)/5)
				block(q,m,solids,a-0.15,a+0.15,0.15,4.74,-3.22,-3.14,SEAL,Parts.METAL)
			block(q,m,solids,bend.x-0.24,bend.y+0.24,4.91,5.32,-3.49,2.38,GUNMETAL,Parts.METAL)
			block(q,m,solids,bend.x+0.27,bend.y-0.35,3.53,3.59,-3.24,-3.215,EDGE,Parts.LAMP)
			for a in [bend.x-5.6,bend.y+5.6]:
				var pt:Vector3=q.origin+q.dir*a
				m.beam(pt-q.side*4.72-Vector3.UP*0.5,pt+q.side*0.81-Vector3.UP*4.12,0.48,0.38,GUNMETAL,Parts.METAL)
	var cursor := 0.0
	for i in 4:
		var stop: float = q.cuts[i].x if i<3 else end
		var edge := -2.62 if i==0 or i==3 else (-1.38 if i==1 else -1.96)
		block(q,m,solids,cursor,stop,-0.61,0.0,edge,0.61,CAST,Parts.DECK,true)
		block(q,m,solids,cursor,stop,-2.00,-0.61,0.38,0.94,GUNMETAL,Parts.METAL,true)
		if m != null and near:
			if i==1 and bend!=Vector2.ZERO:
				block(q,m,solids,bend.x-6.7,bend.y+6.7,-0.64,-0.15,-5.21,-5.12,GUNMETAL,Parts.METAL)
			else:
				block(q,m,solids,cursor,stop,-0.64,-0.15,edge-0.09,edge,GUNMETAL,Parts.METAL)
			for a in [cursor+0.13,stop-0.23]:
				block(q,m,solids,a,a+0.10,0.002,0.012,edge+0.04,0.48,ZINC,Parts.METAL)
		if i<3: cursor=q.cuts[i].y
	if m==null: return
	block(q,m,solids,run.x-6.9,run.y+6.9,4.85,5.15,0.56,3.29,GUNMETAL,Parts.METAL)
	# Вертикальная муфта, компенсационные ребра, опоры под выносом.
	block(q,m,solids,run.x-3.17,run.y+1.52,-7.7,7.15,3.16,5.73,SEAL,Parts.METAL)
	block(q,m,solids,run.x-4.32,run.y+2.05,5.15,6.23,1.62,5.24,BASALT,Parts.CONCRETE)
	block(q,m,solids,0,end,-4.98,-4.25,0.83,3.74,SEAL,Parts.METAL)
	if near:
		# Кабелепровод снаружи, хомуты ниже зоны движения.
		for seg: Vector2 in [Vector2(0,run.x-6.8), Vector2(run.y+6.8,end)]:
			for j in 2:
				var pipe: Vector3 = q.origin+q.side*(1.41+1.25*j)-Vector3.UP*1.21
				m.tube(pipe+q.dir*seg.x,pipe+q.dir*seg.y,0.58,GUNMETAL if j==0 else BASALT)
			var count := maxi(1,roundi((seg.y-seg.x)/8))
			for i in count:
				var a := lerpf(seg.x,seg.y,(i+0.5)/count)
				block(q,m,solids,a-0.083,a+0.083,-1.94,-0.56,0.64,3.38,SEAL,Parts.METAL)
		for j in 7:
			var a := run.x-3.13+j*1.86
			block(q,m,solids,a,a+0.39,5.19,7.57,1.51,5.92,CAST,Parts.CONCRETE)
		for a in [run.x-6.8,run.y+6.8]:
			block(q,m,solids,a-0.05,a+0.05,0.51,4.22,0.99,2.85,GUNMETAL,Parts.METAL)
			for j in 8:
				block(q,m,solids,a-0.11,a+0.11,0.66+j*0.34,0.81+j*0.34,1.05,2.78,BASALT,Parts.METAL)
			block(q,m,solids,a-0.055,a+0.055,3.95,4.04,1.18,2.63,EDGE,Parts.LAMP)
		for j in 2:
			var offset: Vector3 = q.origin+q.side*(3.93+j*0.75)-Vector3.UP*(2.8-j*1.03)
			m.tube(offset,offset+q.dir*end,0.54-j*0.13,GUNMETAL if j==0 else BASALT)
		var n := maxi(3,roundi(end/12.0))
		for j in n:
			var a := end*(j+0.5)/n
			block(q,m,solids,a-0.23,a+0.23,-4.54,-0.74,0.71,5.22,GUNMETAL,Parts.METAL)
			var base: Vector3 = q.origin+q.dir*a
			m.beam(base+q.side*0.74-Vector3.UP*3.52,base-q.side*1.39-Vector3.UP*0.7,0.31,0.26,GUNMETAL,Parts.METAL)
		# Торцевые накладки приварены заподлицо. Ничто не выступает над кромкой захвата.
		for a in [high.x,high.y]:
			var outer := -1.0 if a==high.x else 1.0
			var x0:float = a+outer*0.009
			block(q,m,solids,x0-0.009,x0+0.009,0.12,q.ledge-0.13,-2.04,1.91,SEAL,Parts.METAL)
			for j in 3:
				var u:float=-1.96+j*1.28
				var face:float=x0+0.017*outer
				block(q,m,solids,face-0.009,face+0.009,0.21,q.ledge-0.23,u,u+1.22,BASALT,Parts.METAL)
			var rim:float=x0+0.02*outer
			block(q,m,solids,rim-0.009,rim+0.009,q.ledge-0.13,q.ledge-0.04,-2.23,2.08,ZINC,Parts.METAL)
		for a in [high.x,high.y-0.19]:
			block(q,m,solids,a,a+0.19,q.ledge,q.ledge+0.012,-2.27,2.12,EDGE,Parts.METAL)
		for a in [run.x-6.79,run.y+6.56]:
			block(q,m,solids,a,a+0.23,0.14,4.81,0.59,0.61,GUNMETAL,Parts.METAL)
		block(q,m,solids,run.x-5.86,run.y+5.86,3.96,4.02,0.59,0.61,ZINC,Parts.METAL)
		for off in [0.0,end-1.62]:
			block(q,m,solids,off-0.16,off+1.79,-5.53,-0.66,-2.49,4.1,BASALT,Parts.CONCRETE)
			block(q,m,solids,off+0.24,off+1.39,-0.21,-0.15,-2.742,-2.72,EDGE,Parts.LAMP)
	m.collide=saved

static func mass(parts: Parts, k: Vector2i, t: int, near: bool) -> void:
	for s: Vector2i in [P.PX,P.PZ]:
		var q := plan(k,s,t)
		if not q.is_empty(): build(q,parts,[],near)

static func walk(k: Vector2i, t: int, solids: Array, gaps: Dictionary, parent: Node3D=null) -> void:
	for side: Vector2i in P.SIDES:
		var owner := side.x+side.y>0
		var q := plan(k if owner else k+side,side if owner else -side,t)
		if q.is_empty(): continue
		gaps[side].append(q.gate)
		if owner: build(q,null,solids,true)
		if parent:
			var entries:Array=parent.get_meta(&"bypass_entries",[])
			entries.append({"entry":q.origin+q.dir*(0.0 if owner else q.length)-q.side})
			parent.set_meta(&"bypass_entries",entries)
