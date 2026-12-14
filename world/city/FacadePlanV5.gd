extends RefCounted
## Единый план внешнего объёма. u — абсолютная координата вдоль стены,
## y — мировая высота, d — отступ от грани наружу. Ориентация u не зависит от знака нормали.
## Только CPU, без узлов и материалов. Near и far читают один и тот же результат.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")
const Interiors := preload("res://world/city/CityInteriors.gd")
static var _cache := {}

static func draw(k: Vector2i, i: int, salt: int) -> float:
	return float(P.h5(k.x,k.y,i,salt) % 1000003) / 1000003.0

static func local_box(s: Vector2i, edge: float, u: float, y: float, d: float, w: float, h: float, depth: float) -> AABB:
	var pos := edge + float(s.x + s.y) * d
	var center := Vector3(pos,y,u) if s.x != 0 else Vector3(u,y,pos)
	var size := Vector3(depth,h,w) if s.x != 0 else Vector3(w,h,depth)
	return AABB(center - size * 0.5, size)

static func span(r: Rect2, s: Vector2i) -> Vector2:
	return Vector2(r.position.y, r.end.y) if s.x != 0 else Vector2(r.position.x, r.end.x)

static func plan(k: Vector2i) -> Dictionary:
	if _cache.has(k):
		return _cache[k]
	if _cache.size() >= 1400:
		_cache.clear()
	var result := _make(k)
	_cache[k] = result
	return result

static func _mask(m: Dictionary, s: Vector2i, u: float, y: float, w: float, h: float) -> void:
	m.block[s].append(Rect2(u-w*0.5,y-h*0.5,w,h))

static func _free(m: Dictionary, s: Vector2i, area: Rect2) -> bool:
	for b: Rect2 in m.block[s]:
		if b.intersects(area):
			return false
	return true

static func _make(k: Vector2i) -> Dictionary:
	var cuts: Array[AABB] = []
	var deny: Array[AABB] = []
	var m := {"cuts":cuts,"courts":[],"bays":[],"wings":[],"piers":[],"shafts":[],"block":{},"doors":{},"entries":{},"trunks":{},"risers":[],"tiers":P.deck_tiers(k),"lift":{}}
	var l := P.lot(k)
	if l.is_empty():
		return m
	m.role = P._district(k)
	m.drum = P.drum(k)
	for s in P.SIDES:
		m.block[s] = []
		m.lift[s] = []
		m.doors[s] = []
		m.entries[s] = []
		m.trunks[s] = []
		if not m.drum.is_empty() and m.drum.side == s:
			var pos: Vector3 = m.drum.center
			var u := pos.z if s.x != 0 else pos.x
			_mask(m,s,u,(pos.y+float(m.drum.top))*0.5,float(m.drum.radius)*2.0+12.0,float(m.drum.height)+24.0)
		_connections(m,k,s)
	if l.get("colossus",false):
		_decks(m,k)
		return m
	# Эти классы сами запрашивают CityTower.biome, но никогда не вызывают face.
	var warren = load("res://world/city/CityWarren.gd")
	var postal = load("res://world/city/CityPostal.gd")
	deny.append_array(warren.cavities(k,true))
	deny.append_array(postal.cavities(k))
	for wr in warren.plan(k):
		_door(m,wr.s,wr.niche)
	var pw: Dictionary = postal.plan(k)
	if not pw.is_empty():
		_door(m,pw.s,pw.mouth)
	var interior := Interiors.plan(k)
	if not interior.is_empty():
		deny.append(interior.cavity)
		deny.append(interior.door)
		_door(m,interior.side,interior.door)
	_decks(m,k)
	# Сначала самые широкие примыкания к ярусу 0. Ни одного фиксированного адреса.
	var options: Array = []
	for t: int in m.tiers:
		for pair: Array in P.bridges_at(k,t):
			var s: Vector2i = pair[0]
			if s == l.lift_side or (not m.drum.is_empty() and m.drum.side == s):
				continue
			var b: Dictionary = pair[1]
			var rank := float(b.width) * 2.0 - absf(float(t)) * 18.0 + minf(15.0,(float(b.to)-float(b.from))*0.04)
			options.append([rank,s,b])
	options.sort_custom(func(a,b): return a[0] > b[0])
	for opt in options:
		if m.bays.size() >= C.V5_MAX_BAYS:
			break
		var b: Dictionary = opt[2]
		var s: Vector2i = opt[1]
		var y := float(b.y)
		var u := float(b.lateral)
		var wall := P.rect_at(l,y)
		var uv := span(wall,s)
		var role := int(m.role)
		var w := 20.0 if role == 1 else clampf(float(b.width)+2.0,11.0,17.0)
		var ht := [7.5,11.0,8.0,10.0,9.0,9.5][role] as float
		var dep := 6.0 if role == 1 else 4.6
		if minf(u-uv.x,uv.y-u) < w*0.5+2.5 or wall != P.rect_at(l,y+ht+2.0):
			continue
		var edge := P._edge(wall,s)
		var cav := local_box(s,edge,u,y+ht*0.5,(0.5-dep)*0.5,w,ht,dep+0.5)
		if _overlap(cav,deny,2.5) or _overlap(cav,cuts,3.0):
			continue
		var barred := false
		for band: Rect2 in m.block[s]:
			# Собственная галерея не мешает выемке внутрь.
			if absf(band.position.y-(y-9.0)) < 0.01 and band.size.y == 16.0:
				continue
			if band.intersects(Rect2(u-w*0.5,y,w,ht+0.5)):
				barred = true
				break
		if barred:
			continue
		var port := {"s":s,"u":u,"edge":edge,"w":w,"h":ht,"depth":dep,"y":y,"t":int(b.t),"cavity":cav,
			"phase":draw(k,int(b.t)*4+P.SIDES.find(s),7501),"width":float(b.width)}
		for v: Dictionary in l.vols:
			if float(v.lo)<=y and y<float(v.hi):
				port["ceil"] = v.hi
				port["base"] = v.lo
				break
		m.bays.append(port)
		cuts.append(cav)
		_mask(m,s,u,y+ht*0.5,w+6.0,ht+4.0)
		m.doors[s].append(Rect2(u-w*0.5-1.8,y-0.2,w+3.6,ht+1.0))
		if m.wings.is_empty() and role in [1,4,2]:
			_wing(m,k,l,port,b,uv)
	for bay: Dictionary in m.bays:
		if int(bay.t)==0 or (m.role==1 and int(bay.t)>0):
			_pier(m,bay,span(P.rect_at(l,bay.y),bay.s))
	for wing: Dictionary in m.wings:
		_risers(m,l,wing)
	_shaft(m,k,l,deny)
	if C.FACADE_V5 and not C.PINNED_LOTS.has(k) and C.V9_COURTS_PER_TOWER > 0:
		load("res://world/city/CourtPlan.gd").populate(k,l,m,deny)
	return m

static func _overlap(box: AABB, deny: Array, pad: float) -> bool:
	var q := box.grow(pad)
	for ob: AABB in deny:
		if q.intersects(ob):
			return true
	return false

static func _door(m: Dictionary, s: Vector2i, box: AABB) -> void:
	var u := box.position.z if s.x != 0 else box.position.x
	var w := box.size.z if s.x != 0 else box.size.x
	var rect := Rect2(u,box.position.y,w,box.size.y).grow(2.0)
	m.block[s].append(rect)
	m.doors[s].append(rect)
	m.entries[s].append(rect)

static func _decks(m: Dictionary,k: Vector2i) -> void:
	for t: int in m.tiers:
		var deck := P.deck(k,t)
		var y := float(deck.y)
		for s in P.SIDES:
			var ab := span(deck.wall,s)
			_mask(m,s,(ab.x+ab.y)*0.5,y-1.0,ab.y-ab.x+8.0,16.0)
		var li := P.lift(k,t)
		if not li.is_empty():
			var side: Vector2i = P.lot(k).lift_side
			var u := float(li.origin.z) if side.x != 0 else float(li.origin.x)
			var r := Rect2(u-5.9,y-2.0,11.8,float(li.travel)+7.0)
			m.lift[side].append(r)
			m.block[side].append(r)
		var p := P.platform(k,t)
		if not p.is_empty():
			var a := span(p.rect,p.side)
			_mask(m,p.side,(a.x+a.y)*0.5,y-10.0,a.y-a.x+4.0,23.0)

static func _connections(m: Dictionary,k: Vector2i,s: Vector2i) -> void:
	var own := s.x+s.y>0
	var owner := k if own else k+s
	var direction := s if own else -s
	var axis := 0 if s.x != 0 else 1
	for t in range(C.TIER_MIN-1,C.TIER_MAX+1):
		var st := P.strut(owner,direction,t)
		if not st.is_empty():
			var rise := float(st.rise)
			var y := float(st.y)+rise*0.5
			_mask(m,s,st.lateral,y,float(st.width)+5.0,absf(rise)+float(st.thick)*1.4+5.0)
		var tr := P.trunk(owner,direction,t)
		if not tr.is_empty():
			m.trunks[s].append(tr)
			var width := float(tr.count)*float(tr.radius)*2.6
			_mask(m,s,float(tr.lateral)+width*0.5,tr.y,width+3.5,float(tr.radius)*3.0+3.6)
		if P._cable_on(owner,direction,t):
			var yy := P.tier_y(t)+40.0
			var ra := P.rect_at(P.lot(owner),yy)
			var rb := P.rect_at(P.lot(owner+direction),yy)
			var a := span(ra,s)
			var b := span(rb,s)
			var u := lerpf(maxf(a.x,b.x)+2.0,minf(a.y,b.y)-2.0,P.r(owner.x,owner.y,t,61))
			_mask(m,s,u+2.4,yy-3.0,12.0,12.0)
	for j in range(0,1) if own else range(1,5):
		for lk in P.high_links(k+s*j):
			if int(lk.axis) == axis:
				_mask(m,s,lk.lat,float(lk.y)-2.0,float(lk.w)*1.6+4.0,float(lk.d)*1.65+12.0)

static func _wing(m: Dictionary,k: Vector2i,l: Dictionary,bay: Dictionary,b: Dictionary,uv: Vector2) -> void:
	var s: Vector2i = bay.s
	var u := float(bay.u)
	var w := minf(48.0,2.0*minf(u-uv.x-2.0,uv.y-u-2.0))
	if w < 28.0:
		return
	var wall := P.rect_at(l,bay.y)
	for dy: float in [40.0,85.0,132.0,17.0]:
		var y := float(bay.y)+dy
		var h := 21.0 if dy != 17.0 else 12.0
		if P.rect_at(l,y-4.0)!=wall or P.rect_at(l,y+h+3.0)!=wall:
			continue
		if not _free(m,s,Rect2(u-w*0.5-2.0,y-4.0,w+4.0,h+7.0)):
			continue
		var room := minf(P.free_on_side(k,s,y),P.free_on_side(k,s,y+h))*0.36
		var along := float(k.x if s.x != 0 else k.y)*C.LOT
		var boundary := C.LOT*0.5-6.0-(float(bay.edge)-along)*float(s.x+s.y)
		var reach := minf(minf(room,boundary),minf(C.V5_WING_LIMIT, (float(b.to)-float(b.from))*0.25))
		if reach < 16.0:
			continue
		m.wings.append({"s":s,"edge":bay.edge,"y":y,"h":h,"u":u,"w":w,"reach":reach,"phase":bay.phase})
		_mask(m,s,u,y+h*0.5,w+4.0,h+6.0)
		return

## Вертикальный разрез на свободной грани. Проверяется весь объём помещения, включая туннели.
static func _shaft(m: Dictionary,k: Vector2i,l: Dictionary,deny: Array) -> void:
	var count := 2 if int(m.role) in [2,3,5] else 1
	var start := P.h5(k.x,k.y,0,7516)%4
	for j in 4:
		var s: Vector2i = P.SIDES[(start+j)%4]
		if s == l.lift_side or (not m.drum.is_empty() and m.drum.side == s):
			continue
		var best := 0.0
		var pick := {}
		for v: Dictionary in l.vols:
			var ab := span(v.rect,s)
			var wide := ab.y-ab.x
			var width := clampf(wide*0.18,7.0,21.0)
			var u := lerpf(ab.x,ab.y,0.26 if draw(k,j,7513)<0.5 else 0.69)
			var margins: Array[Vector2] = []
			for rect: Rect2 in m.block[s]:
				if rect.position.x<u+width*0.5+2.0 and rect.end.x>u-width*0.5-2.0:
					margins.append(Vector2(rect.position.y-1.5,rect.end.y+1.5))
			var top := minf(float(v.hi)-5.0,1560.0)
			var low := maxf(90.0,float(v.lo)+5.0)
			if top-low<34.0:
				continue
			for pair in P.subtract_bands(Vector2(low,top),margins):
				var h := minf(168.0,pair.y-pair.x)
				var center := clampf(570.0,pair.x+h*0.5,pair.y-h*0.5)
				var score := h/(1.0+absf(center-545.0)*0.003)
				if h < 33.0 or score <= best:
					continue
				var dep := minf(13.0,width*0.72)
				var e := P._edge(v.rect,s)
				var cav := local_box(s,e,u,center,(0.5-dep)*0.5,width,h,dep+0.5)
				if _overlap(cav,deny,3.0) or _overlap(cav,m.cuts,3.0):
					continue
				best = score
				pick = {"s":s,"edge":e,"y":center,"u":u,"h":h,"w":width,"depth":dep,"cavity":cav}
		if not pick.is_empty():
			m.cuts.append(pick.cavity)
			m.shafts.append(pick)
			_mask(m,s,pick.u,pick.y,float(pick.w)+3.0,float(pick.h)+2.0)
			if m.shafts.size()>=count:
				break


## Стойки дока занимают только свободные простенки. Верх и низ проверяются раздельно.
static func _pier(m: Dictionary,bay: Dictionary,ab: Vector2) -> void:
	var s: Vector2i=bay.s
	var y:=float(bay.y)
	var reach:=minf(7.2,(ab.y-ab.x)*0.1)

	for sign_u: float in [-1.0,1.0]:
		var limit:=float(bay.u)+sign_u*(float(bay.w)*0.5+3.8)
		for step in 5:
			var u:=limit+sign_u*float(step)*3.25
			if u<ab.x+3.8 or u>ab.y-3.8:break
			var a:=y+7.4
			var b:=minf(y+72.0,float(bay.ceil)-1.75)
			var low:=maxf(y-50.0,float(bay.base)+1.75)
			var high:=y-9.6
			for mask: Rect2 in m.block[s]:
				if mask.position.x>=u+3.25 or mask.end.x<=u-3.25:continue
				if mask.end.y>a and mask.position.y<b:b=mask.position.y-0.23
				if mask.position.y<high and mask.end.y>low:low=mask.end.y+0.23
			if b-a<10.0:continue
			m.piers.append({"edge":bay.edge,"s":s,"u":u,"a":a,"b":b,"reach":reach,"dir":sign_u})
			_mask(m,s,u,(a+b)*0.5,6.45,b-a+0.32)
			if high-low>10.0:
				m.piers.append({"edge":bay.edge,"s":s,"u":u,"a":low,"b":high,"reach":reach,"dir":sign_u})
				_mask(m,s,u,(low+high)*0.5,6.45,high-low+0.32)

			break

## Подача с крыши консоли в реальную магистраль. Проверяем боковую привязку,
## высоту, грань секции и свободный промежуток между масками зала и труб.
static func _risers(m: Dictionary,l: Dictionary,q: Dictionary) -> void:
	var s: Vector2i=q.s
	var roof:=float(q.y)+float(q.h)
	for tr: Dictionary in m.trunks[s]:
		var rad:=float(tr.radius)
		var y:=float(tr.y)
		if y-roof<8.5 or y-roof>39.0: continue
		if absf(P._edge(P.rect_at(l,y),s)-float(q.edge))>0.02:continue
		var low:=roof+3.08
		var high:=y-rad*1.5-1.88
		if high-low<1.2:continue
		for i in int(tr.count):
			var u:=float(tr.lateral)+rad*(1.3+2.6*i)
			if absf(u-float(q.u))>float(q.w)*0.5-3.3:continue
			if not _free(m,s,Rect2(u-2.1,low,4.2,high-low)):continue
			m.risers.append({"s":s,"edge":q.edge,"u":u,"lo":roof,"hi":y,"rad":minf(1.36,rad*0.62)})
			_mask(m,s,u,(y+roof)*0.5,4.2,y-roof)
