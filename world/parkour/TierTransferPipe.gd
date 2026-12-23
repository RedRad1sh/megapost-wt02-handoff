extends RefCounted
## Соседние галереи разделены 46 м. Каждая площадка принадлежит своему Walk-чанку;
## стояк и его триггер — только верхнему. Старый парапет открывается лишь у площадки.
const Plan := preload("res://world/parkour/TierPipePlan.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Kit := preload("res://world/parkour/FacadeRouteKit.gd")
const Grip := preload("res://world/parkour/DownpipeGrip.gd")

static func build_for_tier(parts:Parts,solids:Array,parent:Node3D,key:Vector2i,tier:int) -> void:
	var high := Plan.at(key,tier)
	if not high.is_empty(): _landing(parts,solids,parent,high,true)
	var low := Plan.at(key,tier+1)
	if not low.is_empty(): _landing(parts,solids,parent,low,false)

static func parapet_gaps(key:Vector2i,tier:int) -> Dictionary:
	var out:Dictionary={}
	for i in 2:
		var s:=Plan.at(key,tier+i)
		if s.is_empty(): continue
		var gate:Vector2 = Plan.UPPER_GATE if i==0 else Plan.LOWER_GATE
		var side:Vector2i=s.side
		if not out.has(side): out[side]=[]
		(out[side] as Array).append(gate+Vector2.ONE*float(s.u))
	return out

static func _landing(parts:Parts,solids:Array,parent:Node3D,s:Dictionary,upper:bool) -> void:
	var k:=Kit.new(); k.parts=parts; k.solids=solids; k.base=s.high_lip if upper else s.low_lip
	k.along=s.along; k.normal=s.normal
	var entries:Array=parent.get_meta(&"pipe_landings",[])
	entries.append({"entry":k._p(2.5,0,0),"rise":(s.low_lip.y-s.high_lip.y)*(1 if upper else -1)})
	parent.set_meta(&"pipe_landings",entries)
	var depth:float=s.v if upper else float(s.v)-float(s.stagger)
	var left:=0.62 if upper else Plan.LOWER_GATE.x
	var right:=Plan.UPPER_GATE.y
	var front:=depth+(1.16 if upper else 1.66)
	k._box(Vector3((left+right)*.5,-.19,(front-.12)*.5),Vector3(right-left,.38,front+.12),Kit.TREAD,Parts.DECK,true)
	# Keep the 12 cm overlap for physics only. The visible tread starts at
	# the gallery lip, so the two floors never draw on the same plane.
	var ext:=k.along.abs()*(right-left)+Vector3.UP*0.38+k.normal.abs()*front
	var centre:=k._p((left+right)*0.5,-0.19,front*0.5)
	(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(ext),centre))
	# Опоры под настилом, вне траектории капсулы.
	for u:float in [left+.17,right-.17]:
		k._beam(Vector3(u,-1.95,-.65),Vector3(u,-.36,front-.26),.24,.28,Kit.GIRDER,Parts.METAL,true)
	# Переднее/крайнее ограждения. На верхнем кармане открыт только небольшой боковой вход к трубе.
	_rail(k,Vector3(right,0,-.03),Vector3(right,0,front))
	_rail(k,Vector3(left,0,front),Vector3(right,0,front))
	if upper:
		_rail(k,Vector3(left,0,-.03),Vector3(left,0,maxf(.24,depth-.56)))
	else:
		_rail(k,Vector3(left,0,-.03),Vector3(left,0,front))
	for i in 3:
		k._ink(1.86+i*.22,.018 + .001*i,depth*.52,.12,.024,.57,Kit.PIPE)
	if not upper: return
	var bottom:Vector3=s.axis+Vector3.DOWN*46.0+Vector3.UP*.055
	var top:Vector3=s.axis+Vector3.UP*2.04
	k._round(0,depth,-45.945,2.04,Kit.PIPE_RADIUS,Kit.PIPE,Parts.ROUTE_PAINT,true)
	# Парные муфты читаются по силуэту и сверху; мелкие хомуты не цепляют игрока.
	for h:float in [-45.45,-38.0,-30.0,-22.0,-14.0,-6.0,.66]:
		k._round(0,depth,h,h+.12,.172,Kit.CHALK,Parts.ROUTE_PAINT)
		k._round(0,depth,h+.21,h+.28,.172,Kit.CHALK,Parts.ROUTE_PAINT)
	for h:float in [-45.68,-.32]:
		k._box(Vector3(0,h,(depth-.60)*.5),Vector3(.18,.18,depth+.60),Kit.STEEL,Parts.METAL,true)
	# Табличка за боковым ограждением, вне входа и спуска; белая стрелка, а не ещё одна полоса хвата.
	k._ink(right-.15,1.32,front-.055,.66,.93,.055,Kit.PIPE)
	var mid:=k._p(right-.15,1.04,front-.094)
	k._stripe(k._p(right-.34,1.26,front-.094),mid,.096,Kit.CHALK)
	k._stripe(mid,k._p(right+.04,1.26,front-.094),.096,Kit.CHALK)
	var up:=k._p(right-.15,1.61,front-.094)
	k._stripe(k._p(right-.34,1.39,front-.094),up,.096,Kit.CHALK)
	k._stripe(up,k._p(right+.04,1.39,front-.094),.096,Kit.CHALK)
	var grip:=Grip.new(); var id:Vector3i=s.id
	grip.name="TierDownpipe_%d_%d_%d"%[id.x,id.y,id.z]
	grip.position=bottom-parent.position
	var landing:Vector3=s.axis+s.along*1.38+s.normal*.21
	grip.configure(Vector3.ZERO,top-bottom,s.normal,landing-bottom)
	parent.add_child(grip)

static func _rail(k:RefCounted,a:Vector3,b:Vector3)->void:
	# Настоящие поручни и стойки, не сплошной невидимый коллайдер.
	for y:float in [.54,1.08]:
		k._beam(a+Vector3.UP*y,b+Vector3.UP*y,.10,.10,Kit.GIRDER,Parts.METAL,true)
	var c:=a.lerp(b,.5); k._box(c+Vector3.UP*.55,Vector3(.12,1.10,.12),Kit.STEEL,Parts.METAL,true)
