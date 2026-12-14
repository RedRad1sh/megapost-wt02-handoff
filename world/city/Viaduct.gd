extends "res://world/city/CivilWorks.gd"
## Кровля коробчатой балки грузового моста. Два входа со старого настила.
## Единственный владелец, как у CityBuild._bridge_slab. Длинные пролёты оставляем сценарию.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")

static func plan(b:Dictionary) -> Dictionary:
	if b.long or C.V9_VIADUCT_PERCENT<=0 or b.a in C.PINNED_LOTS or b.b in C.PINNED_LOTS: return {}
	var k:Vector2i=b.a
	var s:Vector2i=b.b-k
	var roll:=P.h5(k.x,k.y,int(b.t)*2+int(b.axis),9317)
	var length:=float(b.to)-float(b.from)
	if length<97.0 or roll%100>=C.V9_VIADUCT_PERCENT: return {}
	if not P.strut(k,s,b.t).is_empty(): return {}
	for pair in [[k,s],[b.b,-s]]:
		var lot:=P.lot(pair[0])
		if lot.get("colossus",false) or P._drum_blocks(pair[0],pair[1],b.y): return {}
	var side:=Vector2i(s.y,s.x)*(1 if (roll>>10)%2==0 else -1)
	var x:=Vector3(s.x,0,s.y)
	var z:=Vector3(side.x,0,side.y)
	var origin:=x*float(b.from)+Vector3.UP*float(b.y)+Vector3(s.y,0,s.x)*float(b.lateral)+z*float(b.width)*0.5
	var mid:float=length*(0.43+0.01*((roll>>7)%15))
	var wall:bool=(roll>>9)%3==0
	var gap:=9.4 if wall else C.V7_JUMP+0.18*((roll>>12)%5)
	var width:=7.4+0.6*((roll>>4)%5)
	var level:=4.75+0.55*((roll>>15)%4)
	var entry:=10.0+float((roll>>5)%6)
	var exit:=length-10.0-float((roll>>17)%6)
	return {"origin":origin,"side":side,"x":x,"z":z,"t":b.t,"roll":roll,"length":length,
		"level":level,"width":width,"wall":wall,"joint":mid,"gap":gap,"entry":entry,"exit":exit,
		"gates":[Vector2(b.from+entry-3.4,b.from+entry+3.4),Vector2(b.from+exit-3.4,b.from+exit+3.4)],
		"tone":P.lot(k).tint.lerp(P.lot(b.b).tint,0.5)}

func build() -> void:
	var old:=mesh.collide
	mesh.collide=false
	var w:=float(q.width)
	var y:=float(q.level)
	var run:=y*1.94
	var first:float=q.entry+4.0
	var last:float=q.exit-4.0
	var a:float=q.joint-q.gap*0.5
	var b:float=q.joint+q.gap*0.5
	# Обе лестницы опираются на поперечины старой фермы. Пустота между крышами
	# видна с нижней дороги и не закрывается невидимой коллизией.
	for p:float in [q.entry,q.exit]:
		block(p-4.0,p+4.0,-1.35,0,0,w,stone,Parts.DECK)
		block(p-4.0,p+4.0,0,0.85,w-0.44,w,cast)
		var xx:=p-4.0 if p==q.entry else p+3.5
		block(xx,xx+0.5,0,0.98,0.1,w-0.44,cast)
		for offset:float in [-2.7,2.7]:
			_brace(p+offset,w,-1.35)
	flight(Vector3(first,0,w*0.5),Vector3(first+run,y,w*0.5),w)
	flight(Vector3(last,0,w*0.5),Vector3(last-run,y,w*0.5),w)
	for interval:Vector2 in [Vector2(first+run,a),Vector2(b,last-run)]:
		var lo:=interval.x
		var hi:=interval.y
		block(lo,hi,y-1.08,y,0,w,stone,Parts.DECK)
		block(lo,hi,-3.0,y-1.08,0.46,w-0.9,shadow)
		block(lo,hi,-3.7,-3.0,0.08,w-0.48,cast)
		# Наружный край кровли — водоотвод и крышки секций, без ступенек под ногами.
		if close:
			for z0:float in [0.39,w-0.58]:
				block(lo,hi,y,y+0.024,z0,z0+0.16,STEEL,Parts.METAL,false)
			var drain:=lo if lo>q.joint else hi-0.59
			block(drain,drain+0.59,y,y+0.021,0.68,w-0.62,SEAL,Parts.METAL,false)
			for j in 4:
				var seam:=drain+0.03+j*0.15
				block(seam,seam+0.064,y+0.021,y+0.042,0.68,w-0.62,stone,Parts.METAL,false)
		var n:=maxi(1,roundi((hi-lo)/11.0))
		for i in n:
			var x:=lerpf(lo,hi,(i+0.5)/n)
			_brace(x,w,-3.7)
			# Вынесенное ребро связывает короб с нижним поясом.
			block(x-0.58,x+0.58,-4.05,y-0.43,w-0.53,w+0.38,cast)
			if not close: continue
			var r:=(hi-lo)*0.42/n
			block(x-r,x+r,1.15,y-1.47,0.28,0.46,SEAL,Parts.DARK,false)
			block(x-r,x-r+0.55,0.6,y-1.08,0.02,0.28,cast)
			block(x-r+0.57,x+r,y-1.99,y-1.7,0.11,0.28,STEEL,Parts.METAL,false)
			if (q.roll+i)%3==0:
				block(x-0.83,x+0.83,y-1.62,y-1.51,0.12,0.28,COLD,Parts.LAMP,false)
			block(x-r,x+r,0.7,y-1.11,w-0.9,w-0.54,STEEL,Parts.PANEL,false)
	# На части пролётов крайняя стенка продолжается над разрывом для бега.
	var start:=a-minf(13.0,a-first-run)
	var finish:=b+minf(13.0,last-run-b)
	if q.wall:
		block(start,finish,-2.8,y+5.4,w,w+2.25,cast)
		block(start,finish,y+5.4,y+6.05,w-0.8,w+2.6,shadow)
		# Внутренняя плоскость ровная для бега. Обратная сторона открыта в город.
		block(start+0.5,finish-0.5,-2.16,y+4.96,w+2.25,w+2.52,SEAL,Parts.DARK)
		var bays:=maxi(2,roundi((finish-start)/7.0))
		var pitch:=(finish-start-1.0)/bays
		for i in bays:
			var x:=start+0.5+i*pitch
			block(x,x+1.6,-3.1,y+5.4,w+2.52,w+3.62,stone)
			block(x+1.6,x+pitch,-2.16,y-1.52,w+2.52,w+3.09,shadow)
			if close:
				for j in 5:
					var v:=y-1.1+j*1.17
					block(x+1.6,x+pitch,v,v+0.38,w+2.52,w+3.27,STEEL,Parts.METAL,false)
		if close:
			block(start+0.3,finish-0.3,y+3.95,y+4.26,w-0.12,w,SEAL,Parts.DARK,false)
			for x:float in [start+1.6,finish-1.6]:
				block(x-0.84,x+0.84,y+4.02,y+4.2,w-0.17,w-0.12,COLD,Parts.LAMP,false)
	else:
		# Глубокие асимметричные упоры у деформационного шва.
		for x:float in [a-2.2,b+2.2]:
			var height:=y+(3.8 if x<a else 1.15)
			block(x-1.5,x+1.5,-4.65,height,w-1.08,w+1.18,cast)
			block(x-1.18,x+1.18,height,height+0.27,w-0.83,w+1.11,STEEL,Parts.METAL)
	# Сопряжение лестниц с телом фермы и торцевые экраны.
	for edge:Vector2 in [Vector2(first,1.0),Vector2(last,-1.0)]:
		for i in 2:
			var x:=edge.x+edge.y*run*(0.22+0.52*i)
			var top:=y*(0.22+0.52*i)-1.0
			block(x-0.63,x+0.63,-3.25,top,0.36,w-0.36,shadow)
			_brace(x,w,-3.25)
	mesh.collide=old

func _brace(x:float,w:float,top:float) -> void:
	block(x-0.74,x+0.74,top-1.1,top,-1.2,w-0.3,shadow)
	slope(Vector3(x,top-4.5,-0.98),Vector3(x,top-1.0,w-1.05),1.08,0.83,cast)
