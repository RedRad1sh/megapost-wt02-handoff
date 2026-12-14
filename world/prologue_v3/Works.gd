extends "res://world/prologue_v3/Precast.gd"
## Load paths for the courier line. Coordinates in the same site frame as
## Shell. Only seals, lamps, fins and pipework are in non-solid batches.

func build(room: Node3D) -> void:
	_begin(room)
	_basin()
	_drum()
	_relief()
	_turbines()
	_trunk()
	_riser()
	_intake()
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
	_solid("UpperSlab",-18,116,16.5,21.5,44,130)
	# The walk with the narrow view of the bridge is inside the dam.
	_solid("Abutment",22,59.98,-95,-44.19,57.4,70.96)
	_solid("Threshold",22.02,27.98,-44.21,-42.45,65.94,70.97,"reveal")
	_solid("Sill",37.85,59.97,-44.33,-42.45,65.88,70.94,"reveal")
	_solid("Heel",22.45,55.99,-44.2,-16,48,65.64)
	_solid("Header",22.45,55.96,-36.54,-17.5,65.64,70.95)
	_solid("Bed",56.51,71.99,-94,-46.42,66.1,83.48,"reveal")
	_solid("Weir",56.5,72,-48.9,-44.98,83.48,84.36)
	_solid("ReturnWall",55.6,56.5,-92,-38.2,71.025,84.36)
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
	_solid("Feed",74.42,75.18,-39.48,-38.72,66.32,68.45,"iron")
	_solid("RiserFoot",77.88,82.64,-94,-42.41,66.41,72.44)
	_soffit(Vector3(78,-42,70.7),Vector3(82.5,-39,70.7),3.4)
	_soffit(Vector3(75.5,-40.8,70.7),Vector3(78,-42,70.7),3.4,0.88)
	# The back of sorting and its return galleries close the west end of
	# the ravine, below the lookout. No cut through the original lift court.
	_solid("ReturnCore",22.46,25.44,-94,16.56,86.33,94.25)
	_solid("ReturnCore",22.52,25.02,-91,16.51,72.05,75.61)
	_solid("ReturnWeb",22.17,22.54,-27.42,16.58,75.57,86.49)
	for i in 4:
		var y := -28.42+i*10.83
		_walk(Vector3(24.91,y,73.41),Vector3(24.91,y,90.34),2.82,false,1.32)
		_span(Vector3(23.84,y-2.55,74.29),Vector3(23.84,y-1.42,83.37),2.29,1.36)
		for j in 3:
			var p := Vector3(22.52,y+3.46,77.69+j*3.16)
			slab("reveal",p,Vector3(0.19,6.52,2.77))
			slab("iron",p+Vector3(0.21,0,0.43),Vector3(0.32,6.46,0.58))
			if i==j:
				slab("cold",p+Vector3(0.27,-0.5,-0.47),Vector3(0.39,0.12,1.09))
	_lantern(Vector3(63.9,16.45,76.8),Vector2(7.7,15),63.0)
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
	_solid("Fin",75.52,76.42,-92,16.54,72.44,82.39,"ashlar")
	_solid("Fin",81.64,82.48,-92,16.54,72.49,82.38,"ashlar")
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
	_solid("DeckBeam",69.03,93.87,-31.66,-30.445,65.47,69.94)
	_solid("Socket",67.1,88.95,-32.84,-23.55,65.49,66.48,"ashlar")
	_solid("Coping",67.11,88.82,-25.83,-23.58,66.45,69.96)
	for x in [70,77.4,84.8,93]:
		_span(Vector3(x,-34.38,65.34),Vector3(x,-31.61,69.16),0.86,1.23)
	_solid("Portal",88.02,88.97,-26.86,-20,66.42,70.77,"reveal")
	_solid("Jamb",88.02,88.97,-93,-26.8,69.84,72.67)
	q.sign_at("04   /   НАСОСНАЯ",Vector3(87.98,-25.88,68.26),-PI/2,0.0065)
	_lantern(Vector3(89.4,16.45,80.45),Vector2(7.4,16),55)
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
	_solid("WestBank",87.56,88.99,-96,-17.23,44.45,66.39)
	_solid("Headwall",87.61,88.97,-17.24,16.56,44.45,58.71)
	_solid("Headwall",87.61,88.97,-17.24,16.56,64.29,66.39)
	_solid("Architrave",87.54,89.06,-11.27,16.56,58.7,64.3)
	_solid("WestBed",88.98,93.94,-93,-30.46,47.73,69.96,"reveal")
	_solid("WestSeat",89.03,93.97,-31,-27.44,48,52.07)
	_soffit(Vector3(91.5,-30,66.5),Vector3(91.5,-27,52),5,1.56)
	_solid("NorthBank",88.97,115.34,-95,16.56,44.13,47.98)
	_solid("NorthBed",93.96,108.12,-94,-27.5,47.97,51.94)
	_soffit(Vector3(94,-27,50),Vector3(108,-24,50),4,2.1)
	_solid("EastBed",108.02,114.97,-96,-24.44,47.94,51.98)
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
	_lantern(Vector3(106.8,16.45,58.3),Vector2(7.46,12.15),42)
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
	_lantern(Vector3(104.35,16.45,72.24),Vector2(12.37,5.72),55)

# Both halves terminate at bearing walls. Nothing crosses the joint at
# x=60..64. The short approach catches a lower flashing along the outer edge.
const START := Vector3(60,-10.4,61.5)
const END := Vector3(31.5,0,61.5)
const SILL := Vector3(58.6,-12.56,65.21)
const JOIN := Vector3(48.5,-10.4*17/28.5,65.21)

func _trunk() -> void:
	q.section("Aqueduct")
	_at("Aqueduct")
	_solid("Bulkhead",64.04,87.59,-21.55,16.56,45.1,58.74)
	_solid("Shoulder",64.03,68.97,-21.53,-10.84,58.68,63.95,"reveal")
	_solid("Cantilever",69,87.55,-21.54,-16.71,58.69,63.7)
	_soffit(Vector3(103,-19.85,61.5),Vector3(69,-10.4,61.5),5,1.39)
	for i in 4:
		var x := 70.52+i*5.15
		var y := -10.4-(x-69)*9.45/34
		_solid("Rib",x-0.7,x+0.7,-20.3,16.53,58.71,59.29,"ashlar")
		_span(Vector3(x,y-5.62,58.37),Vector3(x,y-1.42,63.14),0.96,1.49)
		for j in 3:
			var p := Vector3(x+2.56,y+3.03+j*7.82,58.81)
			slab("reveal",p,Vector3(3.63,5.75,0.18))
			for k in 6:
				slab("dark",p+Vector3(k*0.531-1.32,0,0.19),Vector3(0.25,5.71,0.32))
	for z in [59.43,63.57]:
		_span(Vector3(88.04,-16.76,z),Vector3(104.17,-21.27,z),0.4,1.31,"iron","Stringer")
		for i in 4:
			var a := Vector3(88.43+i*3.77,-17.38-i*1.05,z)
			_span(a,a+Vector3(2.84,0.67,0),0.53,0.31,"reveal","Strut")
	_solid("Gantry",64.19,86.93,-5.64,-3.95,58.67,66.83,"ashlar")
	for x in [65.14,73.43,81.72]:
		_span(Vector3(x,-7.64,58.36),Vector3(x,-5.89,65.75),0.91,1.1)
		slab("cold",Vector3(x,-6.58,64.99),Vector3(0.54,0.16,1.36),Vector3(0.23,0,0))
	for j in 3:
		var y := -7.46+j*0.42
		bar("iron",Vector3(64.28,y,59.58),Vector3(87.49,y,59.58),0.17)
		bar("dark",Vector3(64.28,y,59.58),Vector3(64.62,y,59.58),0.22)
	# End wall and marker lights of the expansion joint.
	q.ramp("UpperIncline",START,END,5,"paving")
	_soffit(START,END,5,1.98)
	_solid("EndBearing",56.12,59.93,-16.38,-10.76,58.56,63.95,"reveal")
	_solid("Shaft",31.46,59.98,-21.59,16.59,45.34,58.96)
	for x in [32.5,39.85,48.25,56.55]:
		var y: float = -(x-31.5)*10.4/28.5
		_solid("DrainRib",x-0.59,x+0.59,-17.13,y-1.55,58.93,63.75)
		_span(Vector3(x,y-5.36,58.53),Vector3(x,y-1.95,63.79),1.81,1.23)
		_solid("Pilaster",x-0.61,x+0.61,y-1.56,16.56,58.89,59.32,"ashlar")
	for z in [60.1,62.91]:
		slab("cold",Vector3(59.99,-10.58,z),Vector3(0.12,0.098,1.16))
		slab("pale",Vector3(59.78,-10.304,z),Vector3(0.36,0.027,1.23),Vector3(0,0,-0.35))
	# Lower lip continues up beside the roof and meets it just before the
	# head of the ventilation shaft. The inside face stays open to grabs.
	_solid("Catch",58.59,60.68,-13.21,-12.56,64,66.42,"iron")
	q.ramp("ReliefWalk",SILL,JOIN,2.42,"iron")
	_soffit(SILL,JOIN,2.42,0.78)
	_solid("Transom",57.98,60.46,-14.12,-13.2,62.91,66.31)
	for i in 3:
		var p := SILL.lerp(JOIN,0.25+i*0.32)
		_span(p+Vector3(0,-3.45,-6.86),p+Vector3(0,-0.92,0.97),0.73,0.92)
	slab("cold",Vector3(60.69,-12.72,65.2),Vector3(0.04,0.08,1.74))
	# Wrap the head of the exhaust flue. The roof widens only over the
	# three projecting piers. The player runs along the outside cornice.
	var far := Vector3(36,-10.4*4.5/28.5,65.21)
	q.ramp("Cornice",JOIN,far,2.42,"paving")
	_soffit(JOIN,far,2.42)
	_solid("Flue",41.5,47.78,-17.36,16.54,58.83,63.78,"ashlar")
	for i in 9:
		slab("reveal",Vector3(41.92+i*0.68,2.39,63.8),Vector3(0.34,26.86,0.12))
	for x in [37.26,43.21,46.6]:
		var y: float = -(x-31.5)*10.4/28.5
		_span(Vector3(x,y-5.4,61.12),Vector3(x,y-1.36,66.18),1.18,1.22)
	for j in 3:
		var y := -5.88+j*6.86
		_solid("Tie",41.29,47.99,y,y+0.46,59,64,"wall")
	for x in [41.38,47.89]:
		slab("cold",Vector3(x,-3.42,63.51),Vector3(0.24,2.8,0.12))
	q.lamp(Vector3(48.44,-3.91,64.75),Color("ccedfb"),1.1,7)
	q.lamp(Vector3(39.58,-0.75,64.84),Color("eff4fc"),1.13,8)
	_trim_roofs()
	q.lamp(Vector3(73,-8.12,61.93),Color("dce8f3"),1.01,8.2)
	_lantern(Vector3(60.65,16.45,62.33),Vector2(5.16,5.13),29)

func _riser() -> void:
	q.section("MailShaft")
	_at("MailShaft")
	_solid("Spine",18.02,23.89,-93,16.51,12.41,53.42)
	_solid("Lookout",22.13,31.48,-16.31,-0.44,53.79,66.93)
	_solid("Hood",23.73,31.51,4.84,16.58,47.78,58.86)
	_solid("Throat",29.06,31.57,-0.44,5.08,46.21,58.03,"ashlar")
	_solid("Throat",23.93,29.03,3.89,4.89,46.06,57.97,"reveal")
	_solid("Bearing",24.04,29.1,-16.42,-0.44,45.97,53.79)
	# A staggered opening in the wall of the pneumatic trunk. Both
	# turns share the roof of the trunk, with a higher casing in between.
	_solid("Riser",23.75,29.87,-94,19.5,30.05,38.44,"ashlar")
	_solid("Turn",24,32.53,-0.56,0,24,30,"paving")
	_solid("Turn",24,32.53,-0.56,0,39.22,46,"paving")
	_solid("Threshold",24,29.89,-0.53,0,38.44,39.22,"iron")
	for z in [27.0,42.22]:
		_solid("ReturnBeam",23.82,32.49,-1.69,-0.55,z-2.95,z+2.94)
		for s in [-1,1]:
			var p := Vector3(23.6,-7.42,z+1.92*s)
			_span(p,p+Vector3(8.04,5.9,0),0.97,1.39)
	q.ramp("InletHood",Vector3(31.22,0,39.22),Vector3(31.22,1.59,35.82),2.62,"iron")
	q.ramp("OutletHood",Vector3(31.22,1.59,33.64),Vector3(31.22,0,30),2.62,"iron")
	_solid("Crown",29.91,32.53,-4.36,1.59,33.64,35.82,"reveal")
	_soffit(Vector3(31.22,0,39.22),Vector3(31.22,1.59,35.82),2.62)
	_soffit(Vector3(31.22,1.59,33.64),Vector3(31.22,0,30),2.62)
	_solid("Root",28.77,32.51,-7.14,-1.52,29.96,39.37)
	_solid("Collar",28.78,32.39,-1.54,-0.49,30.02,39.23,"reveal")
	for z in [31.44,37.11]:
		_span(Vector3(29.32,-11.71,z),Vector3(32.16,-7.39,z),0.83,1.16)
		# Tall vertical service niches either side of the crown.
		slab("reveal",Vector3(29.91,8.29,z),Vector3(0.09,12.32,1.94))
		for j in 4:
			slab("iron",Vector3(29.98,8.23,z-0.7+j*0.46),Vector3(0.14,12.1,0.23))
	# Horizontal tube ends disappear into collars in the riser.
	for z in [16.475,22.475,40.475,46.475,52.475]:
		_solid("Strap",23.96,24.14,2.38,2.91,z-0.18,z+0.18,"dark")
	for zs in [Vector2(12,30.06),Vector2(38.4,58)]:
		bar("iron",Vector3(24.28,2.63,zs.x),Vector3(24.28,2.63,zs.y),0.205)
	for z in [29.93,38.55]:
		slab("reveal",Vector3(26.93,3.71,z),Vector3(5.71,7.3,0.26))
		for i in 9:
			slab("dark",Vector3(25.44+i*0.478,3.35,z),Vector3(0.34,5.82,0.39))
		slab("cold",Vector3(29.06,1.6,z),Vector3(0.069,2.56,0.47))
	q.sign_at("6-Б",Vector3(26.56,4.61,38.78),0,0.009)
	q.lamp(Vector3(29.26,3.04,40.86),Color("cbe4f3"),1.33,9.3)
	q.lamp(Vector3(29.07,2.35,25.9),Color("e7ebea"),1.17,8.4)
	# Daylit inner court with landings going around the opposite core.
	_solid("East",46.35,52.43,-95,20.23,9.28,45.56)
	_solid("North",29.26,46.48,-96,20.27,12.06,15.68)
	_solid("South",32.5,46.49,-93,19.63,43.04,45.35)
	_solid("Skylight",23.14,46.45,19.51,20.15,15.54,44.88)
	_solid("Lintel",23.19,29.41,16.5,19.54,13.16,30.08)
	_solid("Lintel",23.19,29.41,16.48,19.54,38.39,44.0)
	_lantern(Vector3(37.39,19.46,29.47),Vector2(9.49,15.16),34)
	_shaft(Vector3(34.83,-93,37.68),19.6,3.12,3.54)
	_shaft(Vector3(34.86,-93,19.61),19.6,2.68,3.38)
	for i in 5:
		var y := 10.97-i*8.15
		_solid("ServiceWalk",42.86,46.58,y-1.35,y,15.49,43.23)
		_solid("OuterWall",42.86,43.19,y,y+1.08,19.9,36.79,"ashlar")
		var z := 18.37 if i%2==0 else 38.32
		var outside := z+(-1.39 if i%2==0 else 1.39)
		_solid("HalfLanding",35.85,42.86,y-1.35,y,z-1.53,z+1.53)
		_solid("StairWall",35.88,42.85,y,y+1.02,outside-0.14,outside+0.14,"ashlar")
		for k in 6:
			var p := Vector3(46.28,y+2.96,18.16+k*4.38)
			slab("reveal",p,Vector3(0.16,4.76,3.72))
			slab("dark",p+Vector3(-0.15,-0.67,0.49),Vector3(0.16,3.4,1.67))
			if (k+2*i)%5==0:
				slab("lamp",p+Vector3(-0.2,1.29,0.47),Vector3(0.26,0.15,1.92))
	_flight(Vector3(41.07,2.82,36.86),Vector3(41.07,10.97,19.83),2.81)
	_flight(Vector3(38.12,-5.33,19.83),Vector3(38.12,2.82,36.86),2.81)

func _intake() -> void:
	q.section("AddressBlock")
	_at("AddressBlock")
	# Pocket on the far face of 12-C. Keep the receiver and its vent dark.
	_solid("Mount",14.01,28.96,-91,-0.44,0.16,12.02)
	_solid("Column",24.02,28.94,-93,-0.445,11.96,24.02)
	_solid("Spandrel",24.04,29.15,3.89,16.51,12.32,23.87)
	_solid("Recess",29.04,29.76,-0.16,13.67,12.02,23.94)
	_solid("Hood",14.01,29.29,4.95,16.56,0.11,12.39,"reveal")
	_solid("Rib",18.1,19.11,-0.04,4.53,10.89,12.06,"ashlar")
	_solid("Rib",18.1,19.11,-0.04,4.53,-0.01,1.16,"ashlar")
	_solid("Soffit",17.63,19.48,3.69,4.58,0.01,11.98,"wall")
	for z in [1.73,9.2]:
		slab("reveal",Vector3(14.035,2.23,z),Vector3(0.14,4.44,2.72))
		for i in 6:
			slab("wall",Vector3(14.145,2.23,z-1.11+i*0.443),Vector3(0.18,4.43,0.36))
	for x in [18.61,24.81]:
		slab("reveal",Vector3(x,0.003,6),Vector3(0.044,0.014,11.98))
	_solid("SideBeam",28.88,41.98,-1.63,-0.39,3.19,6.83,"reveal")
	_solid("SidePier",37.16,41.88,-94,-1.58,3.28,6.76)
	_solid("LinkBeam",38.26,41.73,-1.06,-0.39,-0.41,3.19)
	_span(Vector3(29,-6.39,5),Vector3(37.66,-1.67,5),2.13,1.58)

# Expansion strips, inspection seams and an exposed conduit below the drip
# edge. Derive their pitch from the route so none can stick up into the tread.
func _trim(a: Vector3,b: Vector3,width: float,seams: int) -> void:
	var dir := a.direction_to(b)
	var up := dir.cross(Vector3.UP).cross(dir).normalized()
	var angle := Vector3(0,0,atan2(-dir.y,-dir.x))
	var outer := Vector3.BACK*(width*0.5-0.18)
	for i in seams:
		var p := a.lerp(b,(i+0.5)/seams)
		slab("reveal",p+up*0.006,Vector3(0.054,0.017,width-0.08),angle)
		slab("pale",p+outer+up*0.016,Vector3(1.02,0.027,0.098),angle)
		slab("dark",p+outer-up*0.43,Vector3(0.19,0.73,0.75),angle)
	bar("iron",a+outer-up*0.51+Vector3.BACK*0.29,b+outer-up*0.51+Vector3.BACK*0.29,0.12)

func _trim_roofs() -> void:
	_trim(Vector3(103,-19.85,61.5),Vector3(69,-10.4,61.5),5,10)
	_trim(START,END,5,11)
	_trim(SILL,JOIN,2.42,5)
	_trim(JOIN,Vector3(36,-10.4*4.5/28.5,65.21),2.42,5)
	for i in 4:
		slab("pale",Vector3(60.03,-12.546,64.4+0.51*i),Vector3(1.22,0.02,0.093))
	for x in [57.7,51.58,37.22,34.41]:
		var y: float = -(x-31.5)*10.4/28.5
		slab("reveal",Vector3(x,y+3.27,59.016),Vector3(2.42,5.1,0.16))
		for k in 8:
			slab("iron",Vector3(x,y+1.16+0.59*k,59.19),Vector3(2.39,0.34,0.31),Vector3(-0.45,0,0))
	for x in [47.81,41.47]:
		slab("reveal",Vector3(x,0.19,61.28),Vector3(0.13,9.45,3.8))
		for k in 5:
			slab("iron",Vector3(x,0.34,59.88+k*0.68),Vector3(0.26,9.06,0.27))
	# Recessed union visible from the bend at courier height.
	slab("reveal",Vector3(88.35,-14.5,64.265),Vector3(1.28,5.5,0.087))
	bar("iron",Vector3(41.07,1.33,63.98),Vector3(48.09,1.33,63.98),0.34)
	for x in [41.16,44.08,47.78]:
		bar("dark",Vector3(x,1.33,63.98),Vector3(x+0.26,1.33,63.98),0.465)
	_solid("CableBox",102.71,103.62,-18.68,-16.76,58.96,59.86,"iron")
	_span(Vector3(103.21,-17.61,59.32),Vector3(101.45,-16.68,55.58),0.66,1.22,"iron")
	for i in 3:
		var y := -14.13+i*0.55
		bar("iron",Vector3(103.06,y-4.09,59.27),Vector3(88.43,y,59.27),0.194)
		bar("dark",Vector3(88.43,y,59.27),Vector3(87.49,y,59.27),0.23)
