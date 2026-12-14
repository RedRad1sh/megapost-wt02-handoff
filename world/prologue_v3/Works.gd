extends "res://world/prologue_v3/Precast.gd"
## Load paths for the courier line. Coordinates in the same site frame as
## Shell. Only seals, lamps, fins and pipework are in non-solid batches.

func build(room: Node3D) -> void:
	_begin(room)
	_basin()
	_drum()
	_relief()
	_turbines()
	_flush()

func _solid(id: String,x0: float,x1: float,y0: float,y1: float,z0: float,z1: float,role := "wall") -> void:
	var a := Vector3(x0,y0,z0)
	var b := Vector3(x1,y1,z1)
	_mass((a+b)*0.5,b-a,role,id)

# Thicken the sloped concrete under a traction surface, with recessed edges.
# Set back from its ends so the angled end caps cannot catch the capsule.
func _soffit(a: Vector3,b: Vector3,w: float,depth := 1.18) -> void:
	var dir := a.direction_to(b)
	var up := dir.cross(Vector3.UP).cross(dir).normalized()
	var inset := dir*0.14
	var offset := up*(0.30+depth*0.5)
	_span(a+inset-offset,b-inset-offset,w-0.18,depth,"wall","Haunch")
	_span(a+inset-up*0.38,b-inset-up*0.38,w+0.06,0.12,"reveal","Joint")

func _basin() -> void:
	q.section("Spillway")
	_at("Spillway")
	# The walk with the narrow view of the bridge is inside the dam.
	_solid("Abutment",22,59.98,-94,-44.19,57.4,70.96)
	_solid("Threshold",22.02,27.98,-44.21,-42.45,65.94,70.97,"reveal")
	_solid("Sill",37.85,59.97,-44.33,-42.45,65.88,70.94,"reveal")
	_solid("Heel",22,55.99,-44.2,-16,48,65.64)
	_solid("Header",22,55.99,-36.54,-17.5,65.6,70.95)
	_solid("Bed",56.51,71.99,-94,-46.42,66.1,83.48,"reveal")
	_solid("Weir",56.5,72,-48.9,-44.98,83.48,84.36)
	_solid("ReturnWall",55.6,56.5,-92,-38.2,71,84.36)
	_soffit(Vector3(58,-46.1,81),Vector3(58,-42,71),3,1.9)
	_solid("Face",56,87.6,-94,-21.5,45,65.57)
	_solid("Recess",56.01,74.1,-43.69,-35.71,65.54,65.59,"reveal")
	_solid("Overhang",55.97,88,-35.7,-32.8,65.55,66.93,"ashlar")
	for i in 6:
		var x := 60.8+i*2.08
		slab("dark",Vector3(x,-44.9,65.68),Vector3(1.94,2.24,0.37))
		for j in 7:
			slab("iron",Vector3(x,-45.88+j*0.32,65.91),Vector3(1.93,0.09,0.23),Vector3(-0.33,0,0))
		slab("reveal",Vector3(x,-46.088,75),Vector3(0.094,0.016,16.3))
	for i in 5:
		var x := 57.65+3.46*i
		slab("iron",Vector3(x,-34.2,66.96),Vector3(2.87,1.68,0.13))
		for k in 6:
			slab("reveal",Vector3(x,-34.84+k*0.24,67.07),Vector3(2.82,0.124,0.21))
		slab("cold",Vector3(x,-35.716,66.52),Vector3(1.18,0.039,0.075))
	# Horizontal supply chest. The tall end is behind the first landing.
	_solid("Saddle",75.48,79.8,-93,-43.19,65.5,72.52)
	_solid("ValveChest",70.24,78.95,-43.85,-42.11,68.54,73.45,"reveal")
	_solid("Flange",69.77,75.44,-42.17,-41.69,68.58,73.41,"iron")
	for z in [69.26,72.69]:
		_span(Vector3(71,-43.55,z),Vector3(76.4,-48.1,z),0.84,1.05)
	for x in [71.8,73.63]:
		_span(Vector3(x,-42.38,67.49),Vector3(x,-43.36,65.69),0.26,0.57,"iron")
	_solid("Clamp",74.27,75.33,-40.3,-37.94,65.5,66.38,"iron")
	_solid("RiserFoot",77.88,82.64,-93,-42.41,66.41,72.44)
	_soffit(Vector3(78,-42,70.7),Vector3(82.5,-39,70.7),3.4)
	_soffit(Vector3(75.5,-40.8,70.7),Vector3(78,-42,70.7),3.4,0.88)
	_lantern(Vector3(63.9,16.35,76.8),Vector2(7.7,15),63.0)
	q.lamp(Vector3(63,-36.9,70.2),Color("c9e2f5"),1.58,13)

func _drum() -> void:
	q.section("PressureShaft")
	_at("PressureShaft")
	_solid("Core",76.24,81.79,-95,16.53,72.75,81.88,"reveal")
	# Service elbows are carved out of the three piers of the shaft.
	_solid("SouthToe",82.16,85.44,-93,-39.35,68.84,72.78)
	_solid("NorthToe",81.61,85.43,-93,-35.35,82.03,85.46)
	_solid("Crosswall",72.56,82.34,-94,-35.34,81.96,85.42)
	_solid("GripRoot",72.62,75.41,-35.4,-35.24,82.62,85.43,"reveal")
	_solid("Fin",75.52,76.42,-94,16.54,72.44,82.39,"ashlar")
	_solid("Fin",81.64,82.48,-94,16.54,72.49,82.38,"ashlar")
	_soffit(Vector3(84,-39,72.4),Vector3(84,-35,82.5),3)
	_soffit(Vector3(74,-31.75,82.5),Vector3(74,-30,70),3)
	for i in 4:
		var z := 73.37+i*2.74
		for side in [-1,1]:
			var x: float = 79.0+side*3.48
			var y := (-32.4-0.14*(z-70)) if side<0 else (-41.35+0.396*(z-72.4))
			_span(Vector3(x,y-2.27,z),Vector3(x+2.53*side,y+1.24,z),0.73,0.9,"wall","Knee")
			slab("reveal",Vector3(x,y+3.1,z),Vector3(0.094,3.98,2.39))
			for j in 11:
				slab("iron",Vector3(x+0.068*side,y+1.44+j*0.324,z),Vector3(0.12,0.147,2.36))
	for x in [77.04,79.42,80.7]:
		bar("iron",Vector3(x,-35.4,82.16),Vector3(x,16.49,82.16),0.31)
		for j in 9:
			bar("dark",Vector3(x,-34.32+j*5.61,82.16),Vector3(x,-34.03+j*5.61,82.16),0.39)
	for j in 6:
		var y := -28.35+j*7.61
		_solid("Collar",75.16,82.84,y,y+0.81,71.65,83,"ashlar")
		slab("iron",Vector3(79,y-0.143,82.56),Vector3(6.99,0.31,0.47))
		slab("cold",Vector3(80.72,y-0.22,82.812),Vector3(1.76,0.078,0.056))
	# The rising service deck plugs into the high socket of the dam.
	_solid("DeckBeam",69.03,93.94,-31.66,-30.445,65.47,69.94)
	_solid("Socket",67.1,89,-32.84,-23.55,65.49,66.48,"ashlar")
	_solid("Coping",67.11,88.82,-25.83,-23.58,66.45,69.96)
	for x in [70,77.4,84.8,93]:
		_span(Vector3(x,-34.38,65.34),Vector3(x,-31.61,69.16),0.86,1.23)
	_solid("Portal",88.02,88.97,-26.86,-20,66.42,70.77,"reveal")
	_solid("Jamb",88.02,88.97,-93,-26.8,69.84,72.67)
	q.sign_at("04   /   НАСОСНАЯ",Vector3(87.98,-25.88,68.26),-PI/2,0.0065)
	_lantern(Vector3(89.4,16.35,80.45),Vector2(7.4,16),55)
	q.lamp(Vector3(86.21,-34.38,75.42),Color("c8ddeb"),1.63,11.0)

func _relief() -> void:
	q.section("Overflow")
	_at("Overflow")
	# A second courier crosses between slots in the retaining walls. Keep
	# both jambs out of his swept volume, including the first/last frame.
	_solid("Shortcut",56.6,87.6,-37.175,-36.825,97.24,98.78,"iron")
	_solid("Girder",56.8,87.2,-38.36,-37.17,97.48,98.61)
	for x in [55.6,88.4]:
		_solid("Outfall",x-2.09,x+2.09,-92,16.58,98.92,102.2)
		_solid("Bearing",x-2.16,x+2.16,-91,-37.19,96.62,98.98)
		_solid("Lintel",x-2.12,x+2.12,-33.5,14,96.06,99,"ashlar")
		_solid("Mouth",x-2.1,x+2.1,-37.22,-33.47,96.04,97.16,"reveal")
		slab("cold",Vector3(x,-33.62,97.92),Vector3(3.83,0.25,0.26))
		q.lamp(Vector3(x,-34.2,97.72),Color("d4ecff"),1.74,9)
		_span(Vector3(x,-45,98),Vector3(x+signf(70-x)*10.7,-38.55,98),0.83,1.2)
	for j in 15:
		slab("iron",Vector3(58.07+1.99*j,-36.32,98.71),Vector3(0.09,1.09,0.09))
	bar("pale",Vector3(57.83,-35.78,98.71),Vector3(86.29,-35.78,98.71),0.056)

func _turbines() -> void:
	q.section("MachineHall")
	_at("MachineHall")
	# The ring is the coping of a U-shaped intake. Three sides of its
	# casing return into the foundations and the fourth opens on the shaft.
	_solid("WestBank",87.56,88.99,-94,-17.23,44.45,66.39)
	_solid("Headwall",87.61,88.97,-17.24,16.56,44.45,58.71)
	_solid("Headwall",87.61,88.97,-17.24,16.56,64.29,66.39)
	_solid("Architrave",87.54,89.06,-11.27,16.56,58.7,64.3)
	_solid("WestBed",88.98,93.94,-93,-30.46,47.73,69.96,"reveal")
	_solid("WestSeat",89.03,93.97,-31,-27.44,48,52.07)
	_soffit(Vector3(91.5,-30,66.5),Vector3(91.5,-27,52),5,1.56)
	_solid("NorthBank",88.97,115.34,-94,16.56,44.13,47.98)
	_solid("NorthBed",93.96,108.12,-94,-27.5,47.97,51.94)
	_soffit(Vector3(94,-27,50),Vector3(108,-24,50),4,2.1)
	_solid("EastBed",108.02,114.97,-94,-24.44,47.94,51.98)
	_solid("Tailrace",109.12,115.3,-93,-24.44,51.96,64.93)
	_solid("ReactionWall",115.02,117.82,-94,16.52,44.36,74.8)
	for z in [49.3,55.38,65.94,72.55]:
		_solid("Buttress",114.54,115.08,-23.99,16.57,z-0.8,z+0.8,"ashlar")
		slab("reveal",Vector3(114.53,-3.9,z),Vector3(0.048,39.95,0.42))
	_solid("Head",112.82,115.2,-17.61,-15.88,57.49,66.78,"ashlar")
	_solid("Inlet",94.14,106.91,-94,-33.95,53.42,64.79)
	_solid("ServiceTower",103.27,105.84,-29.95,-21.58,58.62,64.27,"wall")
	_solid("Capital",102.87,106.9,-21.59,-20.28,58.71,64.17,"ashlar")
	for z in [59.24,63.73]:
		_span(Vector3(105.4,-23.15,z),Vector3(108.8,-20.74,z),0.69,0.91,"reveal","Knee")
	# The four pistons now feed a common overhead receiver. Keep the
	# opposite belt clear of the valves and of the warden's observation bay.
	_solid("Manifold",95.44,102.2,-17.15,-14.55,53.76,56.35,"iron")
	for x in [96.8,100.3]:
		bar("dark",Vector3(x,-14.59,55),Vector3(x,16.52,55),1.23)
		for j in 6:
			var y := -14.41+5.23*j
			bar("iron",Vector3(x,y,55),Vector3(x,y+0.42,55),1.34)
		_span(Vector3(x,-15.36,47.97),Vector3(x,-15.36,54.1),1.76,1.59)
	for i in 4:
		var x := 92.36+i*6.38
		_solid("Rib",x-0.77,x+0.77,-26.91,16.51,47.91,48.68,"ashlar")
		for j in 5:
			var y := -21.2+j*6.9
			slab("reveal",Vector3(x+3.18,y,48.032),Vector3(4.79,4.23,0.1))
			for k in 6:
				slab("iron",Vector3(x+1.24+0.78*k,y,48.15),Vector3(0.16,4.21,0.22))
			if (i+j)%3==0:
				slab("cold",Vector3(x+3.18,y+1.74,48.31),Vector3(3.92,0.096,0.14))
	for y in [-12.32,1.88,11.38]:
		_walk(Vector3(89,y,50.2),Vector3(115,y,50.2),3.7)
		_span(Vector3(113.56,y-1.6,48),Vector3(113.56,y-1.6,74.4),3.1,2.12)
	_lantern(Vector3(106.8,16.32,58.3),Vector2(7.46,12.15),42)
	q.lamp(Vector3(93.7,-23.7,62.24),Color("c4dce6"),1.71,13)
	q.lamp(Vector3(109.34,-15.24,61.97),Color("c9e6f4"),1.53,13)
	# Back wall of the outflow well, visible through the turn.
	_solid("Collector",95.4,117.7,-94,16.59,83,88,"reveal")
	for x in [96.4,103.1,110.8,116.3]:
		_solid("Counterfort",x-1.11,x+1.11,-93,16.56,79.7,83.17,"ashlar")
	for i in 7:
		var y := -44.72+i*8.6
		_solid("Outlet",95.47,117.62,y,y+1.24,78.73,82.99)
		for x in [99.75,106.95,113.55]:
			slab("dark",Vector3(x,y+4.4,82.88),Vector3(4.96,5.93,0.28))
			for j in 6:
				slab("iron",Vector3(x,y+2+j*0.94,82.53),Vector3(4.9,0.52,0.62),Vector3(-0.49,0,0))
		slab("cold",Vector3(107.27,y+1.66,81.7),Vector3(4.62,0.2,0.42))
	_span(Vector3(113,-10.97,71),Vector3(113,-10.97,80.34),3.12,2.4)
	_lantern(Vector3(104.35,16.38,72.24),Vector2(12.37,5.72),55)
