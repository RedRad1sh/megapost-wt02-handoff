extends RefCounted
## Human-scale equipment. Local +Z faces the usable lane, Y is measured from
## the actual slab. One simple collision per large object, never per fastener.
const Parts := preload("res://world/city/CityParts.gd")
const Notes := Parts.StreetNotes
enum Kind { RECLAIM, POST, ARCHIVE, PRESSURE, REPAIR, POWER, LOADING, RELAY, BEACON }

const BLACK := Color("#222a2e")
const IRON := Color("#424e53")
const GALV := Color("#899392")
const BONE := Color("#bdc2b9")
const FROST := Color("#abccc9")
const PAINT := [Color("#465d62"),Color("#636f6b"),Color("#576171"),Color("#505e5a")]
const WRAP := [Color("#928779"),Color("#a8a397"),Color("#7e7c72"),Color("#747b79")]

var p: Parts
var solids: Array
var o: Vector3
var x: Vector3
var z: Vector3
var roll: int
var enamel: Color

func _init(parts:Parts, bodies:Array, site:Dictionary) -> void:
	p=parts
	solids=bodies
	o=site.origin
	z=site.front
	x=Vector3.UP.cross(z)
	roll=site.roll
	enamel=PAINT[(roll>>9)%PAINT.size()]
	var old:=p.collide
	p.collide=false
	match site.kind:
		Kind.RECLAIM: _reclaim(site.get("trace")==&"coals")
		Kind.POST:
			_cart()
			if site.get("trace")==&"lantern":
				hull(-0.89,0,-1.10,0.51,1.77,0.39)
		Kind.ARCHIVE: _archive()
		Kind.PRESSURE: _pressure()
		Kind.REPAIR: _bench()
		Kind.POWER: _power()
		Kind.LOADING: _loading(site.has("fault"))
		Kind.RELAY,Kind.BEACON: _bridge(site.kind==Kind.BEACON)
	p.collide=old

func _pt(u:float,y:float,v:float) -> Vector3:
	return o+x*u+Vector3.UP*y+z*v

func _size(w:float,h:float,d:float) -> Vector3:
	return x.abs()*w+Vector3.UP*h+z.abs()*d

func box(u:float,bottom:float,v:float,w:float,h:float,d:float,tone:Color,kind:=Parts.METAL) -> void:
	p.box(_pt(u,bottom+h*0.5,v),_size(w,h,d),tone,kind)

func hull(u:float,bottom:float,v:float,w:float,h:float,d:float) -> void:
	solids.append([_size(w,h,d),Transform3D(Basis.IDENTITY,_pt(u,bottom+h*0.5,v))])

func tube(a:Vector3,b:Vector3,r:float,tone:Color) -> void:
	# Keep short bends and small glands, down to 1 mm.
	p.tube(_pt(a.x,a.y,a.z),_pt(b.x,b.y,b.z),r,tone,Parts.METAL,0.000001)

func post(u:float,y:float,v:float,h:float,r:float,tone:Color) -> void:
	tube(Vector3(u,y,v),Vector3(u,y+h,v),r,tone)

func strip(u:float,y:float,v:float,w:float) -> void:
	box(u,y,v,w,0.046,0.038,FROST,Parts.LAMP)

# A suspended feed cable between two defined terminations. Never spans the path.
func _lead(a:Vector3,b:Vector3,sag:float,r:float) -> void:
	var prev:=a
	for i in range(1,7):
		var t:=float(i)/6.0
		var point:=a.lerp(b,t)-Vector3.UP*(4.0*sag*t*(1.0-t))
		var overlap:=(point-prev).normalized()*r*0.28
		tube(prev-overlap,point+overlap,r,BLACK)
		prev=point

## Folded cartons. The paper, bands and address labels occupy separate planes.
func _parcel(u:float,y:float,v:float,w:float,h:float,d:float,id:int) -> void:
	box(u,y,v,w,h,d,WRAP[id%4],Parts.PANEL)
	var side:=1.0 if id%2 else -1.0
	box(u+side*w*0.23,y+0.009,v,w*0.11,h-0.018,d+0.014,IRON)
	box(u+side*w*0.23,y+h,v,w*0.11,0.008,d,IRON)
	box(u-side*w*0.17,y+h,v+0.03,w*0.29,0.007,d*0.37,BONE,Parts.PANEL)
	if h>0.29: _waybill(u-side*w*0.18,y+0.1,v+d*0.5)

func _waybill(u:float,y:float,v:float) -> void:
	model("label",u,y+0.074,v+0.005,BONE,0.0,Vector3(0.225,0.148,1))

func _trunk(u:float,y:float,v:float,w:float,h:float,d:float) -> void:
	box(u,y,v,w,h-0.076,d,enamel)
	box(u,y+h-0.076,v,w+0.048,0.076,d+0.045,GALV)
	for side in [-1,1]:
		box(u+side*w*0.32,y+h-0.151,v+d*0.5+0.022,0.075,0.119,0.045,BLACK)
	box(u,y+h*0.48,v+d*0.5+0.014,w*0.24,0.052,0.035,BONE)
	if w<1.5:
		for side in [-1,1]:
			var a:float=u+side*w*0.32
			box(a,y+h-0.115,v+d*0.5+0.048,0.046,0.061,0.025,GALV)
			box(a,y+h-0.136,v+d*0.5+0.062,0.028,0.022,0.013,BLACK)
			box(u+side*w*0.445,y+0.018,v+d*0.5,0.035,h-0.113,0.031,IRON)
	if w>1.0: _waybill(u-0.33*w,y+0.105,v+d*0.5+0.004)

# One transform per whole model. All coordinates remain in the reserved strip.
func model(id:String,u:float,y:float,v:float,tone:Color,yaw:=0.0,scale:=Vector3.ONE) -> void:
	var basis := Basis(x,Vector3.UP,z)*Basis(Vector3.UP,yaw)*Basis.from_scale(scale)
	p.add_street(id,[[Transform3D(basis,_pt(u,y,v)),tone,Color(Parts.METAL,0,0,0),false]])

func _axle(id:String,u:float,h:float,v:float,diameter:float) -> void:
	var basis := Basis(x,z,Vector3.DOWN)*Basis.from_scale(Vector3(diameter,1,diameter))
	p.add_street(id,[[Transform3D(basis,_pt(u,h,v)),Color.WHITE,Color(Parts.METAL,0,0,0),false]])

func _note(pool:Array,chance:int,u:float,h:float,v:float,yaw:=0.0) -> void:
	var text := Notes.pick(pool,roll,chance)
	if text.is_empty(): return
	model("note",u,h,v,Color("#ded5bb"),yaw+0.035*float(roll%5-2))
	p.street_notes.append([p.street["note"].back()[0],text])

func _drum(u:float,v:float,index:int) -> void:
	var yaw := 0.095*float(((roll>>(index*3))%9)-4)
	if index==1: yaw -= 1.48
	if index==2: yaw += 0.97
	model("barrel",u,0,v,PAINT[(roll+index)%4] if index!=1 else Color("#646964"),yaw)
	hull(u,0,v,0.597,0.95,0.597)
	if index==0:
		# Follow the recessed lid, between both filler plugs.
		_note(Notes.RECLAIM,24,u+0.034*sin(yaw),0.95,v+0.034*cos(yaw),yaw)

func _bag_at(u:float,v:float,k:float) -> void:
	var scale := Vector3(k,k*(0.84+0.09*((roll>>4)%4)),k*0.93)
	model("bag",u,0,v,Color("#263035") if k>0.8 else Color("#424a47"),float(roll%9)*0.63+k,scale)
	hull(u,0,v,0.57*k,0.53*scale.y,0.53*k)

func _waste_paper(u:float,v:float) -> void:
	model("scrap",u,0,v,WRAP[roll%4],0.5+0.23*(roll%7))
	model("scrap",u+0.246,0,v-0.058,BONE,-0.41,Vector3(0.71,0.84,0.89))

# The machine accepts sealed drums. Human refuse accumulates at one end,
# beyond the sensor post. The clear side always faces the moving courier.
func _reclaim(hot:bool) -> void:
	if hot:
		model("brazier",-0.46,0,0.067,Color("#5a5751"))
		hull(-0.46,0,0.067,0.6,0.53,0.6)
		# Charred broken pieces of a packing skid inside the cut drum.
		for i in 4:
			var a:=0.33+float(i)*1.48
			var xf:=Transform3D(Basis(x,Vector3.UP,z)*Basis(Vector3.UP,a)*Basis(Vector3.BACK,0.55),_pt(-0.46+cos(a)*0.095,0.51,0.067-sin(a)*0.095))
			p.add_street("case",[[xf.scaled_local(Vector3(0.313,0.069,0.083)),BLACK,Color(Parts.METAL,0,0,0),false]])
	else:
		_drum(-0.46,0.067,0)
	var cycle:=(roll>>9)%4
	if cycle!=0: _drum(-1.24,-0.076,1)
	if cycle==0:
		_waste_paper(-1.207,0.028)
	elif roll&8:
		_drum(-2.01,0.063,2)
	else:
		model("carton",-2.08,0,-0.075,Color("#bdb9ac"),0.35,Vector3(0.94,0.63,0.93))
		hull(-2.08,0,-0.075,0.64,0.22,0.46)
	# Weigh-in reader, protected optics, cable gland and skirt.
	box(0.32,0,-0.22,0.43,0.097,0.52,BLACK)
	box(0.32,0.097,-0.22,0.275,1.43,0.36,IRON)
	box(0.32,1.21,-0.015,0.38,0.361,0.194,enamel)
	box(0.32,1.258,0.084,0.301,0.227,0.04,BLACK)
	strip(0.32,1.394,0.109,0.207)
	box(0.32,1.571,-0.004,0.462,0.048,0.35,GALV)
	for side in [-1,1]:
		var a:float=0.32+0.173*side
		box(a,1.217,0.079,0.021,0.33,0.113,IRON)
		tube(Vector3(a,1.519,0.035),Vector3(a,1.519,0.147),0.012,GALV)
	for i in 4: box(0.256+i*0.042,1.3,0.106,0.022,0.037,0.013,GALV if i==0 else IRON)
	_waybill(0.32,0.728,-0.04)
	hull(0.32,0,-0.164,0.355,1.6,0.47)
	for i in 4: box(0.32,0.21+0.065*i,-0.033,0.198,0.032,0.042,BLACK)
	_lead(Vector3(0.14,1.282,-0.056),Vector3(0.19,0.118,-0.284),0.17,0.023)
	if cycle==1:
		# Freshly emptied, with only the split packaging left behind.
		model("carton",1.226,0,-0.171,Color("#cac6b9"),-0.31)
		hull(1.226,0,-0.171,0.69,0.34,0.52)
		_waste_paper(0.919,0.398)
		return
	_bag_at(1.015,-0.102,1.03)
	if cycle==2:
		_waste_paper(0.882,0.464)
		return
	if roll&2:
		_bag_at(1.609,0.082,0.714)
		_waste_paper(1.794,0.425)
	else:
		model("carton",1.886,0,-0.138,Color.WHITE,-0.19)
		hull(1.886,0,-0.138,0.68,0.37,0.48)
		_waste_paper(1.492,0.374)
	model("tin",0.713,0,0.293,GALV)
	if roll%3:
		# A crushed can rolled against the other one, resting on its side.
		var tilt := Basis(x,Vector3.UP,z)*Basis(Vector3.UP,0.38)*Basis(Vector3.FORWARD,PI*0.5)
		p.add_street("tin",[[Transform3D(tilt,_pt(0.439,0.072,0.444)),IRON,Color(Parts.METAL,0,0,0),false]])
		model("scrap",-1.663,0,0.41,WRAP[2],-0.56)

## Sorting trolley with recessed axle hubs, push bar and an open loading side.
func _cart() -> void:
	var u:=-0.74
	for side in [-1,1]:
		var a:float=u+side*0.82
		for at in [-0.39,0.39]:
			_axle("wheel",a,0.15,at,1.0)
			box(a,0.199,at,0.106,0.092,0.171,IRON)
			box(a,0.26,at,0.194,0.034,0.19,GALV)
		for v in [-0.52,0.52]:
			post(u+side*0.99,0.44,v,1.48,0.043,GALV)
		for row in 3:
			box(u+side*0.99,0.61+row*0.61,0,0.058,0.051,1.043,IRON)
		for j in 3:
			post(u+side*0.99,0.44,(j-1)*0.245,1.41,0.015,IRON)
	box(u,0.29,0,2.16,0.15,1.17,enamel)
	for v in [-0.38,0.38]:
		tube(Vector3(u-0.99,0.635,v),Vector3(u-1.42,1.17,v),0.043,GALV)
	tube(Vector3(u-1.42,1.17,-0.41),Vector3(u-1.42,1.17,0.41),0.051,BLACK)
	box(u-0.99,1.28,0.55,0.31,0.224,0.066,enamel)
	_waybill(u-0.99,1.319,0.589)
	for j in 3:
		box(u,0.63+j*0.59,-0.52,1.922,0.055,0.05,GALV)
	for side in [-1,1]:
		var n:=1+(roll>>3)%3 if side==1 else 3
		for j in n:
			_parcel(u+side*0.46,0.44+j*0.382,0.023*side,0.87,0.374,0.86,roll+j+int(side))
	hull(u,0,0,2.16,0.44,1.17)
	hull(u-0.46,0.44,-0.024,0.94,1.146,0.91)
	hull(u+0.46,0.44,0.024,0.94,0.382*(1+(roll>>3)%3),0.91)
	for side in [-1,1]:
		hull(u+side*0.99,0.44,0,0.08,1.48,1.08)
	hull(u,0.44,-0.52,1.91,1.41,0.065)
	_trunk(1.56,0,-0.1,1.36,0.67,1.07)
	hull(1.56,0,-0.1,1.39,0.67,1.09)
	_note(Notes.FREIGHT,17,1.373,0.67,0.147,0.184)
	if roll&16:
		model("carton",2.652,0,0.058,Color.WHITE,-0.13,Vector3.ONE*0.84)
		hull(2.652,0,0.058,0.55,0.29,0.41)
	_waste_paper(0.497,0.37)

func _archive() -> void:
	# Return slots, a shuttered section and envelopes left in the side tray.
	var n:=2+roll%2
	for i in n:
		var u:=-1.52+i*1.03
		box(u,0,-0.13,0.88,0.17,0.59,BLACK)
		box(u,0.17,-0.13,1.0,2.07,0.74,enamel)
		box(u,2.24,-0.075,1.02,0.085,0.89,IRON)
		for j in 4:
			var y:=0.27+j*0.481
			var open:bool=j==(roll>>6)%4 and i==0
			box(u,y,0.267,0.85,0.43,0.077,BLACK if open else IRON)
			box(u-0.21,y+0.24,0.316,0.3,0.1,0.025,BONE if (roll+j+i)%3 else GALV)
			box(u+0.19,y+0.11,0.332,0.26,0.047,0.068,GALV)
			if open: strip(u,y+0.37,0.314,0.72)
		hull(u,0,-0.065,1.0,2.325,0.84)
	var end:=-1.52+n*1.03
	box(end,0,0,0.67,0.91,0.66,IRON)
	box(end,0.91,0,0.85,0.07,0.91,GALV)
	for i in 5:
		box(end-0.26+i*0.13,0.98,-0.185,0.1,0.22+(i*3+roll)%5*0.045,0.39,WRAP[(roll+i)%4],Parts.PANEL)
	hull(end,0,0,0.78,0.98,0.84)
	hull(end,0.98,-0.185,0.64,0.36,0.39)
	_note(Notes.RECORDS,29,end-0.08,0.98,0.244,-0.146)
	_waste_paper(end-0.58,0.52)
	if roll%3==0: _bag_at(end+0.871,-0.089,0.82)

func _pressure() -> void:
	var n:=2+roll%3
	var first:=-0.5*(n-1)*1.03
	for i in n:
		var u:=first+1.03*i
		var h:=1.75+0.17*((roll+i)%3)
		post(u,0,0,0.18,0.44,BLACK)
		post(u,0.18,0,h,0.39,enamel if i else GALV)
		for y in [0.39,h-0.065]: post(u,y,0,0.082,0.417,IRON)
		post(u,h+0.18,0,0.13,0.275,IRON)
		post(u,h+0.31,0,2.43-h,0.084,GALV)
		box(u,1.23,0.395,0.21,0.33,0.065,BLACK)
		if i==(roll>>5)%n: strip(u,1.48,0.432,0.14)
		hull(u,0,0,0.8,h+0.31,0.81)
	tube(Vector3(first-0.19,2.74,0),Vector3(-first+0.19,2.74,0),0.145,IRON)
	hull(0,2.6,0,0.38-2*first,0.28,0.29)
	var a:=first-0.84
	box(a,0,0,0.52,1.28,0.71,IRON)
	box(a,1.28,0,0.58,0.48,0.72,enamel)
	box(a,1.36,0.37,0.42,0.28,0.046,BLACK)
	strip(a-0.045,1.53,0.406,0.23)
	tube(Vector3(a+0.2,0.48,0),Vector3(first,0.48,0),0.12,GALV)
	hull(a,0,0,0.57,1.76,0.75)

	if roll&8: _drum(-first+0.934,0,1)

func _bench() -> void:
	box(-0.4,0,0,1.08,0.9,0.75,IRON)
	for i in 4:
		box(-0.4,0.07+0.2*i,0.393,0.98,0.172,0.058,enamel)
		box(-0.4,0.16+0.2*i,0.44,0.41,0.046,0.048,GALV)
	for u in [-1.6,1.08]:
		box(u,0,0,0.145,0.9,0.72,IRON)
		box(u,0.98,-0.4,0.09,1.22,0.093,GALV)
	box(-0.25,0.9,0,3.21,0.08,0.97,GALV)
	box(-0.26,2.2,-0.28,2.94,0.143,0.46,IRON)
	box(-0.32,2.162,-0.17,2.48,0.038,0.12,FROST,Parts.LAMP)
	box(-0.26,1.42,-0.36,2.66,0.55,0.074,BLACK)
	for j in 5:
		var u:=-1.24+j*0.223
		var length:=0.17+0.03*float((roll+j)%5)
		box(u,1.716,-0.292,0.095,0.1,0.078,IRON)
		post(u,1.45,-0.242,length,0.029,BLACK if j%2 else enamel)
		post(u,1.45+length,-0.242,0.42-length,0.013,GALV)
		box(u,1.415,-0.242,0.056,0.035,0.061,GALV)
	_waybill(0.284,1.669,-0.321)
	for i in 2:
		var u:=0.604+i*0.231
		tube(Vector3(u,1.805,-0.345),Vector3(u,1.805,-0.20),0.054,GALV)
		_lead(Vector3(u,1.81,-0.21),Vector3(u+0.14,1.78,-0.3),0.28+i*0.09,0.017)
	_trunk(0.65,0.98,0.047,0.84,0.41,0.56)
	post(-1.26,0.98,0.14,0.19,0.125,IRON)
	hull(-0.25,0,0,3.18,0.98,0.95)
	hull(-0.26,0.98,-0.4,2.78,1.33,0.15)
	hull(0.65,0.98,0.047,0.86,0.41,0.58)
	# Reel feed and a small vice bolted to the front edge of the bench.
	box(-0.57,0.98,0.29,0.43,0.1,0.31,IRON)
	for j in 2:
		box(-0.69+j*0.22,1.08,0.305,0.079,0.165,0.23,enamel)
		box(-0.69+j*0.22,1.245,0.305,0.102,0.04,0.265,GALV)
	tube(Vector3(-0.97,1.146,0.302),Vector3(-0.69,1.146,0.302),0.032,BLACK)
	box(1.074,1.39,-0.27,0.178,0.34,0.19,enamel)
	var r:=0.44+0.053*float(roll%4)
	_axle("reel",2.12,r,0,2.0*r)
	hull(2.12,0,0,2*r,2*r,0.8)
	_lead(Vector3(1.14,1.51,-0.24),Vector3(2.12,r*1.73,-0.22),0.29,0.034)
	_note(Notes.REPAIR,29,0.563,1.39,0.112,-0.124)
	model("tin",-1.522,0.98,-0.052,IRON)
	if roll&32: _bag_at(-2.37,0,0.89)

func _power() -> void:
	box(0,0,0,3.46,0.25,1.26,BLACK)
	box(0,0.25,0,3.3,1.56,1.11,enamel)
	for i in 3:
		var a:=(i-1)*1.04
		box(a,0.32,0.568,0.93,1.4,0.086,IRON)
		for j in 5: box(a,0.57+j*0.13,0.63,0.76,0.062,0.067,BLACK)
		box(a,1.41,0.624,0.56,0.122,0.057,GALV)
		if i==(roll>>4)%3: strip(a,1.45,0.666,0.37)
		post(a,1.81,-0.14,0.82,0.074,BLACK)
		for j in 4: post(a,1.96+j*0.153,-0.14,0.064,0.159,GALV)
	tube(Vector3(-1.12,2.63,-0.14),Vector3(1.12,2.63,-0.14),0.053,IRON)
	hull(0,0,0,3.38,1.81,1.21)
	hull(0,1.81,-0.14,2.37,0.86,0.27)

	if roll%3==0: _drum(-2.274,0.085,2)

## A two-legged travelling hoist on a shipping pad. Cargo sits on the rollers.
func _loading(fault:bool) -> void:
	var height:=5.8+float(roll%5)*0.36
	for side in [-1,1]:
		var a:float=side*4.32
		box(a,0,0,1.12,0.42,3.54,IRON)
		box(a,0.42,0,0.68,height-0.42,0.72,enamel)
		box(a,0.56,0.39,0.24,height-0.84,0.106,GALV)
		for v in [-1,1]:
			p.beam(_pt(a,0.4,v*1.52),_pt(a,2.7,v*0.26),0.23,0.23,IRON,Parts.METAL)
		box(a,2.81,0.45,0.89,0.43,0.34,BLACK)
		strip(a,2.93,0.626,0.56)
		hull(a,0,0,1.1,0.42,3.52)
		hull(a,0.42,0,0.72,height-0.42,0.78)
	box(0,height,0,10.48,0.69,1.16,IRON)
	box(-0.2,height+0.69,0,10.32,0.14,1.32,GALV)
	hull(0,height,0,10.48,0.83,1.18)
	var u:=0.0 if fault else -1.52+0.41*float((roll>>3)%8)
	if not fault:
		box(u,height-0.51,0,1.86,0.51,1.46,BLACK)
		for side in [-1,1]:
			post(u+side*0.6,height-1.42,0,0.91,0.033,GALV)
		box(u,height-1.73,0,2.08,0.31,0.83,enamel)
		hull(u,height-1.73,0,2.08,0.31,0.83)
	# Running rail, trolley motor and the slack of its live cable.
	box(0,height+0.25,0.601,10.05,0.125,0.091,BLACK)
	box(u,height-0.45,0.76,1.18,0.35,0.212,enamel)
	for i in 3: box(u-0.29+0.29*i,height-0.37,0.881,0.18,0.18,0.064,GALV)
	_lead(Vector3(-4.3,height+0.12,0.49),Vector3(u-0.41,height-0.18,0.77),0.82,0.053)
	for side in [-1,1]:
		var a:float=4.32*side
		p.beam(_pt(a,height-1.76,0),_pt(a-side*1.33,height,0),0.26,0.29,IRON,Parts.METAL)
		for j in 3:
			box(a+0.238,0.87+j*0.219,0.367,0.135,0.145,0.053,BONE)
	box(4.32,1.19,0.54,0.81,0.84,0.32,IRON)
	box(4.32,1.48,0.719,0.62,0.43,0.094,BLACK)
	strip(4.21,1.795,0.769,0.23)
	for side in [-1,1]:
		box(0,0,side*0.73,6.18,0.61,0.16,IRON)
	for i in 16:
		var at:=-2.85+0.38*i
		tube(Vector3(at,0.54,-0.73),Vector3(at,0.54,0.73),0.115,GALV)
	hull(0,0,0,6.18,0.655,1.62)
	for i in 3:
		if fault and i==1: continue # Missing consignment beneath the pickup head.
		var at:=(i-1)*1.83
		var rows:=2 if i==1 else 1+((roll>>(4+i))%3)
		_trunk(at,0.655,0,1.58,0.89,1.19)
		for j in range(1,rows):
			_parcel(at,1.545+(j-1)*0.688,0,1.47,0.68,1.12,roll+i+j)
		hull(at,0.655,0,1.59,0.89+0.688*(rows-1),1.2)

## Outside the bridge fascia. The top rail and the whole running lane stay clear.
func _bridge(beacon:bool) -> void:
	for side in [-1,1]:
		box(side*1.07,-1.23,-0.29,0.23,0.95,1.13,IRON)
		p.beam(_pt(side*1.07,-1.85,0.09),_pt(side*1.07,-1.12,-0.72),0.15,0.21,IRON,Parts.METAL)
	box(0,-0.28,-0.58,2.86,0.21,0.84,enamel)
	if beacon:
		var h:=_mast_height()
		post(-0.84,-0.07,-0.54,h,0.127,GALV)
		box(-0.84,h-0.07,-0.54,0.48,1.19,0.48,IRON)
		for i in 3:
			box(-0.84,h+0.055+0.32*i,-0.287,0.28,0.18,0.064,FROST if i==0 else BLACK,Parts.LAMP if i==0 else Parts.METAL)
		box(-0.84,h+1.12,-0.49,0.63,0.09,0.7,BLACK)
		box(0.39,-0.07,-0.56,1.32,1.52,0.59,enamel)
		for i in 4: box(0.41,0.69+i*0.16,-0.25,1.12,0.064,0.069,BLACK)
	else:
		for i in 3:
			var a:=(i-1)*0.83
			post(a,-0.07,-0.57,1.69,0.31,GALV if i==1 else IRON)
			post(a,1.62,-0.57,0.39,0.093,BLACK)
			post(a,1.77,-0.57,0.09,0.193,enamel)
		tube(Vector3(-0.98,2.01,-0.57),Vector3(0.98,2.01,-0.57),0.085,IRON)
	hull(0,-0.28,-0.58,2.86,0.21,0.84)
	if beacon:
		hull(0.39,-0.07,-0.56,1.32,1.52,0.59)
		hull(-0.84,-0.07,-0.54,0.3,_mast_height()+1.28,0.3)
	else:
		hull(0,-0.07,-0.57,2.27,1.72,0.59)

func _mast_height() -> float:
	return 2.83+0.32*float(roll%5)
