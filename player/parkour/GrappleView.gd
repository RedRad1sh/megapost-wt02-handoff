extends Node3D
## Visuals use the courier's real skinned wrist and normal gameplay camera.
const Hook := preload("res://player/parkour/CourierGrapple.gd")
const Edge := preload("res://player/parkour/GrappleEdge.gd")

class EdgeMarker extends Control:
	var target := Vector2.ZERO
	func _draw() -> void:
		draw_arc(target, 14.0, 0.0, TAU, 36, Color(0.06, 0.10, 0.12, 0.82), 4.0, true)
		draw_arc(target, 14.0, 0.0, TAU, 36, Color(0.77, 0.90, 0.95, 0.94), 1.7, true)
		draw_arc(target, 8.4, 0.0, TAU, 28, Color(0.79, 0.91, 0.94, 0.96), 1.6, true)
		draw_circle(target, 1.75, Color(0.86, 0.95, 0.96), true, -1.0, true)

var _body: CharacterBody3D
var _camera: Camera3D
var _hook: Hook
var _wrist: BoneAttachment3D
var _guide: Node3D
var _marker: EdgeMarker
var _cable: MeshInstance3D
var _geometry := ImmediateMesh.new()
var _cable_material: StandardMaterial3D
var _tip: MeshInstance3D

func setup(body: CharacterBody3D, camera: Camera3D, hook: Hook, avatar: Node3D) -> void:
	_body = body
	_camera = camera
	_hook = hook
	# CourierAvatar sets the final camera pose at priority 1000.
	process_priority = 1010
	var canvas := CanvasLayer.new()
	canvas.name = "GrappleReticle"
	canvas.layer = 11
	add_child(canvas)
	_marker = EdgeMarker.new()
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.hide()
	canvas.add_child(_marker)
	var rig := avatar.get("_skeleton") as Skeleton3D if is_instance_valid(avatar) else null
	if is_instance_valid(rig) and rig.find_bone("hand_r") >= 0:
		_wrist = BoneAttachment3D.new()
		_wrist.name = "GrappleWrist"
		_wrist.bone_name = "hand_r"
		rig.add_child(_wrist)
		var casing := BoxMesh.new()
		casing.size = Vector3(0.080, 0.134, 0.068)
		var reel := _part(casing, Color("#444c53"), _wrist)
		reel.position = Vector3(0.0, -0.035, 0.045)
		var trim := BoxMesh.new()
		trim.size = Vector3(0.043, 0.086, 0.010)
		var band := _part(trim, Color("#ac794e"), reel)
		band.position.z = 0.036
		var fairlead := CylinderMesh.new()
		fairlead.top_radius = 0.017
		fairlead.bottom_radius = 0.024
		fairlead.height = 0.072
		fairlead.radial_segments = 10
		var collar := _part(fairlead, Color("#bc926d"), reel)
		collar.position = Vector3(0.0, 0.085, 0.028)
		_guide = Node3D.new()
		_guide.position.y = 0.036
		collar.add_child(_guide)
		_wrist.hide()
	_cable_material = StandardMaterial3D.new()
	_cable_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cable_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cable_material.albedo_color = Color("#a0b1b7")
	_cable = _part(_geometry, Color.WHITE, self)
	_cable.material_override = _cable_material
	_cable.top_level = true
	_cable.global_transform = Transform3D.IDENTITY
	_cable.hide()
	var end_piece := CylinderMesh.new()
	end_piece.top_radius = 0.032
	end_piece.bottom_radius = 0.060
	end_piece.radial_segments = 6
	end_piece.height = 0.19
	_tip = _part(end_piece, Color("#bf9772"), self)
	_tip.hide()

func _part(mesh: Mesh, color: Color, parent: Node3D) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.68
	part.material_override = material
	parent.add_child(part)
	return part

func _process(_dt: float) -> void:
	if not is_instance_valid(_body) or _hook == null:
		return
	var allowed := _body.is_physics_processing() and _camera.is_current() \
		and not bool(_body.get("spectator_mode")) and not GameManager.is_modal_open()
	_update_marker(allowed)
	var reach := _hook.line_reach()
	var has_line := allowed and not _hook.edge.is_empty() and reach > 0.001
	if is_instance_valid(_wrist):
		_wrist.visible = allowed and (_hook.active() or has_line)
	_cable.visible = has_line
	_tip.visible = has_line
	if not has_line:
		return
	var lens := _camera.get_camera_transform()
	var from := _guide.global_position if is_instance_valid(_guide) else lens * Vector3(0.26, -0.26, -0.63)
	var latch := Edge.latch_point(_hook.edge)
	var end := from.lerp(latch, reach)
	var line := end - from
	if line.length_squared() < 0.0025:
		_cable.hide()
		_tip.hide()
		return
	var sag := 0.0
	if _hook.phase == Hook.Phase.CAST or _hook.phase == Hook.Phase.RETRACT:
		sag = minf(0.50, line.length() * 0.045) * sin(reach * PI)
	elif _hook.phase == Hook.Phase.REEL:
		sag = minf(0.6, sqrt(0.375 * _hook.slack * line.length()))
	_tip.global_position = end
	_tip.global_basis = Basis(Quaternion(Vector3.UP, line.normalized()))
	_draw_cable(from, end, lens.origin, sag)

func _update_marker(allowed: bool) -> void:
	_marker.hide()
	if not allowed or _hook.preview.is_empty():
		return
	var point: Vector3 = _hook.preview.lip + Vector3.UP * 0.036
	var lens := _camera.get_camera_transform()
	if not Edge.still_aimed(_body, lens, _hook.preview) or _camera.is_position_behind(point):
		return
	_marker.target = _camera.unproject_position(point)
	_marker.show()
	_marker.queue_redraw()

func _draw_cable(from: Vector3, to: Vector3, eye: Vector3, sag: float) -> void:
	_geometry.clear_surfaces()
	_geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _cable_material)
	var axis := from.direction_to(to)
	for i in range(13):
		var u := float(i) / 12.0
		var point := from.lerp(to, u) - Vector3.UP * (4.0 * u * (1.0 - u) * sag)
		var side := axis.cross(point - eye).normalized()
		if side.is_zero_approx():
			side = _camera.global_basis.x
		var width := clampf(eye.distance_to(point) * 0.00135, 0.0035, 0.039)
		_geometry.surface_add_vertex(point - side * width)
		_geometry.surface_add_vertex(point + side * width)
	_geometry.surface_end()
