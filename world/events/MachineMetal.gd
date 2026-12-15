extends "res://world/city/StreetMeshes.gd"
## Rigid parts in metres. A turned profile is shared by both LODs. Only
## angular sampling changes, so even the distant mesh keeps the chamfers.
const INK:=Color("#202930")
const IRON:=Color("#46545b")
const PALE:=Color("#93a2a5")
const PLATE:=Color("#738184")
const ENAMEL:=Color("#3c5b61")
const ZINC:=Color("#b1b6b2")
const SEAL:=Color("#171d21")
static var _unit
static var _meshes:Dictionary={}

static func part(label:StringName,make:Callable,parent:Node3D,base:ShaderMaterial) -> MeshInstance3D:
	if not _meshes.has(label):
		var m=new()
		make.call(m)
		_meshes[label]=m._finish()
	var view:=MeshInstance3D.new()
	view.name=label
	view.mesh=_meshes[label]
	view.material_override=material(base,true)
	parent.add_child(view)
	return view

func turned(at:Vector3,axis:Vector3,rows:Array,tone:Color,n:=32,finish:=Finish.PAINT) -> void:
	var start:=verts.size()
	_turn(rows,n,finish,Vector3.ZERO,"",tone)
	var rot:=Basis(Quaternion(Vector3.UP,axis.normalized()))
	for i in range(start,verts.size()):
		verts[i]=at+rot*verts[i]
		normals[i]=rot*normals[i]

func rod(a:Vector3,b:Vector3,r:float,tone:Color,n:=16) -> void:
	var length:=a.distance_to(b)
	var cut:=minf(0.17*r,0.18*length)
	turned(a,b-a,[[0,r-cut],[cut,r,0.75],[length-cut,r,0.5],[length,r-cut]],tone,n)

func panel(at:Vector3,size:Vector3,tone:Color,bevel:=0.018,rot:=Basis.IDENTITY) -> void:
	if not _unit:
		_unit=new()
		_unit._case()
	var start:=verts.size()
	var cut:=minf(bevel,0.26*size[size.min_axis_index()])
	for i in _unit.verts.size():
		var p:Vector3=_unit.verts[i]
		for j in 3:
			if absf(p[j])<0.48: p[j]=signf(p[j])*(0.5*size[j]-cut)
			else: p[j]*=size[j]
		_vertex(at+rot*p,rot*_unit.normals[i],tone,_unit.uv[i],Finish.PAINT,_unit.tags[i].y)
	for i in _unit.near: near.append(start+i)
	for i in _unit.far: far.append(start+i)
