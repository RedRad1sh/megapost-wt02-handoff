class_name ResidentialInterior
extends RefCounted
## Door-local plans; main-thread jobs and palettes are owned by the room parent.

const Batch = preload("res://core/WorldBatch.gd")
const Mats = preload("res://world/WorldMaterials.gd")
const Notes = preload("res://world/gen/ResidentialNotes.gd")
const Clutter = preload("res://world/gen/ResidentialClutter.gd")

static func plan(room: Dictionary) -> Array[Dictionary]:
	if room.get("interior_set", "") in ["reference", "reference_gallery"]:
		return load("res://world/gen/ReferenceApartment.gd").plan(room)
	var items: Array[Dictionary] = []
	var left: float = float(room.get("left", -1.275)) + 0.045
	var right: float = float(room.get("right", 1.275)) - 0.045
	var height: float = float(room.get("height", 3.1))
	var seed: int = int(room.get("seed", 0))
	var variant: int = posmod(seed, 3)
	var width: float = right - left
	# The wider door flank receives the worktop. Ties alternate by seed cycle.
	var work_right: bool = right > -left if absf(right + left) > 0.2 else posmod(seed / 3, 2) == 0
	var side: float = 1.0 if work_right else -1.0
	var work_wall: float = right if work_right else left
	var bed_wall: float = left if work_right else right
	var yaw: float = -PI * 0.5 * side
	var bed_x: float = bed_wall + side * 0.43
	var transverse: bool = variant == 1 and width >= 3.6
	var bed_z: float = -2.745
	var bed_yaw: float = 0.0 if work_right else PI
	if transverse:
		bed_x = bed_wall + side * 1.04
		bed_z = -3.35
		bed_yaw = PI * 0.5
	_add(items, "bed", Vector3(bed_x, 0, bed_z), Vector3(0.86, 2.22 if variant == 2 else 1.05, 2.08), bed_yaw, variant, seed)
	var kitchen_x: float = work_wall - side * 0.3
	var kitchen_yaw: float = yaw
	var kitchen_z: float = -3.14
	if transverse:
		kitchen_x = work_wall - side * 0.64
		kitchen_yaw = 0.0
		kitchen_z = -3.48
	_add(items, "kitchenette", Vector3(kitchen_x, 0, kitchen_z), Vector3(1.24, 1.66, 0.58), kitchen_yaw, variant, seed)
	_add(items, "desk", Vector3(work_wall - side * 0.29, 0, -0.91), Vector3(1.16, 1.08, 0.56), yaw, variant, seed)
	var bed_flank: float = -bed_wall if work_right else bed_wall
	if variant == 0 and bed_flank >= 1.18:
		_add(items, "locker", Vector3(bed_wall + side * 0.27, 0, -0.76), Vector3(0.58, 1.92, 0.52), -yaw, variant, seed)
	elif variant == 1 and bed_flank >= 1.0:
		_add(items, "radiator", Vector3(bed_wall + side * 0.16, 0, -0.85), Vector3(0.7, 0.72, 0.28), -yaw, variant, seed)
		_add(items, "radio_shelf", Vector3(bed_wall + side * 0.17, 1.48, -0.85), Vector3(0.78, 0.5, 0.3), -yaw, variant, seed)
	else:
		_add(items, "radio_shelf", Vector3(kitchen_x, 1.87, kitchen_z), Vector3(0.9, 0.5, 0.3), kitchen_yaw, variant, seed)
	var has_armchair := variant == 1 and width >= 3.6
	_add(items, "armchair" if has_armchair else "parcels", Vector3(work_wall - side * (0.46 if has_armchair else 0.29), 0, -2.13), Vector3(0.82, 1.03, 0.90) if has_armchair else Vector3(0.7, 0.6, 0.56), yaw, variant, seed)
	_add(items, "light", Vector3((left + right) * 0.5, height - 0.64, -2.06), Vector3(0.42, 0.6, 0.34), 0.0, variant, seed)
	# Thin wall lining, not a room shell: bounded even in the 9.1 m apartments.
	_add(items, "wall_lining", Vector3((left + right) * 0.5, 0.03, -3.835), Vector3(width, height - 0.09, 0.05), 0.0, variant, seed)
	if variant == 2:
		_add(items, "curtain", Vector3(bed_x, 0, bed_z), Vector3(0.86, 2.22, 2.08), bed_yaw, variant, seed)
	elif variant == 1:
		_add(items, "clothesline", Vector3(bed_x, 2.2, bed_z), Vector3(0.82, 0.65, 1.9), bed_yaw, variant, seed)
	var shelf_origin := Vector3(work_wall - side * 0.17, 1.45, -0.91)
	_add(items, "household_shelf", shelf_origin, Vector3(1.16, 0.85, 0.30), yaw, variant, seed)
	for level in 2:
		var surface := shelf_origin + Vector3.UP * (0.0975 if level == 0 else 0.5075)
		Clutter.row(items, seed, Transform3D(Basis(Vector3.UP, yaw), surface), 1.04, 0.25, 0.36, "household_shelf", level)
	var bed_span := 2.08 if transverse else 0.86
	var kitchen_span := 1.24 if transverse else 0.60
	var gap_left := left + (bed_span if work_right else kitchen_span) + 0.18
	var gap_right := right - (kitchen_span if work_right else bed_span) - 0.18
	if gap_right - gap_left >= 1.2:
		var cabinet_width := minf(2.2, gap_right - gap_left)
		_add(items, "sideboard", Vector3((gap_left + gap_right) * 0.5, 0, -3.49), Vector3(cabinet_width, 1.7, 0.62), 0, variant, seed)
		if width >= 5.0:
			_add(items, "dining_table", Vector3((gap_left + gap_right) * 0.5, 0, -2.60), Vector3(1.16, 1.1, 0.56), 0, variant, seed)
	return items

static func _add(items: Array[Dictionary], kind: String, position: Vector3, size: Vector3, yaw: float, variant: int, seed: int) -> void:
	var world_size := Vector3(size.x, size.y, size.z)
	if absf(sin(yaw)) > 0.5:
		world_size = Vector3(size.z, size.y, size.x)
	items.append({"kind": kind, "position": [position.x, position.y, position.z], "size": [size.x, size.y, size.z], "yaw": yaw, "variant": variant, "seed": seed, "textile": posmod(seed / 3, 4), "density": 2 + posmod(seed / 3, 3), "bounds": [position.x - world_size.x * 0.5, position.y, position.z - world_size.z * 0.5, world_size.x, world_size.y, world_size.z]})

static func model_paths(room: Dictionary) -> PackedStringArray:
	if room.get("interior_set", "") in ["reference", "reference_gallery"]:
		var selected := PackedStringArray()
		for item in plan(room):
			if item.has("asset") and not selected.has(item.asset):
				selected.append(item.asset)
		return selected
	var paths := PackedStringArray(["res://assets/models/residential_cc0/pillow.glb", "res://assets/models/residential_cc0/mattress.glb"])
	if posmod(int(room.seed), 3) == 1 and float(room.right) - float(room.left) - 0.09 >= 3.6:
		paths.append("res://assets/models/residential_cc0/armchair.glb")
	for item in plan(room):
		if item.has("asset") and not paths.has(item.asset):
			paths.append(item.asset)
	return paths

static func texture_paths(room: Dictionary = {}) -> PackedStringArray:
	if room.get("interior_set", "") == "reference_gallery":
		return PackedStringArray()
	if room.get("interior_set", "") == "reference":
		return PackedStringArray([Mats.ROOT + "wall_board/albedo.jpg", Mats.ROOT + "wall_board/normal.jpg", Mats.ROOT + "wall_board/rough.jpg", Mats.ROOT + "household_linen/albedo.jpg", Mats.ROOT + "household_linen/normal.jpg", Mats.ROOT + "household_linen/rough.jpg"])
	var paths := PackedStringArray()
	for role: String in ["steel_structural", "steel_dark", "steel_rust", "pipe_gunmetal", "painted_dirty", "painted_panel", "wall_board"]:
		for filename: String in ["albedo.jpg", "normal.jpg", "rough.jpg"]:
			var path: String = Mats.ROOT + role + "/" + filename
			if ResourceLoader.exists(path):
				paths.append(path)
	return paths

static func build_item(parent: Node3D, item: Dictionary, room: Dictionary) -> void:
	var job: RefCounted = begin_item(parent, item, room)
	while not job.step():
		pass

# Preload and retain texture_paths() in the caller before starting main-thread jobs.
static func begin_item(parent: Node3D, item: Dictionary, _room: Dictionary) -> RefCounted:
	var assembly := Parts.new(parent, item, _material)
	match str(item.get("kind", "")):
		"window_fill":
			assembly.window_light = true
		"reference_sink_drain":
			assembly.tube(Vector3(0, 0.015, 0), Vector3(0, item.outlet_height, 0), 0.010, "sink_waste")
			assembly.ring(Vector3(0, 0.025, 0), 0.017, 0.004, "sink_waste")
		"reference_blanket":
			_fabric(assembly, Vector3.ZERO, 0.91, 1.20, false, "household_linen")
		"reference_mattress_base":
			# The CC0 mattress is open underneath with an uneven rim; this liner closes the gap to the deck.
			assembly.box(Vector3(0, 0.038, 0), Vector3(1.88, 0.076, 0.728), "canvas")
		"reference_concrete":
			var left: float = item.left
			var right: float = item.right
			var height: float = item.height
			assembly.box(Vector3((left + right) * 0.5, height * 0.5, -3.852), Vector3(right - left, height, 0.028), "reference_concrete")
			for x: float in [left + 0.015, right - 0.015]:
				assembly.box(Vector3(x, height * 0.5, -2.05), Vector3(0.028, height, 3.60), "reference_concrete")
			assembly.box(Vector3((left + right) * 0.5, height - 0.025, -2.05), Vector3(right - left, 0.025, 3.60), "reference_concrete")
		"reference_model":
			assembly.model(item.asset, Vector3.ZERO, Vector3.ZERO if item.get("original_scale", false) else Vector3(item.size[0], item.size[1], item.size[2]))
		"bed": _bed(assembly)
		"kitchenette": _kitchen(assembly)
		"desk", "dining_table": _desk(assembly)
		"locker": _locker(assembly)
		"armchair": _armchair(assembly)
		"radiator": _radiator(assembly)
		"radio_shelf": _radio(assembly)
		"parcels": _parcels(assembly)
		"light": _light(assembly)
		"wall_lining": _lining(assembly)
		"curtain": _curtain(assembly)
		"clothesline": _clothesline(assembly)
		"household_shelf": _household_shelf(assembly)
		"sideboard": _sideboard(assembly)
	assembly.prepare()
	return assembly

class Parts extends RefCounted:
	var root: Node3D
	var node: Node3D
	var item: Dictionary
	var boxes: Dictionary = {}
	var curves: Dictionary = {}
	var shapes: Array = []
	var keys: Array = []
	var count: int = 0
	var variant: int
	var material_factory: Callable
	var material_index: int = 0
	var command_index: int = 0
	var shape_index: int = 0
	var material: StandardMaterial3D
	var surface: SurfaceTool
	var tangents_ready: bool = false
	var body: StaticBody3D
	var pending_light: bool = false
	var window_light := false
	var complete: bool = false
	var note_added := false
	var models: Array = []
	var model_index := 0

	func _init(parent: Node3D, descriptor: Dictionary, factory: Callable) -> void:
		material_factory = factory
		root = parent
		item = descriptor
		variant = int(item.variant)
		node = Node3D.new()
		node.name = str(item.get("name", item.kind))
		var p: Array = item.position
		node.position = Vector3(p[0], p[1], p[2])
		if item.has("on_surface"):
			var support: Dictionary = parent.get_meta("surface_" + str(item.on_surface))
			node.position.y = support.position.y + support.height + 0.006
		node.rotation.y = float(item.yaw)
		node.rotation.z = float(item.get("roll", 0.0))
		node.rotation.x = float(item.get("pitch", 0.0))
		root.add_child(node)

	func box(p: Vector3, size: Vector3, key: String) -> void:
		if not boxes.has(key):
			boxes[key] = []
		boxes[key].append([Transform3D(Basis.IDENTITY, p), size])
		count += 1

	func solid(p: Vector3, size: Vector3) -> void:
		shapes.append([Transform3D(Basis.IDENTITY, p), size])

	func record(key: String, command: Array) -> void:
		if not curves.has(key):
			curves[key] = []
		curves[key].append(command)
		count += 1

	func tube(a: Vector3, b: Vector3, radius: float, key: String = "metal") -> void:
		record(key, ["tube", a, b, radius])

	func ball(p: Vector3, size: Vector3, key: String) -> void:
		record(key, ["ball", p, size])

	func ring(p: Vector3, radius: float, thickness: float, key: String, basis: Basis = Basis.IDENTITY) -> void:
		record(key, ["ring", p, radius, thickness, basis])

	func cylinder(p: Vector3, top: float, bottom: float, height: float, segments: int, key: String) -> void:
		record(key, ["cylinder", p, top, bottom, height, segments])

	func model(asset: String, position: Vector3, bounds: Vector3, yaw: float = 0.0) -> void:
		models.append([asset, position, bounds, yaw])

	func prepare() -> void:
		keys = boxes.keys()
		for key: String in curves:
			if not boxes.has(key):
				keys.append(key)

	# Budget is cooperative: a single primitive, material or surface upload is atomic.
	func step(budget_usec: int = 2000) -> bool:
		if complete:
			return true
		if not is_instance_valid(root) or not is_instance_valid(node):
			return finish()
		if root.is_queued_for_deletion() or node.is_queued_for_deletion():
			return finish()
		var started: int = Time.get_ticks_usec()
		if window_light:
			var light := SpotLight3D.new()
			light.name = "CoolWindowFill"
			light.light_color = Color(0.63, 0.77, 0.92)
			light.light_energy = 1.5
			light.spot_range = 7.0
			light.spot_angle = 74.0
			light.spot_attenuation = 0.6
			light.rotation_degrees.x = -12.0
			light.shadow_enabled = true
			node.add_child(light)
			window_light = false
			return false
		if model_index < models.size():
			var command: Array = models[model_index]
			var path: String = command[0] if str(command[0]).begins_with("res://") else "res://assets/models/residential_cc0/" + command[0] + ".glb"
			var scene: PackedScene = load(path)
			var imported: Node3D = scene.instantiate()
			imported.rotate_x(float(item.get("model_pitch", 0.0)))
			var holder := Node3D.new()
			holder.name = "CC0_" + path.get_file().get_basename() + str(model_index)
			holder.add_child(imported)
			var bounds := AABB()
			var first := true
			var finishes := {}
			for child: MeshInstance3D in imported.find_children("*", "MeshInstance3D", true, false):
				if item.has("finish"):
					for surface_index in child.mesh.get_surface_count():
						var original := child.get_active_material(surface_index) as StandardMaterial3D
						if item.has("finish_material") and original.resource_name != item.finish_material:
							continue
						if not finishes.has(original):
							var finish := original.duplicate() as StandardMaterial3D
							var tint: Array = item.finish
							finish.albedo_color *= Color(tint[0], tint[1], tint[2])
							finishes[original] = finish
						child.set_surface_override_material(surface_index, finishes[original])
				var xf := child.transform
				var ancestor := child.get_parent()
				while ancestor is Node3D and ancestor != holder:
					xf = ancestor.transform * xf
					ancestor = ancestor.get_parent()
				var box := xf * child.mesh.get_aabb()
				bounds = box if first else bounds.merge(box)
				first = false
			var target: Vector3 = command[2]
			var fit := 1.0 if item.get("original_scale", false) else minf(target.x / bounds.size.x, minf(target.y / bounds.size.y, target.z / bounds.size.z))
			imported.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
			holder.scale = Vector3.ONE * fit
			holder.rotation.y = command[3]
			holder.position = command[1]
			node.add_child(holder)
			if item.kind == "reference_model":
				var fitted := bounds.size * fit
				node.set_meta("fitted_size", fitted)
				if item.get("solid", false):
					solid(Vector3(0, fitted.y * 0.5, 0), fitted)
				if item.get("readable", false):
					if ResourceLoader.exists(Notes.WRITTEN_BINDER_TEXTURE):
						var written_tex := load(Notes.WRITTEN_BINDER_TEXTURE) as Texture2D
						if written_tex != null:
							var written_mats := {}
							for child: MeshInstance3D in imported.find_children("*", "MeshInstance3D", true, false):
								for surface_index in child.mesh.get_surface_count():
									var original := child.get_active_material(surface_index) as StandardMaterial3D
									if original == null or original.albedo_texture == null:
										continue
									if not written_mats.has(original):
										var copy := original.duplicate() as StandardMaterial3D
										copy.albedo_texture = written_tex
										written_mats[original] = copy
									child.set_surface_override_material(surface_index, written_mats[original])
					var note = Notes.STORY.new()
					note.name = "ResidentialNotebook"
					var text := Notes.entry(int(item.seed), 0)
					note.custom_title = text.title
					note.custom_text = text.text
					node.add_child(note)
					holder.reparent(note)
					var cs := CollisionShape3D.new()
					var shape := BoxShape3D.new()
					shape.size = fitted
					cs.shape = shape
					cs.position.y = fitted.y * 0.5
					note.add_child(cs)
				if item.has("light"):
					var lamp := OmniLight3D.new()
					lamp.position = Vector3(0, fitted.y * 0.5, fitted.z * 0.5 + 0.12)
					lamp.light_color = Color(1, 0.73, 0.46)
					lamp.light_energy = float(item.get("light_energy", 1.2))
					lamp.omni_range = 6.5
					lamp.shadow_enabled = true
					node.add_child(lamp)
					for mesh: MeshInstance3D in imported.find_children("*", "MeshInstance3D", true, false):
						mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if item.get("surface", false):
					root.set_meta("surface_" + str(item.name), {"position": node.position, "height": fitted.y})
			model_index += 1
			return false
		if pending_light:
			var light := OmniLight3D.new()
			light.name = "CagedWarmLight"
			light.position = Vector3(0, 0.27, 0)
			light.light_color = Color(1.0, 0.69, 0.4) if variant != 2 else Color(0.83, 0.88, 1.0)
			light.light_energy = 1.15
			light.omni_range = 5.5
			light.shadow_enabled = true
			node.add_child(light)
			pending_light = false
			return false
		if material_index < keys.size():
			var key: String = keys[material_index]
			if material == null:
				material = material_factory.call(root, key, variant, int(item.textile)) as StandardMaterial3D
				surface = SurfaceTool.new()
				surface.begin(Mesh.PRIMITIVE_TRIANGLES)
				return false
			var box_commands: Array = boxes.get(key, [])
			var curve_commands: Array = curves.get(key, [])
			var total: int = box_commands.size() + curve_commands.size()
			if command_index < total:
				for i in 8:
					if command_index < box_commands.size():
						var entry: Array = box_commands[command_index]
						Batch._append_box(surface, entry[0], entry[1])
					else:
						append_curve(curve_commands[command_index - box_commands.size()])
					command_index += 1
					if command_index == total or Time.get_ticks_usec() - started >= maxi(1, budget_usec):
						break
				return false
			if not tangents_ready:
				surface.generate_tangents()
				tangents_ready = true
				return false
			var mi := MeshInstance3D.new()
			mi.name = "Merged_" + material.resource_name
			mi.mesh = surface.commit()
			mi.material_override = material
			if item.kind == "light":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
			boxes.erase(key)
			curves.erase(key)
			surface = null
			material = null
			material_index += 1
			command_index = 0
			tangents_ready = false
			return false
		if shape_index < shapes.size():
			if body == null:
				body = StaticBody3D.new()
				body.name = "FurnitureCollision"
				node.add_child(body)
				return false
			for i in 2:
				var entry: Array = shapes[shape_index]
				var shape := BoxShape3D.new()
				shape.size = entry[1]
				var collision := CollisionShape3D.new()
				collision.shape = shape
				collision.transform = entry[0]
				body.add_child(collision)
				shape_index += 1
				if shape_index == shapes.size() or Time.get_ticks_usec() - started >= maxi(1, budget_usec):
					break
			return false
		if item.kind in ["desk", "sideboard"] and not note_added:
			if item.kind == "desk":
				Notes.attach(node, int(item.seed), 0)
			else:
				var paper_support := Node3D.new()
				paper_support.name = "PaperSupport"
				paper_support.position = Vector3(0.05, 0.993, 0.02)
				node.add_child(paper_support)
				Notes.attach(paper_support, int(item.seed), 1)
			note_added = true
			return false
		node.set_meta("primitive_count", count)
		return finish()

	func finish() -> bool:
		complete = true
		boxes.clear()
		curves.clear()
		shapes.clear()
		keys.clear()
		surface = null
		material = null
		return true

	func append_curve(command: Array) -> void:
		var mesh_value: Mesh
		var xf := Transform3D.IDENTITY
		match command[0]:
			"tube":
				var a: Vector3 = command[1]
				var b: Vector3 = command[2]
				var radius: float = command[3]
				var delta: Vector3 = b - a
				var cylinder_mesh := CylinderMesh.new()
				cylinder_mesh.top_radius = radius
				cylinder_mesh.bottom_radius = radius
				cylinder_mesh.height = delta.length()
				cylinder_mesh.radial_segments = 10
				cylinder_mesh.rings = 1
				var arrays: Array = cylinder_mesh.get_mesh_arrays()
				var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				for i in uv.size():
					uv[i] *= Vector2(TAU * radius, delta.length()) * Mats.UV_PER_M
				arrays[Mesh.ARRAY_TEX_UV] = uv
				var mesh_arrays := ArrayMesh.new()
				mesh_arrays.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				mesh_value = mesh_arrays
				xf = Transform3D(Basis(Quaternion(Vector3.UP, delta.normalized())), (a + b) * 0.5)
			"ball":
				var sphere := SphereMesh.new()
				sphere.radius = 0.5
				sphere.height = 1.0
				sphere.radial_segments = 12
				sphere.rings = 6
				mesh_value = sphere
				xf = Transform3D(Basis.IDENTITY.scaled(command[2]), command[1])
			"ring":
				var torus := TorusMesh.new()
				torus.inner_radius = command[2] - command[3]
				torus.outer_radius = command[2] + command[3]
				torus.rings = 12
				torus.ring_segments = 6
				mesh_value = torus
				xf = Transform3D(command[4], command[1])
			"cylinder":
				var cylinder_mesh := CylinderMesh.new()
				cylinder_mesh.top_radius = command[2]
				cylinder_mesh.bottom_radius = command[3]
				cylinder_mesh.height = command[4]
				cylinder_mesh.cap_top = false
				cylinder_mesh.radial_segments = command[5]
				cylinder_mesh.rings = 1
				mesh_value = cylinder_mesh
				xf = Transform3D(Basis.IDENTITY, command[1])
			"fabric":
				var mesh_arrays := ArrayMesh.new()
				mesh_arrays.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, command[1])
				mesh_value = mesh_arrays
		var arrays: Array = mesh_value.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var normal_basis := xf.basis.inverse().transposed()
		# Boxes are unindexed; mixing indexed append_from would drop their triangles.
		for i in vertices.size() if indices.is_empty() else indices.size():
			var index: int = i if indices.is_empty() else indices[i]
			surface.set_normal((normal_basis * normals[index]).normalized())
			surface.set_uv(uv[index])
			surface.set_color(Color.WHITE if colors.is_empty() else colors[index])
			surface.add_vertex(xf * vertices[index])

static func _bed(a: Parts) -> void:
	var bunk: bool = a.variant == 2
	var steel: String = "rust" if a.variant == 1 else "metal"
	var top: float = 2.14 if bunk else 0.94
	for x: float in [-0.385, 0.385]:
		for z: float in [-0.97, 0.97]:
			a.tube(Vector3(x, 0.04, z), Vector3(x, top, z), 0.024, steel)
			a.tube(Vector3(x, 0.025, z), Vector3(x, 0.075, z), 0.036, "dark")
			a.ball(Vector3(x, top, z), Vector3.ONE * 0.057, steel)
	var levels: Array = [0.34, 1.44] if bunk else [0.34]
	for y: float in levels:
		for x: float in [-0.385, 0.385]:
			a.tube(Vector3(x, y, -0.97), Vector3(x, y, 0.97), 0.023, steel)
		for z: float in [-0.97, 0.97]:
			a.tube(Vector3(-0.385, y, z), Vector3(0.385, y, z), 0.023, steel)
		for i in 7:
			a.box(Vector3(0, y - 0.01, -0.81 + i * 0.27), Vector3(0.73, 0.025, 0.065), "wood")
		# The CC0 cushion has an open underside, covered by its fabric bed-base liner.
		a.box(Vector3(0, y + 0.050, 0), Vector3(0.728, 0.094, 1.86), "canvas")
		a.model("mattress", Vector3(0, y + 0.015, 0), Vector3(1.86, 0.22, 0.75), PI * 0.5)
		_fabric(a, Vector3(0, y + 0.21, 0.22), 0.79, 1.2, false, "cloth")
		a.model("pillow", Vector3(0.0, y + 0.205, -0.65), Vector3(0.62, 0.24, 0.42))
	for z: float in [-0.97, 0.97]:
		a.tube(Vector3(-0.385, top - 0.04, z), Vector3(0.385, top - 0.04, z), 0.022, steel)
		if not bunk:
			for x: float in [-0.22, 0.0, 0.22]:
				a.tube(Vector3(x, 0.5, z), Vector3(x, top - 0.04, z), 0.011, steel)
	if bunk:
		for x: float in [0.12, 0.37]:
			a.tube(Vector3(x, 0.12, 1.0), Vector3(x, 1.9, 1.0), 0.018, steel)
		for i in 5:
			a.tube(Vector3(0.12, 0.28 + i * 0.31, 1.0), Vector3(0.37, 0.28 + i * 0.31, 1.0), 0.014, steel)
		for x: float in [-0.385, 0.385]:
			a.tube(Vector3(x, 1.88, -0.97), Vector3(x, 1.88, 0.72), 0.018, steel)
	a.solid(Vector3(0, 0.29 if not bunk else 1.08, 0), Vector3(0.82, 0.58 if not bunk else 2.16, 2.04))

static func _kitchen(a: Parts) -> void:
	var finish: String = "metal" if a.variant == 2 else "enamel"
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.23, 0.23]:
			a.tube(Vector3(x, 0.035, z), Vector3(x, 0.83, z), 0.018)
	for z: float in [-0.25, 0.25]:
		a.box(Vector3(0, 0.82, z), Vector3(1.18, 0.07, 0.035), finish)
	a.box(Vector3(0, 1.015, -0.26), Vector3(1.18, 0.34, 0.025), finish)
	# Actual open basin: bottom, sides, rim and a visible plug.
	a.box(Vector3(-0.29, 0.695, 0), Vector3(0.44, 0.025, 0.37), finish)
	for x: float in [-0.52, -0.06]:
		a.box(Vector3(x, 0.765, 0), Vector3(0.025, 0.15, 0.41), finish)
	for z: float in [-0.2, 0.2]:
		a.box(Vector3(-0.29, 0.765, z), Vector3(0.48, 0.15, 0.025), finish)
	for x: float in [-0.54, -0.04]:
		a.tube(Vector3(x, 0.845, -0.22), Vector3(x, 0.845, 0.22), 0.014)
	for z: float in [-0.22, 0.22]:
		a.tube(Vector3(-0.54, 0.845, z), Vector3(-0.04, 0.845, z), 0.014)
	a.tube(Vector3(-0.29, 0.71, 0), Vector3(-0.29, 0.715, 0), 0.027, "dark")
	var trap: Array[Vector3] = [Vector3(-0.29, 0.68, 0), Vector3(-0.29, 0.38, 0), Vector3(-0.29, 0.33, -0.09), Vector3(-0.29, 0.38, -0.17), Vector3(-0.29, 0.53, -0.17), Vector3(-0.29, 0.53, -0.26)]
	for i in trap.size() - 1:
		a.tube(trap[i], trap[i + 1], 0.022, "pipe")
	for y: float in [0.49, 0.63]:
		a.tube(Vector3(-0.29, y, 0), Vector3(-0.29, y + 0.035, 0), 0.031, "pipe")
	a.tube(Vector3(-0.29, 0.86, -0.19), Vector3(-0.29, 1.12, -0.19), 0.014)
	a.tube(Vector3(-0.29, 1.12, -0.19), Vector3(-0.29, 1.12, 0.0), 0.014)
	a.tube(Vector3(-0.29, 1.12, 0), Vector3(-0.29, 1.07, 0), 0.014)
	a.ring(Vector3(-0.43, 0.9, -0.19), 0.032, 0.008, "metal")
	# Two burners and their individual grates, not a painted stove cube.
	a.box(Vector3(0.3, 0.865, 0), Vector3(0.51, 0.07, 0.46), "enamel")
	for x: float in [0.17, 0.43]:
		a.ring(Vector3(x, 0.915, -0.015), 0.077, 0.012, "dark")
		for z: float in [-0.07, 0.06]:
			a.tube(Vector3(x - 0.09, 0.93, z), Vector3(x + 0.09, 0.93, z), 0.008, "dark")
		a.tube(Vector3(x, 0.86, 0.23), Vector3(x, 0.86, 0.255), 0.021, "dark")
	a.box(Vector3(0.3, 0.2, 0), Vector3(0.5, 0.025, 0.44), "metal")
	if a.variant == 2:
		_bowl(a, Vector3(-0.29, 0.04, 0.015), 0.16)
		for x: float in [0.51, 0.57]:
			a.tube(Vector3(x, 0.1, -0.24), Vector3(x, 1.55, -0.24), 0.012, "pipe")
	else:
		a.tube(Vector3(0.29, 0.24, 0), Vector3(0.29, 0.57, 0), 0.12, "gas")
		a.ball(Vector3(0.29, 0.57, 0), Vector3(0.24, 0.12, 0.24), "gas")
		a.ring(Vector3(0.29, 0.245, 0), 0.113, 0.015, "gas")
		a.tube(Vector3(0.29, 0.6, 0), Vector3(0.29, 0.69, 0), 0.018, "metal")
		a.ring(Vector3(0.29, 0.7, 0), 0.045, 0.009, "dark")
		a.tube(Vector3(0.29, 0.65, 0), Vector3(0.49, 0.76, -0.18), 0.009, "dark")
	_mug(a, Vector3(0.07, 1.21, -0.18), "enamel", 0.7)
	a.box(Vector3(0.12, 1.15, -0.21), Vector3(0.38, 0.025, 0.13), "wood")
	a.solid(Vector3(0, 0.44, 0), Vector3(1.18, 0.88, 0.54))

static func _desk(a: Parts) -> void:
	var wood: String = "wood" if a.variant == 1 else "paint"
	for i in 3:
		a.box(Vector3(0, 0.755, -0.177 + i * 0.176), Vector3(1.12, 0.04, 0.169), wood)
	for x: float in [-0.46, 0.46]:
		if a.variant == 1 or a.item.kind == "dining_table":
			a.box(Vector3(x, 0.38, -0.19), Vector3(0.045, 0.72, 0.045), "wood")
			a.box(Vector3(x, 0.38, 0.19), Vector3(0.045, 0.72, 0.045), "wood")
		else:
			a.tube(Vector3(x, 0.74, 0.21), Vector3(x, 0.38, -0.23), 0.012)
			a.box(Vector3(x, 0.6, -0.24), Vector3(0.07, 0.3, 0.025), "metal")
			if a.variant == 2:
				a.tube(Vector3(x - 0.045, 0.755, -0.2), Vector3(x + 0.045, 0.755, -0.2), 0.02, "dark")
	var seats: Array = [-0.3, 0.3] if a.variant == 2 else [0.0]
	for x: float in seats:
		_stool(a, Vector3(x, 0, 0.08))
	_mug(a, Vector3(0.34, 0.79, -0.09), "enamel", 1.0)
	for i in int(a.item.density):
		var x: float = -0.32 + float(i) * 0.045
		a.box(Vector3(x, 0.784 + i * 0.006, 0.01), Vector3(0.21, 0.005, 0.145), "paper")
		a.tube(Vector3(x - 0.09, 0.788 + i * 0.006, -0.055), Vector3(x, 0.788 + i * 0.006, 0.015), 0.0015, "ink")
		a.box(Vector3(x + 0.062, 0.789 + i * 0.006, -0.025), Vector3(0.022, 0.001, 0.03), "cloth")
	if a.variant == 1:
		_parcel(a, Vector3(-0.31, 0.14, -0.05), Vector3(0.28, 0.25, 0.3))
	a.solid(Vector3(0, 0.74, 0), Vector3(1.12, 0.08, 0.53))

static func _stool(a: Parts, p: Vector3) -> void:
	a.tube(p + Vector3(0, 0.405, 0), p + Vector3(0, 0.445, 0), 0.14, "wood")
	a.ring(p + Vector3(0, 0.406, 0), 0.132, 0.008, "dark")
	for i in 3:
		var angle: float = float(i) * TAU / 3.0
		var offset := Vector3(cos(angle), 0, sin(angle))
		a.tube(p + offset * 0.12 + Vector3(0, 0.035, 0), p + offset * 0.09 + Vector3(0, 0.4, 0), 0.012)
	a.ring(p + Vector3(0, 0.16, 0), 0.108, 0.009, "metal")
	a.solid(p + Vector3(0, 0.22, 0), Vector3(0.28, 0.44, 0.28))

static func _locker(a: Parts) -> void:
	for x: float in [-0.26, 0.26]:
		a.box(Vector3(x, 0.98, 0), Vector3(0.024, 1.8, 0.47), "paint")
	for y: float in [0.09, 0.73, 1.85]:
		a.box(Vector3(0, y, 0), Vector3(0.53, 0.025, 0.47), "metal")
	a.box(Vector3(0, 0.98, -0.23), Vector3(0.5, 1.77, 0.023), "paint")
	# Half-height closed door and open hanging uniform compartment.
	a.box(Vector3(0, 0.4, 0.235), Vector3(0.49, 0.57, 0.022), "paint")
	for i in 5:
		a.box(Vector3(0, 0.24 + i * 0.043, 0.251), Vector3(0.3, 0.012, 0.008), "dark")
	a.tube(Vector3(0.18, 0.45, 0.248), Vector3(0.18, 0.58, 0.248), 0.009)
	a.tube(Vector3(-0.25, 1.67, 0), Vector3(0.25, 1.67, 0), 0.014)
	_uniform(a, Vector3(0, 1.47, 0), 0.9)
	for x: float in [-0.22, 0.22]:
		for z: float in [-0.2, 0.2]:
			a.tube(Vector3(x, 0.025, z), Vector3(x, 0.13, z), 0.018, "dark")
	a.solid(Vector3(0, 0.94, 0), Vector3(0.54, 1.88, 0.49))

static func _armchair(a: Parts) -> void:
	var size := Vector3(a.item.size[0], a.item.size[1], a.item.size[2])
	a.model("armchair", Vector3.ZERO, size)
	var fit := minf(size.x / 0.820344, minf(size.y / 1.022852, size.z / 0.986562))
	a.solid(Vector3(0, 0.5, 0) * fit, Vector3(0.80, 1.0, 0.96) * fit)

static func _household_shelf(a: Parts) -> void:
	for y: float in [0.08, 0.49]:
		a.box(Vector3(0, y, 0), Vector3(1.12, 0.035, 0.28), "wood")
		for x: float in [-0.48, 0.48]:
			a.tube(Vector3(x, y - 0.06, -0.12), Vector3(x, y, 0.12), 0.012)

static func _sideboard(a: Parts) -> void:
	var width: float = a.item.size[0]
	var half := width * 0.5 - 0.035
	for x: float in [-half, half]:
		a.box(Vector3(x, 0.57, 0), Vector3(0.05, 0.98, 0.56), "wood")
		for z: float in [-0.23, 0.23]:
			a.box(Vector3(x, 0.08, z), Vector3(0.055, 0.16, 0.055), "dark")
	for y: float in [0.17, 0.57, 1.05]:
		a.box(Vector3(0, y, 0), Vector3(width, 0.045, 0.60), "wood")
	a.box(Vector3(0, 0.61, -0.27), Vector3(width - 0.06, 0.86, 0.025), "paint")
	if a.variant == 0:
		for x: float in [-width * 0.25, width * 0.25]:
			a.box(Vector3(x, 0.61, 0.275), Vector3(width * 0.5 - 0.05, 0.82, 0.026), "paint")
			a.tube(Vector3(x + 0.13, 0.61, 0.3), Vector3(x + 0.13, 0.75, 0.3), 0.009)
	else:
		for i in 3:
			_parcel(a, Vector3(-width * 0.32 + i * width * 0.31, 0.34, 0), Vector3(width * 0.23, 0.27, 0.42))
		for i in 4:
			a.box(Vector3(-width * 0.22, 0.62 + i * 0.065, 0), Vector3(width * 0.39, 0.058, 0.45), "cloth" if i % 2 else "canvas")
		_bowl(a, Vector3(width * 0.24, 0.6, 0), 0.16)
	for i in 3:
		a.cylinder(Vector3(-width * 0.30 + i * 0.14, 1.18, -0.05), 0.057, 0.057, 0.20, 12, "enamel")
		a.ring(Vector3(-width * 0.30 + i * 0.14, 1.28, -0.05), 0.054, 0.006, "metal")
	_mug(a, Vector3(width * 0.25, 1.08, 0.04), "enamel", 1.2)
	a.box(Vector3(0.05, 1.11, 0.02), Vector3(0.24, 0.06, 0.3), "paper")
	a.box(Vector3(0.05, 1.145, 0.02), Vector3(0.25, 0.008, 0.31), "cloth")
	a.solid(Vector3(0, 0.53, 0), Vector3(width, 1.06, 0.6))

static func _radiator(a: Parts) -> void:
	for i in 8:
		var x: float = -0.27 + i * 0.077
		a.box(Vector3(x, 0.38, 0), Vector3(0.038, 0.53, 0.19), "enamel")
		a.tube(Vector3(x, 0.16, -0.095), Vector3(x, 0.6, -0.095), 0.022, "enamel")
		a.tube(Vector3(x, 0.16, 0.095), Vector3(x, 0.6, 0.095), 0.022, "enamel")
	for y: float in [0.17, 0.57]:
		a.tube(Vector3(-0.31, y, 0), Vector3(0.31, y, 0), 0.025, "pipe")
	for x: float in [-0.23, 0.23]:
		a.box(Vector3(x, 0.065, 0), Vector3(0.05, 0.05, 0.25), "dark")
	a.tube(Vector3(0.3, 0.6, 0), Vector3(0.3, 0.65, 0), 0.025, "dark")
	a.solid(Vector3(0, 0.35, 0), Vector3(0.66, 0.66, 0.26))

static func _radio(a: Parts) -> void:
	a.box(Vector3(0, 0.045, 0), Vector3(0.74, 0.035, 0.28), "wood")
	for x: float in [-0.27, 0.27]:
		a.tube(Vector3(x, 0.03, 0.1), Vector3(x, 0.018, -0.11), 0.013)
	a.box(Vector3(-0.04, 0.18, 0), Vector3(0.42, 0.23, 0.2), "wood")
	a.box(Vector3(-0.11, 0.18, 0.106), Vector3(0.22, 0.17, 0.012), "canvas")
	for i in 6:
		a.box(Vector3(-0.2 + i * 0.035, 0.18, 0.116), Vector3(0.007, 0.17, 0.008), "dark")
	a.box(Vector3(0.09, 0.22, 0.108), Vector3(0.11, 0.04, 0.012), "paper")
	for x: float in [0.05, 0.13]:
		a.tube(Vector3(x, 0.135, 0.1), Vector3(x, 0.135, 0.135), 0.019, "dark")
	a.tube(Vector3(-0.2, 0.29, -0.04), Vector3(-0.09, 0.46, -0.04), 0.004, "metal")
	_mug(a, Vector3(0.29, 0.07, 0), "enamel", 0.8)

static func _parcels(a: Parts) -> void:
	_parcel(a, Vector3(-0.1, 0.16, -0.035), Vector3(0.44, 0.3, 0.43))
	_parcel(a, Vector3(-0.1, 0.4, -0.035), Vector3(0.36, 0.17, 0.35))
	if int(a.item.density) > 2:
		a.box(Vector3(0.24, 0.15, 0.02), Vector3(0.1, 0.29, 0.26), "cloth")
		a.box(Vector3(0.24, 0.298, 0.02), Vector3(0.095, 0.008, 0.24), "paper")
	a.solid(Vector3(-0.08, 0.25, 0), Vector3(0.48, 0.5, 0.46))

static func _parcel(a: Parts, p: Vector3, size: Vector3) -> void:
	a.box(p, size, "paper")
	for x: float in [-0.22, 0.22]:
		a.box(p + Vector3(x * size.x, size.y * 0.5 + 0.002, 0), Vector3(0.012, 0.003, size.z), "seam")
		a.box(p + Vector3(x * size.x, 0, size.z * 0.5 + 0.002), Vector3(0.012, size.y, 0.003), "seam")
	a.box(p + Vector3(0, size.y * 0.5 + 0.004, 0), Vector3(size.x * 0.38, 0.003, size.z * 0.38), "canvas")
	a.box(p + Vector3(0, size.y * 0.5 + 0.006, 0), Vector3(size.x * 0.24, 0.001, 0.012), "ink")

static func _light(a: Parts) -> void:
	a.tube(Vector3(0, 0.48, 0), Vector3(0, 0.59, 0), 0.025, "pipe")
	a.tube(Vector3(0, 0.57, 0), Vector3(0, 0.59, 0), 0.12, "dark")
	a.tube(Vector3(0, 0.4, 0), Vector3(0, 0.46, 0), 0.065, "dark")
	a.ball(Vector3(0, 0.27, 0), Vector3(0.12, 0.23, 0.12), "bulb")
	for y: float in [0.12, 0.26, 0.41]:
		a.ring(Vector3(0, y, 0), 0.115, 0.009, "rust")
	for i in 8:
		var angle: float = float(i) * TAU / 8.0
		var p := Vector3(cos(angle) * 0.115, 0, sin(angle) * 0.115)
		a.tube(p + Vector3(0, 0.12, 0), p + Vector3(0, 0.41, 0), 0.007, "rust")
	a.pending_light = true

static func _lining(a: Parts) -> void:
	var size: Array = a.item.size
	var width: float = float(size[0])
	var height: float = float(size[1])
	for i in 6:
		var x: float = -width * 0.5 + (i + 0.5) * width / 6.0
		a.box(Vector3(x, height * 0.5, -0.009), Vector3(width / 6.0 - 0.008, height, 0.028), "concrete")
		if a.variant == 1:
			a.box(Vector3(x, 0.66, 0.01), Vector3(width / 6.0 - 0.012, 1.3, 0.012), "mint")
			for j in 3:
				a.box(Vector3(x - width / 24.0 + j * width / 48.0, 1.23 + sin(float(i * 7 + j)) * 0.07, 0.019), Vector3(width / 65.0, 0.08, 0.006), "concrete")
		else:
			for y: float in [0.5, 1.7, 2.65]:
				for dx: float in [-0.22, 0.22]:
					a.tube(Vector3(x + dx * width / 6.0, y, 0.007), Vector3(x + dx * width / 6.0, y, 0.014), 0.012, "dark")
	for i in 5:
		a.box(Vector3(0, 0.38 + i * 0.51, 0.011), Vector3(width, 0.006, 0.006), "concrete")

static func _curtain(a: Parts) -> void:
	a.tube(Vector3(0.399, 2.07, -0.95), Vector3(0.399, 2.07, 0.8), 0.012)
	# Partial privacy curtain along the outside bunk edge; leave ladder exposed.
	var basis := Basis(Vector3.UP, PI * 0.5)
	_fabric(a, Vector3(0.398, 1.49, -0.29), 1.25, 1.08, true, "cloth", basis)
	for i in 8:
		a.ring(Vector3(0.399, 2.06, -0.88 + i * 0.17), 0.022, 0.005, "metal", Basis(Vector3.RIGHT, PI * 0.5))
	a.tube(Vector3(0.406, 0.95, -0.9), Vector3(0.406, 0.95, 0.33), 0.006, "seam")

static func _clothesline(a: Parts) -> void:
	a.tube(Vector3(-0.33, 0.59, -0.86), Vector3(0.33, 0.59, 0.86), 0.005, "seam")
	_uniform(a, Vector3(-0.1, 0.38, -0.27), 0.65)
	_fabric(a, Vector3(0.14, 0.31, 0.36), 0.32, 0.5, true, "canvas")
	for i in 4:
		a.box(Vector3(-0.22 + i * 0.11, 0.59, -0.56 + i * 0.3), Vector3(0.025, 0.055, 0.018), "wood")

static func _uniform(a: Parts, p: Vector3, scale: float) -> void:
	_fabric(a, p - Vector3(0, 0.16 * scale, 0), 0.3 * scale, 0.48 * scale, true, "uniform")
	for side: float in [-1.0, 1.0]:
		_fabric(a, p + Vector3(side * 0.19, -0.07, 0) * scale, 0.12 * scale, 0.29 * scale, true, "uniform")
		a.tube(p + Vector3(0, 0.11, 0) * scale, p + Vector3(side * 0.19, 0, 0) * scale, 0.006, "metal")
	a.box(p + Vector3(0.075, -0.08, 0.025) * scale, Vector3(0.075, 0.08, 0.008) * scale, "cloth")
	for i in 4:
		a.ball(p + Vector3(0, -0.03 - i * 0.07, 0.027) * scale, Vector3.ONE * 0.011, "enamel")

static func _fabric(a: Parts, center: Vector3, width: float, length: float, vertical: bool, key: String, basis: Basis = Basis.IDENTITY) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns: int = 12
	var rows: int = 8
	for row in rows:
		for column in columns:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				var u: float = float(column + corner.x) / columns
				var v: float = float(row + corner.y) / rows
				var ripple: float = sin(u * TAU * 5.0) * 0.012 + sin(v * TAU * 2.0 + u) * 0.004
				if key == "household_linen":
					ripple = absf(sin(u * TAU * 2.0 + v * 2.2)) * 0.045 + sin(v * TAU * 3.0) * 0.009
				var p: Vector3
				if vertical:
					p = Vector3((u - 0.5) * width, (0.5 - v) * length, ripple)
				else:
					var drape: float = -pow(maxf(absf(u - 0.5) - 0.39, 0.0) / 0.11, 2.0) * 0.115
					p = Vector3((u - 0.5) * width, ripple + drape, (v - 0.5) * length)
				st.set_color(Color.WHITE)
				st.set_uv(Vector2(u * width, v * length) * Mats.UV_PER_M)
				st.add_vertex(center + basis * p)
	st.generate_normals()
	a.record(key, ["fabric", st.commit_to_arrays()])

static func _mug(a: Parts, base: Vector3, key: String, scale: float) -> void:
	a.cylinder(base + Vector3(0, 0.045 * scale, 0), 0.042 * scale, 0.039 * scale, 0.09 * scale, 12, key)
	a.ring(base + Vector3(0, 0.09 * scale, 0), 0.039 * scale, 0.004 * scale, key)
	a.ring(base + Vector3(0.055, 0.052, 0) * scale, 0.025 * scale, 0.006 * scale, key, Basis(Vector3.RIGHT, PI * 0.5))
	a.tube(base + Vector3(0, 0.007, 0) * scale, base + Vector3(0, 0.009, 0) * scale, 0.034 * scale, "dark")

static func _bowl(a: Parts, p: Vector3, radius: float) -> void:
	a.cylinder(p + Vector3(0, 0.05, 0), radius, radius * 0.65, 0.1, 16, "enamel")
	a.ring(p + Vector3(0, 0.1, 0), radius - 0.004, 0.007, "enamel")
	a.tube(p + Vector3(0, 0.006, 0), p + Vector3(0, 0.009, 0), radius * 0.62, "dark")

# Room-owned palette; never populate WorldMaterials' global role cache.
static func _material(parent: Node3D, key: String, variant: int, textile: int) -> StandardMaterial3D:
	var palette: Dictionary = parent.get_meta("_residential_palette", {})
	var cache_key: String = "%s:%d:%d" % [key, variant, textile]
	if palette.has(cache_key):
		return palette[cache_key]
	var material := StandardMaterial3D.new()
	material.resource_name = key
	material.roughness = 0.85
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var role: String = ""
	var tint := Color.WHITE
	var tile: float = 0.55
	match key:
		"metal": role = "steel_structural"; tint = Color(0.65, 0.69, 0.69)
		"dark", "ink": role = "steel_dark"; tint = Color(0.25, 0.28, 0.29)
		"rust": role = "steel_rust"; tint = Color(0.61, 0.4, 0.27)
		"sink_waste": role = "wall_board"; tint = Color(0.24, 0.25, 0.23)
		"pipe": role = "pipe_gunmetal"; tint = Color(0.62, 0.6, 0.52)
		"enamel": role = "painted_dirty"; tint = Color(0.77, 0.79, 0.7)
		"paint": role = "painted_panel"; tint = Color(0.48, 0.53, 0.48)
		"gas": role = "painted_dirty"; tint = Color(0.67, 0.15, 0.09)
		"mint": role = "painted_dirty"; tint = Color(0.47, 0.7, 0.59); tile = 1.4
		"concrete": role = "wall_board"; tint = Color(0.7, 0.69, 0.64); tile = 1.8
		"reference_concrete": role = "wall_board"; tint = Color(0.67, 0.72, 0.76); tile = 1.8
		"household_linen": role = "household_linen"; tint = Color(0.42, 0.45, 0.32); tile = 0.27
		"cloth":
			tint = [Color(0.48, 0.44, 0.32), Color(0.48, 0.32, 0.22), Color(0.24, 0.38, 0.5)][variant]
			tint = tint.lightened(float(textile) * 0.035)
			tile = 0.38
		"uniform": tint = Color(0.3, 0.4, 0.42); tile = 0.32
		"canvas", "seam": tint = Color(0.74, 0.69, 0.55); tile = 0.3
		"wood": tint = Color(0.5, 0.32, 0.18); tile = 0.55
		"paper": tint = Color(0.76, 0.67, 0.48); tile = 0.24
		"bulb": tint = Color(1.0, 0.79, 0.49); tile = 0.2
	material.albedo_color = tint
	if key == "reference_concrete":
		material.vertex_color_use_as_albedo = false
	material.uv1_scale = Vector3.ONE / (tile * Mats.UV_PER_M)
	if not role.is_empty():
		var base_path: String = Mats.ROOT + role + "/"
		material.albedo_texture = load(base_path + "albedo.jpg") as Texture2D
		if ResourceLoader.exists(base_path + "normal.jpg"):
			material.normal_enabled = true
			material.normal_texture = load(base_path + "normal.jpg") as Texture2D
			material.normal_scale = 0.75
		if ResourceLoader.exists(base_path + "rough.jpg"):
			material.roughness_texture = load(base_path + "rough.jpg") as Texture2D
			material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		material.metallic = 0.55 if key in ["metal", "dark", "rust", "pipe"] else 0.12
	else:
		material.albedo_texture = _weave(key, variant, textile)
	if key == "bulb":
		material.emission_enabled = true
		material.emission = tint
		material.emission_energy_multiplier = 1.2
	palette[cache_key] = material
	parent.set_meta("_residential_palette", palette)
	return material

static func _weave(key: String, variant: int, textile: int) -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var grain: float = float(posmod(x * 47 + y * 71 + x * y * 13, 31)) / 31.0
			var value: float = 0.75 + grain * 0.15
			var color: Color
			if key == "wood":
				value = 0.61 + sin(float(x) * 0.65 + sin(float(y) * 0.12) * 1.4) * 0.12 + grain * 0.16
				if posmod(x * 7 + y / 8, 47) == 0:
					value += 0.15
			elif key in ["cloth", "canvas", "uniform", "seam"]:
				value *= 0.67 if (x % 4 == 0 or y % 4 == 0) else 1.0
				value += 0.12 if (x + y) % 2 == 0 else 0.0
				if key == "cloth":
					if variant == 1:
						value *= 0.66 if (x / 16 + y / 16 + textile) % 2 == 0 else 1.0
					elif posmod(y + textile * 3, 32) < 3:
						value *= 0.55
			color = Color(value, value * 0.98, value * 0.94)
			if key == "cloth" and variant == 1 and (x / 16 + y / 16) % 3 == 0:
				color = Color(value * 0.63, value * 0.82, value)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
