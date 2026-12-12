extends PanelContainer
## Пластина меню. framed = плотная вуаль цвета стекла с рамкой 1 px и уголком-акцентом
## (диалоги, страницы настроек); иначе — «стекло» HUD на том же шейдере GlassPlate.

const Style = preload("res://addons/megapost_menu/MenuStyle.gd")

@export var accent := Color("#b0cee2")
@export var framed := true


func _ready() -> void:
	if framed:
		add_theme_stylebox_override("panel", Style.frame_box())
	else:
		var glass := ShaderMaterial.new()
		glass.shader = Style.GLASS
		glass.set_shader_parameter("edge_tint", accent)
		material = glass
		var spacing := StyleBoxEmpty.new()
		spacing.content_margin_left = 10.0
		spacing.content_margin_right = 10.0
		spacing.content_margin_top = 7.0
		spacing.content_margin_bottom = 7.0
		add_theme_stylebox_override("panel", spacing)
	resized.connect(_sync_size)
	_sync_size()


func _sync_size() -> void:
	if material is ShaderMaterial:
		material.set_shader_parameter("plate_size", size)
	queue_redraw()


func _draw() -> void:
	if not framed:
		# Стеклянная вуаль рисуется шейдером по этому прямоугольнику.
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
		return
	# Уголок-акцент как у панелей HUD: слева 26 px, сверху 48 px.
	draw_line(Vector2(0.5, 0.5), Vector2(0.5, 26.0), Color(accent, 0.70))
	draw_line(Vector2(0.5, 0.5), Vector2(48.0, 0.5), Color(accent, 0.70))
