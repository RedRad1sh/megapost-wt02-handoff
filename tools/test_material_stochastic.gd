extends SceneTree

const Mats := preload("res://world/WorldMaterials.gd")

func _initialize() -> void:
	var materials: Array = [
		[Mats.painted_panel_variant(0), false],
		[Mats.concrete(), false],
		[Mats.steel(), true],
		[Mats.floor_lane(), true],
	]
	var errors: Array[String] = []
	for item: Array in materials:
		var material := item[0] as ShaderMaterial
		var expects_metal := bool(item[1])
		if material == null or material.shader == null:
			errors.append("material did not create a shader material")
			continue
		var code := material.shader.code
		for required in ["hash2", "textureGrad", "stochastic_cell", "rotate_uv", "rotate_derivative", "rotate_normal", "metal_tex", "metallic_strength"]:
			if code.find(required) < 0:
				errors.append("shader lacks %s" % required)
		if code.find("texture(base_tex, buv)") >= 0:
			errors.append("base albedo still uses one regular UV sample")
		if code.find("texture(normal_tex, buv)") >= 0:
			errors.append("normal still uses one regular UV sample")
		var frequency := float(material.get_shader_parameter("stochastic_cell"))
		var second_frequency := float(material.get_shader_parameter("second_stochastic_cell"))
		if frequency >= 1.0 or second_frequency >= 1.0:
			errors.append("stochastic sampling does not subdivide the visible tile")
		var metallic_value = material.get_shader_parameter("metallic_strength")
		if metallic_value == null:
			errors.append("shader has no metallic strength parameter")
		else:
			var metallic_strength := float(metallic_value)
			if expects_metal and metallic_strength <= 0.0:
				errors.append("metal material lost metallic strength")
			if not expects_metal and metallic_strength != 0.0:
				errors.append("non-metal material became metallic")
	print("MATERIAL STOCHASTIC PASS" if errors.is_empty() else "MATERIAL STOCHASTIC FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
