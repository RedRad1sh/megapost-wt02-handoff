extends "res://tools/ExportEventModels.gd"
## godot --headless --path . -s tools/ExportExchange.gd -- /absolute/output/directory
## Bake the same clock and transforms as the game. No actors or audio in GLB.
const Drive:=Job.ExchangeDrive
const Site:=Drive.Site
const LABEL:="MegaPost_Exchange"
const FPS:=12
const LEAD_IN:=30.0
var unit:=BoxMesh.new()
var animation:=Animation.new()
var sources:Array[Node3D]=[]

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].is_absolute_path() or not DirAccess.dir_exists_absolute(args[0]):
		push_error("Pass an existing absolute output directory.")
		quit(1)
		return
	output=args[0]
	var plan:=Site.plan(Vector2i(1,-1),Job.P.PZ,0)
	if plan.is_empty():
		push_error("Missing V7 exchange, seed 418273")
		quit(1)
		return
	scene=Node3D.new()
	scene.name=LABEL
	var inv:=Transform3D(Basis(plan.x,Vector3.UP,plan.z),plan.origin).affine_inverse()
	var parts:=Parts.new()
	Job.B.Bypass.build(Job.B.Bypass.plan(plan.a,plan.s,plan.t),parts,[],true)
	Site.new(parts,[],plan,true).build()
	var cylinder:=CylinderMesh.new()
	cylinder.height=1.0
	cylinder.radial_segments=10
	cylinder.rings=0
	for e:Array in parts.boxes:
		_add("Shell",unit,inv*Parts.draw_transform(e),e[1],e[2].r)
	for e:Array in parts.tubes:
		_add("Pipe",cylinder,inv*Parts.draw_transform(e),e[1],e[2].r)
	var rig:=Drive.new()
	rig.q=plan
	rig.assemble()
	for child in rig.get_children():
		if child is MeshInstance3D:
			var label:=String(child.name)
			if child in rig.drums: label="Pinion%d"%rig.drums.find(child)
			if child in rig.weights: label="Ballast%d"%rig.weights.find(child)
			if child in rig.shoes: label="Shoe%d"%rig.shoes.find(child)
			_add(label,child.mesh,child.transform,Color.WHITE,Parts.METAL)
			if child in rig.drums: _track(child,scene.get_child(-1),Animation.TYPE_ROTATION_3D)
			if child in rig.weights or child in rig.shoes: _track(child,scene.get_child(-1),Animation.TYPE_POSITION_3D)
	for lane in 2:
		var lamps:=Parts.new()
		for i in 2:
			var s:=2*i-1
			var leaf:=rig.decks[lane*2+i]
			var pivot:=_group("Apron%d_%d"%[lane,i],rig.leaf_parts(lane,s))
			pivot.position=leaf.position
			_track(leaf,pivot,Animation.TYPE_POSITION_3D)
			rig._indicators(lamps,lane,s)
		_track(rig.lights[lane],_group("Guide%d"%lane,lamps),Animation.TYPE_SCALE_3D)
	animation.length=2*Drive.LEG
	for tick in int(animation.length*FPS)+1:
		var t:=float(tick)/FPS
		rig._pose(fposmod(t+LEAD_IN,animation.length))
		for i in sources.size():
			var node:=sources[i]
			match animation.track_get_type(i):
				Animation.TYPE_POSITION_3D: animation.position_track_insert_key(i,t,node.position)
				Animation.TYPE_ROTATION_3D: animation.rotation_track_insert_key(i,t,node.quaternion)
				Animation.TYPE_SCALE_3D: animation.scale_track_insert_key(i,t,Vector3.ONE if node.visible else Vector3.ONE*0.0001)
	var player:=AnimationPlayer.new()
	scene.add_child(player)
	player.owner=scene
	var library:=AnimationLibrary.new()
	library.add_animation("Exchange",animation)
	player.add_animation_library("",library)
	rig.free()
	quit(int(not _write_scene(LABEL)))

func _group(label:String,parts:Parts) -> Node3D:
	var pivot:=Node3D.new()
	pivot.name=label
	scene.add_child(pivot,true)
	pivot.owner=scene
	for e:Array in parts.boxes:
		_add("Plate",unit,Parts.draw_transform(e),e[1],e[2].r,pivot)
	return pivot

func _track(source:Node3D,dest:Node3D,kind:Animation.TrackType) -> void:
	var id:=animation.add_track(kind)
	sources.append(source)
	animation.track_set_path(id,scene.get_path_to(dest))
