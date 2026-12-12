extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var mats = load("res://world/WorldMaterials.gd")
	_check_material(mats.horizon_silhouette(), "base")
	_check_material(mats.horizon_silhouette(true), "accent")
	print("HORIZON MATERIAL FAIL: " + "; ".join(errors) if not errors.is_empty() else "HORIZON MATERIAL PASS")
	quit(1 if not errors.is_empty() else 0)

func _check_material(material: StandardMaterial3D, label: String) -> void:
	if material.albedo_texture == null:
		errors.append(label + " has no albedo texture")
	if not material.normal_enabled or material.normal_texture == null:
		errors.append(label + " has no normal texture")
	if material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		errors.append(label + " is unshaded")
	if not material.disable_fog:
		errors.append(label + " does not disable distant fog")
