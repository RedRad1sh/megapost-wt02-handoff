class_name StructuralKit
extends RefCounted

static func beam(batch, a: Vector3, b: Vector3, section: Vector2, material: Material, collision: bool = false, role: String = "brace") -> void:
	var delta := b - a
	if delta.length() < 0.001:
		return
	var y := delta.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	batch.box((a + b) * 0.5, Vector3(section.x, delta.length(), section.y), material, collision, Basis(x, y, z))
	batch.support_links.append({"kind":"beam", "from":a, "to":b, "role":role})


static func bracket(batch, anchor: Vector3, tip: Vector3, section: Vector2, material: Material, role: String = "console") -> void:
	beam(batch, anchor, tip, section, material, false, role)
	batch.support_links.append({"kind":"bracket", "from":anchor, "to":tip, "role":role})


static func supported_mass(batch, center: Vector3, size: Vector3, base_y: float, material: Material, collision: bool, role: String) -> void:
	batch.box(center, size, material, collision)
	var underside := center.y - size.y * 0.5
	if underside <= base_y + 0.01:
		return
	var section := Vector2(clampf(minf(size.x, size.z) * 0.08, 0.24, 0.52), clampf(minf(size.x, size.z) * 0.08, 0.24, 0.52))
	for side: float in [-1.0, 1.0]:
		var from := Vector3(center.x + side * size.x * 0.32, base_y, center.z)
		var to := Vector3(center.x + side * size.x * 0.32, underside, center.z)
		beam(batch, from, to, section, material, false, "mass_support_%s" % role)


static func truss_span(batch, a: Vector3, b: Vector3, start_anchor: Vector3, end_anchor: Vector3, width: float, depth: float, material: Material) -> void:
	var length := a.distance_to(b)
	if length < 0.1:
		return
	var direction := (b - a).normalized()
	var perp := Vector3(0.0, 0.0, 1.0) if absf(direction.x) >= absf(direction.z) else Vector3(1.0, 0.0, 0.0)
	var section := Vector2(clampf(width * 0.06, 0.28, 0.48), clampf(width * 0.06, 0.28, 0.48))
	var segments := maxi(1, ceili(length / 12.0))
	for side: float in [-1.0, 1.0]:
		var offset: Vector3 = perp * side * (width * 0.5 - 0.35)
		for i in segments + 1:
			var t := float(i) / float(segments)
			var top: Vector3 = a.lerp(b, t) + offset + Vector3.DOWN * 1.2
			var bottom: Vector3 = a.lerp(b, t) + offset + Vector3.DOWN * depth
			if i < segments:
				var next_t := float(i + 1) / float(segments)
				var next_top: Vector3 = a.lerp(b, next_t) + offset + Vector3.DOWN * 1.2
				var next_bottom: Vector3 = a.lerp(b, next_t) + offset + Vector3.DOWN * depth
				beam(batch, top, next_top, section, material, false, "truss_top")
				beam(batch, bottom, next_bottom, section, material, false, "truss_bottom")
				if i % 2 == 0:
					beam(batch, top, next_bottom, section, material, false, "truss_diagonal")
				else:
					beam(batch, bottom, next_top, section, material, false, "truss_diagonal")
			if i > 0 and i < segments:
				beam(batch, top, bottom, section, material, false, "truss_vertical")
		beam(batch, a + offset, start_anchor + offset, section, material, false, "abutment_side")
		beam(batch, b + offset, end_anchor + offset, section, material, false, "abutment_side")
	for i in segments + 1:
		var t := float(i) / float(segments)
		var center: Vector3 = a.lerp(b, t) + Vector3.DOWN * 1.2
		beam(batch, center - perp * (width * 0.5 - 0.35), center + perp * (width * 0.5 - 0.35), section, material, false, "truss_cross")
	batch.support_links.append({"kind":"abutment", "from":a, "to":start_anchor, "role":"start"})
	batch.support_links.append({"kind":"abutment", "from":b, "to":end_anchor, "role":"end"})
	beam(batch, a, start_anchor, section, material, false, "abutment")
	beam(batch, b, end_anchor, section, material, false, "abutment")
