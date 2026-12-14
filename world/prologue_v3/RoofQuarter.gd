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
	_flush()

func _transformer(roll: float) -> void:
	# Two bays share a roof but have different column spacing. Keep both
	# long axes open. The west side is a continuous takeoff for 27 metres.
	var apron := lerpf(8.35,12.32,roll)
	var end := lerpf(92.6,98.5,roll)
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
	for z in [22.57,24.02,31.56,35.18]:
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
