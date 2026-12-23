extends "res://tools/VerifyCourierSpans.gd"
## godot --headless --fixed-fps 60 --path . -s tools/VerifyCourierNetwork.gd
const Guide=preload("res://world/parkour/RouteWayfinding.gd")
const P=Links.P
const C=Links.C

func survey() -> Array:
	var sampled:=[]
	var open:=0
	var faces:={}
	var cuts:={}
	var total:=0
	var flat:=0
	for x in range(-5,6):
		for z in range(-5,6):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				var local:=absi(t)==1 and maxi(absi(x),absi(z))<=2
				if local and P.bridges_at(k,t).is_empty():open+=1
				var route:=Links.at(k,t)
				if route.is_empty():continue
				var d:Vector3i=route.dest
				var s:Vector2i=route.side
				var b:=k+s
				check(P.bridges_at(k,t).is_empty() and not P.bridges_at(b,d.y).is_empty(),"Redundant or orphan span")
				check(d==Vector3i(b.x,d.y,b.y) and absi(t-d.y)<=1,"Invalid neighbour")
				var key:=[d,s]
				check(not faces.has(key),"Double gate "+str(key))
				faces[key]=true
				var cross:Vector3=route.z*(route.gate.x+route.gate.y)*0.5
				var start:=Links._axis(s).abs()*Links._edge(P.deck(k,t),s)+Vector3.UP*P.tier_y(t)+cross
				var end:=Links._axis(s).abs()*Links._edge(P.deck(b,d.y),-s)+Vector3.UP*P.tier_y(d.y)+cross
				var last:Vector3=route.origin+route.x*route.length+Vector3.UP*route.rise
				check(route.origin.distance_to(end if route.reversed else start)<0.002 and last.distance_to(start if route.reversed else end)<0.002,"Misaligned span")
				check(maxf(absf(route.low)/(route.mid-Span.RUN-Span.END),absf(route.rise-route.high)/(route.length-route.mid-Span.RUN-Span.END))<0.84,"Grade")
				total+=1
				if route.rise==0:flat+=1
				if local:
					sampled.append(route)
					cuts[route.cut]=true
	print("Network 11x11 links=",total," level=",flat," central 5x5 +1/-1 linked=",sampled.size(),"/",open," cuts=",cuts.keys())
	if C.SEED==418273 and C.LAYOUT_VERSION==4 and C.COURIER_LINKS:
		check(sampled.size()>=8 and cuts.size()==3 and flat>0,"Central connectivity")
	return sampled

func load_pair(link:Dictionary) -> void:
	if terrain:terrain.free()
	terrain=Node3D.new()
	var solids:=[]
	var parts:=Parts.new()
	q=link
	# Receive first. Rebuild the sender with a cold cache, including both
	# neighbouring tower shells, their attached structures and walking layers.
	for id:Vector3i in [q.dest,q.source]:
		Links._plans.clear()
		var k:=Vector2i(id.x,id.z)
		Build.mass(parts,solids,k,true)
		Build.walk(parts,solids,terrain,k,id.y)
	var copies:=0
	for built:Dictionary in terrain.get_meta(&"courier_spans",[]):
		if built.source==q.source:
			copies+=1
			check(hash(built)==hash(q),"Streaming changed geometry")
	check(copies==1,"Incorrect owner count")
	terrain.add_child(Build.solids_body(solids,Vector3.ZERO))
	world.add_child(terrain)
	await ticks(3)
	for step:int in [1,-1]:
		var p:Vector3=q.origin+q.x*2.0 if step>0 else q.origin+q.x*(q.length-2)+Vector3.UP*q.rise
		var choice:=Guide.nearest(p,[{"node":terrain}])
		check(choice.get("kind")==&"courier_spans" and choice.rise==q.rise*step and not Guide.legend(choice).is_empty(),"Wrong gallery marker")
		var other:=Node3D.new()
		other.set_meta(&"parkour_routes",[{"entry":p+Vector3.UP*C.TIER_STEP}])
		check(Guide.nearest(p,[{"node":other}]).is_empty(),"Marker through ceiling")
		other.free()

func run() -> void:
	root.add_child(world)
	player=load("res://player/PlayerCourier.tscn").instantiate()
	world.add_child(player)
	await ticks(6)
	var gm=root.get_node("GameManager")
	if gm.is_dialogue_open:gm.close_dialogue()
	motor=player.parkour
	for link:Dictionary in survey():
		await load_pair(link)
		print("PAIR ",q.source," -> ",q.dest," cut=",q.cut)
		if q.cut==Span.Cut.SHAFT:await shaft()
		else:await direct()
		await bypass(true)
	release()
	world.queue_free()
	await ticks(3)
	print("Network errors=",errors)
	quit(1 if errors else 0)
