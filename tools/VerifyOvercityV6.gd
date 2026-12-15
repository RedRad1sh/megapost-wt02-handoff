extends SceneTree
## godot --headless --path . --script res://tools/VerifyOvercityV6.gd
const C=preload("res://world/city/CityConfig.gd")
const P=preload("res://world/city/CityPlan.gd")
const V=preload("res://world/city/OvercityV6.gd")
const B=preload("res://world/city/CityBuild.gd")
const Parts=preload("res://world/city/CityParts.gd")
const Kit=preload("res://world/city/SurfaceKitV6.gd")
const UNIT=AABB(-Vector3.ONE*0.5,Vector3.ONE)
var counts:={"rings":0,"arches":0,"rotors":0,"gallery_units":0,"tier0_units":0,"checked_decks":0,"maps":0,"blades":0}
var errors:=0
func check(ok:bool,msg:String)->void:
	if not ok:
		errors+=1
		if errors<12:push_error(msg)
func _initialize():
	call_deferred("run")
func run():
	check(V.on() and C.V6_MATERIALS and C.V6_FURNITURE,"Enable V6 before the test")
	var mat:=Parts.material()
	check(mat.shader.get_shader_uniform_list().size()>=24,"shader")
	for id in Kit.DATA:
		var tex:=mat.get_shader_parameter(id) as Texture2D
		check(tex!=null and tex.get_width()==1024 and tex.get_height()==1024 and tex.get_image().has_mipmaps(),"texture "+id)
		counts.maps+=1
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				var p:=Parts.new()
				B.Facade.gallery(p,k,t,P.deck(k,t))
				check(p.solid_specs().is_empty(),"walk furniture collision")
				for b in p.boxes:
					var size:Vector3=b[0].basis.get_scale()
					if absf(size.y-3.34)<0.002 and absf(maxf(size.x,size.z)-6.88)<0.002:
						counts.gallery_units+=1
						if t==0:counts.tier0_units+=1
	for x in range(-12,13):
		for z in range(-12,13):
			var k:=Vector2i(x,z)
			var q:=V.plan(k)
			if not q.is_empty():
				counts.rings+=1
				check(q.anchors.size()>=2 and hash(q)==hash(V.plan(k)),"ring anchors")
				if k==Vector2i.ZERO:print("central ring ",q)
				var a:=Parts.new()
				var b:=Parts.new()
				V.build(a,k,true)
				V.build(b,k,false)
				check(a.count()>b.count() and b.count()>100,"LOD")
				check(a.collide and b.collide and b.solid_specs().is_empty(),"far station or leaked collision state")
				check(a.solid_specs().size()>=10*int(q.count),"missing station supports")
				for i in 10*int(q.count):
					check(a.boxes[i][3] and a.boxes[i][0]==b.boxes[i][0],"ring surface differs across LODs")
				var decks:Array[AABB]=[]
				for tx in range(x-3,x+4):
					for tz in range(z-3,z+4):
						var site:=Vector2i(tx,tz)
						for t in P.deck_tiers(site):
							if P.tier_y(t)<V.FLOOR-5.0:continue
							for r in P.gallery_rects(site,t):decks.append(prism(r,P.tier_y(t)))
							for s:Vector2i in [P.PX,P.PZ]:
								var link:=P.bridge(site,s,t)
								if not link.is_empty():decks.append(prism(P.bridge_rect(link),link.y))
				counts.checked_decks+=decks.size()
				for set0:Array in [a.boxes,a.tubes,a.drums]:
					for ob in set0:
						var xf:Transform3D=ob[0]
						var bounds:=xf*UNIT
						check(xf.is_finite() and xf.basis.determinant()>0.0,"invalid matrix")
						check(bounds.position.y>V.FLOOR,"below limit")
						if bounds.position.y>1005.0:continue
						for box:AABB in decks:
							if box.intersects(bounds):check(false,"route overlap "+str(k)+" "+str(box))
			if not V.mouth(k).is_empty():
				counts.rotors+=1
				var p:=Parts.new()
				V.build(p,k,true)
				if q.is_empty():check(p.solid_specs().is_empty(),"fan collision")
				var blades:=0
				for ob in p.boxes:
					if ob[2].r==10.0 or ob[2].r==11.0:
						check(not ob[3],"spinning blade collision")
						blades+=1
				check(blades==32,"blade count")
				counts.blades+=blades
			var spans:=P.high_links(k)
			for link:Dictionary in spans:
				var p:=Parts.new()
				V.spine(p,k,link,spans,true)
				if p.count()==0:continue
				counts.arches+=1
				check(p.collide and p.solid_specs().is_empty(),"arch collision")
				for ob in p.boxes:check(((ob[0] as Transform3D)*UNIT).position.y>1010.0,"arch below limit")
	if C.SEED==418273 and C.LAYOUT_VERSION==4:
		check(not V.plan(Vector2i.ZERO).is_empty(),"reference ring")
		check(counts.rotors>0 and counts.arches>0 and counts.tier0_units>0,"missing family")
	print("V6 layout ",C.LAYOUT_VERSION,"  ",JSON.stringify(counts)," errors=",errors)
	quit(1 if errors else 0)
func prism(r:Rect2,y:float)->AABB:
	return AABB(Vector3(r.position.x,y-0.1,r.position.y),Vector3(r.size.x,4.15,r.size.y))
