extends RefCounted
## A bay in the facade, shared by MASS, WALK, the upper floor and the street.
const P=preload("res://world/city/CityPlan.gd")
const C=preload("res://world/city/CityConfig.gd")
const A=preload("res://world/city/FacadePlanV5.gd")
const G=preload("res://world/parkour/FacadeGrips.gd")
const Parts=preload("res://world/city/CityParts.gd")
const FRONT=3.15
const HALF=4.3
const OPEN=4.95
const CORNICE=3
static var cache:={}

static func routes(k:Vector2i) -> Array:
	if not C.FACADE_V5 or k in C.PINNED_LOTS:return []
	if cache.has(k):return cache[k]
	var lot:=P.lot(k)
	if lot.is_empty() or lot.has("giga") or lot.get("colossus",false):return []
	var m:=A.plan(k)
	var result:=[]
	for i in m.tiers.size():
		var t:int=m.tiers[i]
		var d:=P.deck(k,t)
		var top:int=m.tiers[i+1] if i+1<m.tiers.size() else t
		var high:=P.deck(k,top)
		var through:bool=top>t and top-t<=2 and high.wall==d.wall and high.depth>=9.0
		if not through and absi(t)>3:continue
		var roll:=P.h5(k.x,k.y,t,61150)
		var count:=0
		for pass_id in 2:
			var tall:=pass_id==0
			if tall and not through:continue
			if not tall and absi(t)>3:continue
			for j in 4:
				var side:Vector2i=P.SIDES[(roll+j)%4]
				if side==lot.lift_side or P._drum_blocks(k,side,d.y):continue
				var salt:=P.h5(k.x,k.y,t*4+j,61151)
				var h:float=high.y-d.y if tall else 9.6+float(salt%5)*1.25
				if P.rect_at(lot,d.y+h+2.8)!=d.wall:continue
				var band:=_space(k,m,result,side,t,top if tall else t,d,h)
				if band.y<=band.x:continue
				var u:=lerpf(band.x,band.y,0.28+0.01*((salt>>4)%45))
				var n:=Vector3(side.x,0,side.y)
				var a:=Vector3.BACK if side.x else Vector3.RIGHT
				var base:Vector3=n.abs()*P._edge(d.wall,side)+a*u+Vector3.UP*d.y
				# Keep the longer free return for a service roof across a
				# lateral jump. Leave room for the capsule on both sides.
				var sign_u:=1 if band.y-u>u-band.x else -1
				var room:=maxf(band.y-u,u-band.x)
				var wing:=minf(room,6.0+float((salt>>9)%7)) if room>=3.1 else 0.0
				result.append({"wing":wing,"dir":sign_u,"base":base,"side":side,"a":a,"n":n,"u":u,"h":h,"t":t,
					"top":top if tall else t,"tall":tall,"salt":salt,"entry":base+n*(FRONT+1.9)-a*1.91})
				count+=1
				if tall or count>=2:break
			if count>=2:break
	if cache.size()>=2048:cache.clear()
	cache[k]=result
	return result

static func _space(k:Vector2i,m:Dictionary,prior:Array,s:Vector2i,t:int,top:int,d:Dictionary,h:float) -> Vector2:
	var extent:=A.span(d.wall,s)
	var blocked:Array[Vector2]=[]
	for r:Rect2 in m.block[s]:
		if r.end.y<d.y-0.2 or r.position.y>d.y+h+2.8:continue
		# The gallery slab is cut below. Other reservations stay intact.
		if is_equal_approx(r.size.y,16.0) and is_equal_approx(r.size.x,extent.y-extent.x+8.0):continue
		blocked.append(Vector2(r.position.x-1.2,r.end.x+1.2))
	for prev:Dictionary in prior:
		if prev.side!=s:continue
		if prev.t==t:return Vector2.ZERO
		if prev.top==t:blocked.append(reserved(prev))
	if s==-P.lot(k).lift_side:
		var mid:float=(extent.x+extent.y)*0.5
		blocked.append(Vector2(mid-3,mid+3))
	for level in ([t] if top==t else [t,top]):
		var deck:=P.deck(k,level)
		var old:=G.Sites.at(k,level)
		var grips:=G.at(k,level,deck)
		if old.get("side")==s:blocked.append(A.span(old.footprint,s)+Vector2(-1,1))
		if grips.get("side")==s:blocked.append(A.span(grips.bounds,s)+Vector2(-1,1))
		for nest:Dictionary in G.R.nests(k,level):
			if nest.s==s:blocked.append(A.span(G._xz(nest.bounds),s)+Vector2(-2,2))
		for idx in [level,level+1]:
			var pipe:=G.Pipe.at(k,idx)
			if pipe.get("side")==s:blocked.append(Vector2(pipe.u-3,pipe.u+5))
	var best:=Vector2.ZERO
	for free:Vector2 in P.subtract_bands(extent+Vector2(2,-2),blocked):
		if free.y-free.x>best.y-best.x+12:best=free+Vector2(6,-6)
	return best

static func floors(k:Vector2i,t:int) -> Array[Rect2]:
	var slabs:=P.gallery_rects(k,t)
	for q:Dictionary in routes(k):
		if not q.tall or q.top!=t:continue
		var p:Vector3=q.base+q.n*OPEN*0.5
		var r:Vector3=q.a*HALF+q.n.abs()*OPEN*0.5
		var hole:=Rect2(p.x-r.x,p.z-r.z,2*r.x,2*r.z)
		var cut:Array[Rect2]=[]
		for slab in slabs:
			for piece_rect in P.subtract(slab,hole):
				if minf(piece_rect.size.x,piece_rect.size.y)>0.001:cut.append(piece_rect)
		slabs=cut
	return slabs

static func reserved(q:Dictionary) -> Vector2:
	var room:float=q.wing if q.dir>0 else -q.wing
	return Vector2(q.u-5.5+minf(0,room),q.u+5.5+maxf(0,room))

static func occupied(k:Vector2i,s:Vector2i,t:int) -> Array[Vector2]:
	var result:Array[Vector2]=[]
	for q:Dictionary in routes(k):
		if q.side==s and (q.t==t or q.top==t):
			result.append(reserved(q))
	return result

static func mount(parent:Node3D,k:Vector2i,t:int) -> void:
	for q:Dictionary in routes(k):
		if q.t!=t:continue
		var entries:Array=parent.get_meta(&"climb_bays",[])
		for lane in [-1,1]:
			entries.append({"entry":q.base+q.n*(FRONT+1.9)+q.a*1.91*lane,"rise":q.h,"tall":q.tall})
		parent.set_meta(&"climb_bays",entries)

const IRON:=Color("#475457")
const RIM:=Color("#adc6c5")
const LIGHT:=Color("#cee5df")

static func mass(k:Vector2i,mesh:Parts,shapes:Array,near:bool) -> void:
	var old:=mesh.collide
	mesh.collide=false
	for q:Dictionary in routes(k):
		var bay:=new()
		bay.parts=mesh
		bay.solids=shapes
		bay.site=q
		bay.close=near
		bay.build(P.lot(k).tint)
	mesh.collide=old

var parts:Parts
var solids:Array
var site:Dictionary
var close:bool

func piece(x:float,y:float,z:float,w:float,h:float,d:float,col:Color,mat:float,grip:=0) -> void:
	var p:Vector3=site.base+site.a*x+Vector3.UP*(y-h*0.5)+site.n*(z-d*0.5)
	var size:Vector3=site.a*w+Vector3.UP*h+site.n.abs()*d
	parts.box(p,size,col,mat)
	if close and grip!=0:solids.append([size,Transform3D(Basis.IDENTITY,p),false,grip])

func build(tint:Color) -> void:
	var height:float=site.h
	var rows:=ceili((height-2.42)/1.37)
	var rhythm:int=3+(site.salt>>6)%4
	var stone:=tint.lightened(0.12)
	# Twin load-bearing pilasters recessed behind the gripping edges.
	for sign_x:float in [-1,1]:
		piece(2.25*sign_x,height-0.42,2.70,3.32,height-0.42,2.70,tint,Parts.CONCRETE,-1)
		piece(0.41*sign_x,height-0.42,2.35,0.23,height-0.42,2.35,IRON,Parts.METAL,-1)
	for i in rows:
		var y:=level(i,rows)
		var belt:=i%rhythm==0
		if belt:
			piece(0,y,FRONT,2*HALF,0.37,2.36,stone,Parts.CONCRETE,CORNICE)
		else:
			for hand:float in [-1,1]:
				var w:=2.96+0.16*float((int(site.salt)+i*3+int(hand))%6)
				piece(hand*(HALF-w*0.5),y,FRONT,w,0.31,2.36,IRON if i%3 else stone,Parts.METAL,CORNICE)
		if close:
			for hand:float in [-1,1]:
				var x:=hand*(2.15+0.24*((i+int(site.salt))%4))
				piece(x,y-0.01,FRONT+0.04,1.82 if belt else 1.31,0.109,0.04,RIM,Parts.ROUTE_PAINT)
				if belt:piece(hand*3.94,y-0.17,FRONT+0.06,0.32,0.09,0.06,LIGHT,Parts.LAMP)
	if site.wing>0:
		var first:=mini(5,rows-2)
		var every:int=9+int((site.salt>>8)%4)
		for i in range(first,rows-1,every):
			var width:float=site.wing*(1.0 if i==first else 0.76)
			house(level(i,rows)+0.16,width,i==first,stone)
	# The last shelf replaces the inner strip of the gallery. The opening in
	# front of it leaves room for head, hands and capsule during the pull-up.
	piece(0,height,FRONT,2*HALF,0.42,FRONT,stone,Parts.DECK,2)
	if site.tall:
		piece(0,height+0.86,OPEN+0.31,2*HALF,0.86,0.31,tint,Parts.CONCRETE,-1)
		piece(0,height+0.93,OPEN+0.34,2*HALF,0.07,0.37,IRON,Parts.METAL)
	if close:
		piece(0,height-0.08,FRONT+0.04,6.84,0.1,0.04,LIGHT,Parts.LAMP)

# Compress groups near structural joints while keeping the next hold in reach.
func level(i:int,rows:int) -> float:
	var f:=float(i)/rows
	return lerpf(2.42,site.h,f)+sin(f*TAU*floorf(rows/5.0))*0.13

func house(y:float,w:float,first:bool,col:Color) -> void:
	var x:float=site.dir*(5.55+w*0.5)
	var h:=y if first else minf(5.1,y-2.95)
	piece(x,y,FRONT,w,0.48,FRONT,col,Parts.DECK,2)
	piece(x,y-0.48,2.28,w-0.28,h-0.48,2.28,IRON,Parts.PANEL,-1)
	for side:float in [-1,1]:
		piece(x+side*(w*0.5-0.42),y-0.48,2.94,0.54,h-0.48,0.66,col,Parts.CONCRETE,-1)
	# The first enclosure can also be entered from the street. Above it
	# the belts only connect sideways, with a standing surface to rest on.
	if first:
		var count:=ceili((y-2.42)/1.40)
		for j in count:
			var v:=lerpf(2.42,y,float(j)/count)
			var width:=minf(3.6,w-0.41)
			var center:float=x+site.dir*(width-w)*0.46
			piece(center,v,FRONT,width,0.29,1.03,IRON,Parts.METAL,CORNICE)
			if close:piece(center,v-0.03,FRONT+0.04,width*0.57,0.08,0.04,RIM,Parts.ROUTE_PAINT)
	if not close:return
	piece(x,y-0.13,FRONT+0.055,w-0.4,0.11,0.055,RIM,Parts.ROUTE_PAINT)
	var vent:=w-1.66
	for i in 7:
		piece(x,y-0.92-i*0.38,2.49,vent,0.21,0.21,col.darkened(0.24),Parts.METAL)
	piece(x,y-0.58,2.46,vent*0.71,0.10,0.18,LIGHT,Parts.LAMP)
