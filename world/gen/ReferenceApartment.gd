extends RefCounted

const ROOT := "res://assets/models/apartment_kit/"
const UTILITY := "res://assets/models/apartment_kitchen/"
const CLUTTER := "res://assets/models/apartment_clutter/"
const SALVAGE := "res://assets/models/postal_salvage/"
const PACKS := "res://assets/models/postal_salvage_packs/"
const Clutter := preload("res://world/gen/ResidentialClutter.gd")
const LEFT_FACE := -3.825
const BACK_FACE := -3.87

static func plan(room: Dictionary) -> Array[Dictionary]:
	var seed: int = room.seed
	var items: Array[Dictionary] = []
	if room.interior_set == "reference_gallery":
		_gallery(items, seed)
		return items
	var variant := posmod(int(room.get("layout_variant", seed)), 3)
	var bed_origin := Vector2(0.04, 1.55 if variant == 2 else 0.04)
	var bed_size := Vector2(2.002, 0.905) if variant == 1 else Vector2(0.905, 2.002)
	var bed_yaw := PI * 0.5 if variant == 1 else 0.0
	var bed := _place(items, "old_bed_frame", bed_origin, bed_size, bed_yaw, seed, true)
	bed["finish"] = [0.62, 0.64, 0.56]
	var bed_center := bed_origin + bed_size * 0.5
	items.append({"kind": "reference_mattress_base", "name": "MattressBase", "position": _array(_point(bed_center, 0.494)), "yaw": bed_yaw + PI * 0.5, "seed": seed, "variant": variant, "textile": 0})
	_model(items, "res://assets/models/residential_cc0/mattress.glb", _point(bed_center, 0.497), bed_yaw + PI * 0.5, seed)
	var pillow_offset := Vector3(-0.62, 0, 0) if variant == 1 else Vector3(0, 0, -0.62)
	_model(items, "res://assets/models/residential_cc0/pillow.glb", _point(bed_center, 0.706) + pillow_offset, bed_yaw, seed)
	var blanket_center := bed_center + (Vector2(0.15, 0) if variant == 1 else Vector2(0, 0.15))
	items.append({"kind": "reference_blanket", "name": "BedCover", "position": _array(_point(blanket_center, 0.706)), "yaw": bed_yaw, "seed": seed, "variant": variant, "textile": 0})
	var cabinet_origin := Vector2(2.15, 0.04)
	var cabinet_size := Vector2(1.195, 0.617)
	var cabinet_yaw := 0.0
	if variant == 0:
		var nightstand := _place(items, "painted_wooden_nightstand", Vector2(0.985, 0.04), Vector2(0.505, 0.509), 0, seed, true)
		nightstand["finish"] = [0.43, 0.44, 0.41]
		nightstand["surface"] = true
	elif variant == 1:
		_place(items, "painted_wooden_nightstand", Vector2(0.04, 0.995), Vector2(0.509, 0.505), PI * 0.5, seed, true)["finish"] = [0.43, 0.44, 0.41]
		cabinet_origin = Vector2(0.04, 1.56)
		cabinet_size = Vector2(0.617, 1.195)
		cabinet_yaw = PI * 0.5
	else:
		cabinet_origin = Vector2(2.60, 0.04)
	var cabinet := _place(items, "painted_wooden_cabinet", cabinet_origin, cabinet_size, cabinet_yaw, seed, true)
	cabinet["finish"] = [0.43, 0.43, 0.40]
	cabinet["surface"] = true
	var note_position := Vector2(2.36, 0.36)
	var radio_position := Vector2(3.02, 0.36)
	var support := "painted_wooden_cabinet"
	if variant == 1:
		note_position = Vector2(0.35, 2.44)
		radio_position = Vector2(0.35, 1.91)
		_place(items, "wooden_bookshelf_worn", Vector2(2.15, 0.04), Vector2(1.374, 0.581), 0, seed, true)
	elif variant == 2:
		var table := _place(items, "painted_wooden_table", Vector2(0.04, 0.04), Vector2(2.406, 1.137), 0, seed, true)
		table["surface"] = true
		support = "painted_wooden_table"
		note_position = Vector2(1.91, 0.91)
		radio_position = Vector2(0.40, 0.32)
		_model(items, "metal_toolbox", _point(Vector2(1.09, 0.35)), 0, seed)["on_surface"] = support
	_model(items, "vintage_radio_transceiver", _point(radio_position), cabinet_yaw, seed)["on_surface"] = support
	var cassette_position := Vector2(1.53, 0.35) if variant == 2 else Vector2(0.35, 2.685) if variant == 1 else Vector2(2.63, 0.30)
	_model(items, CLUTTER + "cassette_player.glb", _point(cassette_position), cabinet_yaw, seed)["on_surface"] = support
	if variant != 2:
		var desk_left := 0.60 if variant == 0 else 1.10
		var desk := _place(items, SALVAGE + "metal_desk.glb", Vector2(desk_left, 3.01), Vector2(1.10, 0.60), 0, seed, true)
		desk["surface"] = true
		_place(items, "metal_stool_02", Vector2(desk_left + 0.50, 2.29), Vector2(0.4481, 0.4731), 0, seed, true)
		support = "metal_desk"
		note_position = Vector2(desk_left + 0.37, 3.18)
		_model(items, SALVAGE + ("metal_cup_enamel.glb" if variant == 0 else "metal_cup_dark.glb"), _point(Vector2(desk_left + 0.88, 3.32)), 0, seed)["on_surface"] = support
	else:
		_model(items, SALVAGE + "metal_cup_enamel.glb", _point(Vector2(2.20, 0.33)), 0, seed)["on_surface"] = support
	var note := _model(items, "binder_notebook", _point(note_position), 0, seed)
	note["on_surface"] = support
	note["readable"] = true
	if variant == 0:
		Clutter.row(items, seed, Transform3D(Basis.IDENTITY, _point(Vector2(1.2375, 0.2945))), 0.43, 0.43, 0.33, "nightstand", 0, "painted_wooden_nightstand")
	elif variant == 2:
		Clutter.row(items, seed, Transform3D(Basis.IDENTITY, _point(Vector2(1.05, 0.62))), 1.15, 0.30, 0.30, "workbench", 0, "painted_wooden_table")
	var sink := _model(items, SALVAGE + "metal_sink.glb", _point(Vector2(5.40, 0.227), 0.42), 0, seed, true)
	sink["mount"] = "back_wall"
	items.append({"kind": "reference_sink_drain", "name": "SinkWasteConnection", "position": _array(_point(Vector2(5.40, 0.193), 0)), "yaw": 0.0, "seed": seed, "variant": variant, "textile": 0, "outlet_height": 0.425})
	var stove := _place(items, UTILITY + "electric_stove.glb", Vector2(5.93, 0.04), Vector2(0.503, 0.648), 0, seed, true)
	stove["finish"] = [0.40, 0.41, 0.38]
	stove["finish_material"] = "electric_stove"
	stove["surface"] = true
	_model(items, UTILITY + "pot_enamel_01.glb", _point(Vector2(6.0565, 0.4902), 0.8577665), 0, seed)
	var lamp := _model(items, "industrial_caged_sconce", _point(Vector2(4.0, 0.103), 2.15), 0, seed)
	lamp["light"] = true
	lamp["light_energy"] = 2.0
	items.append({"kind": "window_fill", "name": "WindowLight", "position": [-2.7, 1.8, -0.24], "yaw": 0.0, "seed": seed, "variant": variant, "textile": 0})
	items.append({"kind": "reference_concrete", "name": "InteriorConcrete", "position": [0, 0, 0], "yaw": 0.0, "seed": seed, "variant": variant, "textile": 0, "left": room.left, "right": room.right, "height": room.height, "missing_assets": ["kitchen_worktop", "entrance_tray"] + (["wall_bookshelf"] if variant != 2 else [])})
	if variant == 1:
		var boards := [0.108, 0.392, 0.672, 0.960, 1.277, 1.663]
		var ceilings := [0.348, 0.627549, 0.9158, 1.232526, 1.6187, 2.019]
		for level in boards.size():
			Clutter.row(items, seed, Transform3D(Basis.IDENTITY, _point(Vector2(2.837, 0.34), boards[level])), 1.22, 0.49, ceilings[level] - boards[level], "bookshelf", level)
	return items

static func _gallery(items: Array[Dictionary], seed: int) -> void:
	_model(items, "utility_box_02", Vector3(1.5, 1.10, 0.496), 0, seed)
	_model(items, "exterior_aircon_unit", Vector3(-2.7, 2.12, 0.467), 0, seed)
	_model(items, "tool_cart", Vector3(3.0, 0, 4.53), PI, seed, true)
	var lamp := _model(items, "industrial_caged_sconce", Vector3(0.72, 2.18, 0.383), 0, seed)
	lamp["light"] = true

static func _point(p: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(LEFT_FACE + p.x, height, BACK_FACE + p.y)

static func _place(items: Array[Dictionary], asset: String, corner: Vector2, footprint: Vector2, yaw: float, seed: int, solid: bool) -> Dictionary:
	return _model(items, asset, _point(corner + footprint * 0.5), yaw, seed, solid)

static func _array(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

static func _model(items: Array[Dictionary], asset: String, position: Vector3, yaw: float, seed: int, solid: bool = false) -> Dictionary:
	var item := {"kind": "reference_model", "asset": asset if asset.begins_with("res://") else ROOT + asset + ".glb", "name": asset.get_file().get_basename(), "position": _array(position), "original_scale": true, "yaw": yaw, "seed": seed, "variant": 0, "textile": 0, "solid": solid}
	items.append(item)
	return item
