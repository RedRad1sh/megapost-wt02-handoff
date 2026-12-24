extends RefCounted
## Elevation schedule for the occupied plant. Each storey has a continuous
## wall or two independent castings separated by the riser chase. Intake
## banks sit under the clerestory. Smooth shear walls have no reveals.
const Front=preload("res://world/city/ProcessFront.gd")
const Parts=Front.Parts
const HALF:=4.3
const FACE:=3.15
const JOINT:=0.81
enum { INTAKE, LIGHTS, SHUTTER, WALL }
const PLINTH:=2.42
const MODULES:=[1.22,1.28,1.35]
const IRON=Front.IRON
const CON=Front.CON
const METAL=Front.METAL

# x extents are openings in the envelope, not centres of handholds.
# Determine the layout before resolving any access path through it.
static func schedule(height:float,apron:float,hand:int,salt:int,role:int) -> Array[Dictionary]:
	var rng:=RandomNumberGenerator.new()
	rng.seed=salt
	var floors:Array[Dictionary]=[]
	# Different equipment families use different panel stock. Fit the
	# module to the deck datum, then keep each storey on its own grid.
	var stock:float=MODULES[(role+salt%3)%MODULES.size()]
	var cells:=ceili((height-PLINTH)/stock)
	var pitch:float=(height-PLINTH)/cells
	var intake_side:=hand if apron>0 else -hand
	var start:=0
	var datum:=0.0
	var stack:=rng.randi_range(1,2)
	if apron>0 and salt%3==1:stack=0
	while start<cells:
		var idx:=floors.size()
		var height_cells:=rng.randi_range(3,5) if idx==0 else rng.randi_range(4,7)
		if idx==0 and apron>0:height_cells=3
		var end:=mini(start+height_cells,cells)
		if idx==0:end=mini(end,cells-3)
		elif cells-end<3:end=cells
		var shaft:=idx==stack and end<cells
		if shaft:stack+=rng.randi_range(3,5)
		var left:=-HALF
		var right:=HALF
		if idx==0:
			left+=minf(0.0,apron*hand)
			right+=maxf(0.0,apron*hand)
		var bearing:=rng.randf_range(0.53,1.21)
		var bounds:=Vector2(left,-bearing) if intake_side<0 else Vector2(bearing,right)
		if idx==0 and apron>0:
			bounds=Vector2(left,left+3.45) if hand<0 else Vector2(right-3.45,right)
		var screen:=Vector2(bounds.y,right) if intake_side<0 else Vector2(left,bounds.x)
		var kind:=(int((salt>>4)%3)+role+idx)%3
		var z:=FACE if idx==0 or end==cells else FACE+rng.randf_range(-0.075,0.075)
		var courses:=PackedFloat32Array()
		for i in range(start,end):
			# Deeper head above a short fan, aligned lintels at floor boundaries.
			var offset:float=-0.12 if i>0 and i==end-2 and kind==INTAKE else 0.0
			courses.append(PLINTH+pitch*i+offset)
		var top:float=height if end==cells else courses[-1]
		var plenum:=idx>0 and not shaft and (idx%3==2 or rng.randf()<0.18)
		floors.append({"bottom":datum,"top":top,"courses":courses,"front":z,
			"face":Vector2(left,right),"bank":bounds,"screen":screen,"type":kind,
			"shaft":shaft,"glazed":plenum,"riser":idx==0 or idx==stack-1})
		# The return plenum shares a side with the supply until a storey
		# transfer. An expansion joint always separates different cores.
		if shaft or idx==0 or rng.randf()<0.57:intake_side=-intake_side
		start=end
		datum=top
	return floors

static func build(t:Front,storeys:Array,wing:float,hand:int) -> void:
	for i in storeys.size():
		var floor_data:Dictionary=storeys[i]
		var cuts:PackedFloat32Array=floor_data.courses
		var last:bool=i==storeys.size()-1
		var ceiling:float=cuts[-1] if last else cuts[-2]
		var front:float=floor_data.front
		var bank:Vector2=floor_data.bank
		var panel:Vector2=floor_data.screen
		var kind:int=floor_data.type
		var low:float=floor_data.bottom
		var cells:=cuts.size() if last else cuts.size()-1
		# A shared ribbon of glazing serves both chambers above the
		# equipment. Its steel mullions stop at the concrete floor edge.
		var ribbon:bool=(cells>=3 and kind!=INTAKE) or (cells>=2 and i==0)
		if ribbon and t.close:
			ceiling=cuts[cells-2]
			var w:=panel.y-panel.x
			var x:float=(panel.x+panel.y)*0.5
			var h:=cuts[cells-1]-ceiling
			t.ribbon(x,cuts[cells-1],front-0.44,w,h,-signf(bank.x+bank.y),i==0)
		shear(t,panel,low,ceiling,front,i,floor_data)
		for j in cells:
			var use:=kind
			if i==0 and j==0:use=WALL
			elif j==cells-1 and (ribbon or cells>2):use=LIGHTS
			elif j%4==2 and kind==INTAKE:use=WALL
			cassette(t,bank,low,cuts[j],front,use,i==0 and j<=2,j==0)
			low=cuts[j]
		if last:
			t.block(0,floor_data.top-0.46,FACE-0.48,HALF*2,floor_data.top-0.46-low,FACE-0.48,t.stone,CON,-1)
			t.block(0,floor_data.top,FACE,HALF*2,0.46,FACE,t.stone,CON,2)
		else:
			# The wall above the aperture is itself the bearing. A pipe
			# chased through the joint interrupts its concrete top edge.
			var spans:=[floor_data.face]
			if floor_data.shaft:
				spans=[Vector2(floor_data.face.x,-JOINT),Vector2(JOINT,floor_data.face.y)]
				t.block(0,floor_data.top,0.72,JOINT*2,floor_data.top-low,0.72,IRON,Parts.DARK,-1)
				if t.close:t.tube(t.at(0,low,1.15),t.at(0,floor_data.top,1.15),0.34,IRON,true)
			for span:Vector2 in spans:
				var x:float=(span.x+span.y)*0.5
				var w:float=span.y-span.x
				var h:float=floor_data.top-low
				t.block(x,floor_data.top,front,w,h-0.07,front,t.stone,CON,3)
				if not t.close:continue
				t.block(x,low+0.07,front-0.18,w,0.07,front-0.18,IRON,METAL)
				t.rake(x,low+0.11,low+h*0.58,front+0.065,front-0.13,w-0.06,0.18,t.stone,false)
	if wing>0:plant_room(t,hand,wing,storeys[0].top+0.16)

static func cassette(t:Front,span:Vector2,lo:float,hi:float,z:float,kind:int,corner:bool,service:bool) -> void:
	var x:float=(span.x+span.y)*0.5
	var w:float=span.y-span.x
	var h:=hi-lo
	var stone:=t.stone
	var inset:=0.23 if corner else 0.035
	if kind==WALL:
		# Thick plinth with a battered toe. The top return belongs to
		# the plinth itself. No additional collision-only ledge.
		t.block(x,hi,z,w,h*0.57,z,stone,CON,3)
		t.block(x,lo+h*0.43,z-0.31,w-2*inset,h*0.43,z-0.31,stone.darkened(0.09),CON,-1)
		if not t.close:return
		t.rake(x,lo+0.15,lo+h*0.57,z-0.055,z-0.43,w-2*inset,0.20,stone,false)
		return
	var steel:=kind!=LIGHTS
	var cap:=0.26 if steel else 0.35
	var opening:=h-cap
	var back:=z-0.54
	var width:=w-2*inset
	# At distance the opaque grille can be the backing itself. The
	# castings above it keep the exact same transform at both LODs.
	if t.close:
		t.block(x,hi-cap,back,width,opening,back,t.stone,CON,-1)
		t.grille(x,hi-cap,back+0.12,width,opening,not steel,service and kind==LIGHTS)
	else:
		t.block(x,hi-cap,back+0.12,width,opening,back+0.12,Front.DARK if steel else Front.PANE,Parts.DARK)
	t.block(x,hi,z,w,cap,z,IRON if kind==INTAKE else stone,METAL if kind==INTAKE else CON,3)
	if kind==SHUTTER and t.close:
		t.block(x,hi-cap,z-0.065,0.19,opening,0.16,IRON,METAL)

static func shear(t:Front,span:Vector2,lo:float,hi:float,z:float,index:int,floor_data:Dictionary) -> void:
	var w:float=span.y-span.x
	var x:float=(span.x+span.y)*0.5
	var h:=hi-lo
	var apron:=w>6.0
	var service:bool=floor_data.riser and not apron
	var depth:=z-(1.64 if service else 0.85)
	if not t.close:
		t.block(x,hi,depth,w,h,depth,t.stone.darkened(0.23) if service else t.stone)
		return
	if index==0 and apron:
		# Bank of recessed shutters spanning a sorting hall.
		t.block(x,hi,depth,w,h,depth,t.stone,CON,-1)
		t.grille(x,hi,depth+0.13,w-0.66,h*0.82,false)
		t.block(x,lo+h*0.18,z-0.22,w,h*0.18,z-0.22-depth,t.stone,CON,-1)
		t.rake(x,lo+h*0.13,lo+h*0.22,z-0.19,z-0.45,w-0.12,0.14,t.stone,false)
		if t.close:
			t.block(x,hi-0.12,depth+0.62,1.70,0.14,0.35,IRON,METAL)
			t.block(x,hi-0.14,depth+0.66,1.54,0.075,0.04,Front.LIGHT,Parts.LAMP)
	else:
		t.block(x,hi,depth,w,h,depth,t.stone,CON,-1)
		if service:
			var r:=minf(0.35,w*0.092)
			var plinth:=minf(0.65,h*0.12)
			t.block(x,lo+plinth,z-0.32,w*0.63,plinth,z-0.32-depth,t.stone,CON,-1)
			t.riser(x-r*1.55,lo+plinth,hi-0.60,z-r*1.53,depth,r)
			t.riser(x+r*1.55,lo+plinth,hi-1.29,z-r*1.55,depth,r*0.73)
		elif floor_data.glazed:
			t.grille(x,hi,depth+0.13,w-0.54,h-0.32,true)

	var side:=signf(x)
	if apron:side=-signf(floor_data.bank.x+floor_data.bank.y)
	var width:=minf(w*(0.23 if service or apron else 0.35),1.55)
	var u:=x+side*(w-width-0.08)*0.5
	t.rake(u,lo+0.08,hi-0.08,z-0.66,z-1.35,width,0.74,t.stone)

static func plant_room(t:Front,hand:int,w:float,y:float) -> void:
	var x:=hand*(5.55+w*0.5)
	var jamb:=clampf(w*0.17,0.48,1.4)
	var boot:=minf(1.35,y*0.2)
	t.block(x,y,FACE,w,0.64,FACE,t.stone,CON,2)
	if not t.close:
		t.block(x,y-0.64,FACE-0.52,w,y-0.64,FACE-0.52,t.stone.darkened(0.20))
		return
	t.block(x,boot,FACE-0.16,w,boot,FACE-0.16,t.stone,CON,-1)
	t.rake(x,boot-0.26,boot+0.21,FACE-0.18,FACE-0.62,w-0.12,0.16,t.stone,false)
	var soffit:=y-0.64
	if w>4.5:
		var head:=minf(1.72,(soffit-boot)*0.37)
		t.ribbon(x,soffit,FACE-0.52,w,head,hand,false)
		soffit-=head
		t.block(x,soffit,FACE-0.12,w,0.36,FACE-0.12,t.stone,CON,-1)
		soffit-=0.36
	t.block(x,soffit,1.24,w,soffit-boot,1.24,t.stone.darkened(0.20),CON,-1)
	t.grille(x,soffit,1.36,w-2*jamb,soffit-boot,false)
	for s in [-1,1]:
		var u:float=x+s*(w-jamb)*0.5
		t.block(u,soffit,2.15,jamb,soffit-boot,0.91,t.stone,CON,-1)
		t.rake(u,boot-0.1,soffit-0.04,2.76,1.85,jamb*0.95,0.72,t.stone)
