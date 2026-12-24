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
				var q:={"wing":wing,"dir":sign_u,"base":base,"side":side,"a":a,"n":n,"u":u,"h":h,"t":t,
					"top":top if tall else t,"tall":tall,"salt":salt}
				# Wide low equipment halls use this whole reservation as
				# a long transverse approach instead of a separate roof.
				q.apron=minf(8.6,wing) if not tall and wing>=5 and salt%3!=2 else 0.0
				q.runs=profile(q)
				q.entry=base+n*(FRONT+1.9)+a*q.runs[0].x
				result.append(q)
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
		entries.append({"entry":q.entry,"rise":q.h,"tall":q.tall})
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

# Each run is a piece of the building. Its last edge carries the courier
# across to the next piece. A drained expansion joint breaks some crossings.
enum { JOINTS, WINDOWS, INTAKE }
static func profile(q:Dictionary) -> Array[Dictionary]:
	var rng:=RandomNumberGenerator.new()
	rng.seed=q.salt
	var runs:Array[Dictionary]=[]
	var rows:=ceili((q.h-2.42)/1.36)
	var first:=0
	var lane:float=q.dir*(2.74+q.apron) if q.apron>0 else -q.dir*2.74
	var style:=rng.randi_range(0,2)
	var jump:=rng.randi_range(1,2)
	if q.apron>0 and q.salt%3==1:jump=0
	var depth:=FRONT
	while first<rows:
		var end:=first+(rng.randi_range(3,6) if first==0 else rng.randi_range(4,8))
		if first==0:end=mini(end,mini(4,rows-3) if q.apron>0 else rows-3)
		elif rows-end<3:end=rows
		var idx:=runs.size()
		var gap:=end<rows and idx==jump
		if gap:jump+=rng.randi_range(3,5)
		var target:float=-signf(lane)*rng.randf_range(2.1,2.76)
		if idx>0:
			target=-signf(lane)*rng.randf_range(1.7,2.74)
			# Cross above the lower plant room into a projecting upper bay.
			if idx==2 and q.wing>0 and rows-end>=11:
				target=q.dir*(2.5+minf(4.7,q.wing*0.74))
		if end==rows:target=lane
		var dest:=FRONT
		if first>0 and rows-end>=4:
			dest=clampf(FRONT+rng.randf_range(-0.57,0.32),depth-0.14*(end-first),depth+0.14*(end-first))
		var ledges:Array[Vector2]=[]
		for i in range(first,end):
			var y:=lerpf(2.42,q.h,float(i)/rows)
			if i>0:y+=rng.randf_range(-0.085,0.085)
			ledges.append(Vector2(y,lerpf(depth,dest,float(i-first+1)/(end-first))))
		runs.append({"x":lane,"to":target,"gap":gap,"style":style,"edges":ledges,
			"width":rng.randf_range(2.22,3.02),"salt":rng.randi()})
		first=end
		lane=target
		depth=dest
		style=(style+rng.randi_range(1,2))%3
	return runs

func build(tint:Color) -> void:
	var height:float=site.h
	var stone:=tint.lightened(0.07)
	var bottom:=0.0
	for idx in site.runs.size():
		var run:Dictionary=site.runs[idx]
		var last:bool=idx==site.runs.size()-1
		var span:Vector2=run.edges.back()
		var ceiling:=height-0.42 if last else span.x-0.44
		var first:bool=idx==0
		var side:=signf(run.x)
		var width:float=run.width
		# A recessed wall, a single load-bearing pier and a shadow reveal.
		# Stop the wall short of the exposed return at the bottom corner.
		var outer:=maxf(HALF,absf(run.x)+width*0.5+0.15)
		if first:outer=HALF+site.apron
		var back:=outer-0.52
		var inner:float=0.9 if first else absf(run.x)-width*0.5-0.39
		if not first and run.style==WINDOWS:inner-=minf(2.16,absf(run.x)+0.15)
		var height_here:=ceiling-bottom
		var depth:float=minf(run.edges[0].y,span.y)-0.59
		var reach_back:=1.24 if first else depth
		piece(side*(back-HALF)*0.5,ceiling,reach_back,back+HALF-0.36,height_here,reach_back,tint,Parts.CONCRETE,-1)
		var pier:=0.78+0.19*(int(run.salt)%5)
		piece(-side*(HALF-pier*0.5-0.12),ceiling,depth+0.26,pier,height_here,depth+0.26-reach_back,stone,Parts.CONCRETE,-1)
		if first:
			piece(side*(2.42+site.apron),ceiling,depth,2.94,height_here,depth-reach_back,tint,Parts.CONCRETE,-1)
			if site.apron>0:shutter(side,ceiling,reach_back,stone)
		if close and (not first or site.apron==0):
			var slot:=minf(1.45,inner+HALF-pier-0.6)
			var u:float=side*(inner-slot*0.5-0.12)
			piece(u,ceiling,reach_back+0.09,slot,height_here,0.09,IRON,Parts.DARK)
			if slot>0.4:
				for i in 2:
					piece(u+slot*(i-0.5)*0.48,ceiling,reach_back+0.23,0.095,height_here,0.14,IRON,Parts.METAL)
		for j in run.edges.size():
			var edge:Vector2=run.edges[j]
			if not last and j==run.edges.size()-1:
				crossing(run,edge,first,stone)
			else:
				sill(run,j,edge,bottom,first,tint,depth)
			bottom=edge.x
		if first and site.wing>0 and site.apron==0:house(span.x+0.16,site.wing,stone)
	# The final header replaces the inner strip of the gallery.
	piece(0,height,FRONT,2*HALF,0.42,FRONT,stone,Parts.DECK,2)
	if site.tall:
		piece(0,height+0.86,OPEN+0.31,2*HALF,0.86,0.31,tint,Parts.CONCRETE,-1)
		piece(0,height+0.93,OPEN+0.34,2*HALF,0.07,0.37,IRON,Parts.METAL)
	if close:piece(site.runs.back().x,height-0.1,FRONT+0.045,1.23,0.068,0.045,LIGHT,Parts.LAMP)

func sill(run:Dictionary,j:int,edge:Vector2,below:float,first:bool,tint:Color,back:float) -> void:
	var y:=edge.x
	var z:=edge.y
	var side:=signf(run.x)
	var pitch:=y-below
	var w:float=run.width
	var x:float=run.x
	var h:=0.26
	var finish:=Parts.CONCRETE
	var col:=tint
	var start:=back
	# Recessed panel joints, window heads, or collars around an intake.
	match int(run.style):
		JOINTS:
			w+=0.12 if j%2 else -0.15
			h=0.41
		WINDOWS:
			# Paired panes open towards the centre of the wall. The
			# jamb on the outside remains aligned all the way up.
			var extra:=0.45 if first else minf(2.16,absf(x)+0.15)
			var wide:bool=((j+int(run.salt))%5)<3
			if not wide:extra*=0.18
			w+=extra
			x-=side*extra*0.5
			col=tint.lightened(0.06) if wide else tint.darkened(0.18)
			h=0.33 if wide else 0.25
		INTAKE:
			w-=0.32 if j%3 else 0.0
			col=IRON
			finish=Parts.METAL
	if first:
		w=maxf(w,2.46) # Both palms fit even on an off-centre approach.
		x=side*(HALF+site.apron-w*0.5)
		start=0.93
	var inset:=z-0.23
	if run.style==JOINTS:
		piece(x,y-h,inset,w-0.09,pitch-h-0.13,inset-back,tint,Parts.PANEL,-1)
	elif close:
		var face:=z-0.34
		piece(x,y-h,face,w-0.31,pitch-h,face-back,IRON,Parts.DARK)
		var count:=3 if run.style==INTAKE else (2 if w>3.52 else 1)
		for i in count:
			var u:=x+(i-(count-1)*0.5)*(w*0.32 if count==2 else 0.47)
			piece(u,y-h,face+0.13,0.18 if count==3 else 0.068,pitch-h,0.13,IRON,Parts.METAL)
	piece(x,y,z,w,h,z-start,col,finish,CORNICE)
	if close and first and j==0:
		piece(x,y-0.05,z+0.045,0.84,0.065,0.045,RIM,Parts.ROUTE_PAINT)

func crossing(run:Dictionary,edge:Vector2,first:bool,stone:Color) -> void:
	var lo:float=minf(run.x,run.to)-1.05
	var hi:float=maxf(run.x,run.to)+1.05
	if first:
		lo=-HALF+minf(0,site.dir*site.apron)
		hi=HALF+maxf(0,site.dir*site.apron)
	var ranges:=[Vector2(lo,hi)]
	if run.gap:ranges=[Vector2(lo,-0.81),Vector2(0.81,hi)]
	for span:Vector2 in ranges:
		var mid:=(span.x+span.y)*0.5
		var width:=span.y-span.x
		piece(mid,edge.x,edge.y,width,0.44,edge.y,stone,Parts.CONCRETE,CORNICE)
		if close:
			piece(mid,edge.x-0.32,edge.y+0.052,width-0.18,0.08,0.052,IRON,Parts.METAL)
			var tip:=clampf(run.to,span.x+0.39,span.y-0.39)
			if run.gap:tip=signf(mid)*1.20
			piece(tip,edge.x-0.09,edge.y+0.035,0.56,0.064,0.035,RIM,Parts.ROUTE_PAINT)

# A set-back machine screen with a continuous cap, or two heads
# separated by a shear joint. Its jambs sit behind the hanging capsule.
func shutter(side:float,y:float,z:float,stone:Color) -> void:
	var width:float=site.apron+2.44
	var x:=side*(width*0.5-2.28)
	piece(x,y,z+0.17,width,y,0.17,IRON,Parts.PANEL,-1)
	piece(x,0.57,z+0.55,width,0.57,0.38,stone,Parts.CONCRETE,-1)
	var count:=ceili(width/2.7)
	var step:=width/count
	for j in count+1:
		var u:=x+j*step-width*0.5
		piece(u,y,z+0.88,0.24,y-0.57,0.71,stone,Parts.CONCRETE,-1)
		if not close or j==count:continue
		var center:=u+step*0.5
		piece(center,y-0.51,z+0.24,step-0.34,y-1.27,0.07,IRON,Parts.DARK)
		for i in 4:
			piece(center,y-0.68-i*0.31,z+0.47,step-0.34,0.14,0.23,IRON,Parts.METAL)
		if j==0:piece(center,y-0.22,z+0.27,step*0.68,0.079,0.10,LIGHT,Parts.LAMP)

func house(y:float,w:float,col:Color) -> void:
	var x:float=site.dir*(5.55+w*0.5)
	piece(x,y,FRONT,w,0.48,FRONT,col,Parts.DECK,2)
	piece(x,y-0.48,2.28,w-0.28,y-0.48,2.28,IRON,Parts.PANEL,-1)
	for side:float in [-1,1]:
		piece(x+side*(w*0.5-0.42),y-0.48,2.94,0.54,y-0.48,0.66,col,Parts.CONCRETE,-1)
	if not close:return
	var vent:=w-1.66
	for i in 7:
		piece(x,y-0.92-i*0.38,2.49,vent,0.21,0.21,col.darkened(0.24),Parts.METAL)
	piece(x,y-0.58,2.46,vent*0.71,0.10,0.18,LIGHT,Parts.LAMP)
