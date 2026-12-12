extends RefCounted


class Plate extends PanelContainer:
	const GLASS = preload("res://addons/megapost_hud/GlassPlate.gdshader")

	var accent := Color("#b0cee2")
	var use_glass := true

	func _ready() -> void:
		if use_glass:
			var glass := ShaderMaterial.new()
			glass.shader = GLASS
			glass.set_shader_parameter("edge_tint", accent)
			material = glass
		resized.connect(_sync_surface)
		_sync_surface()

	## Переключить «стекло» на лету (настройка графики в меню).
	func set_glass(on: bool) -> void:
		use_glass = on
		if on:
			var glass := ShaderMaterial.new()
			glass.shader = GLASS
			glass.set_shader_parameter("edge_tint", accent)
			material = glass
		else:
			material = null
		_sync_surface()

	func _sync_surface() -> void:
		if material is ShaderMaterial:
			material.set_shader_parameter("plate_size", size)
		queue_redraw()

	func _draw() -> void:
		if use_glass:
			draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.056, 0.074, 0.52))
		draw_line(Vector2(0.5, 0.5), Vector2(0.5, minf(size.y, 25.0)), Color(accent, 0.40))
		draw_line(Vector2(0.5, 0.5), Vector2(minf(size.x, 44.0), 0.5), Color(accent, 0.40))


class Meter extends Control:
	const TRACK := Color(0.43, 0.53, 0.60, 0.37)

	var value := 0.0:
		set(percent):
			value = percent
			queue_redraw()
	var tint := Color("#b5cfe3"):
		set(color):
			tint = color
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), TRACK)
		var fill := Vector2(size.x * clampf(value / 100.0, 0.0, 1.0), size.y)
		draw_rect(Rect2(Vector2.ZERO, fill), tint)


class Compass extends Control:
	const MARK := Color("#a5b4ba")
	const BEARING := Color("#e7eeef")
	const ACTIVE := Color("#b5cfe3")
	const FONT = preload("res://addons/megapost_hud/fonts/DejaVuSansMono-HUD.ttf")

	var heading := 0.0:
		set(degrees):
			heading = fposmod(degrees, 360.0)
			queue_redraw()

	func _draw() -> void:
		var center := size.x * 0.5
		var screen_step := size.x / 122.0
		var rail_y := 31.0
		draw_line(Vector2(0, rail_y), Vector2(size.x, rail_y), Color(MARK, 0.30))
		for index in range(floori((heading - 60.0) / 5.0), ceili((heading + 60.0) / 5.0) + 1):
			var degrees := index * 5.0
			var offset := degrees - heading
			if absf(offset) >= 60.0:
				continue
			var x := center + offset * screen_step
			var cardinal := posmod(index, 18) == 0
			var major := posmod(index, 3) == 0
			var opacity := clampf((60.0 - absf(offset)) / 22.0, 0.0, 0.80)
			var tick_height := 9.0 if cardinal else (6.0 if major else 3.0)
			draw_line(Vector2(x, rail_y - tick_height), Vector2(x, rail_y), Color(MARK, opacity))
			if cardinal and absf(offset) > 13.0:
				var name := ["С", "В", "Ю", "З"][posmod(index / 18, 4)] as String
				draw_string(FONT, Vector2(x - 4.5, 15.0), name,
						HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(BEARING, opacity))
		draw_colored_polygon(PackedVector2Array([
			Vector2(center, 30.0), Vector2(center - 4.0, 37.0), Vector2(center + 4.0, 37.0)
		]), ACTIVE)
		draw_string(FONT, Vector2(center - 16.0, 15.0), "%03d°" % (roundi(heading) % 360),
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, BEARING)
