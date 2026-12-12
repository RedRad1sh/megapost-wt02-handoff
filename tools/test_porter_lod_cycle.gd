extends SceneTree
## Geometry-independent game regression: require scene LOD resources to be resident,
## preserve close mesh/rig/materials and collision while a loaded porter changes tiers.
const Post := preload("res://world/freight/FreightPost.gd")
const Sites := preload("res://world/freight/FreightSites.gd")
const ACTOR := "res://addons/megapost_carrier/Carrier.tscn"
var problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, what: String) -> void:
	if not condition and not problems.has(what): problems.append(what)

func _run() -> void:
	var post := Post.new()
	post.configure(Sites.at(Vector2i(1,1),0),load(ACTOR) as PackedScene)
	root.add_child(post)
	post.set_simulating(false)
	var c := post.carrier
	c.set_city_visual_detail(false,3.0)
	var original := c._hull.mesh
	var distances := [4.,18.,13.,55.,42.,35.,170.,3.]
	var tiers := [0,1,1,2,2,1,0,0]
	var count := [0,0,0]
	var events := [0,0]
	c.cargo_attached.connect(func(_item): events[0] += 1)
	c.cargo_released.connect(func(_item): events[1] += 1)
	var start := c.position
	for tick in 8200:
		if tick % 61 == 0:
			var i := (tick / 61) % distances.size()
			var low := i != 6
			c.set_city_visual_detail(low,distances[i])
			var tier: int = tiers[i]
			var expected: Mesh = [c.city_near_rig,c.city_mid_mesh,c.city_far_mesh][tier] if low else original
			_expect(c._hull.mesh == expected,"wrong mesh or LOD hysteresis")
			_expect(c._chassis != null and c._chassis.visible == (low and tier == 0),"duplicate/missing chassis")
			if low and tier == 0:
				for surface in original.get_surface_count():
					_expect(c.city_near_rig.surface_get_array_index_len(surface) + c.city_near_chassis.surface_get_array_index_len(surface) == original.surface_get_array_index_len(surface),"near detail lost or duplicated")
			_expect(c._hull.get_active_material(0) == original.surface_get_material(0) and c._hull.get_active_material(1) == original.surface_get_material(1),"lost donor material")
			_expect(c._shadow != null and c._shadow.visible == low and c._shadow.mesh == c.city_shadow_mesh,"wrong shadow tier")
			_expect(c._hull.cast_shadow == (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON),"wrong hull shadow pass")
			_expect(c._shadow.skin == c._hull.skin and c._shadow.get_node(c._shadow.skeleton) == c._skeleton,"detached shadow")
			count[tier] += 1
		post._physics_process(1./60.)
		c._physics_process(1./60.)
		if post.phase == 0 and events == [2,2]: break
	_expect(count.min() > 2,"LOD switches not exercised")
	_expect(events == [2,2] and post.phase == 0 and c.position.distance_to(start) < .03,"both dock handoffs and return")
	_expect(post.find_children("*","AnimatableBody3D",true,false).size() == 18,"changed solid count")
	print("PORTER_LOD events=",events," samples=",count," problems=",problems)
	post.queue_free(); await process_frame; await process_frame
	quit(0 if problems.is_empty() else 1)
