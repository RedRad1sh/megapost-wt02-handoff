extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var builder = load("res://world/gen/CellBuilder.gd")
	builder.build_cell(host, Vector3i.ZERO, false)
	var plan = load("res://world/gen/ResidentialLayout.gd").plan(Vector3i(1, 0, 1), 1)
	for section in plan.sections:
		builder.build_cell(host, section.cell, false, plan)
	var receiving = load("res://world/interactables/ReceivingCell.gd").new()
	host.add_child(receiving)
	check(host.find_children("*", "Label3D", true, false).is_empty(), "active world still uses floating Label3D signage")
	var count := 0
	for node: MeshInstance3D in host.find_children("*", "MeshInstance3D", true, false):
		if not node.mesh is TextMesh:
			continue
		count += 1
		var text: String = node.mesh.text
		check(not text.contains("[E]") and not text.contains("ЛКМ"), "keyboard instructions printed on architecture")
		for character in text:
			check(character.unicode_at(0) < 128, "world sign contains non-English text: " + text)
		check(node.material_override.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "sign ignores world lighting")
		check(node.material_override.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED, "sign faces camera")
		check(node.has_node("Backing"), "letters have no physical backing")
	check(count >= 12, "world signage removed rather than replaced")
	host.free()
	print("WORLD SIGNAGE PASS" if errors.is_empty() else "WORLD SIGNAGE FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)
