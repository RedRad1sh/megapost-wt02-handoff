class_name GraphicsProfile
extends RefCounted
## Профиль задаёт базу; отдельные параметры могут её переопределить.
const PROFILES := ["low", "balanced", "high"]
const PROFILE_LABELS := ["Низкий", "Сбалансированный", "Высокий"]
const CUSTOM_VALUES := {
	"graphics/render_scale": [0, 50, 67, 75, 85, 100], # 0: по профилю
	"graphics/msaa": [-1, 0, 1, 2], # Viewport.MSAA: выкл., 2×, 4×
	"graphics/shadows": [-1, 0, 1, 2, 3],
	"graphics/draw_distance": [-1, 0, 1, 2],
	"graphics/glow": [-1, 0, 1],
}
const SHADOW_DISTANCE := [0.0, 80.0, 112.0, 144.0]
# The two city cascades share one atlas. Keep the near silhouette crisp
# in every enabled mode; the quality tiers budget how far shadows extend.
const SHADOW_ATLAS := [1024, 4096, 4096, 4096]

static func resolve(mode: String, values: Dictionary = {}) -> Dictionary:
	var high := mode == "high"
	var low := mode != "balanced" and not high
	var scale := int(values.get("graphics/render_scale", 0))
	var msaa := int(values.get("graphics/msaa", -1))
	var shadows := int(values.get("graphics/shadows", -1))
	var glow := int(values.get("graphics/glow", -1))
	var distance := int(values.get("graphics/draw_distance", -1))
	return {
		"scale": float(scale if scale > 0 else (100 if high else (75 if low else 85))) * 0.01,
		"msaa": msaa if msaa >= 0 else (Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X),
		"shadows": shadows if shadows >= 0 else (3 if high else (1 if low else 2)),
		"draw_distance": distance,
		"glow": high if glow < 0 else glow == 1,
		"color_grade": bool(values.get("graphics/color_grade", true)),
		"low_geometry": not high,
		"local_atlas": 2048 if high else (512 if low else 1024),
	}


static func apply(mode: String, tree: SceneTree, values: Dictionary = {}) -> void:
	var options := resolve(mode, values)
	var viewport := tree.root
	Engine.max_fps = 0 if mode == "high" else 60
	viewport.scaling_3d_scale = options.scale
	viewport.msaa_3d = int(options.msaa) as Viewport.MSAA
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[options.shadows], true)
	viewport.positional_shadow_atlas_size = options.local_atlas
	for node in tree.get_nodes_in_group("world_streamer"):
		if node.has_method("apply_graphics_options"):
			node.apply_graphics_options(options)
		elif node.has_method("set_graphics_low"):
			node.set_graphics_low(options.low_geometry)

static func label(mode: String) -> String:
	return PROFILE_LABELS[maxi(PROFILES.find(mode), 0)].to_upper()
