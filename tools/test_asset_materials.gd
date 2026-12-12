extends SceneTree

const MODELS := [
	"indoors/ceiling_rib_arch", "indoors/tunnel_arch_portal", "indoors/acoustic_scanner_arch",
	"indoors/acoustic_foam_wall", "indoors/anomaly_cage_table", "indoors/archive_shelf_rack",
	"indoors/courier_bunk_bench", "indoors/ghost_drop_chute", "indoors/incident_filing_wall",
	"indoors/quarantine_locker", "props/conveyor_belt", "props/pneumatic_pipe",
	"props/hanging_cables", "parcels/letter_envelope", "parcels/parcel_box",
]

func _initialize() -> void:
	var errors: Array[String] = []
	for model in MODELS:
		var path: String = "res://assets/models/" + model + ".glb"
		var scene: PackedScene = load(path)
		var node := scene.instantiate()
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		if meshes.size() != 1:
			errors.append(model + ": batching requires one mesh instance")
		for instance: MeshInstance3D in meshes:
			for s in instance.mesh.get_surface_count():
				var material := instance.get_active_material(s) as BaseMaterial3D
				if material == null or material.albedo_texture == null or material.normal_texture == null:
					errors.append("%s surface %d lacks PBR textures" % [model, s])
				var arrays := instance.mesh.surface_get_arrays(s)
				if arrays[Mesh.ARRAY_TEX_UV] == null or arrays[Mesh.ARRAY_TANGENT] == null:
					errors.append(model + ": missing UVs or tangent basis")
		node.free()
	print("ASSET MATERIALS PASS: 15 models" if errors.is_empty() else "ASSET MATERIALS FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
