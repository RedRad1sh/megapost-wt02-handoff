extends RefCounted
## Shared WALK meshes. Built once on the main thread, never per site or per frame.
## UV2.x selects the finish. UV2.y marks edges where bare steel shows through.
const SURFACE := preload("res://world/city/StreetSurface.gdshader")
enum Finish { PAINT, BOX, STEEL, FILM, PAPER, NOTE, BARREL, LABEL }
static var _cache := {}
static var _material: ShaderMaterial
static var _casting: ShaderMaterial
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var tags := PackedVector2Array()
var near := PackedInt32Array()
var far := PackedInt32Array()

static func material(base: ShaderMaterial, rigid := false) -> ShaderMaterial:
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = SURFACE
		_material.set_shader_parameter("ink", ImageTexture.create_from_image(ink()))
		for k in ["tex_metal", "nrm_metal", "mean_lin"]:
			_material.set_shader_parameter(k, base.get_shader_parameter(k))
	# Keep the shared guideway and streets on the continuous world projection.
	if rigid:
		if not _casting:
			_casting = _material.duplicate()
			_casting.set_shader_parameter("rigid_surface", true)
		return _casting
	return _material

static func mesh(id: String) -> ArrayMesh:
	if not _cache.has(id):
		var b = new()
		match id:
			"case": b._case()
			"pipe": b._pipe()
			"barrel": b._barrel()
			"brazier": b._brazier()
			"wheel": b._wheel()
			"reel": b._reel()
			"bag": b._bag()
			"tin": b._tin()
			"carton": b._carton()
			"label": b._label()
			"note", "scrap": b._paper(id=="note")
			_: assert(false, "Unknown street part "+id)
		_cache[id] = b._finish()
	return _cache[id]

func _finish() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_COLOR] = colors
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = tags
	a[Mesh.ARRAY_INDEX] = near
	var m := ArrayMesh.new()
	var lods := {0.037: far} if far.size() and far.size() < near.size() else {}
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods)
	return m

func _vertex(pos: Vector3, n: Vector3, col: Color, tex: Vector2, finish: int, wear := 0.0) -> void:
	verts.append(pos)
	normals.append(n.normalized())
	colors.append(col)
	uv.append(tex)
	tags.append(Vector2(finish, wear))

# Input is counterclockwise as seen from outside. Godot uses clockwise triangles.
func _face(points: Array, col: Color, finish: int, wear := 0.0) -> void:
	var start := verts.size()
	var n: Vector3 = (points[1]-points[0]).cross(points[2]-points[0])
	var coords := [Vector2(0,1), Vector2(1,1), Vector2(1,0), Vector2.ZERO]
	for i in points.size():
		_vertex(points[i], n, col, coords[i], finish, wear)
	for i in range(2,points.size()):
		near.append_array([start,start+i,start+i-1])

# Flat panels, twelve mitres and eight corner cuts. The vertex shader sizes
# the bevel in metres after instance scaling, even on a ten-metre crane beam.
func _case() -> void:
	for i in 3:
		var a: Vector3 = Basis.IDENTITY[i]
		var b: Vector3 = Basis.IDENTITY[(i+1)%3]
		var c: Vector3 = Basis.IDENTITY[(i+2)%3]
		for s in [-1,1]:
			var h: Vector3 = a*s*0.5
			var u: Vector3 = b*s*0.45
			var v := c*0.45
			_face([h-u-v,h+u-v,h+u+v,h-u+v], Color.WHITE, Finish.BOX)
			for t in [-1,1]:
				var p: Vector3 = h+b*t*0.45
				var q: Vector3 = a*s*0.45+b*t*0.5
				var e: Vector3 = v*s*t
				_face([p-e,q-e,q+e,p+e], Color.WHITE, Finish.BOX, 0.83)
	for sx in [-1,1]:
		for sy in [-1,1]:
			for sz in [-1,1]:
				var s := Vector3(sx,sy,sz)
				var tri := [s*Vector3(0.5,0.45,0.45),s*Vector3(0.45,0.5,0.45),s*Vector3(0.45,0.45,0.5)]
				if sx*sy*sz < 0: tri.reverse()
				_face(tri,Color.WHITE,Finish.BOX,0.94)
	# Distant panels only need the outer silhouette.
	for i in 6:
		var j := verts.size()
		for k in 4:
			_vertex(verts[i*12+k].sign()*0.5,normals[i*12+k],Color.WHITE,uv[i*12+k],Finish.PAINT)
		far.append_array([j,j+2,j+1,j,j+3,j+2])

func _pipe() -> void:
	_turn([[-0.5,0.46],[-0.495,0.485,0.75],[-0.484,0.5,0.4],
		[0.484,0.5,0.4],[0.495,0.485,0.75],[0.5,0.46]],32,Finish.PAINT)

func _point(row: Array, a: float, shape: String) -> Vector3:
	var h: float = row[0]
	var r: float = row[1]
	var p := Vector3(sin(a),0,cos(a))
	match shape:
		"bag":
			var t := minf(0.69,h)/0.8
			var bunch := smoothstep(0.34,0.67,h)
			var fold := a*12.0+1.6*sin(a*3.0+t*4.4)+t*3.8
			var wrinkle := sin(fold)+0.42*sin(fold*2.0+1.1)+0.49*cos(a*7.0-t*16.0)
			r *= 1.0+0.07*cos(a*3.0+h*5.0)+wrinkle*(0.048+0.048*bunch)
			r += 0.012*sin(56.0*h+2.7*sin(a*3.0+h*5.0)+a*2.0)*(1.0-bunch)
			p = p*r+Vector3(0.065*t*t, h, -0.035*t)
			p.y += 0.016*sin(a*4.0+h*11.0)*sin(PI*t)*(1.0-bunch)+0.011*sin(a*6.0)*smoothstep(0.71,0.81,h)
			return p
		"barrel":
			# One shallow transport dent. Both stacking rings stay round.
			var d := Vector2((p.x-0.77)*3.2,(h-0.52)*8.0)
			r -= 0.022*exp(-d.length_squared())*smoothstep(0.1,0.5,p.z)
		"tin":
			r *= 1.0+sin(a*4.0+h*38.0)*0.18*sin(PI*h/0.17)
	return p*r+Vector3.UP*h

# Rows: axial position, radius, optional edge wear and optional paint tint.
# Profiles run from the bottom rim upwards and inwards over the shoulder.
# Split the two cap loops for flat normals. Duplicate the UV seam only.
func _turn(rows: Array, steps: int, finish: int, offset:=Vector3.ZERO, shape:="", tint:=Color.WHITE) -> void:
	var start := verts.size()
	var stride := steps+1
	# Sample the profile once. Tangents reuse neighbours on the closed
	# ring. The final UV vertex shares its position and normal with i=0.
	var points := PackedVector3Array()
	points.resize(steps * rows.size())
	for j in rows.size():
		var row: Array = rows[j]
		for i in steps:
			points[j*steps+i] = _point(row,TAU*i/steps,shape)
	for j in rows.size():
		var row: Array = rows[j]
		var color: Color = row[3] if row.size()>3 else tint
		var base := j*steps
		for i in stride:
			var idx := base+i%steps
			var pt := points[idx]
			var x := points[base+(i+1)%steps]-points[base+(i+steps-1)%steps]
			var up := Vector3.ZERO
			if j>0: up += (pt-points[idx-steps]).normalized()
			if j+1<rows.size(): up += (points[idx+steps]-pt).normalized()
			var n := x.cross(up)
			_vertex(pt+offset,n,color,Vector2(float(i)/steps,pt.y),finish,row[2] if row.size()>2 else 0.0)
	for cap in 2:
		var row: Array = rows[0 if cap==0 else -1]
		var color: Color = row[3] if row.size()>3 else tint
		var n := Vector3.UP*(2*cap-1)
		var centre: Vector3 = offset+Vector3.UP*row[0]
		if shape=="bag":
			var t := minf(0.69,row[0])/0.8
			centre += Vector3(0.065*t*t,0,-0.035*t)
		var cap_uv := Vector2(0,row[0])
		_vertex(centre,n,color,cap_uv,finish)
		var rim := 0 if cap==0 else points.size()-steps
		for i in steps:
			_vertex(offset+points[rim+i],n,color,cap_uv,finish)
	for skip: int in [1,2 if steps<16 else 4]:
		var indices := near if skip==1 else far
		for i in range(0,steps,skip):
			for j in rows.size()-1:
				var k := start+j*stride+i
				indices.append_array([k,k+stride,k+skip,k+skip,k+stride,k+stride+skip])
			for cap in 2:
				var c := start+(rows.size()+cap)*stride
				var a := c+1+i
				var b := c+1+(i+skip)%steps
				indices.append_array([c,a,b] if cap==0 else [c,b,a])

func _brazier() -> void:
	var soot:=Color("#393635")
	_turn([[0,0.315],[0.008,0.336,0.84],[0.027,0.336,1],[0.04,0.319],
		[0.253,0.319],[0.269,0.332,0.77],[0.283,0.332,1],[0.296,0.319],
		[0.47,0.319,0.2,soot],[0.518,0.322,0.61,soot],[0.533,0.315,0.97],
		[0.526,0.307,0.87],[0.462,0.303,0,soot],[0.393,0.286,0,soot]],64,Finish.PAINT)

func _barrel() -> void:
	var profile := [[0,0.316],[0.004,0.329,0.92],[0.012,0.333,1],[0.025,0.333,0.85],
		[0.033,0.322],[0.046,0.316],[0.12,0.316],[0.22,0.316]]
	for h in [0.307,0.682]:
		for d in [[-0.038,0.316],[-0.022,0.317],[-0.012,0.327,0.39],[-0.005,0.33,0.91],
			[0.005,0.33,0.9],[0.012,0.327,0.32],[0.022,0.317],[0.038,0.316]]:
			profile.append([h+d[0],d[1],d[2] if d.size()>2 else 0.0])
		if h<0.5:
			for i in 9: profile.append([0.38+0.03*i,0.316])
	profile.append_array([[0.81,0.316],[0.921,0.316],[0.939,0.318],[0.946,0.329,0.77],
		[0.956,0.332,1],[0.968,0.328,1],[0.972,0.319,1],[0.969,0.312,0.65],
		[0.956,0.309],[0.95,0.298],[0.95,0.287],[0.957,0.28,0.61],[0.957,0.27],[0.95,0.262]])
	_turn(profile,64,Finish.BARREL,Vector3.ZERO,"barrel")
	for side in [-1,1]:
		var at := Vector3(0.193*side,0.95,-0.096)
		var r := 0.052 if side==1 else 0.036
		_turn([[0,r],[0.01,r],[0.015,r*0.91,1],[0.016,r*0.75],[0.009,r*0.72]],32,Finish.STEEL,at)
		_turn([[0.009,r*0.68],[0.023,r*0.68],[0.027,r*0.59,1],
			[0.027,r*0.39],[0.024,r*0.36],[0.014,r*0.34]],8,Finish.STEEL,at,"",Color("#868883"))

# Flanged castor with rubber tread, pressed hub and recessed hex axle.
# One continuous profile keeps the hub and tyre from sharing flat caps.
func _wheel() -> void:
	var rubber := Color("#272c30")
	var hub := Color("#838c89")
	_turn([[-0.077,0.038,0.35,hub],[-0.074,0.079,0.52,hub],[-0.063,0.093,0.32,hub],
		[-0.069,0.119,0.0,rubber],[-0.062,0.14,0.0,rubber],[-0.05,0.15,0.0,rubber],
		[0.05,0.15,0.0,rubber],[0.062,0.14,0.0,rubber],[0.069,0.119,0.0,rubber],
		[0.065,0.098,0.0,rubber],[0.066,0.092,0.32,hub],[0.076,0.085,0.6,hub],
		[0.076,0.078,0.36,hub],[0.059,0.071,0.0,hub],[0.057,0.052,0.0,hub],
		[0.079,0.039,0.52,hub],[0.08,0.036,0.3,hub]],32,Finish.PAINT)
	_turn([[0.08,0.027],[0.094,0.027],[0.096,0.022,1]],8,Finish.STEEL)

func _reel() -> void:
	var rim := Color("#52656a")
	var cable := Color("#252a2d")
	var rows := [[-0.42,0.096],[-0.394,0.125],[-0.39,0.487,0.2,rim],
		[-0.382,0.5,0.9,rim],[-0.339,0.5,0.8,rim],[-0.331,0.491,0.1,rim],[-0.33,0.39,0.0,rim]]
	for i in 16:
		var at := (float(i)-7.5)*0.041
		rows.append([at-0.020,0.393,0.0,cable])
		rows.append([at-0.012,0.411,0.0,cable])
		rows.append([at,0.415,0.0,cable])
		rows.append([at+0.013,0.41,0.0,cable])
	rows.append_array([[0.33,0.39,0.0,cable],[0.331,0.485,0.1,rim],[0.341,0.50,0.9,rim],
		[0.382,0.5,0.8,rim],[0.39,0.484,0.3,rim],[0.39,0.432,0.0,rim],
		[0.376,0.411,0.0,rim],[0.374,0.169,0.0,rim],[0.396,0.149,0.25,rim],
		[0.398,0.117,0.34],[0.43,0.112,0.35],[0.44,0.104,0.9],[0.44,0.084,0.65],
		[0.434,0.074,0.08,cable],[0.351,0.071,0.0,cable]])
	_turn(rows,48,Finish.PAINT)
	for i in 8:
		var a := TAU*i/8
		_turn([[0.374,0.018],[0.388,0.018,0.35],[0.392,0.014,1]],8,Finish.STEEL,
			Vector3(0.223*sin(a),0,0.223*cos(a)))

func _tin() -> void:
	_turn([[0,0.052],[0.004,0.058,1],[0.011,0.058],[0.027,0.064],[0.055,0.06],
		[0.078,0.049],[0.09,0.062],[0.116,0.058],[0.146,0.063],[0.16,0.054],
		[0.166,0.057,1],[0.17,0.055,1],[0.17,0.05],[0.165,0.046]],32,Finish.STEEL,Vector3.ZERO,"tin")

func _bag() -> void:
	var profile := [[0,0.19],[0.008,0.253],[0.024,0.299],[0.068,0.316]]
	for i in 21:
		var h := 0.092+0.026*i
		profile.append([h,0.31+0.021*sin(17.0*h)-0.25*smoothstep(0.284,0.675,h)])
	profile.append_array([[0.635,0.044],[0.65,0.029],[0.676,0.026],[0.694,0.036],
		[0.73,0.065],[0.772,0.081],[0.793,0.088],[0.805,0.077],[0.77,0.053],[0.703,0.018]])
	_turn(profile,64,Finish.FILM,Vector3.ZERO,"bag")
	_turn([[-0.013,0.038],[-0.01,0.047],[0.01,0.047],[0.014,0.039]],20,Finish.PAPER,
		Vector3(0.045,0.663,-0.029),"",Color("#baa782"))

# Folded board with exposed cut edges. The flaps hinge on the wall tops.
func _board(a:Vector3,b:Vector3,rise:Vector3,col:Color) -> void:
	var d := (b-a).cross(rise).normalized()*0.006
	_face([a,b,b+rise,a+rise],col,Finish.PAPER)
	_face([b-d,a-d,a+rise-d,b+rise-d],col.darkened(0.19),Finish.PAPER)
	_face([a+rise,b+rise,b+rise-d,a+rise-d],col.lightened(0.18),Finish.PAPER)
	_face([a,a+rise,a+rise-d,a-d],col,Finish.PAPER)
	_face([b+rise,b,b-d,b+rise-d],col,Finish.PAPER)

func _carton() -> void:
	var corners := [Vector3(-0.31,0,0.206),Vector3(0.31,0,0.206),Vector3(0.31,0,-0.206),Vector3(-0.31,0,-0.206)]
	var flaps := [Vector3(0,0.074,0.167),Vector3(-0.195,0.048,0),Vector3(0,0.193,-0.04),Vector3(-0.158,-0.069,0)]
	var col := Color("#a49479")
	var h := Vector3.UP*0.305
	_face(corners,col.darkened(0.42),Finish.PAPER)
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i+1)%4]
		_board(a,b,h,col)
		var inset := (b-a).normalized()*0.012
		_board(a+h+inset,b+h-inset,flaps[i],col.lightened(0.05))
	# Remains of the shipping label and a torn strip of binding tape.
	_face([Vector3(-0.253,0.117,0.209),Vector3(-0.077,0.117,0.209),
		Vector3(-0.077,0.241,0.209),Vector3(-0.253,0.241,0.209)],Color("#d3ccb9"),Finish.LABEL)
	_face([Vector3(0.11,0.047,0.209),Vector3(0.164,0.072,0.209),
		Vector3(0.164,0.303,0.209),Vector3(0.11,0.303,0.209)],Color("#73604e"),Finish.PAPER)

func _label() -> void:
	_face([Vector3(-0.5,-0.5,0),Vector3(0.5,-0.5,0),Vector3(0.5,0.5,0),Vector3(-0.5,0.5,0)],Color.WHITE,Finish.LABEL)

func _paper(letter:bool) -> void:
	var w := 0.219 if letter else 0.164
	var d := 0.293 if letter else 0.118
	var count := 12
	for j in count+1:
		for i in count+1:
			var u := float(i)/count
			var v := float(j)/count
			var h := 0.0016+0.006*absf(sin(TAU*u))*sin(PI*v)+0.018*pow(u*v,8)
			if not letter:
				h += 0.023*absf(sin(6*u+v)*sin(3*v))+0.007*absf(cos(15*u+8*v))
				if i==0: u += 0.061*absf(sin(41*j))
			var pt := Vector3(w*(u-0.5),h,d*(v-0.5))
			_vertex(pt,Vector3.UP,Color.WHITE,Vector2(u,v),Finish.NOTE if letter else Finish.PAPER)
	for skip: int in [1,4]:
		var indices := near if skip==1 else far
		for j in range(0,count,skip):
			for i in range(0,count,skip):
				var a := j*(count+1)+i
				var b := a+skip*(count+1)
				indices.append_array([a,a+skip,b,b,a+skip,b+skip])
	for i in verts.size():
		var dx := verts[i+1 if i%(count+1)<count else i]-verts[i-1 if i%(count+1)>0 else i]
		var dz := verts[i+count+1 if i<verts.size()-count-1 else i]-verts[i-count-1 if i>count else i]
		normals[i] = dz.cross(dx).normalized()

# Single ink sheet with mipmaps. Top half is a folded letter. Bottom left is
# a tracking label, bottom right a punched recovery stencil. No floating decals.
static func ink() -> Image:
	var img := Image.create(512,512,false,Image.FORMAT_L8)
	img.fill(Color.BLACK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 781
	var grey := Color(0.52,0.52,0.52)
	img.fill_rect(Rect2i(44,23,116,8),Color.WHITE)
	img.fill_rect(Rect2i(44,39,424,2),grey)
	img.fill_rect(Rect2i(44,222,424,1),grey)
	for row in 9:
		if row==3 or row==7: continue
		var end := rng.randi_range(298,457) if row!=8 else 185
		var y := 55+row*18
		for i in range(52,end):
			if sin(i*0.1+row)>0.88: continue
			var h := int(3*sin(i*0.28+row)+2*sin(i*0.67)+rng.randi_range(0,2))
			img.fill_rect(Rect2i(i,y+h,3,2),Color.WHITE)
			if i%13==0: img.fill_rect(Rect2i(i,y-5,2,9),grey)
	for x in [348,446]: img.fill_rect(Rect2i(x,179,4,34),grey)
	for y in [179,209]: img.fill_rect(Rect2i(348,y,102,4),grey)
	for x in range(362,434,9): img.fill_rect(Rect2i(x,188,5,16),grey)
	for i in range(16,239,5):
		img.fill_rect(Rect2i(i,365,rng.randi_range(1,4),108),Color.WHITE)
		if i<210: img.fill_rect(Rect2i(i,317,rng.randi_range(1,4),19),grey)
	img.fill_rect(Rect2i(16,273,74,26),Color.WHITE)
	img.fill_rect(Rect2i(142,281,93,9),Color.WHITE)
	img.fill_rect(Rect2i(16,345,218,5),grey)
	# Stencil 07, split bridges like the stamped routing plates.
	for r in [Rect2i(274,285,87,20),Rect2i(274,306,20,114),Rect2i(341,306,20,114),
			Rect2i(274,421,87,20),Rect2i(391,285,94,20),Rect2i(273,470,215,7)]:
		img.fill_rect(r,Color.WHITE)
	for j in 136: img.fill_rect(Rect2i(465-int(j*0.46),305+j,20,1),Color.WHITE)
	img.fill_rect(Rect2i(266,361,226,6),Color.BLACK)
	img.generate_mipmaps()
	return img
