extends RefCounted

const Mats = preload("res://world/WorldMaterials.gd")
const DISTRICTS := {
	"ЖИЛОЙ": "RESIDENTIAL", "ЖИЛОЙ ЯРУС": "RESIDENTIAL TIER",
	"АРХИВ": "RECORDS", "КАРАНТИННЫЙ АРХИВ": "QUARANTINE ARCHIVE",
	"ОТДЕЛ ПРОИСШЕСТВИЙ": "INCIDENT BUREAU",
	"СОРТИРОВКА": "SORTING", "ГРУЗОВАЯ СОРТИРОВКА": "CARGO SORTING",
	"ПНЕВМОМАГИСТРАЛЬ": "PNEUMATIC MAIL", "ТОЧКА ИСЧЕЗНОВЕНИЯ": "VANISHING POINT",
	"МАШИННЫЙ ЗАЛ": "MACHINE HALL",
	"КОЛОДЕЦ": "SHAFT", "ТРАНЗИТНЫЙ КОЛОДЕЦ": "TRANSIT WELL",
	"МОНОЛИТ": "STRUCTURAL CORE",
}
static var _sign_font: SystemFont

static func address(value: String) -> String:
	return value.replace("БП-", "MP-")

static func district_label(value: String) -> String:
	return DISTRICTS.get(value, value)

static func create(parent: Node3D, text: String, pose: Transform3D, size: Vector2, node_name: String = "BuildingSign") -> MeshInstance3D:
	var letters := MeshInstance3D.new()
	letters.name = node_name
	var mesh := TextMesh.new()
	# Reuse the system font and its glyph cache across streamed addresses.
	if _sign_font == null:
		_sign_font = SystemFont.new()
		_sign_font.font_names = PackedStringArray(["Arial"])
		_sign_font.font_weight = 700
	mesh.font = _sign_font
	mesh.font_size = 64
	# These letters are a few screen pixels wide even near the panel. Avoid
	# tessellating every curved glyph at sub-pixel precision on the main thread.
	mesh.curve_step = 6.0
	mesh.pixel_size = 0.01
	mesh.depth = 0.008
	mesh.text = text
	letters.mesh = mesh
	var bounds := mesh.get_aabb()
	var fit := maxf(0.0001, minf(size.x * 0.84 / maxf(bounds.size.x, 0.01), size.y * 0.7 / maxf(bounds.size.y, 0.01)))

	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.72, 0.68, 0.54)
	ink.roughness = 0.88
	letters.material_override = ink
	# Fit the text in its local plane without regenerating all glyph contours.
	letters.transform = pose * Transform3D(Basis.from_scale(Vector3(fit, fit, 1.0)), Vector3.ZERO)
	parent.add_child(letters)
	var backing := MeshInstance3D.new()
	backing.name = "Backing"
	var panel := BoxMesh.new()
	panel.size = Vector3(size.x, size.y, 0.045)
	backing.mesh = panel
	backing.position = Vector3(bounds.get_center().x, bounds.get_center().y, -0.03)
	backing.scale = Vector3(1.0 / fit, 1.0 / fit, 1.0)
	backing.material_override = Mats.role("painted_dirty", 0.8, 0.12, Color(0.20, 0.25, 0.25))
	letters.add_child(backing)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var fastener := MeshInstance3D.new()
			var bolt := CylinderMesh.new()
			bolt.top_radius = minf(0.018, size.y * 0.035)
			bolt.bottom_radius = bolt.top_radius
			bolt.height = 0.012
			bolt.radial_segments = 6
			fastener.mesh = bolt
			fastener.material_override = Mats.steel()
			fastener.rotation.x = PI * 0.5
			fastener.position = Vector3(x * size.x * 0.45, y * size.y * 0.36, 0.03)
			backing.add_child(fastener)
	return letters
