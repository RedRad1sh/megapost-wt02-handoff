extends RefCounted
## Крупные машины верхнего города. Точка отсчёта — ось обслуживающего сектора.
## Решения не зависят от порядка загрузки участков. Геометрия принадлежит одному владельцу.
const P=preload("res://world/city/CityPlan.gd")
const C=preload("res://world/city/CityConfig.gd")
const Parts=preload("res://world/city/CityParts.gd")
const G=preload("res://world/city/CityGiga.gd")
const STEEL:=Color("#444c51")
const SLATE:=Color("#383c40")
const IRON:=Color("#262c30")
const OXIDE:=Color("#475157")
const CAST:=Color("#737c81")
const BONE:=Color("#a0a9aa")
const JADE:=Color("#536c71")
const FOG:=Color("#cbddd5")
const HOT:=Color("#c6d4cf")
const M:=Parts.METAL
const L:=Parts.LAMP
const T:=Parts.PANEL
const U:=Vector3.UP
const AXIS_Y:=1057.0
const PITCH:=6
const FLOOR:=880.0

static func on() -> bool:
	return C.FACADE_V5 and C.V6_LANDMARKS

static func pick(k:Vector2i,n:int,salt:int)->float:
	return float(P.h5(k.x,k.y,n,8600+salt)%100003)/100003.0

static func plan(k:Vector2i)->Dictionary:
	if posmod(k.x,PITCH)!=0 or posmod(k.y,PITCH)!=0: return {}
	if k!=Vector2i.ZERO and pick(k,0,0)>C.V6_STATION_CHANCE:return {}
	# Ограничиваем отбор локальным сектором. Не трогаем оба авторских ориентира.
	var sites:Array=[]
	for dx in range(-2,3):
		for dz in range(-2,3):
			var kk:=k+Vector2i(dx,dz)
			if G.is_site(kk):return {}
			var l:=P.lot(kk)
			if l.is_empty() or l.top<FLOOR-84.0:continue
			var rect:=Rect2()
			for v:Dictionary in l.vols:
				if v.hi<FLOOR-84.0 or v.lo>AXIS_Y+65.0:continue
				rect=v.rect if rect.size==Vector2.ZERO else rect.merge(v.rect)
			if rect.size!=Vector2.ZERO:sites.append([kk,rect])
	var best:={}
	var score:=-1.0
	# Если четырёх межбашенных позиций нет, пробуем меньший раструб над крышей.
	for quadrant in 5:
		if quadrant==4 and not best.is_empty():break
		var mid:=(Vector2(k)+Vector2(-0.5 if quadrant&1 else 0.5,-0.5 if quadrant&2 else 0.5))*C.LOT
		var radius:=lerpf(224.0,262.0,pick(k,quadrant,1))
		if quadrant==4:
			mid=Vector2(k)*C.LOT
			radius=185.0
		if G.blocks(Rect2(mid-Vector2.ONE*535.0,Vector2.ONE*1070.0)):continue
		for pair:Array in sites:
			var rect:Rect2=pair[1]
			var d:=mid.distance_to(mid.clamp(rect.position,rect.end))
			radius=minf(radius,d-54.0)
		if radius<163.0:continue
		var mounts:Array=[]
		for pair:Array in sites:
			var kk:Vector2i=pair[0]
			var l:=P.lot(kk)
			if l.top<AXIS_Y+60.0 or l.get("colossus",false) or C.PINNED_LOTS.has(kk):continue
			var anchor:=P.rect_at(l,AXIS_Y).get_center()
			var reach:=anchor.distance_to(mid)
			if reach>585.0 or reach<radius+37.0:continue
			var dir:=(anchor-mid).normalized()
			var path_start:=mid+dir*radius*0.82
			var clear:=true
			for other:Array in sites:
				if other[0]==kk:continue
				var box:Rect2=(other[1] as Rect2).grow(36.0)
				var volume:=AABB(Vector3(box.position.x,-1,box.position.y),Vector3(box.size.x,2,box.size.y))
				if volume.intersects_segment(Vector3(path_start.x,0,path_start.y),Vector3(anchor.x,0,anchor.y))!=null:
					clear=false
					break
			if clear: mounts.append([reach,anchor,dir,kk])
		mounts.sort_custom(func(a,b):return a[0]<b[0])
		var chosen:Array=[]
		for item:Array in mounts:
			if chosen.any(func(a):return (a[2] as Vector2).dot(item[2])>0.50):continue
			chosen.append(item)
			if chosen.size()==4:break
		if chosen.size()<2:continue
		if chosen.size()==2 and chosen[0][2].dot(chosen[1][2])>-0.30:continue
		var value:=radius+chosen.size()*27.0
		if value>score:
			score=value
			best={"origin":Vector3(mid.x,AXIS_Y,mid.y),"radius":radius,"anchors":chosen,"key":k,
				"count":24+4*(P.h5(k.x,k.y,0,8602)%3),"yaw":pick(k,0,3)*TAU,"bore":lerpf(0.26,0.36,pick(k,1,4))}
	return best

static func build(p:Parts,k:Vector2i,near:bool)->void:
	if not on():return
	var prev:=p.collide
	var a:=plan(k)
	if not a.is_empty():
		# ChunkJob keeps the long spans. Shorter pieces stream with DetailCollision.
		p.collide=near and prev
		station(p,a,near)
	p.collide=false
	if P.is_colossus(k) and not G.is_site(k):resonator(p,k,near)
	p.collide=prev

## Формируем действительную открытую кольцевую полость. Один модуль состоит из
## пары хорд и ребра. Количество несущих сегментов сохраняется в обоих LOD.
static func hoop(p:Parts,o:Vector3,x:Vector3,z:Vector3,r:float,w:float,h:float,n:int,col:Color,kind:float,yaw:=0.0)->void:
	var y:=z.cross(x).normalized()
	var length:=(r+w*0.5)*2.0*tan(PI/n)+0.12
	for i in n:
		var a:=yaw+TAU*i/n
		var ray:=x*cos(a)+z*sin(a)
		var tangent:=ray.cross(y)
		p.beam_xf(Transform3D(Basis(ray,y,tangent),o+ray*r),Vector3(w,h,length),col,kind)

static func band(p:Parts,o:Vector3,r:float,dy:float,w:float,h:float,n:int,col:Color,kind:float,yaw:float)->void:
	hoop(p,o+U*dy,Vector3.RIGHT,Vector3.BACK,r,w,h,n,col,kind,yaw)

static func station(p:Parts,a:Dictionary,near:bool)->void:
	var o:Vector3=a.origin
	var k:Vector2i=a.key
	var r:=float(a.radius)
	var bore:=float(a.bore)*r
	var n:=int(a.count)
	var yaw:=float(a.yaw)
	var structural:=p.collide
	var stone:=CAST.lerp(Color("#5e6869"),pick(k,3,11))
	# Внешняя обойма, верхний привод, спуск к открытому зеву.
	band(p,o,r*0.918,-5.0,r*0.156,46.0,n,stone,0,yaw)
	band(p,o,r*0.923,-29.0,r*0.178,6.5,n,SLATE,M,yaw)
	band(p,o,r*0.920,20.0,r*0.183,4.8,n,BONE,0,yaw)
	band(p,o,r*0.764,-21.0,r*0.173,25.5,n,IRON,M,yaw)
	band(p,o,r*0.672,-40.0,r*0.081,38.0,n,STEEL,M,yaw)
	band(p,o,r*0.57,-66.0,r*0.155,31.0,n,stone,0,yaw)
	band(p,o,r*0.498,-86.0,r*0.068,14.0,n,IRON,M,yaw)
	band(p,o,(bore+r*0.49)*0.5,-95.0,r*0.49-bore,30.0,n,SLATE,M,yaw)
	band(p,o,bore+6.0,-119.0,14.0,28.0,n,STEEL,M,yaw)
	band(p,o,bore+5.6,-132.0,16.0,4.6,n,OXIDE,M,yaw)
	for arm:Array in a.anchors:
		var target:Vector2=arm[1]
		var end:=Vector3(target.x,o.y,target.y)
		var ray:=(end-o).normalized()
		var axis:=ray.cross(U)
		var start:=o+ray*r*0.925
		var dist:=start.distance_to(end)
		p.beam(start,end,32.0,29.0,stone,0)
		p.beam(start-U*14.0,end-U*14.0,43.0,6.0,SLATE,M)
		# Keep the underside at +12.5. A 25 cm step meets the +22.4 lip.
		p.beam(start+U*17.325,end+U*17.325,36.0,9.65,CAST,0)
		for side:float in [-1.0,1.0]:
			var v:=axis*side*19.0
			p.tube(start+v+U*6.0,end+v+U*6.0,3.9,OXIDE if side>0 else STEEL)
			p.beam(start+v-U*8.0,end+v-U*8.0,4.0,7.0,STEEL,M)
			p.beam(start+v*1.45-U*25.0,start.lerp(end,0.48)+v+U*11.0,6.0,8.0,CAST,0)
		if near:
			p.collide=false
			for j in range(0,int(dist),18):
				p.beam(start+ray*j-axis*21.0-U*17.0,start+ray*j+axis*21.0-U*17.0,1.8,3.2,IRON,M)
				p.box(start+ray*j-U*18.7,Vector3(4.0,0.57,2.3),FOG,L)
			p.collide=structural
	for i in n:
		var ang:=yaw+TAU*i/n
		var v:=Vector3(cos(ang),0.0,sin(ang))
		var t:=v.cross(U)
		var primary:=i%4==0
		var col:=BONE if primary else stone
		var outer:=o+v*(r*0.96)
		var inner:=o+v*(bore+5.6)
		var pivot:=o+v*r*0.64
		p.beam(outer-U*22.0,pivot-U*60.0,12.0 if primary else 7.6,16.0,col,0)
		p.beam(pivot-U*53.0,inner-U*116.0,8.8 if primary else 5.2,10.0,STEEL,M)
		p.beam(outer-U*13.0,outer+v*0.058*r-U*13.0,14.0 if primary else 7.0,51.0,SLATE,M)
		var tube:=o+v*r*0.774
		var ht:=33.0+pick(k,i,13)*35.0
		if primary:ht=maxf(ht,55.0)
		if i%4!=2:
			p.drum(tube-U*ht,7.6,ht+11.0,STEEL if primary else SLATE,M)
			p.drum(tube-U*ht,8.2,3.3,OXIDE,M)
			if primary or near:
				var lip:=tube-U*(ht+10.4)
				p.drum(tube-U*(ht+10.0),5.9,10.0,IRON,M)
				p.drum(lip,4.5,0.5,STEEL,M)
				if primary:
					# Open with the passing 42 s signal, then let the jet decay.
					p.exhaust(lip,-U*(75.0+ht*0.4),pick(k,i,67),42.0,42.0*i/n)
		if i%3!=0:
			p.beam(inner-U*130.0-v*8.9-t*4.4,inner-U*130.0-v*8.9+t*4.4,1.1,2.6,HOT,L)
		# A recessed travelling light remains readable from below the station.
		p.collide=false
		var socket:=o+v*(r*0.866)-U*34.4
		p.beam(socket-t*8.0,socket+t*8.0,6.0,5.2,IRON,M)
		p.beam(socket-t*6.9-U*2.9,socket+t*6.9-U*2.9,4.7,1.1,HOT,9.0)
		p.boxes[-1][2].a=float(i)/n
		p.collide=structural
		if not near:continue
		p.collide=false
		for sg:float in [-1.0,1.0]:
			var off:=t*sg*6.6
			p.tube(outer+off-U*29.0,pivot+off-U*68.0,1.27,IRON)
			p.tube(pivot+off-U*68.0,inner+off-U*121.0,1.01,OXIDE if sg<0 else STEEL)
		var tip:=inner-v*8.3
		p.tube(tip-U*123.0,tip-U*76.0,1.6,IRON)
		p.collide=structural
		var plate:=o+v*(r*1.005)
		if primary:
			p.beam(plate-U*20.0,plate+U*33.0,6.8,9.0,OXIDE,M)
			p.tube(plate+U*25.0,plate+U*41.0,2.1,STEEL)
			p.box(plate+U*41.0,Vector3(2.8,1.1,2.8),HOT,L)
		p.collide=false
		for j in 3:
			var center:=plate+v*0.66+t*(j-1)*10.0+U*6.0
			p.beam(center-t*4.9,center+t*4.9,1.4,5.4,IRON,M)
			if (i+j)%4==0:p.beam(center+v*0.95-t*3.1,center+v*0.95+t*3.1,0.8,0.82,FOG,L)
		p.collide=structural
		if i%4!=2:
			for j in 3:p.drum(tube-U*(ht-6.0-j*7.0),7.96,1.36,IRON,M)
	if near:
		band(p,o,r*0.995,-19.0,4.5,2.9,n,OXIDE,M,yaw)
		band(p,o,r*0.653,-65.0,5.1,5.1,n,IRON,M,yaw)
		band(p,o,r*0.495,-105.0,5.0,5.0,n,STEEL,M,yaw)
		band(p,o,bore+3.0,-119.0,11.6,2.6,n,OXIDE,M,yaw)

	# Устье видно с обычной галереи. Грузовые люльки и их подвесы дают
	# понятную шкалу на фоне обода в несколько сотен метров.
	for sg:float in [-1.0,1.0]:
		var line:=Vector3(cos(yaw),0,sin(yaw))
		var cross_axis:=line.cross(U)
		var rail:=o+cross_axis*bore*sg*0.72-U*108.0
		var vec:=line*(bore*0.76)
		p.beam(rail-vec,rail+vec,4.5,3.0,IRON,M)
		if near:
			for j in range(-3,4):
				var bar:=rail+vec*j/4.0
				p.box(bar+U*1.76,Vector3(1.2,0.72,1.2),FOG,L)
		if C.DISTRICT_EVENTS:
			p.ring_tracks.append({"rail":rail,"axis":line,"bore":bore,"side":sg,"center":o})
		elif near:
			var cab:=rail+vec*sg*0.28-U*(26.0 if sg>0 else 45.0)
			p.collide=false
			for side:float in [-1.0,1.0]:
				p.tube(rail+vec*sg*0.28+line*side*4.4,cab+line*side*4.4,0.37,STEEL)
			p.collide=structural
			p.beam(cab-line*5.5,cab+line*5.5,7.4,8.8,OXIDE,M)
			p.beam(cab-line*6.0-U*4.1,cab+line*6.0-U*4.1,8.8,1.8,SLATE,M)
			p.beam(cab-line*3.5-U*5.1,cab+line*3.5-U*5.1,0.77,0.65,HOT,L)
	if near:
		for dy:float in [23.2,25.15]:
			band(p,o,0.888*r,dy,1.4,1.65,n,STEEL,M,yaw)
		band(p,o,0.62*r,-60.0,5.1,2.4,n,OXIDE,M,yaw)
		for j in n:
			var ang:=yaw+TAU*j/n
			var ray:=Vector3(cos(ang),0,sin(ang))
			var tan_axis:=ray.cross(U)
			var toe:=o+ray*r*0.916+U*22.0
			p.beam(toe-ray*17.0,toe+ray*17.0,4.0,2.4,SLATE,M)
			if j%3==1:
				for s:float in [-1.0,1.0]:
					var anchor:=toe+tan_axis*8.0*s
					var cross_pt:=anchor-ray*50.0-U*35.0
					p.tube(anchor,cross_pt,3.2,STEEL)
					p.tube(anchor+U*2.0,cross_pt+U*2.0,1.54,OXIDE)
					p.drum(anchor-U*4.0,4.2,7.5,IRON,M)
			if j%5==2:
				var c:=toe-U*59.0+ray*8.0
				p.beam(c-tan_axis*17.0,c+tan_axis*17.0,12.6,11.0,CAST,0)
				var win:=c+ray*6.54
				p.beam(win-tan_axis*14.0,win+tan_axis*14.0,1.1,5.8,IRON,M)
				for b in 6:
					var mid:=win+ray*0.68+tan_axis*(b-2.5)*4.3
					p.beam(mid-tan_axis*1.78,mid+tan_axis*1.78,0.62,1.15,FOG if b==1 or b==3 else STEEL,L if b==1 or b==3 else M)
				for t:float in [-1.0,1.0]:
					var lower:=c+tan_axis*t*14.0
					p.tube(lower,lower-U*32.0,0.49,STEEL)
				p.beam(c-tan_axis*15.0-U*32.0,c+tan_axis*15.0-U*32.0,4.6,3.1,OXIDE,M)
				p.box(c-U*33.8,Vector3(3.0,0.9,1.6),HOT,L)


## Арочный тракт. Берём лишь верхнюю связь каждой пары. Арка опирается
## на балку, нижняя цепь подвесов имеет нерегулярные пропуски.
static func spine(p:Parts,key:Vector2i,link:Dictionary,links:Array,near:bool)->void:
	var w:=float(link.w)
	var d:=float(link.d)
	var span:=float(link.to)-float(link.from)
	if span<438.0 or link.y<1290.0:return
	for other:Dictionary in links:
		if other.axis==link.axis and other.y>link.y:return
	var prev:=p.collide
	p.collide=false
	var v:=Vector3.RIGHT if link.axis==0 else Vector3.BACK
	var side:=Vector3.BACK if link.axis==0 else Vector3.RIGHT
	var o:Vector3=v*link.from+U*link.y+side*link.lat
	var rise:=clampf(span*lerpf(0.18,0.31,pick(key,link.axis,32)),97.0,249.0)
	var n:=clampi(roundi(span/32.0),14,34)
	var skew:=pick(key,link.axis,33)*0.38-0.19
	for sign_f:float in [-1.0,1.0]:
		var root:=o+side*w*sign_f*0.45
		var last:=root+v*(span*0.055)
		for j in range(1,n+1):
			var t:=float(j)/n
			var y:=4.0*t*(1.0-t)*rise*(1.0+(2.0*t-1.0)*skew)
			var foot:=root+v*span*(0.055+0.89*t)
			var point:=foot+U*y-side*(w*sign_f*y/rise*0.16)
			p.beam(last-(point-last).normalized(),point,10.0,14.8,CAST,0)
			if j<n:
				p.tube(foot,point,2.2 if j%5 else 4.5,STEEL)
				if sign_f>0 and j%2==0:p.beam(point,point-side*w*(0.9-0.32*y/rise),4.2,5.4,SLATE,M)
			if near:
				p.tube(last+U*7.3,point+U*7.3,1.6,OXIDE)
				p.tube(last-U*6.4,point-U*6.4,2.2,SLATE)
				if j<n:p.beam(last,foot,2.9,2.9,STEEL,M)
			last=point
	# Трубная линия и несущие короба идут между рядами ёмкостей.
	for sg:float in [-1.0,1.0]:
		var tube:=o+side*sg*(w*0.5+2.6)-U*d*0.25
		p.tube(tube,tube+v*span,3.5,OXIDE if sg>0.0 else STEEL)
		if near:
			for i in range(1,n):
				var c:=tube+v*span*i/n
				p.tube(c-v,c+v,4.37,IRON)
				p.beam(c-U*4.0,c+U*6.0,2.21,4.2,STEEL,M)
	var cut:=float(link.y)-1184.0
	for other:Dictionary in links:
		if other.axis==link.axis and other.y<link.y:
			cut=minf(cut,float(link.y)-float(other.y)-float(other.d)*0.5-12.0)
	for i in range(2,n-1):
		if i%5==0 or pick(key,i,63)<0.43: continue
		var q:=o+v*span*(0.055+0.89*i/n)-U*d*0.47
		var h:=minf(cut-d*0.5,lerpf(35.0,114.0,pick(key,i,31)))
		if h<24.0:continue
		var bottom:=q-U*h
		p.tube(q,bottom,7.6,SLATE)
		p.drum(bottom,9.2,h*0.52,CAST,M)
		p.drum(bottom-U*1.6,9.6,4.8,STEEL,M)
		if not near:continue
		p.drum(bottom-U*5.0,4.8,3.5,IRON,M)
		p.drum(bottom-U*5.6,2.7,0.7,HOT,L)
		for s:float in [-1.0,1.0]:p.tube(q+side*s*8.8,bottom+side*s*8.8,1.04,OXIDE)
	p.collide=prev

## Пневматическая батарея на грани колосса. Свободный диапазон над ярусами
## выбирается по фактическим высотам всех приходящих к этой грани связей.
static func mouth(k:Vector2i)->Dictionary:
	if not P.is_colossus(k) or G.is_site(k):return {}
	var s:=P.PX if absi(k.x)>=absi(k.y) else P.PZ
	if (s.x*k.x+s.y*k.y)>0:s=-s
	var axis:=0 if s.x!=0 else 1
	var blocked:Array[Vector2]=[]
	for j in range(0,1) if s.x+s.y>0 else range(1,5):
		for lk:Dictionary in P.high_links(k+j*s):
			if lk.axis!=axis:continue
			var center:=Vector2(k)*C.LOT
			var p:=center.x if axis==0 else center.y
			if p<lk.from-220.0 or p>lk.to+220.0:continue
			blocked.append(Vector2(lk.y-175.0,lk.y+52.0))
	var room:=P.subtract_bands(Vector2(1115.0,C.COLOSSUS_TOP-120.0),blocked)
	var width:=0.0
	var at:=0.0
	for rg:Vector2 in room:
		if rg.y-rg.x>width:
			width=rg.y-rg.x
			if width>=450.0:
				at=clampf(1430.0+pick(k,0,41)*180.0,rg.x+218.0,rg.y-218.0)
				break
	if width<450.0:return {}
	var r:=P.rect_at(P.lot(k),at)
	var normal:=Vector3(s.x,0,s.y)
	var face:=Vector3(r.get_center().x,at,r.get_center().y)
	var span:=r.size.x if s.x else r.size.y
	var origin:=face+normal*(span*0.5+85.0)
	return {"o":origin,"n":normal,"r":lerpf(107.0,142.0,pick(k,0,42))}

static func resonator(p:Parts,k:Vector2i,near:bool)->void:
	var q:=mouth(k)
	if q.is_empty():return
	var o:Vector3=q.o
	var front:Vector3=q.n
	var r:=float(q.r)
	var x:=front.cross(U)
	var n:=32
	# Смотровая ферма с тремя сигналами под машиной.
	var walk:=o+front*11.0-U*(r+17.0)
	p.beam(walk-x*r*0.65,walk+x*r*0.84,16.0,6.4,SLATE,M)
	for j in 11:
		var pos:=walk+x*r*(-0.62+j*0.14)
		p.beam(pos,pos-front*103.0+U*13.0,4.3,4.8,STEEL,M)
		if j%4==1:p.beam(pos-x*5.0-U*3.6,pos+x*5.0-U*3.6,1.7,1.0,FOG,L)
		if near:
			p.tube(pos+front*7.5,pos+front*7.5+U*6.5,0.57,OXIDE)
	for sg:float in [-1.0,1.0]:
		for j in 4:
			var base:=o+x*sg*(r*1.04+23.0*j)-front*(70.0+j*25.0)
			var top:=base+U*lerpf(220.0,1040.0,pick(k,j+int(sg)*22,44))
			var foot:=base-U*lerpf(114.0,248.0,pick(k,j+int(sg)*22,45))
			p.tube(foot,top,12.9,STEEL if j%2 else CAST)
			p.drum(top-U*9.0,15.0,12.0,IRON,M)
			p.drum(foot,15.4,13.0,OXIDE,M)
			for i in 6:
				var c:=foot.lerp(top,(i+0.5)/6.0)
				p.drum(c,14.8,5.0,SLATE,M)
				p.beam(c,c-x*sg*(110.0+j*23.0),6.6,8.0,IRON,M)
			if near:
				p.tube(foot+front*14.0,top+front*14.0,1.9,OXIDE)
			if near or j==0:
				p.drum(top+U*3.0,9.5,1.5,IRON,M)
			if j==0:
				# Only the first stack on either side is outside the tower wall.
				var timing:=pick(k,int(sg),69)
				p.exhaust(top+U*4.5,U*(151.0+timing*43.0),timing,37.0+timing*12.0,timing*36.0)
		p.beam(o+x*sg*r*0.66-U*0.70*r,o-front*131.0+x*sg*r*0.41-U*191.0,22.0,31.0,CAST,0)
	p.tube(o-front*116.0,o-front*37.0,r*0.86,SLATE)
	p.tube(o-front*40.0,o-front*28.0,r*0.847,Color("#11171b"))
	hoop(p,o-front*42.0,x,U,r*0.902,r*0.206,104.0,n,CAST,0)
	hoop(p,o+front*8.0,x,U,r*0.918,r*0.196,9.0,n,STEEL,M)
	hoop(p,o+front*12.0,x,U,r*0.814,r*0.045,8.0,n,OXIDE,M)
	hoop(p,o-front*9.0,x,U,r*0.672,r*0.086,12.0,n,IRON,M)
	p.tube(o-front*36.0,o+front*9.0,r*0.32,STEEL)
	p.tube(o+front*9.0,o+front*14.0,r*0.244,IRON)
	p.tube(o+front*14.0,o+front*14.6,r*0.081,OXIDE)
	for i in n:
		var a:=TAU*i/n
		var v:=x*cos(a)+U*sin(a)
		var t:=x*(-sin(a))+U*cos(a)
		var b:=o+v*r*0.30-front*14.0
		var end:=o+v*r*0.795+t*r*0.132-front*8.0
		p.beam(b,end,10.0,9.0,STEEL if i%4 else SLATE,M)
		# Два смещения от середины лопасти к оси. Не зависят от положения чанка.
		var delta:=o-(b+end)*0.5
		p.boxes[-1][2]=Color(10.0 if front.x!=0 else 11.0,delta.z if front.x!=0 else delta.x,delta.y,1.0 if front.x+front.z>0 else -1.0)
		p.beam(o+v*r*0.91-front*75.0,o+v*r*1.05+front*15.0,8.0,10.0,CAST if i%4 else OXIDE,0)
		if i%4!=0: continue
		p.beam(o+v*r*0.26+front*6.0,o+v*r*0.887+front*12.0,5.0,6.2,SLATE,M)
		var edge:=o+v*r*0.795+front*16.0
		p.beam(edge-t*6.0,edge+t*6.0,1.35,1.46,HOT,L)
		if near:
			p.tube(b-U*3.5,end-U*3.5,1.64,IRON)
			p.tubes[-1][2]=Color(10.0 if front.x!=0 else 11.0,delta.z if front.x!=0 else delta.x,delta.y+3.5,1.0 if front.x+front.z>0 else -1.0)
			p.tube(edge+v*12.0,edge+v*12.0+front*4.0,4.3,SLATE)
