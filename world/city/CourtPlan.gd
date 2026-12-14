extends RefCounted
## Два устья в одном массиве. X идёт от входа вглубь, Z от глухой стены к свету.
## Проверки ведутся до записи в общий план. Никаких запросов к соседним фасадам.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")
const Res := preload("res://world/city/CityResidential.gd")
const Grips := preload("res://world/parkour/FacadeGrips.gd")
const Sites := preload("res://world/parkour/FacadeRouteSites.gd")

static func populate(k:Vector2i,l:Dictionary,m:Dictionary,deny:Array) -> void:
	var tiers:Array = []
	for t:int in m.tiers:
		var links := P.bridges_at(k,t)
		if not links.is_empty():
			tiers.append([int(t==0)*1000+links.size()*20+P.h5(k.x,k.y,t,9011)%20,t,links])
	tiers.sort_custom(func(a,b):return a[0]>b[0] or (a[0]==b[0] and a[1]<b[1]))
	for row:Array in tiers:
		var t:int = row[1]
		var deck := P.deck(k,t)
		var y := float(deck.y)
		var height := 18.0+2.0*(P.h5(k.x,k.y,t,9012)%5)
		while height>=16.0 and P.rect_at(l,y+height+1.5)!=deck.wall:
			height-=2.0
		if height<16.0 or P.rect_at(l,y-2.0)!=deck.wall:
			continue
		var reserved:Array[Rect2]=[]
		var grips := Grips.at(k,t,deck)
		if not grips.is_empty(): reserved.append(grips.bounds)
		var site := Sites.at(k,t)
		if not site.is_empty(): reserved.append(site.footprint)
		for nest:Dictionary in Res.nests(k,t):
			var b:AABB = nest.bounds
			reserved.append(Rect2(b.position.x,b.position.z,b.size.x,b.size.z))
		var roll := P.h5(k.x,k.y,t,9013)
		var corner := (roll+int(m.role))%2==0
		for bend:bool in [corner,not corner]:
			var q := _fit(l,m,deny,deck,t,height,reserved,row[2],roll,bend)
			if q.is_empty(): continue
			m.courts.append(q)
			m.cuts.append(q.cavity)
			for s:Vector2i in q.ports:
				var opening:Rect2 = q.ports[s]
				m.block[s].append(opening.grow(2.0))
				m.doors[s].append(opening.grow(1.6))
			break
		if m.courts.size()>=C.V9_COURTS_PER_TOWER: return

static func _fit(l:Dictionary,m:Dictionary,deny:Array,d:Dictionary,t:int,h:float,keep:Array,links:Array,roll:int,bend:bool) -> Dictionary:
	var r:Rect2=d.wall
	var y:=float(d.y)
	var sides:Array[Vector2i]=[]
	for i in links.size(): sides.append(links[(i+roll)%links.size()][0])
	for s in P.SIDES:
		if not s in sides: sides.append(s)
	for s in sides:
		var across:=r.size.y if s.x else r.size.x
		var deep:=r.size.x if s.x else r.size.y
		var length:=minf(deep-6.0,44.0+float(roll%23)) if bend else deep
		if length<41.0 or across<33.0: continue
		var axis:=Vector3(-s.x,0,-s.y)
		var lateral:=Vector3(0,0,1) if s.x else Vector3(1,0,0)
		var mid:=Vector3(r.get_center().x,y,r.get_center().y)-axis*deep*0.5
		for sign_z in [1,-1]:
			var z:=lateral*float(sign_z)*(1.0 if roll%7<3 else -1.0)
			var out:=Vector2i(int(z.x),int(z.z)) if bend else -s
			if not m.drum.is_empty() and m.drum.side in [s,out]: continue
			for width in [minf(across-9,28.0+float(roll%12)),23.0]:
				var slack:float=across-width
				for frac in ([1.0] if bend else [0.5,0.0,1.0,0.25,0.75]):
					var inset:=0.0 if bend else 4.5+(slack-9.0)*float(frac)
					var o:Vector3=mid+z*(across*0.5-inset-width)
					var v:Vector3=axis*length+z*width+Vector3.UP*h
					var box:=AABB(o,v).abs()
					var ports:Dictionary={}
					for side:Vector2i in [s,out]:
						var u:=box.position.z if side.x else box.position.x
						var w:=box.size.z if side.x else box.size.x
						ports[side]=Rect2(u,y,w,h)
					if not _free(box,ports,m,deny,keep): continue
					var level:=5.0+float(roll%4)*0.45
					var joint:=clampf(length*(0.39+float(roll%22)*0.01),19.0,length-19.0)
					var q:={"t":t,"origin":o,"x":axis,"z":z,"length":length,"width":width,
						"height":h,"level":level,"corner":bend,"cavity":box,"ports":ports,
						"joint":joint,"gap":2.85+0.25*(roll%4),"role":m.role,"roll":roll,"tone":l.tint}
					_plan_upper(q)
					return q
	return {}

## Закладываем марш между опорами до отрисовки, на более длинном крыле.
## Там, где хватает высоты, верхняя улица огибает фасад и возвращается внутрь.
static func _plan_upper(q:Dictionary) -> void:
	var depth:=clampf(q.width*0.31,7.2,10.6)
	var start:float=1.6+q.level*1.72
	var end:float=q.length-2.0 if q.corner else q.length-start
	var a:float=q.joint-q.gap*0.5
	var b:float=q.joint+q.gap*0.5
	q.merge({"start":start,"end":end,"depth":depth,"a":a,"b":b,"upper":{}})
	if q.corner and q.width<=27: return
	var first:=a-start>end-b
	var walk:=minf(q.length-5.0,b+6.0) if first else maxf(4.0,a-6.0)
	var level:=minf(q.height-6.4,q.level+5.4)
	q.upper={"x":(start+a)*0.5 if first else (b+end)*0.5,"y":level,
		"z":q.width-6.5,"walk":walk,"loop":level-q.level>=4.75 and (q.corner or q.role in [0,3,5])}

static func _free(box:AABB,ports:Dictionary,m:Dictionary,deny:Array,keep:Array) -> bool:
	var apron:=Rect2(box.position.x,box.position.z,box.size.x,box.size.z).grow(3.2)
	for r:Rect2 in keep:
		if apron.intersects(r): return false
	var padded:=box.grow(2.6)
	for cuts:Array in [deny,m.cuts]:
		for cut:AABB in cuts:
			if cut.intersects(padded): return false
	for s:Vector2i in ports:
		var opening:Rect2=ports[s]
		for band:Rect2 in m.block[s]:
			if band.size.y==16.0 and absf(band.position.y-(box.position.y-9.0))<0.01: continue
			if band.intersects(opening.grow(0.8)): return false
	return true
