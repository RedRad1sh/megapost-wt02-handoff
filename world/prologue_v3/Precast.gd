extends "res://world/prologue_v3/Fixtures.gd"
## Same concrete sections, stairs and clerestories throughout the quarter.
func _begin(room: Node3D) -> void:
	q = room
	unit.size = Vector3.ONE
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 12
	tube.rings = 0

func _mass(at: Vector3,size: Vector3,role := "ashlar",id := "Pier") -> Node3D:
	return q.box(id,at,size,role)

func _span(a: Vector3,b: Vector3,width: float,depth: float,role := "ashlar",name := "Span") -> void:
	# a,b are the centres of the two end faces. Local X always follows the
	# flight. Skew plans are useful at the joints between two gallery runs.
	var x := a.direction_to(b)
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	q.box(name,(a+b)*0.5,Vector3(a.distance_to(b),depth,width),role,true,Basis(x,y,z).get_euler())

func _walk(a: Vector3,b: Vector3,width: float,both := true,depth := 0.84) -> void:
	var side := a.direction_to(b).cross(Vector3.UP).normalized()
	_span(a-Vector3.UP*depth*0.5,b-Vector3.UP*depth*0.5,width,depth,"wall","Gallery")
	for signum in [-1,1]:
		if not both and signum<0:
			continue
		var lip: Vector3 = side*signum*(width*0.5-0.155)
		_span(a+lip+Vector3.UP*0.53,b+lip+Vector3.UP*0.53,0.31,1.06,"ashlar","Parapet")
		_span(a+lip+Vector3.UP*1.092,b+lip+Vector3.UP*1.092,0.385,0.064,"paving","Cap")
		_span(a+lip-Vector3.UP*0.16,b+lip-Vector3.UP*0.16,0.39,0.15,"reveal","Rebate")

func _flight(a: Vector3,b: Vector3,width: float) -> void:
	# A solid smooth incline backs the steps. No per-riser collision contacts.
	var count := ceili((b.y-a.y)/0.174)
	var step := (b-a)/count
	var dir := Vector3(step.x,0,step.z)
	var edge := dir.normalized().cross(Vector3.UP)
	_span(a-Vector3.UP*0.34,b-Vector3.UP*0.34,width,0.6,"wall","StairWaist")
	var rot := Vector3(0,-atan2(dir.z,dir.x),0)
	for i in count:
		var mid := a+step*(i+0.5)
		slab("paving",mid-Vector3.UP*0.043,Vector3(dir.length(),step.y+0.092,width-0.39),rot)
		slab("ashlar",mid-dir*0.47+Vector3.UP*(step.y*0.5-0.003),Vector3(0.055,0.019,width-0.416),rot)
	for s in [-1,1]:
		var offset: Vector3 = edge*s*(width*0.5-0.106)+Vector3.UP*0.195
		_span(a+offset,b+offset,0.26,1.514,"ashlar","Stringer")
		_span(a+offset+Vector3.UP*0.856,b+offset+Vector3.UP*0.856,0.32,0.076,"paving","Rail")

func _shaft(at: Vector3,ceiling: float,w: float,d: float) -> void:
	var height := ceiling-at.y
	_mass(at+Vector3.UP*height*0.5,Vector3(w,height,d),"wall")
	for z in [-1,1]:
		var face := at+Vector3(0,height*0.5,d*z*0.5)
		slab("reveal",face,Vector3(w*0.39,height-0.18,0.045))
		for s in [-1,1]:
			slab("ashlar",face+Vector3(w*0.337*s,0,0),Vector3(w*0.31,height-0.12,0.137))
	for i in range(1,int(height/4.0)):
		slab("reveal",at+Vector3.UP*i*4.0,Vector3(w+0.025,0.037,d+0.027))

func _lantern(at: Vector3,size: Vector2,depth: float) -> void:
	# Opaque diffusers in a deep light well keep the exterior hidden until
	# the slit, even when the skyline is unloaded.
	slab("vault",at,Vector3(size.x,0.13,size.y))
	for s in [-1,1]:
		_mass(at+Vector3(s*(size.x*0.5+0.31),-1.11,0),Vector3(0.62,2.4,size.y+0.95),"ashlar","Reveal")
		_mass(at+Vector3(0,-1.11,s*(size.y*0.5+0.235)),Vector3(size.x,2.4,0.47),"ashlar","Reveal")
	for i in 4:
		slab("paving",at+Vector3((i-1.5)*size.x*0.2,-0.41,0),Vector3(0.143,0.71,size.y))
	var wash := SpotLight3D.new()
	wash.name = "TopLight"
	wash.position = at-Vector3.UP*1.1
	wash.rotation.x = -PI/2
	wash.light_color = Color("e6f4ff")
	wash.light_energy = 5.2
	wash.spot_range = depth*1.52
	wash.spot_attenuation = 0.32
	wash.spot_angle = 47.0
	wash.spot_angle_attenuation = 0.78
	wash.shadow_enabled = true
	wash.shadow_normal_bias = 1.4
	wash.distance_fade_enabled = true
	wash.distance_fade_begin = depth+23.0
	wash.distance_fade_length = 9.0
	parent.add_child(wash)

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
