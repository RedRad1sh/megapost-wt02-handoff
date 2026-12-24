extends RefCounted
## Plant envelopes use a local frame in metres: x along wall, y above datum,
## z out from core. Used on blind upper walls as well as occupied galleries.
const Parts=preload("res://world/city/CityParts.gd")
const DARK:=Color("#19252b")
const IRON:=Color("#38464b")
const STEEL:=Color("#535e60")
const PANE:=Color("#394d50")
const LIGHT:=Color("#c3d1c9")
const CON=Parts.CONCRETE
const METAL=Parts.METAL
const OPAQUE=Parts.DARK

var p:Parts
var base:Vector3
var a:Vector3
var n:Vector3
var stone:Color
var close:bool
var bodies:Array
var structural:=false
var physics:=false

func _init(batch:Parts,origin:Vector3,along:Vector3,normal:Vector3,tint:Color,fine:bool):
	p=batch
	base=origin
	a=along
	n=normal
	stone=tint
	close=fine

func at(x:float,y:float,z:float) -> Vector3:
	return base+a*x+Vector3.UP*y+n*z

# Top and front coordinates keep reveals and bearing faces exactly adjacent.
func block(x:float,y:float,z:float,w:float,h:float,d:float,col:Color,material:=CON,solid:=0) -> void:
	if minf(w,minf(h,d))<0.008:return
	var pos:=at(x,y-h*0.5,z-d*0.5)
	var size:=a*w+Vector3.UP*h+n.abs()*d
	var prev:=p.collide
	p.collide=not structural and physics and solid!=0
	p.box(pos,size,col,material)
	p.collide=prev
	if structural and close and solid!=0:
		bodies.append([size,Transform3D(Basis.IDENTITY,pos),false,solid])

# Sloped load paths and drip faces. The oriented solid uses the same local
# axes as the draw transform, including when the wall faces -X or -Z.
func rake(x:float,y0:float,y1:float,z0:float,z1:float,w:float,d:float,col:Color,solid:=true) -> void:
	var leg:=at(x,y1,z1)-at(x,y0,z0)
	var up:=leg.normalized()
	var xf:=Transform3D(Basis(a,up,a.cross(up)),at(x,(y1+y0)*0.5,(z1+z0)*0.5))
	var size:=Vector3(w,leg.length(),d)
	var prev:=p.collide
	p.collide=not structural and physics and solid
	p.beam_xf(xf,size,col,CON)
	p.collide=prev
	if structural and close and solid:bodies.append([size,xf,false,-1])

func tube(start:Vector3,end:Vector3,r:float,col:Color,solid:=false) -> void:
	var prev:=p.collide
	p.collide=not structural and physics and solid
	p.tube(start,end,r,col,METAL,0.0001)
	p.collide=prev
	if structural and close and solid:
		var axis:=end-start
		var xf:=Transform3D(Basis(Quaternion(Vector3.UP,axis.normalized())),(start+end)*0.5)
		bodies.append([Vector3(2*r,axis.length(),2*r),xf,true,-1])

func coupling(pos:Vector3,axis:Vector3,r:float) -> void:
	var v:=axis*r
	tube(pos-v*0.26,pos+v*0.26,r*1.11,IRON)
	for side in [-1.0,1.0]:
		tube(pos+v*(side*0.13-0.07),pos+v*(side*0.13+0.07),r*1.28,STEEL)

# Return from a vertical riser to an inlet in the wall. Straight ends
# terminate inside their sockets; curved spans are tangent at both ends.
func riser(x:float,lo:float,top:float,z:float,inlet:float,r:float) -> void:
	var bend:=minf(r*1.96,(z-inlet)*0.76)
	var end:=at(x,top-bend,z)
	tube(at(x,lo,z),end,r,IRON,true)
	tube(at(x,top,z-bend),at(x,top,inlet),r,IRON,true)
	var prev:=end
	var count:=6 if close else 3
	for i in range(1,count+1):
		var angle:=PI*0.5*i/count
		var pt:=end+Vector3.UP*(bend*sin(angle))-n*(bend*(1.0-cos(angle)))
		var margin:=(pt-prev).normalized()*r*0.16
		tube(prev-margin,pt+margin,r,IRON)
		prev=pt
	if close:
		coupling(end-Vector3.UP*r*1.1,Vector3.UP,r)
		coupling(at(x,lo+r*0.46,z),Vector3.UP,r)
		coupling(at(x,top,inlet+r*0.32),n,r)

func grille(x:float,y:float,z:float,w:float,h:float,glass:bool,lit:=false) -> void:
	block(x,y,z,w,h,0.12,PANE if glass else DARK,OPAQUE)
	if not close:return
	var bays:=clampi(ceili(w/(1.55 if glass else 3.0)),1,9)
	var step:=w/bays
	for i in range(1,bays):
		block(x-w*0.5+step*i,y,z+0.19,0.09,h,0.19 if glass else 0.085,IRON,METAL)
	if not glass:
		var count:=clampi(roundi(h/0.23),2,13)
		for i in count:
			block(x,y-h*(i+0.18)/count,z+0.105,w-0.08,h/count*0.42,0.105,STEEL,METAL)
	elif lit:
		block(x-w*0.5+step*0.5,y-0.17,z+0.055,step*0.61,0.068,0.055,LIGHT,Parts.LAMP)

# Full-scale service halls on the ordinary facade. No relation to player
# position, route metadata or reachable floors.
func hall(w:float,h:float,d:float,variant:float,freight:bool) -> void:
	var hand:=1.0 if variant>0.5 else -1.0
	var jamb:=clampf(w*0.14,1.85,4.6)
	var chase:=clampf(w*0.21,3.0,7.4)
	var bay:=w-jamb-chase
	var x:=hand*(jamb-chase)*0.5
	var back:=d*0.36
	var boot:=minf(h*0.14,2.4)
	var head:=minf(h*0.57,17.0)
	var panes:=minf(2.35,h*0.145)
	var apron:=minf(h*0.11,1.85)
	var crown:=head+panes+apron
	block(0,boot,d,w,boot,d,stone,CON,-1)
	block(0,h,back,w,h-boot,back,stone.darkened(0.16),CON,-1)
	block(0,h,d*0.93,w,h-crown,d*0.93-back,stone,CON,-1)
	block(x,head,d,bay,apron,d-back,stone,CON,-1)
	grille(x,crown-apron,back+0.13,bay,panes,true)
	block(x,crown,d*0.96,bay,apron,d*0.96-back,stone,CON,-1)
	grille(x,head-apron,back+0.13,bay,head-apron-boot,false)
	if freight and close:
		block(x,head-apron-0.12,back+0.61,bay*0.36,0.103,0.14,LIGHT,Parts.LAMP)
	var u:float=-hand*(w-jamb)*0.5
	block(u,crown,d*0.74,jamb,crown-boot,d*0.74-back,stone,CON,-1)
	rake(u,boot-0.31,crown+0.42,d*0.92,d*0.59,jamb*0.87,d*0.39,stone)
	rake(x,boot*0.64,boot+0.34,d*0.99,d*0.72,bay-0.12,0.22,stone,false)
	var rad:=minf(0.63,minf(d*0.145,chase*0.136))
	var pipe_x:float=hand*(w-chase)*0.5
	riser(pipe_x-hand*rad*1.61,boot,crown-1.05,d-rad*1.2,back,rad)
	if close:riser(pipe_x+hand*rad*1.61,boot,head-0.42,d-rad*1.55,back,rad*0.72)
