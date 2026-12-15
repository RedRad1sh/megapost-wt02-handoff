extends Node3D
## All coordinates refer to the same service wall. Never scale a physics shape.
const PALETTE := {
	"wall":"858883", "floor":"72777a", "iron":"485459", "dark":"222b30",
	"pale":"a3ada9", "oxide":"764c3e", "lamp":"ffcf94", "cold":"bce9ed",
	"paper":"a6855c", "tape":"9d642d", "cloth":"54656a", "skin":"937361",
	"rubber":"181b20", "glass":"839895", "ticket":"e6dbbe",
	"enamel":"34504e", "brass":"a68a62", "wool":"645647", "ink":"383833",
	"wet":"332f2c", "oak":"665448", "linen":"adaba0", "felt":"3a434c",
	"ashlar":"bebdb6", "reveal":"575f61", "vault":"e2f1ff", "paving":"929697"
}
const Config := preload("res://world/city/CityConfig.gd")
const COAT := {"ashlar":"concrete","paving":"concrete","reveal":"concrete","floor":"deck", "wall":"concrete", "iron":"metal", "pale":"panel", "dark":"metal","oxide":"metal"}
const SURFACES := {"ashlar":"concrete_seamless","paving":"concrete_seamless","reveal":"concrete_seamless","wall":"concrete_seamless","floor":"deck_plate","iron":"steel_structural","dark":"steel_dark"}
var group: Node3D
var mirrored := false
var materials := {}

func section(id: String) -> void:
	group = Node3D.new()
	group.name = id
	add_child(group)

var _city_coated := -1

func _wear_available() -> bool:
	if _city_coated < 0:
		var city := preload("res://world/city/CityParts.gd").material()
		_city_coated = 1 if city.get_shader_parameter("coated_v6") == true else 0
	return _city_coated == 1

func finish(role: String) -> StandardMaterial3D:
	if materials.has(role):
		return materials[role]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(PALETTE[role])
	m.roughness = 0.88 if role in ["wall","paper","cloth"] else 0.54
	m.metallic = 0.48 if role in ["iron","pale","floor","oxide"] else 0.0
	if role == "glass":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.32
	if role in ["lamp","cold"]:
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 2.1 if role=="lamp" else 1.55
	if role in ["ashlar","reveal","paving"]:
		m.roughness = 0.94
	if role=="vault":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 3.8
	if role=="rubber": m.roughness = 0.38
	if role=="oxide": m.albedo_color = Color("715849")
	if role=="iron": m.metallic = 0.38
	if role in ["enamel","brass","wet"]:
		m.roughness = 0.25
		m.metallic = 0.62 if role=="brass" else 0.12
	if role in ["wool","felt","linen","ticket","ink"]:
		m.roughness = 0.96
	var coat := "res://world/city/finish_v6/"
	if Config.V6_MATERIALS and COAT.has(role) and _wear_available():
		var id: String = COAT[role]
		m.albedo_texture = load(coat+"tex_"+id+".png")
		m.normal_texture = load(coat+"nrm_"+id+".png")
		m.normal_enabled = true
		m.normal_scale = 0.24 if role=="wall" else 0.33
		m.albedo_color = m.albedo_color.lightened(0.42 if role in ["floor","iron","wall"] else 0.22)
		m.roughness_texture = load(coat+"finish.png")
		m.roughness_texture_channel = {"concrete":BaseMaterial3D.TEXTURE_CHANNEL_RED,"panel":BaseMaterial3D.TEXTURE_CHANNEL_GREEN,"metal":BaseMaterial3D.TEXTURE_CHANNEL_BLUE,"deck":BaseMaterial3D.TEXTURE_CHANNEL_ALPHA}[id]
		m.roughness = 0.93
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / float({"concrete":7.2,"panel":3.6,"metal":3.2,"deck":2.4}[id])
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	elif SURFACES.has(role):
		var base := "res://assets/materials/%s/" % SURFACES[role]
		if ResourceLoader.exists(base + "albedo.jpg"):
			m.albedo_texture = load(base + "albedo.jpg")
			m.albedo_color = m.albedo_color.lightened(0.34)
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE / (6.0 if role in ["wall","ashlar","paving","reveal"] else 1.8)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if ResourceLoader.exists(base + "normal.jpg"):
				m.normal_enabled = true
				m.normal_scale = 0.38
				m.normal_texture = load(base + "normal.jpg")
	materials[role] = m
	return m

# Keep the triplanar finish on a moving part without changing its static
# neighbours. A scaled unit pipe needs its length included in the tile scale.
var _rigid_finishes := {}

func bind_rigid_finish(root: Node) -> void:
	if root is MeshInstance3D:
		var src := root.material_override as StandardMaterial3D
		if src and src.uv1_world_triplanar and materials.find_key(src) != null:
			var scale_m: Vector3 = root.scale.abs()
			var key := [src, scale_m]
			if not _rigid_finishes.has(key):
				var copy := src.duplicate() as StandardMaterial3D
				copy.uv1_world_triplanar = false
				copy.uv1_scale *= scale_m
				_rigid_finishes[key] = copy
			root.material_override = _rigid_finishes[key]
	for child in root.get_children():
		bind_rigid_finish(child)

func box(id: String, p: Vector3, size: Vector3, role: String, solid := true, rot := Vector3.ZERO) -> Node3D:
	var node: Node3D = StaticBody3D.new() if solid else MeshInstance3D.new()
	node.name = id
	node.position = p
	node.rotation = rot
	group.add_child(node)
	var skin: MeshInstance3D
	if solid:
		if mirrored:
			node.basis = node.basis * Basis.FLIP_X
		var hit := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		hit.shape = shape
		node.add_child(hit)
		skin = MeshInstance3D.new()
		node.add_child(skin)
	else:
		skin = node
	var mesh := BoxMesh.new()
	mesh.size = size
	skin.mesh = mesh
	skin.material_override = finish(role)
	if not solid:
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func fit_pipe(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())).scaled_local(Vector3(1,d.length(),1)), (a + b) * 0.5)

func pipe(a: Vector3, b: Vector3, radius: float, role: String) -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = 1.0
	tube.radial_segments = 16
	var mi := MeshInstance3D.new()
	mi.mesh = tube
	mi.material_override = finish(role)
	group.add_child(mi)
	fit_pipe(mi,a,b)
	return mi

func sign_at(message: String, p: Vector3, yaw: float, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.position = p
	label.rotation.y = yaw
	if mirrored:
		label.basis = label.basis * Basis.FLIP_X
	label.text = message
	label.font_size = 60
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = Color("dbd8c5")
	label.shaded = true
	group.add_child(label)
	return label

func lamp(p: Vector3, tint: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = p
	light.light_color = tint
	light.light_energy = energy
	light.omni_range = reach
	light.distance_fade_enabled = true
	light.distance_fade_begin = maxf(23.0, reach * 2.0)
	light.distance_fade_length = 10.0
	group.add_child(light)

## Exact endpoints on the WALKABLE plane, including the normal offset.
func ramp(id: String, a: Vector3, b: Vector3, width: float, material := "floor") -> void:
	var delta := b - a
	var x := delta.normalized()
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	var pose := Basis(x,y,z)
	box(id,(a+b)*0.5-y*0.16,Vector3(delta.length(),0.32,width),material,true,pose.get_euler())
