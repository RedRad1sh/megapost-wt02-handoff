extends RefCounted
## Sections perpendicular to the throat. The last ring keeps the address face flat.
var points := PackedVector3Array()
var normals := PackedVector3Array()

func _face(a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	if n.dot(outward)<0:
		n = -n
		points.append_array(PackedVector3Array([a,c,b]))
	else:
		points.append_array(PackedVector3Array([a,b,c]))
	normals.append_array(PackedVector3Array([n,n,n]))

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	_face(a,b,c,outward)
	_face(a,c,d,outward)

func _mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

func carton(t: float) -> ArrayMesh:
	var last := PackedVector3Array()
	for i in 6:
		var z: float = [-0.19,-0.115,-0.049,0.063,0.122,0.19][i]
		var crush := smoothstep(5.10+0.37*i,6.09+0.37*i,t)
		var pleat := crush * (1.0 if i%2 else 0.12)
		var bulge := sin(PI*smoothstep(3.1,5.3,t)) * maxf(0.0,z/0.19)
		var top := 0.14-0.11*crush-0.054*pleat
		var width := 0.19-0.025*crush
		var inset := 0.071*pleat if i<5 else 0.0
		var ring := PackedVector3Array([
			Vector3(-width,-0.14,z),Vector3(-width+inset,-0.01-0.07*crush,z),
			Vector3(-width,top,z),Vector3(0.025,top-0.016*pleat,z),
			Vector3(width+0.018*bulge,top+0.022*bulge,z),Vector3(width-inset,0.01-0.075*crush,z),
			Vector3(width,-0.14,z),Vector3(0.025,-0.14+0.02*pleat,z)])
		if i==0 or i==5:
			var center := Vector3(0,(top-0.14)*0.5,z)
			for j in 8:
				_face(center,ring[j],ring[(j+1)%8],Vector3.BACK if i else Vector3.FORWARD)
		if i:
			for j in 8:
				var k := (j+1)%8
				var normal: Vector3 = [Vector3.LEFT,Vector3.UP,Vector3.RIGHT,Vector3.DOWN][j/2]
				_quad(last[j],last[k],ring[k],ring[j],normal)
		last = ring
	return _mesh()

# The free end folds back over the original strip and comes away with the fibres.
func ribbon(f: float) -> ArrayMesh:
	var last: Vector3
	var side := Vector3(0.024,0,0)
	for j in 21:
		var u := j/20.0
		var up := maxf(0,u-(1.0-f))
		var tab := smoothstep(0.9,1.0,u)
		var p := Vector3(0.07+up*0.042,0.298+0.082*sin(up*PI)+0.013*tab, -0.01+0.39*u-0.61*up)
		if j: _quad(last-side,last+side,p+side,p-side,Vector3.UP)
		last = p
	return _mesh()
