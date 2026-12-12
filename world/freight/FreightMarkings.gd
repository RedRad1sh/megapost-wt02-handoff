extends RefCounted
## Разметка проезда и мест для кассет одной поверхностью, без новых препятствий.


static func build(post: Node3D, half_lane: float, dock_offset: float, side: Vector2i) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#a69060")
	paint.roughness = 0.94
	paint.emission_enabled = true
	paint.emission = Color("#53492f")
	paint.emission_energy_multiplier = 0.28
	st.set_material(paint)
	for z: float in [-3.95, 3.95]:
		for x: int in range(-4, 6):
			_rect(st, Vector2(float(x) * 2.0, z), Vector2(1.35, 0.095))
	for end: float in [-1.0, 1.0]:
		var x := dock_offset + end * half_lane + 1.04
		for z: float in [-3.1, 3.1]:
			_rect(st, Vector2(x, z), Vector2(2.55, 0.11))
			for edge: float in [-1.0, 1.0]:
				_rect(st, Vector2(x + edge * 1.23, z - signf(z) * 0.24), Vector2(0.095, 0.48))
	var lines := MeshInstance3D.new()
	lines.name = "FreightLanePaint"
	lines.mesh = st.commit()
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post.add_child(lines)
	var outward := Vector3(side.x, 0, side.y)
	var inside := -signf(post.global_basis.z.dot(outward))
	var sign_board := Label3D.new()
	sign_board.name = "FreightLaneLegend"
	sign_board.text = "ГРУЗОВОЙ ПОСТ  /  ГП"
	sign_board.font_size = 70
	sign_board.pixel_size = 0.012
	sign_board.outline_size = 0
	sign_board.modulate = Color("#c9b581")
	sign_board.rotation.x = -PI * 0.5
	sign_board.rotation.y = PI if inside < 0.0 else 0.0
	sign_board.position = Vector3(0.0, 0.023, inside * 5.25)
	post.add_child(sign_board)


static func _rect(st: SurfaceTool, center: Vector2, size: Vector2) -> void:
	var a := center - size * 0.5
	var b := center + size * 0.5
	for v: Vector2 in [a, Vector2(b.x, a.y), b, a, b, Vector2(a.x, b.y)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(v.x, 0.018, v.y))
