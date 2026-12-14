extends "res://world/prologue_v3/Kit.gd"
## Structural spans from the V3 quarter blockout. Positions in the shared wall frame.


func shell() -> void:
	_SharedWall()
	_Window12C()
	_BackStreet()
	_LiftShaft()
	_Sorting()
	_ReturnBranch()
	_FirstAperture()
	_Compensator()
	_PumpHall()
	_TrussBelts()
	_Overlook()
	_ReturnDuct()
	_Receiver()
	_ExitGallery()
	_FreightBridge()


func _SharedWall() -> void:
	section("SharedWall")
	box("Spine", Vector3(13, 2.6, 6), Vector3(2, 6.8, 12.6), "wall")
	box("WindowDuct", Vector3(11.95, 2.02, 5), Vector3(0.12, 0.78, 1.38), "dark")
	box("TrayDuct", Vector3(14.05, 2.02, 5), Vector3(0.12, 0.78, 1.38), "dark")

func _Window12C() -> void:
	section("Window12C")
	# 12-C occupies the pocket below the east gallery. The court wraps
	# around the street without exposing the 6-B side of the shared wall.
	box("Slab",Vector3(-2.2,-0.26,6),Vector3(28.4,0.52,12),"paving")
	box("WestCourt",Vector3(-6.85,-0.26,17.81),Vector3(19.1,0.52,11.62),"paving")
	box("Roof",Vector3(-2.2,24.37,11.8),Vector3(28.4,0.86,23.6),"wall")
	box("North",Vector3(-2.2,11.97,-0.2),Vector3(28.4,23.94,0.4),"wall")
	box("West",Vector3(-16.75,11.97,11.81),Vector3(0.7,23.94,23.62),"wall")
	box("SouthA",Vector3(2.85,2.1,12.175),Vector3(0.3,4.2,0.35),"wall")
	box("SouthB",Vector3(9.5,2.1,12.175),Vector3(5,4.2,0.35),"wall")
	box("Rear",Vector3(-2.2,14.4,23.81),Vector3(28.4,19.08,0.38),"wall")
	box("CourtEnd",Vector3(-6.85,2.43,23.82),Vector3(19.1,4.86,0.4),"reveal")
	box("EastHigh",Vector3(11.73,14.97,6),Vector3(0.54,17.94,12),"wall")
	box("EastRear",Vector3(11.73,14.27,17.81),Vector3(0.54,19.34,11.62),"wall")
	box("Kitchen",Vector3(-15.27,1.25,3.15),Vector3(2.26,2.5,2.7),"iron")
	box("Overhang",Vector3(9.69,5.04,5.99),Vector3(4.62,0.78,11.98),"wall")
	box("Lintel",Vector3(5,4.76,12.17),Vector3(4,1.08,0.34),"ashlar")
	box("ServiceRoof",Vector3(7.37,5.02,17.81),Vector3(9.26,0.84,11.62),"wall")
	box("SideCore",Vector3(9.65,2.3,17.985),Vector3(4.7,4.6,11.27),"reveal")
	sign_at("12-С", Vector3(10.85, 3.53, 5), -PI/2, 0.0056)
	box("ServiceLightLens", Vector3(8.7, 3.86, 5), Vector3(0.17, 0.08, 1.36), "lamp", false)
	box("Bench",Vector3(2.04,0.42,0.42),Vector3(2.89,0.1,0.55),"oak")
	box("DoorBeam",Vector3(5,3.755,11.86),Vector3(4,0.89,0.28),"wall")
	box("Files",Vector3(11.62,1.34,1.01),Vector3(0.76,2.68,1.98),"iron")
	box("ReturnLocker",Vector3(-16.06,1.22,8.52),Vector3(0.68,2.44,4.32),"dark")
	lamp(Vector3(8.7, 3.61, 5), Color("ffdfb6"), 1.16, 10)

func _BackStreet() -> void:
	section("BackStreet")
	box("ServiceWalk", Vector3(5, -0.225, 18), Vector3(4, 0.45, 12), "floor")
	box("ServiceLid", Vector3(5, 4.4, 18), Vector3(4, 0.4, 12), "wall")
	# The two jamb walls already span z=12.0..12.35. Butt the hall against them.
	box("ServiceW", Vector3(2.85, 2.1, 18.175), Vector3(0.3, 4.2, 11.65), "wall")
	box("ServiceE", Vector3(7.15, 2.1, 18.175), Vector3(0.3, 4.2, 11.65), "wall")
	box("Bend", Vector3(-2.5, -0.225, 26), Vector3(19, 0.45, 4), "floor")
	box("Soffit", Vector3(-2.5, 4.375, 26), Vector3(19, 0.45, 4), "floor")
	box("BlankFront", Vector3(-4.5, 2.125, 23.825), Vector3(15, 4.25, 0.35), "wall")
	box("BlankBack", Vector3(-0.5, 2.125, 28.175), Vector3(15, 4.25, 0.35), "wall")
	box("BlindEnd", Vector3(7.2, 2.125, 26), Vector3(0.4, 4.25, 4), "wall")
	box("OldCore", Vector3(-12.2, 2.125, 26), Vector3(0.4, 4.25, 4), "wall")
	box("ApproachWalk", Vector3(-10, -0.225, 34), Vector3(4, 0.45, 12), "floor")
	box("ApproachLid", Vector3(-10, 4.4, 34), Vector3(4, 0.4, 12), "wall")
	box("ApproachW", Vector3(-12.15, 2.1, 34), Vector3(0.3, 4.2, 12), "wall")
	box("ApproachE", Vector3(-7.85, 2.1, 34), Vector3(0.3, 4.2, 12), "wall")
	box("ServiceDoor0", Vector3(3.06, 1.09, 15.5), Vector3(0.12, 2.18, 1), "iron")
	box("ServiceDoor1", Vector3(3.06, 1.09, 19.5), Vector3(0.12, 2.18, 1), "iron")
	box("ServiceDoor2", Vector3(3.06, 1.09, 22.5), Vector3(0.12, 2.18, 1), "iron")
	box("Duct", Vector3(6.605, 3.13, 18.05), Vector3(0.45, 0.42, 11.5), "oxide")
	box("YardLens", Vector3(5, 3.8, 19), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(5, 3.6, 19), Color(1, 0.78, 0.50, 1), 1.25, 12)
	box("LandingLens", Vector3(-10, 3.7, 34), Vector3(1.15, 0.1, 0.19), "cold", false)
	lamp(Vector3(-10, 3.5, 34), Color(0.72, 0.87, 0.95, 1), 1.25, 12)

func _LiftShaft() -> void:
	section("LiftShaft")
	box("West", Vector3(-13.21, -19.1, 43), Vector3(0.42, 47.8, 6), "wall")
	box("East", Vector3(-6.79, -19.1, 43), Vector3(0.42, 47.8, 6), "wall")
	box("TopJambW", Vector3(-12.5, -18.85, 39.825), Vector3(1, 47.3, 0.35), "wall")
	box("TopJambE", Vector3(-7.5, -18.85, 39.825), Vector3(1, 47.3, 0.35), "wall")
	box("NorthBack", Vector3(-10, -21.305, 39.825), Vector3(4, 42.59, 0.35), "wall")
	box("SouthBack", Vector3(-10, -16.65, 46.175), Vector3(6, 42.9, 0.35), "wall")
	box("Cap", Vector3(-10, 4.925, 43), Vector3(6.84, 0.45, 6.7), "floor")
	box("TopLens", Vector3(-10, 3.4, 43), Vector3(1.15, 0.1, 0.19), "cold", false)
	lamp(Vector3(-10, 3.2, 43), Color(0.72, 0.87, 0.95, 1), 1.25, 12)
	box("BottomLens", Vector3(-10, -38.6, 43), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(-10, -38.8, 43), Color(1, 0.78, 0.50, 1), 1.25, 12)

func _Sorting() -> void:
	section("Sorting")
	box("VestibuleWalk", Vector3(-10, -42.225, 49.5), Vector3(6, 0.45, 7), "floor")
	box("VestibuleLid", Vector3(-10, -37.9, 49.5), Vector3(6, 0.4, 7), "wall")
	box("VestibuleW", Vector3(-13.15, -40.05, 49.5), Vector3(0.3, 3.9, 7), "wall")
	box("VestibuleE", Vector3(-6.85, -40.05, 49.5), Vector3(0.3, 3.9, 7), "wall")
	# The public floor stops above the freight pit. Its outer wall is
	# continuous up to the cover, preserving the later reveal at the slit.
	box("Hall",Vector3(2.5,-42.34,62.05),Vector3(39,0.68,18.1),"paving")
	box("Pit",Vector3(2.5,-44.71,82.55),Vector3(39,0.64,22.9),"reveal")
	box("Roof",Vector3(2.5,-5.43,73.5),Vector3(39,1.14,41),"wall")
	box("North1",Vector3(-15,-24,52.8),Vector3(4,36,0.4),"wall")
	box("North2",Vector3(7.5,-24,52.8),Vector3(29,36,0.4),"wall")
	box("Lintel",Vector3(-10,-21.85,52.8),Vector3(6,31.7,0.4),"wall")
	box("South",Vector3(2.5,-25.2,94.36),Vector3(39,38.4,0.72),"wall")
	box("Archives",Vector3(-17.35,-25.2,73.5),Vector3(0.7,38.4,41),"wall")
	box("EndA",Vector3(22.225,-24,59.5),Vector3(0.45,36,13),"wall")
	box("EndB",Vector3(22.225,-25.2,82.5),Vector3(0.45,38.4,23),"wall")
	box("ExitSpandrel",Vector3(22.225,-21.5,68.5),Vector3(0.45,31,5),"wall")
	box("DockFace",Vector3(2.5,-43.535,70.8),Vector3(39,1.71,0.6),"wall")
	# Returning under the transfer belt is fast. The longer route around
	# the near end (z=56) stays clear at standing height.
	box("ReturnBelt",Vector3(3.05,-40.32,68.325),Vector3(6.5,0.8,4.15),"iron")
	box("LowGuide",Vector3(3.05,-41,66.125),Vector3(6.5,2,0.25),"wall")
	box("BeltBearing",Vector3(3.05,-41,70.525),Vector3(6.5,2,0.25),"wall")
	box("Intake",Vector3(5.06,-40.95,62.1),Vector3(2.5,2.1,7.8),"iron")
	box("InfeedUnderpass",Vector3(5.06,-39.95,54.62),Vector3(2.86,0.1,3.24),"iron")
	box("Mouth",Vector3(5.06,-40.95,57.22),Vector3(3.12,2.1,1.96),"reveal")
	box("Hood",Vector3(5.06,-37.41,57.22),Vector3(3.12,0.37,1.96),"wall")
	for x in [3.64,6.48]:
		box("Slot",Vector3(x,-38.75,57.22),Vector3(0.28,2.3,1.96),"iron")
	box("Brush",Vector3(5.06,-38.75,57.03),Vector3(2.84,2.3,0.047),"rubber")
	box("Belt",Vector3(5.06,-39.917,68.6625),Vector3(2.43,0.034,4.925),"dark",false)
	# Two protected overlooks on either side of the lowering platen.
	for span in [Vector2(-17,3.56),Vector2(6.56,22)]:
		var x: float = (span.x+span.y)*0.5
		var length: float = span.y-span.x
		box("Apron",Vector3(x,-42.36,72.58),Vector3(length,0.72,2.96),"paving")
	# The courier can clear a parapet. Give both sides of the machinery
	# a way back to the public level without climbing the moving platforms.
	for span in [Vector2(-17,-4.06),Vector2(-1.54,3.56),Vector2(6.56,19.04),Vector2(21.56,22)]:
		box("Coping",Vector3((span.x+span.y)*0.5,-41.43,73.85),Vector3(span.y-span.x,1.14,0.42),"ashlar")
	for x in [-2.8,20.3]:
		var bottom: float = -44.39 if x<0 else -43.55
		ramp("Maintenance",Vector3(x,-42,74.06),Vector3(x,bottom,80.22),2.52,"paving")
		for side in [-1,1]:
			box("Threshold",Vector3(x+1.236*side,-41.16,74.085),Vector3(0.051,0.31,0.063),"cold",false)
	for x in [3.39,6.73]:
		box("SideGuard",Vector3(x,-40.82,72.37),Vector3(0.34,2.36,2.54),"iron")
	box("LipGuard",Vector3(5.06,-40.95,70.88),Vector3(2.99,2.1,0.44),"dark")
	box("Dock",Vector3(14.135,-43.968,84),Vector3(15.73,0.836,20),"reveal")
	box("Crosshead",Vector3(4.735,-43.97,81.7),Vector3(3.07,0.84,6.94),"iron")
	box("LiftTower",Vector3(1.652,-15,81.7),Vector3(4.21,18,8.35),"reveal")
	for x in [0.03,3.29]:
		for z in [77.95,85.45]:
			box("Mast",Vector3(x,-34.2,z),Vector3(0.4,20.4,0.44),"iron")
	for x in [-15.58,-13.94,15.92,17.56,19.2]:
		box("FileBank",Vector3(x,-40.57,59.79),Vector3(1.58,2.86,6.86),"iron")
	sign_at("03   /   СОРТИРОВКА",Vector3(11.98,-35.26,53.05),0,0.011)

func _ReturnBranch() -> void:
	section("ReturnBranch")
	box("RunIn", Vector3(25, -42.225, 68.5), Vector3(6, 0.45, 5), "floor")
	box("North", Vector3(32, -40.4, 65.825), Vector3(20, 7.2, 0.35), "wall")
	box("South", Vector3(32, -40.4, 71.175), Vector3(20, 7.2, 0.35), "wall")
	box("Roof", Vector3(32, -36.775, 68.5), Vector3(20, 0.45, 5), "floor")
	box("CasingLens", Vector3(33, -38.1, 68), Vector3(1.15, 0.1, 0.19), "cold", false)
	lamp(Vector3(33, -38.3, 68), Color(0.72, 0.87, 0.95, 1), 1.25, 12)

func _FirstAperture() -> void:
	section("FirstAperture")
	box("Walk", Vector3(49, -42.225, 68.5), Vector3(14, 0.45, 5), "floor")
	box("Lid", Vector3(49, -37.675, 68.5), Vector3(14, 0.45, 5), "floor")
	box("Back", Vector3(49, -39.725, 65.825), Vector3(14, 4.55, 0.35), "wall")
	box("CheekA", Vector3(43, -40.225, 71.4), Vector3(2, 5.55, 0.8), "wall")
	box("CheekB", Vector3(52.5, -40.225, 71.4), Vector3(7, 5.55, 0.8), "wall")
	box("Parapet", Vector3(46.5, -42.06, 71.2), Vector3(5, 1.88, 0.4), "iron")
	box("SlitLeftReveal", Vector3(43.45, -40.9, 74), Vector3(1.1, 7.2, 5.6), "wall")
	box("SlitRightReveal", Vector3(49.65, -40.9, 74), Vector3(1.3, 7.2, 5.6), "wall")

func _Compensator() -> void:
	section("Compensator")
	box("Runup", Vector3(58, -42.225, 68.5), Vector3(4, 0.45, 5), "floor")

func _PumpHall() -> void:
	section("PumpHall")
	box("Throat", Vector3(89, -30.225, 68.25), Vector3(10, 0.45, 3.5), "floor")
	box("RingWest", Vector3(91.5, -28.671371, 59.214544), Vector3(5, 0.35, 14.807093), "iron", true, Vector3(0.204018, 0, 0))
	box("Elbow", Vector3(91.5, -27.225, 50), Vector3(5, 0.45, 4), "floor")
	box("RingNorth", Vector3(101.036668, -25.671115, 50), Vector3(14.317821, 0.35, 4), "iron", true, Vector3(0, 0, 0.211093))
	box("EastPier", Vector3(111.5, -24.225, 50), Vector3(7, 0.45, 4), "floor")
	box("PumpPlinth", Vector3(100.5, -31.925, 59.1), Vector3(13, 4.15, 11.8), "dark")
	box("Impeller0", Vector3(98, -27.9, 58), Vector3(1.65, 4.7, 7.1), "iron")
	box("Impeller1", Vector3(99.9, -27.9, 58), Vector3(1.65, 4.7, 7.1), "iron")
	box("Impeller2", Vector3(101.8, -27.9, 58), Vector3(1.65, 4.7, 7.1), "iron")
	box("Impeller3", Vector3(103.7, -27.9, 58), Vector3(1.65, 4.7, 7.1), "iron")
	box("West", Vector3(88.75, -25.5, 57.225), Vector3(0.5, 11, 18.45), "wall")
	box("North", Vector3(102, -24.5, 47.725), Vector3(26, 11, 0.55), "wall")
	box("WellLens", Vector3(98, -23, 52), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(98, -23.2, 52), Color(1, 0.78, 0.50, 1), 1.25, 12)
	box("OutletLens", Vector3(110, -19.7, 51), Vector3(1.15, 0.1, 0.19), "cold", false)
	lamp(Vector3(110, -19.9, 51), Color(0.72, 0.87, 0.95, 1), 1.25, 12)

func _TrussBelts() -> void:
	section("TrussBelts")
	box("Approach", Vector3(112, -24.225, 58.5), Vector3(6, 0.45, 13), "floor")
	box("KickFace", Vector3(115.225, -22.3, 61.5), Vector3(0.45, 9.4, 7), "wall")
	box("OppositeBelt", Vector3(106.55, -20.075, 61.5), Vector3(7.1, 0.45, 6.4), "floor")
	# Cantilever above the pump. No vertical support under the lip to climb directly.
	ramp("LowerIncline",Vector3(103,-19.85,61.5),Vector3(69,-10.4,61.5),5,"iron")
	box("SeamApproach", Vector3(66.5, -10.625, 61.5), Vector3(5, 0.45, 5), "floor")
	box("UpperIncline", Vector3(46.89563, -5.21634, 61.5), Vector3(32.508768, 0.35, 5), "iron", true, Vector3(0, 0, -0.315914))
	box("Pier0", Vector3(37.6, -27.0965, 61.85), Vector3(1.2, 47.807, 4.1), "dark")
	box("UnderBrace0", Vector3(38.951268, -4.857213, 61.8), Vector3(5.048019, 0.55, 1.35), "wall", true, Vector3(0, 0, 0.281021))
	box("Pier1", Vector3(48.6, -28.8895, 61.85), Vector3(1.2, 44.221, 4.1), "dark")
	box("UnderBrace1", Vector3(49.951268, -8.443213, 61.8), Vector3(5.048019, 0.55, 1.35), "wall", true, Vector3(0, 0, 0.281021))
	box("Pier2", Vector3(59.6, -30.6825, 61.85), Vector3(1.2, 40.635, 4.1), "dark")
	box("UnderBrace2", Vector3(60.951268, -12.029213, 61.8), Vector3(5.048019, 0.55, 1.35), "wall", true, Vector3(0, 0, 0.281021))
	box("Pier3", Vector3(70.6, -31.02235, 61.85), Vector3(1.2, 39.95529, 4.1), "dark")
	box("UnderBrace3", Vector3(71.951268, -15.615213, 61.8), Vector3(5.048019, 0.55, 1.35), "wall", true, Vector3(0, 0, 0.281021))
	box("Pier4", Vector3(81.6, -32.55103, 61.85), Vector3(1.2, 36.89794, 4.1), "dark")
	box("UnderBrace4", Vector3(82.951268, -19.201213, 61.8), Vector3(5.048019, 0.55, 1.35), "wall", true, Vector3(0, 0, 0.281021))
	box("Pier5", Vector3(97.1, -34.70507, 61.85), Vector3(1.2, 32.58985, 4.1), "dark")

func _Overlook() -> void:
	section("Overlook")
	box("Landing", Vector3(27.75, -0.225, 62.5), Vector3(7.5, 0.45, 9), "floor")
	box("Handrail", Vector3(27.75, 1.0, 66.98), Vector3(7.5, 0.21, 0.12), "iron")
	box("WestRail", Vector3(23.9, 0.5, 62.5), Vector3(0.2, 1, 9), "wall")
	box("EastRail", Vector3(31.55, 0.5, 65.55), Vector3(0.2, 1, 2.9), "wall")

func _ReturnDuct() -> void:
	section("ReturnDuct")
	box("DuctWalk", Vector3(26.5, -0.225, 35), Vector3(5, 0.45, 46), "floor")
	box("DuctLid", Vector3(26.5, 3.7, 35), Vector3(5, 0.4, 46), "iron")
	box("DuctW", Vector3(23.85, 1.75, 35), Vector3(0.3, 3.5, 46), "iron")
	box("DuctE", Vector3(29.15, 1.75, 35), Vector3(0.3, 3.5, 46), "iron")
	box("PipeCoupling0", Vector3(24.26, 2.625, 16.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("PipeCoupling1", Vector3(24.26, 2.625, 22.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("PipeCoupling2", Vector3(24.26, 2.625, 28.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("PipeCoupling3", Vector3(24.26, 2.625, 34.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("PipeCoupling4", Vector3(24.26, 2.625, 40.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("PipeCoupling5", Vector3(24.26, 2.625, 46.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("PipeCoupling6", Vector3(24.26, 2.625, 52.475), Vector3(0.44, 0.77, 0.95), "oxide")
	box("Strip0Lens", Vector3(26.7, 3.13, 16), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(26.7, 2.93, 16), Color(1, 0.78, 0.50, 1), 1.25, 12)
	box("Strip1Lens", Vector3(26.7, 3.13, 32), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(26.7, 2.93, 32), Color(1, 0.78, 0.50, 1), 1.25, 12)
	box("Strip2Lens", Vector3(26.7, 3.13, 49), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(26.7, 2.93, 49), Color(1, 0.78, 0.50, 1), 1.25, 12)

func _Receiver() -> void:
	section("Receiver")
	box("Floor", Vector3(21.5, -0.225, 6), Vector3(15, 0.45, 12), "floor")
	box("Ceiling", Vector3(21.5, 4.775, 6), Vector3(15, 0.45, 12), "floor")
	box("North", Vector3(21.5, 2.3, -0.2), Vector3(15, 4.6, 0.4), "wall")
	box("South", Vector3(19, 2.3, 12.2), Vector3(10, 4.6, 0.4), "wall")
	box("East1", Vector3(29.2, 2.3, 1.5), Vector3(0.4, 4.6, 3), "wall")
	box("East2", Vector3(29.2, 2.3, 9.5), Vector3(0.4, 4.6, 5), "wall")
	sign_at("6-Б", Vector3(14.28, 2.95, 5), 1.570796, 0.008)
	box("TrayLightLens", Vector3(16.1, 3.3, 5), Vector3(1.15, 0.1, 0.19), "lamp", false)
	lamp(Vector3(16.1, 3.1, 5), Color(1, 0.78, 0.50, 1), 1.25, 12)

func _ExitGallery() -> void:
	section("ExitGallery")
	box("SideExitWalk", Vector3(33, -0.225, 5), Vector3(8, 0.45, 4), "floor")
	box("SideExitLid", Vector3(33, 3.6, 5), Vector3(8, 0.4, 4), "wall")
	box("SideExitN", Vector3(33, 1.7, 2.85), Vector3(8, 3.4, 0.3), "wall")
	box("SideExitS", Vector3(33, 1.7, 7.15), Vector3(8, 3.4, 0.3), "wall")

func _FreightBridge() -> void:
	section("FreightBridge")
	box("Spine", Vector3(50.5, -38.15, 115.5), Vector3(91, 2.3, 5), "iron")
	box("UpperChord", Vector3(50.5, -32.225, 117.2), Vector3(91, 0.45, 0.6), "pale")
	box("BridgeSeat0", Vector3(4.75, -41.13, 116), Vector3(5.5, 3.74, 14), "oxide")
	box("Shaft0", Vector3(4, -40.5, 122.5), Vector3(4, 107, 9), "wall")
	box("BridgeSeat1", Vector3(94.75, -41.13, 116), Vector3(5.5, 3.74, 14), "oxide")
	box("Shaft1", Vector3(94, -34.5, 122.5), Vector3(4, 119, 9), "wall")
	box("LoadPier0", Vector3(6.85, -64.625, 115.4), Vector3(2.2, 46.75, 4.4), "iron")
	box("BearingPlate0", Vector3(6.95, -41.3, 115.3), Vector3(3.7, 0.7, 6.8), "pale")
	box("LoadPier1", Vector3(91.65, -64.625, 115.4), Vector3(2.2, 46.75, 4.4), "iron")
	box("BearingPlate1", Vector3(91.75, -41.3, 115.3), Vector3(3.7, 0.7, 6.8), "pale")
