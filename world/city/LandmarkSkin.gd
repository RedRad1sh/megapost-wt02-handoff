extends RefCounted
## Union of static axis-aligned boxes, in draw space. Emit only the exposed
## rectangles. Adjacent walls meet at a seam, with no second wall behind them.
## Never run this over tubes, moving parts or the walk/physics representation.
const Parts := preload("res://world/city/CityParts.gd")
const UNLIMITED := 0x7FFFFFFFFFFFFFFF
const EPS := 0.001  # several float32 ULPs at the top of a 4 km landmark

var _entries: Array = []
var _bounds: Array[AABB] = []
var _adjacent: Array[PackedInt32Array] = []
var _order: Array
var _sweep := 0
var _index := 0
var _uploaded := 0
var _planes: QuadMesh
var faces: Array = []

## Only the new lot belongs to this envelope. Earlier lots in the same chunk,
## effects and non-axis-aligned entries still go through Parts.commit.
func _init(parts:Parts, first:=0) -> void:
	var unit:=AABB(-Vector3.ONE*0.5,Vector3.ONE)
	var keep:=first
	for i in range(first,parts.boxes.size()):
		var entry:Array=parts.boxes[i]
		var xf:=Parts.draw_transform(entry)
		if xf.basis==Basis.from_scale(xf.basis.get_scale()) and entry[2].r<Parts.ROUTE_PAINT:
			_entries.append(entry)
			_bounds.append(xf*unit)
			_adjacent.append(PackedInt32Array())
		else:
			parts.boxes[keep]=entry
			keep+=1
	parts.boxes.resize(keep)
	_order=range(_bounds.size())
	_order.sort_custom(func(i,j):return _bounds[i].position.x<_bounds[j].position.x)

## A streamed colossus spans several time slices. Keep insertion order for ties.
func step(deadline:int) -> bool:
	while _sweep<_order.size():
		if (_sweep&15)==0 and Time.get_ticks_usec()>=deadline: return false
		var i:int=_order[_sweep]
		var query:=_bounds[i].grow(EPS)
		_sweep+=1
		for b in range(_sweep,_order.size()):
			var j:int=_order[b]
			if _bounds[j].position.x>query.end.x: break
			if query.intersects(_bounds[j]):
				_adjacent[i].append(j)
				_adjacent[j].append(i)
	while _index<_entries.size():
		if (_index&7)==0 and Time.get_ticks_usec()>=deadline: return false
		for axis in 3:
			for side in [-1,1]:
				_face(faces,_entries[_index],_index,_bounds,_adjacent[_index],axis,side)
		_index+=1
	return true

static func _face(out:Array,entry:Array,i:int,bounds:Array[AABB],neighbors:PackedInt32Array,axis:int,side:int) -> void:
	var u:=(axis+1)%3
	var v:=(axis+2)%3
	var box:=bounds[i]
	var plane:=box.end[axis] if side>0 else box.position[axis]
	var spans:Array[Rect2]=[Rect2(box.position[u],box.position[v],box.size[u],box.size[v])]
	for j in neighbors:
		var other:=bounds[j]
		var front:=other.end[axis] if side>0 else other.position[axis]
		var back:=other.position[axis] if side>0 else other.end[axis]
		if (back-plane)*side>EPS: continue
		var reach:=(front-plane)*side
		# Later trim owns a coplanar overlap. Always cut a buried face.
		if reach < -EPS or (reach<=EPS and j<i): continue
		var mask:=Rect2(other.position[u],other.position[v],other.size[u],other.size[v])
		for k in range(spans.size()-1,-1,-1):
			var r:=spans[k]
			if not r.intersects(mask): continue
			spans.remove_at(k)
			var cut:=r.intersection(mask)
			if cut.position.x-r.position.x>EPS:
				spans.append(Rect2(r.position.x,r.position.y,cut.position.x-r.position.x,r.size.y))
			if r.end.x-cut.end.x>EPS:
				spans.append(Rect2(cut.end.x,r.position.y,r.end.x-cut.end.x,r.size.y))
			if cut.position.y-r.position.y>EPS:
				spans.append(Rect2(cut.position.x,r.position.y,cut.size.x,cut.position.y-r.position.y))
			if r.end.y-cut.end.y>EPS:
				spans.append(Rect2(cut.position.x,cut.end.y,cut.size.x,r.end.y-cut.end.y))
		if spans.is_empty(): return
	for rect in spans:
		if minf(rect.size.x,rect.size.y)<=EPS: continue
		var p:=Vector3.ZERO
		p[axis]=plane
		p[u]=rect.get_center().x
		p[v]=rect.get_center().y
		var axes:=Basis.IDENTITY
		var basis:=Basis(axes[u]*rect.size.x,axes[v]*rect.size.y*side,axes[axis]*side)
		out.append([Transform3D(basis,p),entry[1],entry[2],false])

func upload(parent:Node3D, mat:ShaderMaterial, origin:Vector3, deadline:int, batch:int) -> bool:
	while _uploaded<faces.size():
		if Time.get_ticks_usec()>=deadline: return false
		if _planes==null:
			_planes=QuadMesh.new()
			_planes.size=Vector2.ONE
		var end:=mini(_uploaded+batch,faces.size())
		var group:=faces if end==faces.size() and _uploaded==0 else faces.slice(_uploaded,end)
		var skin:=Parts._instance(group,_planes,mat,origin)
		skin.name="LandmarkSkin_%d" % _uploaded
		parent.add_child(skin)
		_uploaded=end
	return true

static func mount(parent:Node3D,parts:Parts,mat:ShaderMaterial) -> void:
	var job:=new(parts)
	job.step(UNLIMITED)
	job.upload(parent,mat,Vector3.ZERO,UNLIMITED,job.faces.size())
