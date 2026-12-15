extends RefCounted
## A single transparent batch per occupied MASS chunk. All particles are
## evaluated analytically, without timers, physics or particle warm-up.
const SHADER := preload("res://world/events/Exhaust.gdshader")
const PUFFS := 24
static var _mat:ShaderMaterial
static var _quad:QuadMesh

static func material() -> ShaderMaterial:
	if _mat==null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		_quad = QuadMesh.new()
	return _mat

static func outlet_basis(flow:Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP,flow.normalized())).scaled(Vector3.ONE*flow.length())

static func attach(parent:Node3D, origin:Vector3, sites:Array[Dictionary]) -> void:
	if sites.is_empty(): return
	var view := MultiMeshInstance3D.new()
	view.name = "Exhaust"
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.material_override = material()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _quad
	mm.instance_count = PUFFS*sites.size()
	var bounds := AABB()
	var i := 0
	for site in sites:
		var at:Vector3 = site.at-origin
		var flow:Vector3 = site.flow
		var xf := Transform3D(outlet_basis(flow),at)
		# Include billboarding, crosswind, lift and turbulence in the culling bounds.
		var box := AABB(at,Vector3.ZERO).expand(at+flow).grow(0.94*flow.length())
		bounds = box if i==0 else bounds.merge(box)
		for j in PUFFS:
			mm.set_instance_transform(i,xf)
			mm.set_instance_custom_data(i,Color(float(j)/PUFFS,site.seed,site.period,site.delay))
			i += 1
	mm.custom_aabb = bounds
	view.multimesh = mm
	parent.add_child(view)
