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

func _sorting() -> void:
	section("ServiceLine")
	# Short line under the return belt, low lip and jump. The sloping edge
	# by the right wall is accessible from standing and from the catch tray.
	box("BypassHeader", Vector3(5.93,1.68,21.2), Vector3(2.14,0.84,1.35),"iron")
	box("Vault",Vector3(23.075,-41.61,67.65),Vector3(0.35,0.78,3.3),"iron")
	box("Cowl",Vector3(34,-41.775,68.5),Vector3(8,0.45,5),"iron")
	ramp("Tail",Vector3(38,-41.55,68.5),Vector3(42,-42,68.5),5,"iron")
	ramp("Bypass",Vector3(28,-42,70.18),Vector3(30,-41.55,70.18),1.58)
	box("Tray",Vector3(29,-43.93,68.5),Vector3(2.1,0.36,5),"dark")
	box("HandStep",Vector3(29.55,-43.1,67.5),Vector3(0.9,0.36,2.8),"pale")
	box("Sleeve",Vector3(35,-39.8,67.65),Vector3(1.55,0.92,3.3),"iron")
	for x in [22.9,32.5,39.6]:
		box("Strip", Vector3(x,-38.7,71.0),Vector3(1.1,0.065,0.07),"cold",false)

func _seam() -> void:
	section("ExpansionJoint")
	# Wall at the left shoulder. Short landing opposite the cowl lip.
	box("OuterWall",Vector3(65,-40.4,65.79),Vector3(18,6.2,0.42),"wall")
	box("Balcony",Vector3(67.6,-43.44,66.8),Vector3(4.6,0.38,1.6),"pale")
	box("CowlRoof",Vector3(73,-42.38,70.7),Vector3(10,0.76,3.4),"iron")
	box("LowPipe",Vector3(75.4,-40.31,70.1),Vector3(0.95,0.88,2.2),"dark")
	pipe(Vector3(75.4,-40.31,66),Vector3(75.4,-40.31,71.18),0.48,"oxide")
	box("Lamp",Vector3(67.8,-43.7,67.48),Vector3(1.6,0.1,0.16),"lamp",false)
	lamp(Vector3(68,-43.7,68.1),Color("ffd9b0"),1.4,8)
	# Lower collector is both a walking line and the recovery for a short jump.
	box("Drain",Vector3(65,-44.22,70.1),Vector3(6,0.44,8.2),"dark")
	box("Trough",Vector3(70.1,-44.22,67.6),Vector3(4.2,0.44,2.8),"dark")
	ramp("Down",Vector3(60.5,-42,71),Vector3(60.5,-44,76),2.95)
	box("DrainTurn",Vector3(60.5,-44.18,77.5),Vector3(3,0.36,3),"floor")
	box("CatchReturn",Vector3(65,-44.18,76.6),Vector3(6,0.36,4.8),"floor")
	ramp("Out",Vector3(68,-44,77.5),Vector3(73,-42,77.5),3)
	box("ServiceTurn",Vector3(74.5,-42.18,77.5),Vector3(3,0.36,3),"floor")
	box("WalkBack",Vector3(74.5,-42.18,74.2),Vector3(3,0.36,3.6),"floor")
	# A continuous folded rib climbs twelve metres without a moving platform.
	ramp("Riser",Vector3(78,-42,70.7),Vector3(82.5,-39,70.7),3.4)
	box("ElbowA",Vector3(84,-39.18,70.7),Vector3(3,0.36,3.4),"floor")
	ramp("RiserB",Vector3(84,-39,72.4),Vector3(84,-35,82.5),3)
	box("ElbowB",Vector3(84,-35.18,84),Vector3(3,0.36,3),"floor")
	ramp("RiserC",Vector3(82.5,-35,84),Vector3(75.5,-32,84),3)
	box("ElbowC",Vector3(74,-32.18,84),Vector3(3,0.36,3),"floor")
	ramp("RiserD",Vector3(74,-32,82.5),Vector3(74,-30,70),3)
	box("ExitApron",Vector3(76.5,-30.225,68.25),Vector3(15,0.45,3.5),"floor")
	for p in [Vector3(60,-41,77.8),Vector3(75,-39,77.9),Vector3(83,-32.5,84),Vector3(74,-28.5,69)]:
		lamp(p,Color("c2dbe0"),1.05,9)
	box("DoorLamp",Vector3(88,-26.8,68.5),Vector3(0.28,0.22,2.2),"lamp",false)
	lamp(Vector3(87,-27.2,68.5),Color("ffd2a1"),1.55,12)

func _truss() -> void:
	section("CableWay")
	# Zig-zag up to the opposite belt. The end wall is free for a wall kick.
	box("Landing",Vector3(109.95,-24.16,56.3),Vector3(2.1,0.32,2.6),"floor")
	ramp("CableConsole",Vector3(109.95,-24,57.6),Vector3(109.95,-21.8,61.3),2.1)
	box("Head",Vector3(110,-21.96,62.35),Vector3(2,0.32,2.1),"pale")
	ramp("UpperLip",Vector3(64,-10.4,59.83),Vector3(62.3,-10.08,59.83),1.66)
	for x in [24.2,27.6,31.25]:
		box("Post", Vector3(x,0.48,66.98), Vector3(0.12,0.96,0.12),"iron")
	box("Kickplate", Vector3(27.75,0.24,66.92), Vector3(7.5,0.48,0.14),"iron")
	pipe(Vector3(27.75,0.64,66.98)-Vector3.RIGHT*3.7,Vector3(31.45,0.64,66.98),0.045,"iron")

func _dock() -> void:
	section("BridgeDock")
	# Exit via the side wall. The parapet gap belongs to the original walk job.
	shutter = box("Shutter",Vector3(29.23,1.7,5),Vector3(0.21,3.4,4),"iron") as StaticBody3D
	sign_at("09",Vector3(28.95,3.96,5),-PI/2,0.009)
	box("Landing",Vector3(39.5,-0.2,5),Vector3(5,0.4,4),"floor")
	box("Link",Vector3(40,-0.2,-0.5),Vector3(3.8,0.4,7),"floor")
	box("Rail",Vector3(41.96,0.56,1.5),Vector3(0.12,1.12,11),"wall")
	box("Rail",Vector3(38.04,0.56,-0.5),Vector3(0.12,1.12,7),"wall")
	box("Rail",Vector3(39.45,0.56,6.94),Vector3(4.9,1.12,0.12),"wall")
	lamp(Vector3(33,2.9,5), Color("cce7ee"),1.45,10)

# The shutter retracts into its lintel. Restore the pose from the order clock.
func open_exit(seconds: float) -> void:
	var opened := smoothstep(0.12,1.46,seconds)
	shutter.position.y = 1.7 + 3.46*opened
	if opened >= 1.0 and shutter.visible:
		shutter.hide()
		shutter.get_child(0).set_deferred("disabled",true)
