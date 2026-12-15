extends SceneTree
## После импорта полной игры, из её корня:
## godot --headless --path . -s tools/CheckGraphicsV8.gd -- res://graphics_boxes.tmp
## Для дальнего LOD добавьте far после имени файла.
## python tools/check_planes_v8.py graphics_boxes.tmp
## Без аргументов проверяет только профили, кривую цвета и загрузку шейдеров.
const Builder = preload("res://world/city/CityBuild.gd")
const Plan = preload("res://world/city/CityPlan.gd")
const Parts = preload("res://world/city/CityParts.gd")
const Config = preload("res://world/city/CityConfig.gd")
const Look = preload("res://core/CityLook.gd")
const Profile = preload("res://core/GraphicsProfile.gd")

func _initialize() -> void:
	var camera := Camera3D.new()
	var preview := Look.near_for(camera, 0.05)
	camera.near = 0.35
	Look.apply_projection(camera)
	var valid := is_equal_approx(preview, 0.05) and is_equal_approx(camera.near, 0.35)
	valid = valid and is_equal_approx(Look.near_for(camera, 0.05), 0.12) and camera.far == 6000.0
	camera.free()
	if not valid:
		push_error("Camera projection policy failed")
		quit(1)
		return
	var old := Vector3.ZERO
	for i in 1025:
		var col := Look._grade(Vector3.ONE * (float(i) / 1024.0))
		if not col.is_finite() or col.x < old.x or col.y < old.y or col.z < old.z:
			push_error("Invalid neutral ramp at step %d" % i)
			quit(1)
			return
		old = col
	var expected := {"low": Viewport.MSAA_2X, "balanced": Viewport.MSAA_2X, "high": Viewport.MSAA_4X}
	for mode in Profile.PROFILES:
		var options := Profile.resolve(mode)
		if options.msaa != expected[mode] or Profile.resolve(mode, {"graphics/msaa": 0}).msaa != 0:
			push_error("MSAA preset or manual override failed for " + mode)
			quit(1)
			return
		print(mode, "  scale=", options.scale, "  MSAA enum=", options.msaa)
	for path in ["core/Atmosphere.gdshader","world/city/Megastructure.gdshader","world/city/StreetSurface.gdshader","world/city/AbyssSky.gdshader"]:
		var shader := load("res://"+path) as Shader
		if shader == null or shader.get_shader_uniform_list().is_empty():
			push_error("Check shader " + path)
			quit(1)
			return
	var cast := Parts.StreetMeshes.material(Parts.material(), true)
	var fixed := Parts.StreetMeshes.material(Parts.material())
	if cast == fixed or cast.get_shader_parameter("rigid_surface") != true or fixed.get_shader_parameter("rigid_surface") == true:
		push_error("Shared static and moving projections")
		quit(1)
		return
	print("Gradient, shader resources and rigid materials OK. Layout ", Config.LAYOUT_VERSION)
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit()
		return
	if args.size() > 1 and args[1] not in ["near","far"]:
		push_error("Expected near or far as the second argument")
		quit(1)
		return
	var near := args.size() == 1 or args[1] == "near"
	var file := FileAccess.open(args[0],FileAccess.WRITE)
	if not file:
		push_error("Can't create " + args[0])
		quit(1)
		return
	var groups := {}
	var total := 0
	for x in range(-2,3):
		for z in range(-2,3):
			var key := Vector2i(x,z)
			var lot := Plan.lot(key)
			var parts := Parts.new()
			Builder.mass(parts,[],key,near)
			for vi in lot.get("vols",[]).size():
				for side in 4:
					Builder.face(parts,key,vi+1,side,near)
			for ob in parts.boxes:
				var tr := Parts.draw_transform(ob)
				var b := tr.basis
				if b.x.y != 0 or b.x.z != 0 or b.y.z != 0 or b.y.x != 0 or b.z.x != 0 or b.z.y != 0:
					continue
				var group := [ob[1], ob[2]]
				if not groups.has(group):
					groups[group] = groups.size()
				var s := b.get_scale()
				var o := tr.origin
				file.store_csv_line(PackedStringArray(["%d/%d" % [x,z],groups[group],o.x,o.y,o.z,s.x,s.y,s.z]))
				total+=1
	var err := file.get_error()
	file.close()
	if total == 0 or err != OK:
		push_error("Empty geometry or failed write to " + args[0])
		quit(1)
		return
	print("LOD=", "near" if near else "far", " boxes=",total," output=",args[0])
	quit()
