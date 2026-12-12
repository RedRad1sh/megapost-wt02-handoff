extends SceneTree

func _initialize() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": 0, "interior_set": "reference"}
	var host := Node3D.new()
	root.add_child(host)
	var errors: Array[String] = []
	for item in builder.plan(room):
		if item.name not in ["electric_stove", "painted_wooden_nightstand", "painted_wooden_cabinet"]:
			continue
		builder.build_item(host, item, room)
		for mesh: MeshInstance3D in host.get_child(host.get_child_count() - 1).find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var original: StandardMaterial3D = mesh.mesh.surface_get_material(surface)
				var active: StandardMaterial3D = mesh.get_active_material(surface)
				if original.resource_name.ends_with("glass"):
					if active != original:
						errors.append("glass recolored with enamel")
					continue
				if active.albedo_color.get_luminance() > 0.6:
					errors.append("white finish still dominates palette: " + item.name)
				if active == original or original.albedo_color != Color.WHITE:
					errors.append("shared imported material mutated")
				if active.albedo_texture != original.albedo_texture or active.normal_texture != original.normal_texture or active.roughness_texture != original.roughness_texture:
					errors.append("palette adjustment discarded PBR detail")
	host.free()
	print("REFERENCE PALETTE PASS" if errors.is_empty() else "REFERENCE PALETTE FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
