extends SceneTree
## Offline geometry snapshots for Blender. Never used by the streamer.
## godot --headless --path . -s tools/ExportEventModels.gd -- /absolute/output/directory [freight]
const Job:=preload("res://world/city/ChunkJob.gd")
const Parts:=Job.Parts
const Street:=Job.B.Street
const Metal:=Job.Rotor.Metal
var output:String
var palette:={}
var scene:Node3D

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [1,2] or (args.size()==2 and args[1]!="freight") or not args[0].is_absolute_path() or not DirAccess.dir_exists_absolute(args[0]):
		push_error("Pass an existing absolute output directory.")
		quit(1)
		return
	output=args[0]
	if args.size()==2:
		quit(int(not _freight()))
		return
	var crane:=_hoist()
	var intake:=_fan()
	quit(int(not crane or not intake))

func _freight() -> bool:
	var b:=Job.P.bridge(Vector2i.ZERO,Job.P.PX,0)
	var route:=Job.B.Line.plan(b,{},{})
	if route.is_empty():
		push_error("Missing freight route for seed 418273")
		return false
	var parts:=Parts.new()
	var body:=AnimatableBody3D.new()
	Job.Train.Stock.assemble(body,route,parts)
	return _save("MegaPost_Freight",parts,body,true)

func _hoist() -> bool:
	var key:=Vector2i(0,1)
	for site:Dictionary in Street.platform(key,4,Job.P.platform(key,4),false):
		if not site.has("fault"): continue
		site=site.duplicate()
		site.origin=Vector3.ZERO
		site.front=Vector3.BACK
		var parts:=Parts.new()
		Street.emit(parts,[],[site])
		var rig:=Node3D.new()
		Job.FaultHoist.attach(rig,Vector3.ZERO,site)
		var crane:Job.FaultHoist=rig.get_child(0)
		crane._place(0.83)
		return _save("MegaPost_Hoist",parts,rig)
	push_error("Missing hoist for seed 418273")
	return false

func _fan() -> bool:
	var q:=Job.B.Vent.plan(Vector2i(-1,0),Job.P.PZ,0).duplicate()
	if q.is_empty():
		push_error("Missing intake for seed 418273")
		return false
	q.origin=Vector3.ZERO
	q.x=Vector3.RIGHT
	q.z=Vector3.BACK
	var parts:=Parts.new()
	Job.B.Vent.new(parts,[],q,true).build()
	Job.Rotor.indicators(parts)
	var rig:=Node3D.new()
	Job.Rotor.attach(rig,Vector3.ZERO,q)
	return _save("MegaPost_Intake",parts,rig)

func _material(tint:Color,kind:float) -> StandardMaterial3D:
	var id:="%d_%s"%[int(kind),tint.to_html(false)]
	if palette.has(id): return palette[id]
	var mat:=StandardMaterial3D.new()
	mat.resource_name=id
	mat.albedo_color=tint
	mat.vertex_color_use_as_albedo=true
	mat.metallic=0.48 if kind==Parts.METAL else 0.0
	mat.roughness=0.45 if kind==Parts.METAL else 0.77
	if kind==Parts.LAMP:
		mat.emission_enabled=true
		mat.emission=tint
		mat.emission_energy_multiplier=2.0
	palette[id]=mat
	return mat

func _add(label:String,mesh:Mesh,xf:Transform3D,tint:Color,kind:float,parent:Node3D=null) -> void:
	var view:=MeshInstance3D.new()
	view.name=label
	view.transform=xf
	# glTF stores COLOR_0 in linear space. Keep the shared game mesh intact.
	if mesh is ArrayMesh:
		var arrays:=mesh.surface_get_arrays(0)
		var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		for i in colors.size(): colors[i]=colors[i].srgb_to_linear()
		arrays[Mesh.ARRAY_COLOR]=colors
		var snapshot:=ArrayMesh.new()
		snapshot.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		view.mesh=snapshot
	else: view.mesh=mesh
	view.material_override=_material(tint,kind)
	if parent==null: parent=scene
	parent.add_child(view,true)
	view.owner=scene

func _moving(node:Node3D,xf:Transform3D,parent:Node3D=null) -> void:
	var pose:=xf*node.transform
	if node is MeshInstance3D:
		_add(node.name,node.mesh,pose,Color.WHITE,Parts.METAL,parent)
	for child in node.get_children():
		if child is Node3D: _moving(child,pose,parent)

# Preserve the car pivots, including the reversed tractor. In the game the
# marker lights share one batch in train coordinates. Give each car its own
# lights in the export so a modeller can rearrange the consist.
func _cars(rig:Node3D,lamps:Parts,unit:BoxMesh) -> void:
	var cars:={}
	for car in rig.get_children():
		if not car.has_node("Suspension"): continue
		var pivot:=Node3D.new()
		pivot.name=car.name
		pivot.transform=car.transform
		scene.add_child(pivot,true)
		pivot.owner=scene
		cars[roundi(pivot.position.x/Job.B.Line.PITCH)]=pivot
		for child in car.get_children():
			if child is Node3D: _moving(child,Transform3D.IDENTITY,pivot)
	for e:Array in lamps.boxes:
		var xf:=Parts.draw_transform(e)
		var pivot:Node3D=cars[roundi(xf.origin.x/Job.B.Line.PITCH)]
		_add("Marker",unit,pivot.transform.affine_inverse()*xf,e[1],e[2].r,pivot)

func _save(label:String,parts:Parts,rig:Node3D,as_cars:=false) -> bool:
	scene=Node3D.new()
	scene.name=label
	var unit:=BoxMesh.new()
	var cylinder:=CylinderMesh.new()
	cylinder.height=1.0
	cylinder.radial_segments=10
	cylinder.rings=0
	if as_cars:
		_cars(rig,parts,unit)
	else:
		for e:Array in parts.boxes:
			_add("Casting",unit,Parts.draw_transform(e),e[1],e[2].r)
	for e:Array in parts.tubes:
		_add("Duct",cylinder,Parts.draw_transform(e),e[1],e[2].r)
	for id:String in parts.street:
		for e:Array in parts.street[id]:
			var xf:=Parts.draw_transform(e)
			var model:=Parts.StreetMeshes.mesh(id)
			# StreetSurface normally adjusts the corner cuts in the vertex shader.
			if id=="case":
				var m:=Metal.new()
				var size:=xf.basis.get_scale()
				m.panel(Vector3.ZERO,size,Color.WHITE,minf(0.021,0.16*size[size.min_axis_index()]))
				xf.basis=xf.basis.orthonormalized()
				model=m._finish()
			_add(id,model,xf,e[1],e[2].r)
	if not as_cars: _moving(rig,Transform3D.IDENTITY)
	rig.free()
	return _write_scene(label)

func _write_scene(label:String) -> bool:
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	var path:=output.path_join(label+".glb")
	var err:=doc.append_from_scene(scene,state)
	if err==OK: err=doc.write_to_filesystem(state,path)
	print(label," nodes=",scene.get_child_count()," ",error_string(err))
	scene.free()
	return err==OK
