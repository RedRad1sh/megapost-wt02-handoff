extends "res://world/prologue_v3/Precast.gd"
## The service roof of the transformer faces the mail exchange across a
## light slot. The existing indoor cornice remains available at the fork.
const Plan := preload("res://world/city/CityPlan.gd")

func build(room: Node3D,site: Dictionary) -> void:
	_begin(room)
	q.section("TransformerYard")
	_at("TransformerYard")
	var lot: Vector2i = site.lot
	var roll := Plan.r(lot.x,lot.y,site.t,14532)
	_transformer(roll)
	q.section("Exchange")
	_at("Exchange")
	_exchange()
	_public_hall()
	_flush()

func _transformer(roll: float) -> void:
	# Two bays share a roof but have different column spacing. Keep both
	# long axes open. The west side is a continuous takeoff for 27 metres.
	var apron := lerpf(8.35,12.32,roll)
	var end := lerpf(92.6,98.5,roll)
	_feed(end,apron)
	_solid("Plant",64.09,end-0.18,-94.5,-12.1,apron+0.21,44.99)
	_solid("Roof",64,end,-12.1,-10.4,apron,45.1,"paving")
	_solid("Core",end-6.86,end-0.39,-10.4,18.52,31.16,44.76,"wall")
	_solid("Crown",end-7.5,end+0.39,17.92,20.35,30.51,45,"ashlar")
	# The upright transformer bank splits the run into a short cut past
	# the vents and a wide arc around the outer side.
	var x := 74.6+roll*1.6
	_solid("Bank",x,x+5.66,-10.4,-3.69,30.6,39.46,"reveal")
	_solid("Hood",x-0.38,x+6.08,-3.71,-2.62,30.22,39.83,"ashlar")
	for j in 9:
		slab("iron",Vector3(x-0.08,-9.56+j*0.64,35),Vector3(0.39,0.36,7.89),Vector3(0,0,-0.36))
	for i in 7:
		var z := 13.2+i*4.46
		slab("reveal",Vector3(64.13,-11.15,z),Vector3(0.32,0.54,4.23))
		slab("reveal",Vector3(75.16,-10.397,z),Vector3(22.26,0.016,0.046))
		if i%2==0:
			slab("pale",Vector3(64.37,-10.39,z),Vector3(0.27,0.024,2.62))
	for i in 5:
		var p := Vector3(66.68+4.49*i,-10.397,(apron+44.9)*0.5)
		slab("reveal",p,Vector3(0.046,0.012,44.9-apron))
	q.lamp(Vector3(70.8,-6.91,50.2),Color("c7dde1"),1.14,11)

func _exchange() -> void:
	# The loading roof climbs north to a window across the open shaft,
	# or the player may mantle the sill directly from the incline.
	_solid("Vault",52.54,59.57,-94.12,-11.43,2.96,37.94,"wall")
	_solid("Apron",52.43,59.75,-11.43,-10.4,28.75,38.16,"paving")
	_solid("Bed",52.45,59.71,-11.43,-10.82,12.58,28.76,"reveal")
	var lo := Vector3(56.09,-10.4,28.75)
	var hi := Vector3(56.09,-5.33,12.58)
	q.ramp("Slope",lo,hi,7.32,"paving")
	_soffit(lo,hi,7.32,1.41)
	_pitch(lo,hi,7.32)
	_solid("Head",43.02,59.75,-6.92,-5.33,2.78,12.58,"paving")
	_solid("Bearing",43.31,52.6,-95.1,-6.92,3.01,12.31)
	_solid("Plinth",52.59,59.56,-11.46,-6.92,3.06,12.7)
	_solid("Balcony",37.44,43.02,-6.91,-5.33,7.09,12.58,"paving")
	_span(Vector3(43.71,-11.07,9.65),Vector3(38.17,-7.21,9.65),4.98,1.21)
	# Rib under the lintel defines the opening, leaving the full gap clear.
	_solid("Threshold",36.46,44.96,-6.67,-5.33,15.94,16.84,"reveal")
	for x in [37.76,41.97,44.26]:
		slab("pale",Vector3(x,-5.318,12.18),Vector3(1.09,0.025,0.19))
		slab("cold",Vector3(x,-5.49,15.91),Vector3(1.23,0.084,0.081))
	for z in [29.23,31.56,35.18]:
		slab("pale",Vector3(59.78,-10.65,z),Vector3(0.13,0.27,1.17))
	for z in [22.21,23.26,24.31]:
		slab("cold",Vector3(52.47,-5.51,z),Vector3(0.087,0.114,0.67))
	# Both windows lead to the same switchback. Turn west at the half
	# landing and descend to the original pneumatic trunk and receiver.
	_solid("Turn",32.53,35.85,1.47,2.82,36.79,39.85,"paving")
	var a := Vector3(34.19,2.82,36.79)
	var b := Vector3(34.19,0,29.24)
	q.ramp("Return",a,b,3.32,"paving")
	_soffit(a,b,3.32)
	_solid("Foot",32.53,35.85,-1.34,0,24.21,29.24)
	_span(Vector3(35.07,-5.22,27.46),Vector3(31.45,-1.18,27.46),1.3,1.11)
	q.lamp(Vector3(42.15,-1.91,17.86),Color("c9e6f4"),1.42,11)
	q.sign_at("6-Б",Vector3(45.03,-2.72,12.01),PI,0.011)

# Freight doors open directly on the generated city bridge. The outer
# concourse belongs to the city side of the loop, above the loading roofs.
func _public_hall() -> void:
	q.section("Concourse")
	_at("Concourse")
	_solid("ExitScreen",32.6,36,0,1.06,2.63,3)
	_solid("ExitScreen",32.6,37,0,1.06,7,7.36)
	_solid("Shelf",35.92,43.89,-1.59,-0.46,-0.41,3.12,"reveal")
	_solid("Abutment",75.78,89.79,-92.31,-1.41,0.92,8.31)
	_solid("Abutment",95.01,115.5,-94.62,-1.78,1.16,25.86)
	_solid("EastDock",102,112,-1.8,0,-4,1,"paving")
	_solid("WestDock",75.5,84.5,-1.42,0,-4,1,"paving")
	_solid("Dispatch",75.5,90,-1.42,0,1,13.7,"paving")
	_solid("Receiving",94.1,116,-1.8,0,1,26.8,"paving")
	_sorting_loft()
	_solid("Column",111.87,115.12,0,9.25,2.24,6.94,"reveal")
	_solid("Shear",75.92,78.18,0,12.5,6.62,13.19,"wall")
	_solid("Canopy",75.05,88.43,7.22,9.43,3.55,13.71,"ashlar")
	_span(Vector3(77.54,4.3,11.56),Vector3(86.97,7.36,11.56),2.72,1.23)
	_span(Vector3(101,4.8,15.37),Vector3(101,9.42,3.3),2.61,1.23)
	for x in [79.14,85.39]:
		_span(Vector3(x,-7.3,6.47),Vector3(x,-1.76,13),1.02,1.47)
	for x in [79.6,106.9]:
		_span(Vector3(x,-5.22,1.74),Vector3(x,-1.9,-3.46),3.7,1.28)
	for x in [80.27,84.16,87.85]:
		slab("reveal",Vector3(x,0.003,7.6),Vector3(0.056,0.016,11.72))
	for z in [4.73,7.63,10.53]:
		slab("pale",Vector3(89.63,0.013,z),Vector3(0.23,0.025,1.61))
		slab("cold",Vector3(94.08,-0.28,z),Vector3(0.092,0.115,1.75))
	_solid("Rail",75.58,89.78,0,0.84,13.4,13.7)
	_solid("Rail",94.29,98,0,0.86,14.31,14.61)
	for x in [101.28,112.02]:
		slab("reveal",Vector3(x,3.91,14.06),Vector3(5.12,7.82,0.42))
		slab("iron",Vector3(x,3.3,13.78),Vector3(4.41,6.56,0.24))
		for j in 17:
			slab("dark",Vector3(x,0.28+j*0.36,13.64),Vector3(4.39,0.065,0.12))
		slab("cold",Vector3(x,6.91,13.77),Vector3(3.2,0.16,0.44))
	q.sign_at("09",Vector3(113.45,4.54,2.2),PI,0.021)
	q.lamp(Vector3(106,6.18,10.77),Color("cbe4ef"),1.2,14)

# The enclosed freight line climbs out of the building and turns beneath
# the distribution hall. The casing doubles as a high take-off. Keep the
# full-height undercroft open between its two bearing walls.
func _feed(end: float,apron: float) -> void:
	var x := lerpf(87.98,90.34,(end-92.6)/5.9)
	var start := Vector3(x,-10.4,30.52)
	var top := Vector3(x,-5.33,20)
	q.ramp("Feed",start,top,5,"iron")
	_soffit(start,top,5,1.58)
	_solid("Head",64,x+2.5,-7.12,-5.33,13.89,20,"paving")
	_solid("Turn",64,74.9,-7.12,-5.33,7.44,13.89,"paving")
	_solid("Bearing",64.26,68.64,-13.57,-7.12,apron+0.14,19.77)
	_solid("Bearing",x-2.27,x+2.28,-10.4,-7.12,14.01,19.73,"reveal")
	_span(Vector3(66.63,-11.01,apron+1.85),Vector3(66.63,-7.42,8.17),3.22,1.16)
	_span(Vector3(68,-9.41,16.56),Vector3(73,-7.54,16.56),2.72,1.12)
	_span(Vector3(76.16,-7.46,7.61),Vector3(72.17,-7.46,10.06),2.04,1.28)
	for i in 6:
		var u := 65.7+i*3.86
		slab("reveal",Vector3(u,-5.325,16.95),Vector3(0.055,0.015,6.06))
		slab("dark",Vector3(u,-6.2,19.98),Vector3(3.66,1.14,0.23))
		for j in 3:
			slab("iron",Vector3(u,-6.48+j*0.28,20.11),Vector3(3.59,0.12,0.13))
	for u in [69,74,79,84]:
		slab("cold",Vector3(u,-6.01,20.19),Vector3(1.11,0.077,0.09))
	# Roller covers and transverse seams follow the same pitch as the floor.
	_pitch(start,top,5)
	for z in [8.44,10.07,11.7]:
		slab("pale",Vector3(64.39,-5.32,z),Vector3(0.27,0.023,1.08))
		slab("reveal",Vector3(59.49,-5.32,z-0.37),Vector3(0.23,0.023,0.82))


func _pitch(a: Vector3,b: Vector3,w: float) -> void:
	var slope := atan2(b.y-a.y,a.z-b.z)
	var up := Vector3.UP.rotated(Vector3.RIGHT,slope)
	for j in 6:
		var p := a.lerp(b,(j+0.5)/6)
		slab("reveal",p+up*0.007,Vector3(w-0.05,0.019,0.076),Vector3.RIGHT*slope)
		for s: int in [-1,1]:
			var edge := p+Vector3.RIGHT*(w*0.5-0.22)*s
			slab("pale",edge+up*0.011,Vector3(0.095,0.024,1.43),Vector3.RIGHT*slope)
			slab("dark",edge-up*0.48,Vector3(0.54,0.87,0.32),Vector3.RIGHT*slope)
	for s: int in [-1,1]:
		var d := Vector3.RIGHT*s*(w*0.5+0.03)-up*0.72
		bar("iron",a+d,b+d,0.127)

# Walk through the open centre shutter, cross the inside of the tower
# and emerge on its west elevation. The last flight shares the canopy lip.
func _sorting_loft() -> void:
	_solid("Lintel",98.52,115.44,8.97,22.94,14.18,25.63)
	_solid("Bay",98.52,103.98,0,8.97,14.18,20.9)
	_solid("Bay",108.86,115.44,0,8.97,14.18,25.63)
	_solid("Back",98.52,108.86,0,8.97,25.38,25.63)
	_solid("Canopy",94.33,116,8.97,12.41,1.13,9.37,"ashlar")
	_solid("Canopy",98.52,116,8.97,12.41,9.37,14.18,"ashlar")
	# Stair flights fit under the roof girder until the outer turn.
	_flight(Vector3(106.42,0,13.55),Vector3(106.42,3.54,21.14),4.49)
	_solid("Landing",104.17,108.86,0,3.54,21.14,25.38,"paving")
	_flight(Vector3(104.17,3.54,23.24),Vector3(98.39,6.18,23.24),4.16)
	_solid("Corbel",94.12,98.39,4.92,6.18,21.14,25.46,"paving")
	_solid("Cheek",94.16,98.39,6.18,7.23,25.14,25.46)
	_solid("Cheek",94.12,94.47,6.18,7.23,21.14,25.14)
	_span(Vector3(97.18,-0.5,23.4),Vector3(96.16,5.08,23.4),3.29,1.72)
	_span(Vector3(105.41,1.37,23.4),Vector3(97.4,5.3,23.4),2.93,1.21)
	_flight(Vector3(96.37,6.18,21.14),Vector3(96.37,12.41,9.37),4.04)
	_span(Vector3(99.28,5.21,17.1),Vector3(94.46,7.86,17.1),1.67,1.16)
	_solid("Head",98.41,115.5,7.61,8.98,13.41,14.2,"reveal")
	slab("cold",Vector3(106.41,7.51,13.79),Vector3(4.62,0.17,0.25))
	slab("cold",Vector3(106.41,8.82,24.49),Vector3(4.59,0.33,0.16))
	q.lamp(Vector3(106.15,7.09,21.51),Color("c4dbe3"),1.53,11)
	# Ribbed cap and expansion seams stop short of the crossover.
	for i in 5:
		var x := 96.58+i*4.3
		slab("reveal",Vector3(x,12.415,5.23),Vector3(0.055,0.015,8.14))
		slab("reveal",Vector3(x,10.72,1.11),Vector3(3.96,2.4,0.18))
		for j in 4:
			slab("iron",Vector3(x,9.92+j*0.52,1.01),Vector3(3.91,0.27,0.19))
	_solid("Coping",94.34,115.91,12.41,13.31,1.13,1.45)
	_solid("Coping",115.58,116,12.41,13.31,1.45,14.16)
	for z in [4.51,6.29,8.07]:
		slab("pale",Vector3(94.62,12.421,z),Vector3(0.21,0.025,1.23))
		slab("cold",Vector3(88.45,9.14,z),Vector3(0.13,0.18,1.12))
	# Keep the approach clear while tying both canopies into their piers.
	_solid("Coping",75.16,88.36,9.43,10.29,13.4,13.71)
	for x in [78.72,83.5]:
		slab("dark",Vector3(x,8.24,3.51),Vector3(4.62,1.08,0.23))
		for i in 6:
			slab("iron",Vector3(x-1.93+i*0.77,8.24,3.39),Vector3(0.25,1.06,0.22))
