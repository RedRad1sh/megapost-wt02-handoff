extends RefCounted
## Shared castings, one body per coach. X follows the coaches, -Z faces the
## loading edge. Both power units face out. Y is relative to station level.
const M:=preload("res://world/events/MachineMetal.gd")
const Line:=preload("res://world/events/FreightLine.gd")
const Parts:=Line.Parts
const INK:=M.INK
const STEEL:=M.IRON
const SHELL:=Color("#475f67")
const LIGHT:=Color("#aeb7b5")
const GLASS:=Color("#111a20")
const PALE:=M.PLATE
const WHITE:=Color("#c6e2e3")

static func hull(body:AnimatableBody3D,at:Vector3,size:Vector3) -> void:
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	shape.shape=box
	shape.position=at
	body.add_child(shape)

static func assemble(body:AnimatableBody3D,q:Dictionary,lamps:Parts) -> void:
	# Straight pose for offline model export.
	var half:=int(q.cars)>>1
	for i in range(-half,half+1):
		coach(body,q,lamps,i,Vector3.RIGHT*(i*Line.PITCH))

static func coach(body:AnimatableBody3D,q:Dictionary,lamps:Parts,i:int,centre:=Vector3.ZERO,visual:Node3D=body) -> void:
	var base:=Parts.material()
	var half:=int(q.cars)>>1
	var swap:bool=(q.roll>>10)%2==1
	var car:=Node3D.new()
	car.position=centre
	visual.add_child(car)
	M.part(&"Suspension",_frame,car,base)
	if i<half:
		M.part(&"FlexCoupler",_coupler,car,base).position.x=Line.PITCH*0.5
	if i==0:
		car.name="ServiceWell"
		M.part(&"TransitWell",_well,car,base)
		hull(body,Vector3(0,-0.04,0),Vector3(13.54,1,Line.WIDTH))
		hull(body,Vector3(0,1.04,2.93),Vector3(13.4,1.16,0.32))
		hull(body,Vector3(0,6.27,0),Vector3(12.1,0.38,5.41))
		for s:float in [-1,1]:
			hull(body,Vector3(s*5.47,3.27,0),Vector3(0.64,5.62,5.64))
			lamps.box(Vector3(4.95*s,3.93,-2.88),Vector3(0.19,2.78,0.10),WHITE,Parts.LAMP)
			lamps.box(Vector3(0,6.02,1.62*s),Vector3(7.94,0.08,0.18),WHITE,Parts.LAMP)
		lamps.box(Vector3(0,0.06,-3.16),Vector3(7.91,0.17,0.048),WHITE,Parts.LAMP)
		return
	if absi(i)==half:
		car.name="Motor"+str(i)
		if i<0: car.rotation.y=PI
		M.part(&"Tractor",_tractor,car,base)
		for s:float in [-1,1]:
			lamps.box(centre+Vector3(signi(i)*6.87,3.9,s*1.44),Vector3(0.08,0.28,1.26),WHITE,Parts.LAMP)
	elif ((i<0)!=swap if absi(i)==1 else ((q.roll>>(i+9))&1)==0):
		car.name="Reservoir"+str(i)
		M.part(&"Reservoir",_tank,car,base)
	else:
		car.name="Mail"+str(i)
		M.part(&"MailCassettes",_mail,car,base)
	hull(body,centre+Vector3.UP*2.97,Vector3(13.6,6.22,5.93))
	for s:float in [-1,1]:
		lamps.box(centre+Vector3(0,-0.07,s*3.157),Vector3(1.15,0.086,0.046),Line.COLD,Parts.LAMP)

static func _frame(m:M) -> void:
	m.panel(Vector3(0,-0.04,0),Vector3(13.54,1.0,Line.WIDTH),STEEL,0.092)
	m.panel(Vector3(0,-0.73,0),Vector3(12.69,0.4,5.51),INK,0.09)
	for s:float in [-1,1]:
		m.panel(Vector3(0,0.085,s*3.162),Vector3(11.98,0.098,0.086),PALE)
		m.panel(Vector3(0,-0.92,s*2.1),Vector3(11.84,0.24,0.28),STEEL)
		var x:=4.52*s
		m.panel(Vector3(x,6.32,0),Vector3(1.44,0.41,5.33),INK,0.064)
		m.panel(Vector3(x,6.82,0),Vector3(1.14,0.68,2.96),STEEL,0.093)
		m.panel(Vector3(x,7.71,0),Vector3(3.38,1.22,2.78),INK,0.12)
		for k:float in [-1,1]:
			m.panel(Vector3(x,8.49,1.02*k),Vector3(3.58,0.34,0.79),PALE,0.075)
			m.panel(Vector3(x,7.75,1.414*k),Vector3(2.94,0.7,0.14),STEEL)
			for j in 6:
				m.panel(Vector3(x-1.15+0.46*j,7.78,1.53*k),Vector3(0.17,0.92,0.14),PALE)
			m.rod(Vector3(x,6.61,0.89*k),Vector3(x,7.49,2.19*k),0.172,PALE,12)
			m.rod(Vector3(x-1.13,7.49,2.19*k),Vector3(x+1.13,7.49,2.19*k),0.224,STEEL,12)
			m.panel(Vector3(x,-0.22,3.13*k),Vector3(1.42,0.34,0.14),INK)
			for j in 3:
				m.panel(Vector3(x-0.38+0.38*j,-0.21,3.22*k),Vector3(0.19,0.18,0.07),LIGHT)

static func _coupler(m:M) -> void:
	m.panel(Vector3(0,0.96,0),Vector3(2.54,0.67,1.72),INK)
	for z:float in [-1.74,1.74]:
		m.rod(Vector3(-1,0,z),Vector3(1,0,z),0.21,STEEL)
		for i in 6:
			var x:=-0.36+0.144*i
			m.rod(Vector3(x-0.047,0,z),Vector3(x+0.047,0,z),0.29,INK,12)

static func _well(m:M) -> void:
	m.panel(Vector3(0,6.27,0),Vector3(12.1,0.38,5.41),STEEL,0.062)
	# A suspended destination board over the far rail leaves the sightline open.
	m.panel(Vector3(0,4.58,2.47),Vector3(5.06,1.14,0.17),INK,0.05)
	for x:float in [-2.13,2.13]:
		m.rod(Vector3(x,5.11,2.47),Vector3(x,6.14,2.47),0.046,STEEL)
	m.panel(Vector3(0,0.81,2.93),Vector3(13.4,0.7,0.32),INK)
	m.rod(Vector3(-5.36,1.58,2.93),Vector3(5.36,1.58,2.93),0.078,PALE)
	for j in 5:
		m.rod(Vector3(-4+j*2,1.08,2.93),Vector3(-4+j*2,1.57,2.93),0.055,STEEL)
	for s:float in [-1,1]:
		var x:=s*5.47
		m.panel(Vector3(x,3.27,0),Vector3(0.64,5.62,5.64),SHELL,0.113)
		for k:float in [-1,1]:
			m.panel(Vector3(x,3.31,k*2.71),Vector3(1.38,5.7,0.56),INK,0.065)
			m.panel(Vector3(x,3.27,k*3.02),Vector3(0.79,5.33,0.15),STEEL)
			m.panel(Vector3(x,1.06,k*2.82),Vector3(1.54,1.2,0.6),STEEL)
		m.panel(Vector3(x-s*0.36,3.31,0),Vector3(0.16,4.99,3.86),INK)
		for j in 9:
			m.panel(Vector3(x-s*0.51,1.41+j*0.37,0),Vector3(0.18,0.196,3.68),STEEL)
		m.rod(Vector3(x-s*0.47,0.46,2.02),Vector3(x-s*0.47,6.08,2.02),0.077,LIGHT)

static func _tractor(m:M) -> void:
	# Eight-sided cast nose steps down around a recessed scanner slit.
	var rings:=[]
	for r:Array in [[-6.58,2.48,0.54,5.83],[-6.12,2.93,0.46,6.16],[3.56,2.93,0.46,6.16],
			[5.13,2.85,0.46,5.74],[6.12,2.65,0.59,4.71],[6.71,2.36,1.11,4.48]]:
		var x:float=r[0]
		var w:float=r[1]
		var a:float=r[2]
		var b:float=r[3]
		var ring:=[]
		for yz:Vector2 in [Vector2(a,-w+0.57),Vector2(a,w-0.57),Vector2(a+0.61,w),Vector2(b-0.74,w),
			Vector2(b,w-0.68),Vector2(b,-w+0.68),Vector2(b-0.74,-w),Vector2(a+0.61,-w)]:
			ring.append(Vector3(x,yz.x,yz.y))
		rings.append(ring)
	var start:=m.near.size()
	for i in rings.size()-1:
		for j in 8:
			var k:=(j+1)%8
			m._face([rings[i][j],rings[i+1][j],rings[i+1][k],rings[i][k]],SHELL if j>0 else INK,M.Finish.PAINT)
	var cap:Array=rings.back().duplicate()
	cap.reverse()
	for face:Array in [rings.front(),cap]:
		for i in range(1,7): m._face([face[0],face[i],face[i+1]],STEEL,M.Finish.PAINT)
	for i in range(start,m.near.size()): m.far.append(m.near[i])
	m.panel(Vector3(6.74,3.9,0),Vector3(0.19,0.74,4.42),GLASS,0.084)
	m.panel(Vector3(6.72,2.22,0),Vector3(0.24,1.94,3.42),INK,0.08)
	for i in 10:
		m.panel(Vector3(6.91,2.23,(i-4.5)*0.328),Vector3(0.21,1.75,0.143),PALE,0.041)
	for s:float in [-1,1]:
		m.panel(Vector3(-2.34,3.14,s*2.94),Vector3(6.7,3.37,0.22),INK,0.07)
		for i in 14:
			m.panel(Vector3(-5.34+i*0.46,3.2,s*3.094),Vector3(0.25,3.06,0.21),STEEL,0.045)
		m.panel(Vector3(2.39,3.12,s*2.959),Vector3(2.11,3.67,0.19),PALE,0.038)
		for i in 3:
			m.panel(Vector3(2.39,4.26-i*0.29,s*3.069),Vector3(1.73,0.134,0.085),INK)
		m.rod(Vector3(-5.61,1.04,s*2.94),Vector3(4.96,1.04,s*2.94),0.146,PALE)
	m.panel(Vector3(4.51,5.91,0),Vector3(1.49,0.46,3.54),INK,0.055)

static func _tank(m:M) -> void:
	var at:=Vector3(0,3.16,0)
	m.turned(at,Vector3.RIGHT,[[-6.44,0.54],[-6.24,1.45],[-5.83,2.19],[-5.29,2.57],
		[-4.65,2.68],[4.65,2.68],[5.29,2.57],[5.83,2.19],[6.24,1.45],[6.44,0.54]],PALE,40)
	m.panel(Vector3(0,5.94,0),Vector3(11.5,0.38,1.74),STEEL)
	for s:float in [-1,1]:
		for i in [1.56,4.31]:
			m.turned(at+Vector3.RIGHT*i*s,Vector3.RIGHT,[[-0.24,2.66],[-0.19,2.79],[0.19,2.79],[0.24,2.66]],INK,40)
		m.panel(Vector3(s*4.31,1.04,0),Vector3(0.82,1.16,5.32),STEEL,0.087)
		m.rod(Vector3(-5.02,1.78,2.46*s),Vector3(5.02,1.78,2.46*s),0.114,INK,12)
		m.rod(Vector3(0,3.19,2.57*s),Vector3(0,3.19,2.83*s),0.96,STEEL,32)
		m.rod(Vector3(0,3.19,2.82*s),Vector3(0,3.19,2.94*s),0.74,INK,32)
		for i in 12:
			var r:=Vector3.UP.rotated(Vector3.BACK,TAU*i/12.0)*0.85
			m.rod(r+Vector3(0,3.19,2.81*s),r+Vector3(0,3.19,2.91*s),0.074,LIGHT,6)

static func _mail(m:M) -> void:
	m.panel(Vector3(0,3.29,0),Vector3(12.96,5.66,4.94),INK,0.13)
	for i in 4:
		var x:=(i-1.5)*3.16
		for s:float in [-1,1]:
			for j in 2:
				var y:=1.94+2.68*j
				var tint:=LIGHT if (i+2*j)%3==0 else PALE
				m.panel(Vector3(x,y,2.67*s),Vector3(3.04,2.58,0.57),tint,0.089)
				m.panel(Vector3(x,y-0.31,2.97*s),Vector3(0.26,1.96,0.16),STEEL)
				m.panel(Vector3(x,y+0.71,2.96*s),Vector3(1.05,0.31,0.12),INK)
				m.panel(Vector3(x+0.24,y+0.71,3.03*s),Vector3(0.38,0.12,0.063),LIGHT)
			m.panel(Vector3(x,3.28,2.78*s),Vector3(3.12,0.092,0.53),STEEL)
	for s:float in [-1,1]:
		m.panel(Vector3(6.43*s,3.24,0),Vector3(0.47,5.53,5.82),STEEL)
