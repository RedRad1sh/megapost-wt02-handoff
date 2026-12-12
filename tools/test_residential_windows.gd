extends SceneTree

const Cluster = preload("res://world/gen/ResidentialCluster.gd")
const Batch = preload("res://core/WorldBatch.gd")
const Mats = preload("res://world/WorldMaterials.gd")

func _initialize() -> void:
	var cluster := Cluster.new()
	var batch := Batch.new()
	cluster._batch = batch
	cluster._origin = Vector3.ZERO
	cluster._steel = Mats.dark_steel()
	cluster._concrete = Mats.concrete()
	cluster._warm = Mats.window_glass_warm()
	cluster._window(Vector3.ZERO, 1.3, 1.35)
	var errors: Array[String] = []
	for material in batch._boxes:
		for item in batch._boxes[material]:
			var bounds := AABB(item[0].origin - item[1] * 0.5, item[1])
			for x: float in [-0.39, 0.364]:
				if bounds.has_point(Vector3(x, 0, -0.07)):
					errors.append("opaque insert covers glazing at x=" + str(x))
	print("RESIDENTIAL WINDOWS PASS" if errors.is_empty() else "RESIDENTIAL WINDOWS FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
