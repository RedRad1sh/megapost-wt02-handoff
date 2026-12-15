extends "res://world/prologue_v3/Shell.gd"

const LIFT := preload("res://world/prologue_v3/LocalLift.tscn")
var lower_landing := false
var lift: Node3D
var shutter: StaticBody3D

func build(site: Dictionary) -> void:
	name = "Quarter"
	transform = site.pose
	mirrored = site.mirror
	shell()
	lift = LIFT.instantiate()
	lift.position = Vector3(-10,0,43)
	if mirrored:
		lift.basis = Basis.FLIP_X
	# AnimatableBody3D adopts its initial physics pose when entering the tree.
	if lower_landing:
		lift.at_bottom = true
		lift.get_node("Cabin").position.y = -lift.DROP
	$LiftShaft.add_child(lift)
	_sorting()
	_seam()
	_truss()
	_dock()
	bind_rigid_finish(shutter)
	preload("res://world/prologue_v3/Works.gd").new().build(self)
	preload("res://world/prologue_v3/RoofQuarter.gd").new().build(self,site)
	preload("res://world/prologue_v3/Exterior.gd").new().build(self,site)

func _sorting() -> void:
	section("ServiceLine")
	# The low belt admits a crouch or slide. The return branch separates
	# the run-up and the cowl across the entire width of the duct.
	box("BypassHeader", Vector3(5.93,1.68,21.2), Vector3(2.14,0.84,1.35),"iron")
	box("Vault",Vector3(23.075,-41.61,68.5),Vector3(0.35,0.78,5),"iron")
	box("Cowl",Vector3(35.15,-42.91,68.5),Vector3(5.7,2.72,5),"iron")
	ramp("Tail",Vector3(38,-41.55,68.5),Vector3(42,-42,68.5),5,"iron")
	box("Tray",Vector3(30.15,-44.33,68.5),Vector3(4.3,0.36,5),"dark")
	box("Sleeve",Vector3(36.75,-39.80,68.5),Vector3(1.55,0.92,5),"iron")
	for x in [22.9,32.5,39.6]:
		box("Strip", Vector3(x,-38.7,71.0),Vector3(1.1,0.065,0.07),"cold",false)

func _seam() -> void:
	section("ExpansionJoint")
	# Face at z=66. The far cowl is above and sideways from the takeoff.
	box("OuterWall",Vector3(65,-39.7,65.79),Vector3(18,8.0,0.42),"wall")
	box("CowlRoof",Vector3(72.5,-41.25,71),Vector3(6,0.90,5.2),"iron")
	ramp("CowlTail",Vector3(75.5,-40.8,70.7),Vector3(78,-42,70.7),3.4,"iron")
	box("LowPipe",Vector3(74.8,-39.1,71),Vector3(0.92,0.86,5.2),"dark")
	pipe(Vector3(74.8,-39.1,66),Vector3(74.8,-39.1,73.62),0.46,"oxide")
	# Misses land below the line. The only rising drain leads back to takeoff.
	box("Drain",Vector3(66,-46.32,70.25),Vector3(12,0.44,8.5),"dark")
	box("DrainTurn",Vector3(65.75,-46.28,79),Vector3(12.5,0.36,9),"floor")
	ramp("Return",Vector3(58,-46.1,81),Vector3(58,-42,71),3.0)
	box("CatchTurn",Vector3(58,-46.28,82.25),Vector3(3,0.36,2.5),"floor")
	# A late wall dismount can still catch this narrow maintenance balcony.
	box("Balcony",Vector3(72.75,-41.99,67),Vector3(2.6,0.38,2),"pale")
	box("BalconyLamp",Vector3(72.75,-42.28,67.84),Vector3(1.6,0.12,0.22),"lamp",false)
	lamp(Vector3(72.75,-42.43,68.18),Color("ffe7c5"),0.94,5)
	ramp("Riser",Vector3(78,-42,70.7),Vector3(82.5,-39,70.7),3.4)
	box("ElbowA",Vector3(85.16,-39.18,70.7),Vector3(5.32,0.36,3.4),"floor")
	ramp("RiserB",Vector3(85.16,-39,72.4),Vector3(85.16,-35,82.5),5.32)
	box("ElbowB",Vector3(85.16,-35.18,85.26),Vector3(5.32,0.36,5.52),"floor")
	box("RiserC",Vector3(79,-35.18,85.26),Vector3(7,0.36,5.52),"floor")
	# Same climbable crown as the final grip on city facades. The lip has
	# standing room beyond it and cannot turn into an automatic low vault.
	var crown := box("ElbowC",Vector3(73,-33.5,85.26),Vector3(5,3.5,5.52),"floor")
	crown.get_child(0).set_meta(&"facade_grip",2)
	ramp("RiserD",Vector3(73,-31.75,82.5),Vector3(73,-30,70),5)
	box("ExitApron",Vector3(76.5,-30.225,68.25),Vector3(15,0.45,3.5),"floor")
	for p in [Vector3(59,-42.7,80),Vector3(70,-39,72.9),Vector3(83,-32.5,84),Vector3(74,-28.5,69)]:
		lamp(p,Color("c2dbe0"),1.05,9)
	box("DoorLamp",Vector3(88,-26.8,68.5),Vector3(0.28,0.22,2.2),"lamp",false)
	lamp(Vector3(87,-27.2,68.5),Color("ffd2a1"),1.55,12)

func _truss() -> void:
	section("CableWay")
	for x in [24.2,27.6,31.25]:
		box("Post", Vector3(x,0.48,66.98), Vector3(0.12,0.96,0.12),"iron")
	box("Kickplate", Vector3(27.75,0.24,66.92), Vector3(7.5,0.48,0.14),"iron")
	pipe(Vector3(27.75,0.64,66.98)-Vector3.RIGHT*3.7,Vector3(31.45,0.64,66.98),0.045,"iron")

func _dock() -> void:
	section("BridgeDock")
	# Exit via the side wall. The parapet gap belongs to the original walk job.
	shutter = box("Shutter",Vector3(29.23,1.7,5),Vector3(0.21,3.4,4),"iron") as StaticBody3D
	sign_at("09",Vector3(28.95,3.96,5),-PI/2,0.009)
	box("Landing",Vector3(40.5,-0.23,5),Vector3(7,0.46,4),"paving")
	box("Link",Vector3(40,-0.23,-0.5),Vector3(8,0.46,7),"paving")
	box("Rail",Vector3(43.86,0.52,1.5),Vector3(0.28,1.04,11),"wall")
	box("Rail",Vector3(36.14,0.52,-0.5),Vector3(0.28,1.04,7),"wall")
	box("Rail",Vector3(40.31,0.52,6.86),Vector3(6.6,1.04,0.28),"wall")
	lamp(Vector3(33,2.9,5), Color("cce7ee"),1.45,10)

# The shutter retracts into its lintel. Restore the pose from the order clock.
func open_exit(seconds: float) -> void:
	var opened := smoothstep(0.12,1.46,seconds)
	shutter.position.y = 1.7 + 3.46*opened
	if opened >= 1.0 and shutter.visible:
		shutter.hide()
		shutter.get_child(0).set_deferred("disabled",true)
