extends SceneTree
## Inspect the transforms sent to the QuadMesh batch, independent of GPU readback.
const Giga := preload("res://world/city/CityGiga.gd")
const Envelope := preload("res://world/city/LandmarkSkin.gd")
const Parts := preload("res://world/city/CityParts.gd")

func _initialize() -> void:
	var valid := _fixture()
	if not valid:
		push_error("Wrong surface area or material ownership at the test joint")
	for key in Giga.SITES:
		var parts := Giga.components(key)
		var count := parts.boxes.size()
		var faces := Envelope.extract(parts)
		var pairs := _overlaps(faces)
		print(Giga.SITES[key], " static boxes=",count-parts.boxes.size(),
			" faces=",faces.size()," coplanar=",pairs," unmodified boxes=",parts.boxes.size())
		if pairs != 0 or faces.is_empty():
			push_error("Invalid exterior at " + str(key))
			valid = false
	quit(0 if valid else 1)

func _fixture() -> bool:
	# Two-metre cube with a flush inlay, then a raised cap. The backing face
	# under the cap has to disappear even when the planes are well separated.
	for rise in [0.0, 0.5]:
		var parts := Parts.new()
		parts.box(Vector3.ZERO,Vector3.ONE*2.0,Color.WHITE,Parts.CONCRETE)
		parts.box(Vector3.UP*(0.5+rise),Vector3.ONE,Color.BLACK,Parts.METAL)
		var faces := Envelope.extract(parts)
		var area := 0.0
		var cap := 0.0
		for face in faces:
			var xf:Transform3D = face[0]
			area += xf.basis.determinant()
			if xf.basis.z == Vector3.UP and face[1] == Color.BLACK:
				cap += xf.basis.determinant()
		if _overlaps(faces) != 0 or not is_equal_approx(area,24.0+4.0*rise) or not is_equal_approx(cap,1.0):
			return false
	return true

func _overlaps(faces:Array) -> int:
	var bins := {}
	var pairs := 0
	for face in faces:
		var xf:Transform3D = face[0]
		var normal := xf.basis.z
		var axis := normal.abs().max_axis_index()
		if not xf.is_finite() or xf.basis.determinant() <= 0.0 or absf(normal[axis]) != 1.0:
			return -1
		var u := (axis+1)%3
		var v := (axis+2)%3
		var size := Vector2(absf(xf.basis.x[u]),absf(xf.basis.y[v]))
		if minf(size.x,size.y) <= 0.0: return -1
		var rect := Rect2(Vector2(xf.origin[u],xf.origin[v])-size*0.5,size)
		var plane := xf.origin[axis]
		var bucket := floori(plane*100.0)
		for j in range(bucket-1,bucket+2):
			for old in bins.get(Vector2i(axis,j),[]):
				if absf(plane-old[0]) > Envelope.EPS: continue
				var overlap := rect.intersection(old[1])
				if minf(overlap.size.x,overlap.size.y) >= 0.002:
					pairs += 1
		var key := Vector2i(axis,bucket)
		if not bins.has(key): bins[key]=[]
		bins[key].append([plane,rect])
	return pairs
