extends "res://world/city/CivilWorks.gd"
## In local metres X follows the load path, Z is across it. The tread, the
## abutments and their collision shapes share one owner and one datum.
enum Cut { JOINT, WALL, SHAFT }
const HALF := 3.8
const RUN := 18.0
const END := 7.0
const LIP := Color("#ded8b0")
const GLAZE := Color("#72b6bd")

static func layout(origin:Vector3, x:Vector3, z:Vector3, length:float, rise:float, roll:int, cut:int, tone:Color) -> Dictionary:
	var run := length * 0.5 - RUN - END
	var mid := length * 0.5 + minf(9.0,run*0.15) * (float(roll%9)/4.0-1.0)
	# The main ramps stay below 40 degrees in both directions.
	var lift := 7.6 if cut == Cut.SHAFT else 0.0
	var y := (rise-lift)*(mid-RUN-END)/(2.0*run)
	if rise==0 and lift==0: y=4.0+float((roll>>10)%4)
	var gap:float = [3.05 + 0.22*((roll>>4)%6), 7.55 + 0.18*((roll>>8)%5), 2.4][cut]
	return {"origin":origin,"x":x,"z":z,"length":length,"rise":rise,"mid":mid,
		"low":y,"high":y+lift,"gap":gap,"cut":cut,"tone":tone,"roll":roll}

func build(parent:Node3D=null) -> void:
	var old := mesh.collide
	mesh.collide = false
	var m:float = q.mid
	var length:float = q.length
	var y:float = q.low
	var h:float = q.high
	var a:float = m-q.gap*0.5
	var b:float = m+q.gap*0.5
	_deck(0,END,0)
	_rib(END,m-RUN,0,y)
	_deck(m-RUN,a,y)
	_deck(b,m+RUN,h)
	_rib(m+RUN,length-END,h,q.rise)
	_deck(length-END,length,q.rise)
	# A continuous inspection walk wraps around the break. Its inclined
	# section doubles as the accessible return from the top of a shaft.
	_return(m,y,h)
	if q.cut == Cut.SHAFT:
		_well(a,b,y,h)
	else:
		_joint(a,b,y)
	if q.get("flank",false):
		for end:float in [0.0,length-END]:
			block(end,end+END,-1.54,0,HALF,HALF+6.7,stone,Parts.DECK)
	if parent: register_span(parent,q)
	mesh.collide = old

static func register_span(parent:Node3D,link:Dictionary) -> void:
	var rows:Array=parent.get_meta(&"courier_spans",[])
	rows.append(link)
	parent.set_meta(&"courier_spans",rows)

func _deck(a:float,b:float,y:float) -> void:
	block(a,b,y-1.15,y,-HALF,HALF,stone,Parts.DECK)
	var inset:=6.3 if q.cut==Cut.SHAFT and is_equal_approx(a,q.mid+q.gap*0.5) else 0.0
	block(a+inset,b,y-3.86,y-1.15,-2.78,2.44,shadow)
	for z:float in [-3.42,3.22]:
		block(a+inset+0.09,b-0.09,y-1.91,y-1.15,z,z+0.20,STEEL,Parts.METAL,false)

func _rib(a:float,b:float,ya:float,yb:float) -> void:
	var p := Vector3(a,ya,0)
	var r := Vector3(b,yb,0)
	slope(p,r,2.0*HALF,1.12,cast)
	# Recessed longitudinal spar with two shear webs and transverse bearings.
	slope(p-Vector3.UP,r-Vector3.UP,5.3,3.15,shadow,false)
	for side:float in [-1,1]:
		var outer := Vector3(0,0.56,side*(HALF-0.22))
		slope(p+outer,r+outer,0.4,0.96,stone)
		var band := Vector3(0,-0.18,side*(HALF+0.04))
		slope(p+band,r+band,0.10,0.24,STEEL,false)
	var count := maxi(2,roundi((b-a)/13.0))
	for i in count:
		var v := p.lerp(r,(i+0.5)/count)
		block(v.x-0.58,v.x+0.58,v.y-4.87,v.y-1.74,-3.66,3.66,cast,Parts.CONCRETE,false)
		for side:float in [-1,1]:
			var z:=side*3.19
			block(v.x-0.52,v.x+0.52,v.y-1.74,v.y-1.69,z-0.21,z+0.21,COLD,Parts.LAMP,false)
	# Landing sills at an incline are separate from the ramp top.
	for x:float in [a,b]:
		var y:=ya if x==a else yb
		var edge:=x-0.58 if x==a else x+0.39
		block(edge,edge+0.19,y+0.012,y+0.027,-1.2,1.2,STEEL,Parts.METAL,false)

func _return(m:float,y:float,h:float) -> void:
	# Offset the slow path by a whole structural bay. A rear buttress and
	# deep crossheads carry it back to the primary girder at both ends.
	var reach:=10.5+float((int(q.roll)>>5)%4)
	for side:float in [-1,1]:
		var x:=m+side*11.0
		var level:=y if side<0 else h
		block(x-2.7,x+2.7,level-1.32,level,-reach-2.18,-HALF,cast,Parts.DECK)
		block(x-1.84,x+1.84,level-4.32,level-1.32,-reach-1.81,-2.79,shadow)
		block(x-2.67,x+2.67,level,level+0.82,-reach-2.18,-reach-1.76,stone)
		var edge:=x+side*2.48
		block(edge-0.20,edge+0.20,level,level+0.91,-reach-1.76,-HALF-0.27,cast)
		var p:=Vector3(x,level-4.25,-1.96)
		slope(p,p+Vector3(0,2.72,2.07-reach),2.03,1.4,cast,false)
	for j in [-1,1]:
		var offset:=Vector3(0,0.81,j*2.05-reach)
		slope(Vector3(m-8.3,y,0)+offset,Vector3(m+8.3,h,0)+offset,0.24,0.81,stone)
	slope(Vector3(m-8.3,y,-reach),Vector3(m+8.3,h,-reach),4.36,1.4,cast)
	# The lamp sits below the parapet cap, out of the vault arc.
	block(m-0.87,m+0.87,(y+h)*0.5+0.42,(y+h)*0.5+0.54,-reach-1.97,-reach-1.89,COLD,Parts.LAMP,false)

func _joint(a:float,b:float,y:float) -> void:
	var run:bool=q.cut==Cut.WALL
	var face:=0.84 if run else HALF
	block(a-8.1,b+8.1,y-5.25,y+5.6,face,HALF+2.3,cast)
	block(a-8.48,b+8.37,y+5.6,y+6.58,face-0.32,HALF+2.7,stone)
	for x:float in [a-6.9,b+5.55]:
		block(x,x+1.35,y-5.31,y+5.46,HALF+2.3,HALF+3.13,shadow)
	for x:float in [a-0.47,b+0.28]:
		block(x,x+0.19,y+0.008,y+0.022,-2.4,face-0.19,LIP,Parts.METAL,false)
	for i in 5:
		var x:=lerpf(a-3,b+3,i*0.25)
		block(x-0.6,x+0.6,y+1.42,y+1.56,face-0.04,face,GLAZE if run else STEEL,Parts.METAL,false)
	# Recessed tie between abutments leaves a clear break in the deck.
	block(a-0.25,b+0.25,y-5.16,y-4.3,-2.6,face-0.07,STEEL,Parts.METAL)
	# Two staggered bearing shoes let a missed jump climb back onto the deck.
	block(a,a+1.38,y-4.3,y-2.2,-2.58,-0.22,cast)
	block(b-1.35,b,y-4.3,y-2.1,-2.58,-0.22,stone)
	for edge:float in [a,b]:
		var x:=edge-1.35 if edge==a else edge
		block(x,x+1.35,y-5.45,y-1.16,-HALF,-2.79,cast)

func _well(a:float,b:float,y:float,h:float) -> void:
	# Enter through the centre, step sideways between the two vertical webs.
	# Face +X, kick back and alternate. The +X web ends at a real landing.
	block(a,b,y-1.15,y,-HALF,7.7,cast,Parts.DECK)
	block(a-3.2,a,y-3.12,y,HALF,7.7,cast)
	block(a-3.2,a,y,h+3.8,1.56,7.7,cast)
	block(b,b+6.3,y-3.1,h-1.15,-HALF,HALF,shadow)
	block(b,b+6.3,y-3.1,h,HALF,7.7,stone)
	block(a-3.2,b+6.3,y-4.28,h+3.8,7.7,9.3,shadow)
	for x:float in [a+0.04,b-0.08]:
		block(x,x+0.04,y+0.14,h-0.48,7.62,7.7,COLD,Parts.LAMP,false)
	for i in 4:
		var z:=2.19+i*1.27
		block(b+0.11,b+0.37,h+0.01,h+0.024,z,z+0.76,LIP,Parts.METAL,false)
	block(a-3.2,a,y-3.2,y+2.36,-HALF-0.61,-HALF,shadow)
