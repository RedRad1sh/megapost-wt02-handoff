extends RefCounted
## Lighting and display response for the city. No material or screen-space changes.
const SIZE := 32
const NEAR_SHADOW_DISTANCE := 12.0
static var _lut: ImageTexture3D

## POV writes the near clip every frame. Keep the floor on this camera only,
## so the model preview and other scenes can still use their own close-ups.
const NEAR_FLOOR := &"city_near_floor"

static func apply_projection(camera: Camera3D) -> void:
	camera.set_meta(NEAR_FLOOR, 0.12)
	camera.near = near_for(camera, camera.near)
	camera.far = 6000.0

static func near_for(camera: Camera3D, requested: float) -> float:
	return maxf(requested, float(camera.get_meta(NEAR_FLOOR, requested)))

static func apply_lighting(environment: Environment, key: DirectionalLight3D, fill: DirectionalLight3D) -> void:
	# Не «солнце», а свет из прорехи в своде: холодный, почти отвесный, приглушённый.
	# Тёплый амбиент заменён на холодный серо-синий — в тон dark-зениту неба и туману материала.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#788791")
	environment.ambient_light_energy = 0.38
	if key:
		# Отвесный свет (−72° по X): тени ложатся вниз по фасадам, как в шахте.
		# Лёгкий азимут по Y, чтобы не смотрелось строго в зенит.
		key.rotation_degrees = Vector3(-72.0, 24.0, 0.0)
		key.light_energy = 1.09
		key.light_color = Color("#d9dbd9")
	if fill:
		fill.hide()

static func apply_courier_fill(lamp: SpotLight3D) -> void:
	if lamp:
		# This is a close aid for the hands and controls, not a searchlight on every wall.
		lamp.light_energy = 0.48
		lamp.spot_range = 11.0

static func apply_grade(environment: Environment, enabled: bool) -> void:
	environment.adjustment_enabled = enabled
	environment.adjustment_brightness = 1.0
	environment.adjustment_contrast = 1.0
	environment.adjustment_saturation = 1.0
	if enabled and DisplayServer.get_name() != "headless":
		if _lut == null: _lut = _make_lut()
		environment.adjustment_color_correction = _lut
	else:
		environment.adjustment_color_correction = null

static func apply_glow(environment: Environment, enabled: bool) -> void:
	# Compatibility uses a reduced-resolution glow chain.
	environment.glow_enabled = enabled
	environment.glow_intensity = 0.19
	environment.glow_strength = 0.7
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.27
	environment.glow_hdr_scale = 0.8

static func _make_lut() -> ImageTexture3D:
	var layers: Array[Image] = []
	for z in SIZE:
		var layer := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for y in SIZE:
			for x in SIZE:
				# The renderer samples directly in [0, 1]; align the curve to texel centers.
				var rgb := (Vector3(x, y, z) + Vector3.ONE * 0.5) / float(SIZE)
				var c := _grade(rgb)
				layer.set_pixel(x, y, Color(c.x, c.y, c.z))
		layers.append(layer)
	var lut := ImageTexture3D.new()
	if lut.create(Image.FORMAT_RGB8, SIZE, SIZE, SIZE, false, layers) != OK: return null
	return lut

static func _grade(rgb: Vector3) -> Vector3:
	var l := rgb.dot(Vector3(0.2126, 0.7152, 0.0722))
	var chroma := rgb[rgb.max_axis_index()] - rgb[rgb.min_axis_index()]
	var warm := smoothstep(0.025, 0.20, rgb.x - rgb.z)
	var accent := smoothstep(0.10, 0.46, chroma)
	# Keep the darkest visible steps and the pale skylight; recess the middle range.
	var toe := 0.012 * (1.0 - smoothstep(0.0, 0.19, l))
	var mids := 0.067 * sin(PI * l) * (1.0 - 0.35 * smoothstep(0.52, 0.93, l))
	var shaped := l + toe - mids - 0.036 * smoothstep(0.72, 1.0, l)
	var shadow := smoothstep(0.055, 0.22, l) * (1.0 - smoothstep(0.42, 0.74, l))
	var highlight := smoothstep(0.55, 0.92, l)
	var neutral := 1.0 - 0.9 * accent
	# Preserve safety paint and warm lamps; the large cool planes stay muted.
	var chroma_gain := lerpf(0.71, 0.94, accent * lerpf(0.68, 1.0, warm)) * minf(1.0, shaped / maxf(0.03, l))
	var c := Vector3.ONE * shaped + (rgb - Vector3.ONE * l) * chroma_gain
	c += neutral * (Vector3(-0.011, 0.004, 0.015) * shadow + Vector3(0.013, 0.008, -0.008) * highlight)
	return c.clamp(Vector3.ZERO, Vector3.ONE)

static func apply_shadows(key: DirectionalLight3D, distance: float) -> void:
	key.shadow_enabled = distance > 0.0
	if not key.shadow_enabled: return
	# Keep limb silhouettes in the near map, without cutting the city shadow range.
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_split_1 = NEAR_SHADOW_DISTANCE / distance
	key.directional_shadow_blend_splits = true
	key.directional_shadow_max_distance = distance
	key.directional_shadow_fade_start = 0.68
	key.shadow_blur = lerpf(1.2, 1.4, clampf((distance - 80.0) / 64.0, 0.0, 1.0))
	key.shadow_bias = 0.065
	key.shadow_normal_bias = 1.15
