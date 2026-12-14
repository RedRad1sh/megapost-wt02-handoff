extends RefCounted
## Union of static axis-aligned boxes, in draw space. Emit only the exposed
## rectangles. Adjacent walls meet at a seam, with no second wall behind them.
## Never run this over tubes, moving parts or the walk/physics representation.
const Parts := preload("res://world/city/CityParts.gd")
const EPS := 0.001  # several float32 ULPs at the top of a 4 km landmark

static func exposed(entries:Array) -> Array:
	var bounds:Array[AABB]=[]
	var adjacent:Array[PackedInt32Array]=[]
	var unit:=AABB(-Vector3.ONE*0.5,Vector3.ONE)
	for entry:Array in entries:
		var xf:=Parts.draw_transform(entry)
		assert(xf.basis.is_equal_approx(Basis.from_scale(xf.basis.get_scale())))
		bounds.append(xf*unit)
		adjacent.append(PackedInt32Array())
	# Sweep X once per permanent landmark. Preserve insertion order for ties.
	var order:=range(bounds.size())
	order.sort_custom(func(i,j):return bounds[i].position.x<bounds[j].position.x)
	for a in order.size():
		var i:int=order[a]
		var query:=bounds[i].grow(EPS)
		for b in range(a+1,order.size()):
			var j:int=order[b]
			if bounds[j].position.x>query.end.x: break
			if query.intersects(bounds[j]):
				adjacent[i].append(j)
				adjacent[j].append(i)
	var out:=[]
	for i in bounds.size():
		for axis in 3:
			for side in [-1,1]:
				_face(out,entries[i],i,bounds,adjacent[i],axis,side)
	return out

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

## Extract only the static envelope. Leave all other entries for Parts.commit.
static func extract(parts:Parts) -> Array:
	var aligned:=[]
	var rest:=[]
	for entry:Array in parts.boxes:
		var b:=Parts.draw_transform(entry).basis
		if b==Basis.from_scale(b.get_scale()) and entry[2].r<Parts.ROUTE_PAINT:
			aligned.append(entry)
		else:
			rest.append(entry)
	parts.boxes=rest
	return exposed(aligned)

static func mount(parent:Node3D,parts:Parts,mat:ShaderMaterial) -> void:
	var faces:=extract(parts)
	if faces.is_empty(): return
	var planes:=QuadMesh.new()
	planes.size=Vector2.ONE
	var skin:=Parts._instance(faces,planes,mat,Vector3.ZERO)
	skin.name="LandmarkSkin"
	parent.add_child(skin)
