extends SceneTree
## godot --headless --path . -s res://tools/VerifyRoutesV7.gd
const P=preload("res://world/city/CityPlan.gd")
const C=preload("res://world/city/CityConfig.gd")
const R=preload("res://world/city/BypassV7.gd")
const Parts=preload("res://world/city/CityParts.gd")
var errors:=0
var pairs:=0
var t0:=0
var routes:=0
var bridges:=0
var graph:Dictionary={}
var old_graph:Dictionary={}
var center_routes:Array=[]
func check(ok:bool,message:String)->void:
	if ok:return
	if errors<8: push_error(message)
	errors+=1

func distance(g:Dictionary,a:Vector2i)->Dictionary:
	var queue:=[a]
	var dist:={a:0}
	var head:=0
	while head<queue.size():
		var k:Vector2i=queue[head]
		head+=1
		for next in g[k]:
			if dist.has(next):continue
			queue.append(next)
			dist[next]=dist[k]+1
	return dist

func _initialize()->void:
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			if P.deck(k,0).is_empty():continue
			graph[k]=[]
			old_graph[k]=[]
	for x in range(-8,9):
		for z in range(-8,9):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				for s:Vector2i in [P.PX,P.PZ]:
					var b:=P.bridge(k,s,t)
					if t==0 and not b.is_empty() and graph.has(k) and graph.has(b.b):
						graph[k].append(b.b)
						graph[b.b].append(k)
						old_graph[k].append(b.b)
						old_graph[b.b].append(k)
						bridges+=1
					var q:=R.plan(k,s,t)
					if q.is_empty():continue
					pairs+=1
					if t==0:
						t0+=1
						if graph.has(k) and graph.has(q.b):
							routes+=1
							graph[k].append(q.b)
							graph[q.b].append(k)
							center_routes.append(q)
					check(hash(q)==hash(R.plan(k,s,t)) and b.is_empty(),"owner")
					var solids:=[]
					R.build(q,null,solids,true)
					var far:=Parts.new()
					var near:=Parts.new()
					R.build(q,near,[],true)
					R.build(q,far,[],false)
					check(far.count()>0 and near.count()>far.count() and near.collide and near.solid_specs().is_empty(),"LOD")
					for j in solids.size():
						var unit:Array=solids[j]
						check(unit[0].x>0 and unit[0].y>0 and unit[0].z>0,"invalid box")
						var found:=false
						for visual in far.boxes:
							var tr:Transform3D=visual[0]
							if tr.origin.is_equal_approx(unit[1].origin) and tr.basis.get_scale().is_equal_approx(unit[0]):
								found=true
								break
						check(found,"invisible collision")
					for gate in [[k,s],[q.b,-s]]:
						var gaps:=P.gallery_gaps(gate[0],t)
						check(gaps[gate[1]].is_empty(),"reserved side")
						R.walk(gate[0],t,[],gaps)
						check(gaps[gate[1]]==[q.gate],"asymmetric cut")
					var last:=0.0
					for gap:Vector2 in q.cuts:
						check(gap.x-last>5.0 and gap.y>gap.x,"take-off length")
						last=gap.y
					check(q.length-last>=5.0,"run-out")
	if not graph.has(Vector2i.ZERO):
		push_error("No deck at origin")
		quit(1)
		return
	var connected:=distance(graph,Vector2i.ZERO)
	for q in center_routes:
		print("tier 0 ",q.a," -> ",q.b," span=",snappedf(q.length,0.01)," prior hops=",distance(old_graph,q.a).get(q.b,-1)," start=",q.origin," cuts=",q.cuts)
	if C.SEED==418273 and C.LAYOUT_VERSION==4 and C.V7_ROUTES:
		check(routes==4 and connected.size()==25,"reference")
	print("V7 layout=",C.LAYOUT_VERSION," center ",connected.size(),"/",graph.size()," bridges=",bridges," bypasses=",routes," area17x17 owned=",pairs," tier0=",t0," errors=",errors)
	quit(1 if errors else 0)
