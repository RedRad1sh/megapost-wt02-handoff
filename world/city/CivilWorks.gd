extends RefCounted
## Местные оси могут быть зеркальными. В MultiMesh и физику пишем только правые базисы.
const Parts := preload("res://world/city/CityParts.gd")
const F := preload("res://world/city/FacadeV5.gd")
const STEEL := Color("#485157")
const SEAL := Color("#242e33")
const COLD := Color("#c2d4d7")
var mesh:Parts
var shapes:Array
var close:bool
var q:Dictionary
var cast:Color
var shadow:Color
var stone:Color

func _init(p:Parts, solids:Array, plan:Dictionary, near:bool):
	mesh=p
	shapes=solids
	close=near
	q=plan
	cast=q.tone
	shadow=cast.darkened(0.26)
	stone=cast.lightened(0.12)

func point(v:Vector3) -> Vector3:
	return q.origin+q.x*v.x+Vector3.UP*v.y+q.z*v.z

func block(a:float,b:float,lo:float,hi:float,left:float,right:float,col:Color,kind:=Parts.CONCRETE,hard:=true) -> void:
	var size:Vector3=q.x.abs()*(b-a)+Vector3.UP*(hi-lo)+q.z.abs()*(right-left)
	assert(size.x>0 and size.y>0 and size.z>0)
	var pos:=point(Vector3(a+b,lo+hi,left+right)*0.5)
	mesh.box(pos,size,col,kind)
	if close and hard:
		shapes.append([size,Transform3D(Basis.IDENTITY,pos)])

func slope(a:Vector3,b:Vector3,width:float,thick:float,col:Color,hard:=true) -> void:
	var v:=point(b)-point(a)
	var basis:=Basis.looking_at(v.normalized(),Vector3.UP,true)
	var xf:=Transform3D(basis,(point(b)+point(a)-basis.y*thick)*0.5)
	var size:=Vector3(width,thick,v.length())
	mesh.beam_xf(xf,size,col,Parts.CONCRETE)
	if close and hard: shapes.append([size,xf])

## Одна гладкая коллизия на марш. Ступени и утолщённые кромки видны вблизи.
func flight(a:Vector3,b:Vector3,w:float) -> void:
	slope(a,b,w,0.82,shadow)
	var along:=(b-a)*Vector3(1,0,1)
	var cross:=along.normalized().cross(Vector3.UP)
	for side in [-1,1]:
		var shift:=cross*float(side)*(w*0.5-0.18)+Vector3.UP*0.78
		slope(a+shift,b+shift,0.38,1.66,cast)
	if not close: return
	var n:=ceili((b.y-a.y)/0.174)
	var step:=(b-a)/n
	var size:Vector3=q.x.abs()*absf(step.x)+q.z.abs()*absf(step.z)+Vector3.UP*(step.y+0.12)
	size+=(q.x.abs()*absf(cross.x)+q.z.abs()*absf(cross.z))*(w-0.72)
	for i in n:
		mesh.box(point(a+step*(i+0.5)-Vector3.UP*0.06),size,stone,Parts.DECK)

func court() -> void:
	var old:=mesh.collide
	mesh.collide=false
	var length:=float(q.length)
	var w:=float(q.width)
	var h:=float(q.height)
	var deck:=float(q.level)
	var run:=deck*1.72
	var start:float=q.start
	var end:float=q.end
	var a:float=q.a
	var b:float=q.b
	var depth:float=q.depth
	var apron:=6.0
	flight(Vector3(1.6,0,3.8),Vector3(start,deck,3.8),apron)
	if q.corner:
		# Вторая лестница выходит под прямым углом прямо на огибающую галерею.
		flight(Vector3(length-5,0,depth+run),Vector3(length-5,deck,depth),apron)
	else:
		flight(Vector3(length-1.6,0,3.8),Vector3(end,deck,3.8),apron)
	for span:Vector2 in [Vector2(start,a),Vector2(b,end)]:
		block(span.x,span.y,deck-1.14,deck,0,depth,stone,Parts.DECK)
		block(span.x,span.y,deck-2.1,deck-1.14,0,depth*0.62,shadow)
		if close:
			block(span.x+0.06,span.y-0.06,deck-0.52,deck-0.28,depth-0.04,depth+0.08,SEAL,Parts.METAL,false)
			var bays:=maxi(1,roundi((span.y-span.x)/9.0))
			for j in bays:
				var at:=lerpf(span.x,span.y,(j+0.5)/bays)
				block(at-1.46,at+1.46,deck-1.26,deck-1.14,depth-1.05,depth-0.56,SEAL,Parts.METAL,false)
				block(at-1.35,at+1.35,deck-1.29,deck-1.26,depth-0.94,depth-0.69,COLD,Parts.LAMP,false)
				slope(Vector3(at,0.65,0),Vector3(at,deck-1.12,depth*0.84),0.84,0.72,shadow)
	# Цель верхнего марша выбирается до расстановки колонн и моста.
	var overhead:bool=not q.upper.is_empty()
	var upper:float=q.upper.get("y",0.0)
	var cx:float=q.upper.get("x",0.0)
	var count:=maxi(1,floori((length-8.0)/26.0))
	for i in count:
		var x:=8.0+i*(length-16.0)/count
		if overhead and absf(x-cx)<6.0:
			x=cx-6.0 if x<cx else cx+6.0
		var z:=w-2.25
		# Seat the pier in the floor and stop inside the beam, clear of its top.
		block(x-1.65,x+1.65,-0.12,h-2.85,z-1.8,z+1.8,cast)
		block(x-2.32,x+2.32,h-3.3,h,0,w,shadow)
		block(x-2.85,x+2.85,h-4.0,h-3.3,z-3.0,z+2.2,stone)
		if overhead:
			block(x-2.0,x+2.0,upper-2.26,upper-1.26,z-2.85,z+1.95,shadow)
		if close:
			block(x-1.4,x-0.65,0.3,h-4.0,z-1.96,z-1.8,SEAL,Parts.METAL,false)
			block(x-1.3,x-0.75,2.4,2.55,z-2.01,z-1.96,COLD,Parts.LAMP,false)
	if overhead:
		var deep:float=q.upper.z
		var walk:float=q.upper.walk
		block(-2,length-0.25 if q.corner else length+2,upper-1.26,upper,deep,w,cast)
		block(walk-3.2,walk+3.2,upper-1.18,upper,0,deep,cast)
		if q.upper.loop:
			_loop(walk,deep,upper,h)
		else:
			block(walk-3.2,walk-2.75,upper,upper+0.97,0,deep,stone)
		# Наружный край верхней улицы, перед входом остаётся открытая ложа.
		if q.corner:
			block(-1.9,length-1.7,upper,upper+0.86,w-0.34,w,stone)
		block(-2,-1.48,upper,upper+0.97,deep,w-0.36,stone)
		flight(Vector3(cx,deck,depth),Vector3(cx,upper,deep),5.5)
		# Три разрыва ограждения — у лестницы, моста и выхода на консоль.
		var left:=minf(cx,walk)
		var right:=maxf(cx,walk)
		var rail_start:=0.9 if q.upper.loop else -1.48
		if left-3.0>rail_start:
			block(rail_start,left-3,upper,upper+0.87,deep,deep+0.44,stone)
		if right-left>6.0:
			block(left+3,right-3,upper,upper+0.87,deep,deep+0.44,stone)
		block(right+3,length-0.2,upper,upper+0.87,deep,deep+0.44,stone)
		if close:
			block(walk-2.8,walk+2.8,upper-1.27,upper-1.18,deep-2.0,deep-1.72,COLD,Parts.LAMP,false)
			for i in 3:
				var z0:=(5.65 if q.upper.loop else 2.0)+i*1.6
				block(walk-3.28,walk-3.2,upper-0.72,upper-0.36,z0,z0+1.2,SEAL,Parts.DARK,false)
	# Портал вынесен за грань лишь над головой. Пол уже образован вырезом CityBuild.
	block(-2.6,0.0,h-2.6,h,0,w,cast)
	if q.corner:
		block(0,length,h-2.3,h,w,w+2.1,cast)
	else:
		block(length,length+1.8,h-1.8,h,0,w,shadow)
	_relief(length,w,h,deck)
	mesh.collide=old

## Наружная часть кольца подвешена к выносному ригелю. Через открытые
## торцы двора видна высота застройки, под плитой остаётся уличный проход.
func _loop(walk:float,deep:float,y:float,h:float) -> void:
	block(-2.6,walk-3.2,y-0.98,y,0,5.25,cast)
	block(-2.6,0,y-0.98,y,5.25,deep,cast)
	block(-2.6,-2,y-1.11,y,deep,deep+4.0,cast)
	block(walk-3.2,walk-2.75,y,y+0.97,5.25,deep,stone)
	block(-2.6,-2.26,y,y+0.91,0,deep+4.0,stone)
	block(0.45,walk-3.2,y,y+0.91,4.92,5.25,stone)
	for i in 3:
		var at:=lerpf(1.0,deep+2.7,i*0.5)
		block(-2.59,-2.22,y+0.91,h-2.6,at-0.49,at+0.49,STEEL,Parts.METAL)
		if close:
			block(-2.67,-2.59,y-0.97,y+1.53,at-0.53,at+0.53,shadow)
			block(-2.16,-1.91,y-1.09,y-0.98,at-0.55,at+0.55,COLD,Parts.LAMP,false)
	if close:
		block(-2.66,-2.6,y-0.54,y-0.29,0.12,deep+3.9,SEAL,Parts.DARK,false)

func _relief(length:float,w:float,h:float,deck:float) -> void:
	var n:=maxi(2,roundi(length/16.0))
	for back in [false,true]:
		if back and q.corner: continue
		var z:=w if back else 0.0
		var normal:Vector3=-q.z if back else q.z
		var s:=Vector2i(int(normal.x),int(normal.z))
		# Sink panel backs into the core instead of aligning them with slab ends.
		var pos:=point(Vector3(0,0,z))-normal*0.085
		var wall:=F.Wall.new(mesh,s,pos.x if s.x else pos.z,close,cast)
		var lo:=deck+4.0
		if back: lo=0.42
		var hi:=minf(h-0.35,deck+3.4) if back else h-0.35
		for i in n:
			var at:=point(Vector3((i+0.5)*length/n,0,z))
			var motif:int=(q.role+i/2+int(back))%6
			F._panel(wall,at.z if s.x else at.x,pos.y+(lo+hi)*0.5,length/n-0.65,hi-lo,1.25,motif,float((q.roll+i)%17)/17.0,close)
	if close:
		# Независимые полосы настила, без дублирующей поверхности пола.
		for z in [q.depth+0.4,w-2.35]:
			block(0.1,length-0.1,0,0.016,z,z+0.17,STEEL,Parts.METAL,false)
		# Швы опалубки и прерывистая шина на гладкой стене выше зоны касания.
		for i in n:
			var x:=length*(i+0.5)/n
			block(x-0.075,x+0.075,0.12,deck+3.93,-0.016,0.025,STEEL,Parts.METAL,false)
			block(x-2.2,x+2.2,deck+3.3,deck+3.44,0.03,0.14,COLD if i%3==0 else SEAL,Parts.LAMP if i%3==0 else Parts.METAL,false)

	if q.corner:
		# Торец машинного блока над второй лестницей. Рёбра, отдельные ряды
		# световых щелей и вентиляции привязаны к высоте несущего перекрытия.
		block(length-0.45,length,0.15,h-0.45,0.6,w-1.4,SEAL,Parts.DARK)
		var bays:=maxi(2,roundi((w-2.0)/7.0))
		var pitch:=(w-2.0)/bays
		for i in bays:
			var z:=0.6+pitch*i
			block(length-1.6,length-0.45,0.1,h-0.45,z,z+1.25,stone)
			if not close: continue
			for j in 3:
				var at:=deck+0.9+j*(h-deck-2.2)/3.0
				block(length-0.92,length-0.45,at,at+0.83,z+1.25,z+pitch,shadow)
				if (i+j+int(q.role))%4==0:
					block(length-0.63,length-0.45,at+1.04,at+1.24,z+1.6,z+pitch-0.2,COLD,Parts.LAMP,false)
			for j in 5:
				block(length-0.72,length-0.45,1.0+j*0.58,1.22+j*0.58,z+1.25,z+pitch,STEEL,Parts.METAL,false)
