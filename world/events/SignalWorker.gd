extends Node3D
## A hooded adult at the outer railing. Facing local -Z. The coat, boots,
## elbows and lamp are shaped in metres. Meshes are shared by all lookouts.
const COAT:=Color("#515958")
const DARK:=Color("#252d30")
const CUFF:=Color("#79817b")
const PANEL:=Color("#3a4143")
static var _body_mesh:ArrayMesh
static var _sleeve_mesh:ArrayMesh
static var _halo:Texture2D
var arm:=Node3D.new()
var lamp:=Node3D.new()
var flare:=Sprite3D.new()
var bulb:=SpotLight3D.new()
var since:=-100.0
var _builder:SurfaceTool

func _ready() -> void:
	if not _body_mesh: _make_meshes()
	var body:=MeshInstance3D.new()
	body.mesh=_body_mesh
	add_child(body)
	arm.position=Vector3(0.255,1.17,-0.175)
	add_child(arm)
	var sleeve:=MeshInstance3D.new()
	sleeve.mesh=_sleeve_mesh
	arm.add_child(sleeve)
	lamp.position=Vector3(0.0,0.314,-0.187)
	arm.add_child(lamp)
	var torch:=MeshInstance3D.new()
	var case:=CylinderMesh.new()
	case.height=0.208
	case.top_radius=0.067
	case.bottom_radius=0.038
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=DARK
	case.material=mat
	torch.mesh=case
	torch.rotation.x=-PI*0.5
	lamp.add_child(torch)
	if not _halo:
		var texture:=GradientTexture2D.new()
		texture.fill=GradientTexture2D.FILL_RADIAL
		texture.fill_from=Vector2(0.5,0.5)
		texture.fill_to=Vector2(1,0.5)
		texture.gradient=Gradient.new()
		texture.gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
		texture.gradient.add_point(0.12,Color(1,1,1,0.94))
		texture.gradient.add_point(0.28,Color(1,1,1,0.28))
		texture.gradient.add_point(0.68,Color(1,1,1,0.063))
		_halo=texture
	flare.texture=_halo
	flare.position.z=-0.114
	flare.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	flare.shaded=false
	flare.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.add_child(flare)
	bulb.position.z=-0.111
	bulb.light_color=Color("#cee4eb")
	bulb.spot_range=9.5
	bulb.spot_angle=14
	lamp.add_child(bulb)
	flare.hide()
	bulb.hide()

static func pulse(t:float) -> float:
	var value:=0.0
	for beat:Vector2 in [Vector2(0.64,0.91),Vector2(1.23,1.51),Vector2(2.16,3.12)]:
		value+=smoothstep(beat.x,beat.x+0.065,t)*(1.0-smoothstep(beat.y-0.07,beat.y,t))
	return value

func signal_to(host:Node,clock:float,eyes:Vector3) -> void:
	var rel:=to_local(eyes)
	var distance:=rel.length()
	var facing:=distance>36 and distance<240 and -rel.z>0.67*distance and absf(rel.y)<0.34*distance
	if facing and clock>=host.district.next_lantern:
		var query:=PhysicsRayQueryParameters3D.create(to_global(Vector3(0.25,1.58,-0.53)),eyes,1)
		if host.player is CollisionObject3D: query.exclude=[host.player.get_rid()]
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			since=clock
			host.district.next_lantern=clock+105.0
	var t:=clock-since
	var raise:=smoothstep(0,0.57,t)*(1.0-smoothstep(3.15,4.08,t))
	arm.rotation.x=-0.52+raise*(0.97+0.19*sin(t*5.8))
	var amount:=pulse(t) if facing else 0.0
	if raise>0.0 and facing:
		lamp.look_at(eyes)
		lamp.rotate_object_local(Vector3.UP,0.087*sin(t*5.6))
	else: lamp.rotation=Vector3(0.07,0,0)
	flare.visible=amount>0
	bulb.visible=flare.visible
	if flare.visible:
		flare.pixel_size=clampf(distance*0.019,0.43,3.3)/_halo.get_width()
		flare.modulate=Color(3.1,3.7,4.0,amount)
		bulb.light_energy=4.2*amount

# Profile rows are height, side radius, front radius and depth offset.
func _shape(x:float,rows:Array,color:Color) -> void:
	const N:=24
	var rings:=[]
	for r in rows:
		var points:=PackedVector3Array()
		for i in N:
			var a:=TAU*i/N
			var fold:=1.0+0.026*sin(a*7+r[0]*8)+0.017*cos(a*11-r[0]*3)
			points.append(Vector3(x+sin(a)*r[1]*fold,r[0],r[3]+cos(a)*r[2]*fold))
		rings.append(points)
	_builder.set_color(color)
	for j in range(1,rings.size()):
		for i in N:
			var k:=(i+1)%N
			for v:Vector3 in [rings[j-1][i],rings[j][i],rings[j-1][k],rings[j-1][k],rings[j][i],rings[j][k]]:
				_builder.add_vertex(v)
	for end in [0,-1]:
		var row:Array=rows[end]
		for i in N:
			var k:=(i+1)%N
			_builder.add_vertex(Vector3(x,row[0],row[3]))
			_builder.add_vertex(rings[end][i if end==0 else k])
			_builder.add_vertex(rings[end][k if end==0 else i])

func _finish() -> ArrayMesh:
	_builder.generate_normals()
	_builder.index()
	return _builder.commit()

func _make_meshes() -> void:
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=0.89
	_builder=SurfaceTool.new()
	_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	_builder.set_material(mat)
	for s:float in [-1,1]:
		var z:=0.068*s
		_shape(s*0.119,[[0,0.083,0.148,z-0.054],[0.044,0.092,0.154,z-0.054],[0.108,0.09,0.137,z-0.05],[0.17,0.081,0.092,z],[0.24,0.07,0.082,z]],DARK)
		_shape(s*0.119,[[0.163,0.083,0.089,z],[0.26,0.095,0.095,z],[0.468,0.098,0.108,z-0.04],[0.51,0.101,0.116,z-0.052],[0.564,0.089,0.097,z-0.029],[0.874,0.121,0.126,0]],PANEL)
		var elbow:=-0.15 if s>0 else -0.08
		_shape(0.241*s,[[1.106,0.053,0.069,elbow],[1.16,0.086,0.092,elbow],[1.276,0.081,0.089,-0.084],[1.422,0.102,0.112,-0.025],[1.502,0.08,0.076,-0.04],[1.541,0.01,0.024,-0.053]],COAT)
	_shape(-0.25,[[0.99,0.057,0.076,-0.28],[1.054,0.076,0.095,-0.225],[1.166,0.09,0.108,-0.09]],COAT)
	_shape(-0.25,[[0.958,0.047,0.058,-0.299],[0.986,0.068,0.078,-0.291],[1.014,0.072,0.085,-0.264]],CUFF)
	_shape(-0.25,[[0.836,0.035,0.024,-0.327],[0.873,0.055,0.044,-0.332],[0.938,0.062,0.053,-0.319],[0.968,0.045,0.043,-0.297]],DARK)
	_shape(0,[[0.691,0.27,0.18,0.021],[0.727,0.278,0.183,0.024],[0.927,0.242,0.161,0.024],[1.095,0.208,0.147,-0.015],[1.22,0.234,0.177,-0.026],[1.441,0.266,0.157,-0.052],[1.526,0.207,0.13,-0.068],[1.558,0.114,0.1,-0.083]],COAT)
	_shape(0,[[0.993,0.235,0.173,0],[1.051,0.23,0.17,-0.007]],DARK)
	# Belt pouch, stitched flap and a high scarf over the face.
	_shape(-0.122,[[0.866,0.072,0.045,-0.139],[0.88,0.091,0.055,-0.141],[1.018,0.087,0.057,-0.15]],PANEL)
	_shape(-0.122,[[0.959,0.094,0.064,-0.157],[1.024,0.093,0.067,-0.144],[1.035,0.077,0.053,-0.137]],DARK)
	_shape(0,[[1.454,0.164,0.137,-0.09],[1.546,0.162,0.17,-0.106],[1.612,0.124,0.147,-0.11]],CUFF)
	_shape(0,[[1.513,0.138,0.121,-0.09],[1.627,0.151,0.17,-0.115],[1.718,0.132,0.153,-0.13],[1.781,0.079,0.092,-0.124],[1.798,0.001,0.001,-0.116]],PANEL)
	_shape(0,[[1.568,0.057,0.032,-0.23],[1.641,0.101,0.057,-0.242],[1.721,0.075,0.03,-0.241],[1.739,0.012,0.007,-0.231]],DARK)
	_shape(0,[[1.513,0.152,0.131,-0.123],[1.569,0.164,0.183,-0.126],[1.617,0.143,0.171,-0.134],[1.643,0.136,0.168,-0.132]],COAT)
	_body_mesh=_finish()
	_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	_builder.set_material(mat)
	_shape(0,[[0.0,0.077,0.081,0],[0.13,0.086,0.089,-0.072],[0.236,0.065,0.067,-0.148]],COAT)
	_shape(0,[[0.205,0.067,0.077,-0.13],[0.242,0.068,0.068,-0.148]],CUFF)
	_shape(0,[[0.237,0.059,0.062,-0.149],[0.286,0.064,0.065,-0.18],[0.343,0.041,0.062,-0.185],[0.364,0.001,0.004,-0.19]],DARK)
	_sleeve_mesh=_finish()
	_builder=null
