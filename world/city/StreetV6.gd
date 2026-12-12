extends RefCounted
## Устройства галереи стоят на свободном отрезке стены. Никаких узлов
## обработки и физики. Рабочая полоса вдоль парапета остаётся свободной.
const C=preload("res://world/city/CityConfig.gd")
const P=preload("res://world/city/CityPlan.gd")
const Parts=preload("res://world/city/CityParts.gd")
const INK:=Color("#23292d")
const ZINC:=Color("#6f7677")
const GREEN:=Color("#6a918c")
const STEEL:=Color("#454e51")
const TAPE:=Color("#526970")
const PAPER:=Color("#b7bcb7")
const LIGHT:=Color("#c7d3cf")
const HOT:=Color("#adbfbe")
const M:=Parts.METAL
const L:=Parts.LAMP
const GL:=Parts.PANEL
const SEG:=[63,6,91,79,102,109,125,7,127,111]

static func digit(f,u:float,y:float,d:float,number:int,size:float,col:Color,face:=1.0)->void:
	var bits:int=SEG[posmod(number,10)]
	for i in 7:
		if not bits&(1<<i):continue
		var horizontal:=i==0 or i==3 or i==6
		var dx:=0.0 if horizontal else (0.25 if i<3 else -0.25)
		var dy:float=[0.5,0.25,-0.25,-0.5,-0.25,0.25,0.0][i]
		f.box(u+dx*size*face,y+dy*size,d,(0.49 if horizontal else 0.08)*size,(0.08 if horizontal else 0.45)*size,0.023,col,M,false)

static func furnish(f,k:Vector2i,tier:int,s:Vector2i,u:float,y:float,width:float,role:int)->int:
	if not C.V6_FURNITURE or width<10.0:return -1
	var id:=P.h5(k.x,k.y,tier*31+P.SIDES.find(s),8731)
	if id%100>=(C.V7_STREET_PERCENT if tier==0 else C.V7_OTHER_PERCENT):return -1
	var kind:int=([0,1,0,2,2,1][role]+(id>>10)%2*2)%3
	var face:=float(s.y-s.x)
	var sign_id:=id%97+1
	# Плиточная подложка, маркировка, вывод питания и глубоко утопленный плафон.
	f.box(u,y+1.73,0.17,6.88,3.34,0.26,Color("#888781"),GL,false)
	f.box(u,y+3.26,0.52,7.0,0.24,0.98,STEEL,M,false)
	f.box(u,y+3.13,0.76,6.56,0.13,0.32,INK,M,false)
	f.box(u-face*0.31,y+3.059,0.81,3.71,0.056,0.18,LIGHT,L,false)
	f.box(u-face*2.49,y+1.65,0.41,1.45,2.98,0.27,STEEL,M,false)
	f.box(u-face*2.49,y+0.48,0.56,1.39,0.30,0.062,TAPE,M,false)
	digit(f,u-face*2.82,y+2.16,0.56,sign_id/10,0.88,PAPER,face)
	digit(f,u-face*2.19,y+2.16,0.56,sign_id%10,0.88,PAPER,face)
	for j in 5:
		f.box(u-face*2.49,y+1.30-j*0.095,0.58,1.12,0.04,0.087,INK,M,false)
	var mx:=u+face*0.79
	match kind:
		0: _lockers(f,mx,y,id)
		1: _dispatch(f,mx,y,id)
		_: _reels(f,mx,y,id)
	for i in 2:
		var q:=u+face*(3.25-i*0.14)
		f.pipe(f.pt(q,y+0.05,0.48),f.pt(q,y+3.18,0.48),0.053,INK,false)
		f.box(q,y+0.45+0.2*i,0.48,0.14,0.16,0.14,TAPE,M,false)
	return kind

static func _lockers(f,u:float,y:float,id:int)->void:
	f.box(u,y+1.49,0.56,4.68,2.58,0.54,INK,M,false)
	for i in 6:
		var x:=u+(i-2.5)*0.751
		for j in 3:
			var h:=y+0.67+0.812*j
			var special:=(i+6*j)==id%18
			var col:=TAPE if special else (GREEN if (i+j+id)%3==0 else ZINC)
			f.box(x,h,0.865,0.71,0.759,0.11,col,M,false)
			f.box(x-0.16,h+0.21,0.926,0.258,0.084,0.021,PAPER,M,false)
			f.box(x+0.20,h+0.08,0.93,0.14,0.067,0.034,HOT if special else INK,L if special else M,false)
			if special:f.box(x,h-0.08,1.00,0.42,0.055,0.125,INK,M,false)

static func _dispatch(f,u:float,y:float,id:int)->void:
	f.box(u,y+1.54,0.53,4.61,2.26,0.54,INK,M,false)
	f.box(u,y+2.53,0.76,4.49,0.46,0.41,TAPE,M,false)
	f.box(u,y+0.70,0.77,4.52,0.89,0.55,ZINC,M,false)
	for i in 7:
		f.box(u,y+2.33-i*0.078,0.87,4.17,0.063,0.14,STEEL,M,false)
	for sg:float in [-1.0,1.0]:
		f.box(u+sg*2.17,y+1.6,0.86,0.24,1.68,0.29,ZINC,M,false)
		f.box(u+sg*2.17,y+2.04,1.016,0.18,0.55,0.03,HOT,L,false)
	f.box(u,y+1.16,1.00,4.66,0.13,0.74,STEEL,M,false)
	for j in 3:
		var x:=u+(j-1.0)*0.97
		var h:=0.26+0.09*((id+j)%4)
		f.box(x,y+1.22+h*0.5,1.03,0.81,h,0.57,Color("#686c6c"),M,false)
		f.box(x+0.06,y+1.22+h*0.5,1.032,0.095,h+0.014,0.59,PAPER,M,false)
		f.box(x-0.18,y+1.28+h*0.5,1.323,0.16,0.071,0.023,LIGHT,M,false)
	for i in 5:f.box(u+0.73-i*0.364,y+2.55,0.991,0.245,0.12,0.05,INK,M,false)

static func _reels(f,u:float,y:float,id:int)->void:
	for j in 2:
		var x:=u+(-1.08+2.08*j)
		var h:=y+1.76
		f.box(x,h,0.44,1.92,1.98,0.27,STEEL,M,false)
		f.pipe(f.pt(x,h,0.44),f.pt(x,h,1.07),0.817,INK,false)
		f.pipe(f.pt(x,h,1.07),f.pt(x,h,1.15),0.64,TAPE if id%2==j else GREEN,false)
		f.pipe(f.pt(x,h,1.15),f.pt(x,h,1.23),0.26,ZINC,false)
		for a in 8:
			var ang:=a*TAU/8
			var xx:=x+0.48*cos(ang)
			var yy:=h+0.48*sin(ang)
			f.pipe(f.pt(xx,yy,1.13),f.pt(xx,yy,1.185),0.104,INK,false)
		for i in 12:
			var t0:=PI*i/12.0
			var t1:=PI*(i+1)/12.0
			f.pipe(f.pt(x+cos(t0)*0.77,h-sin(t0)*1.42,0.85),f.pt(x+cos(t1)*0.77,h-sin(t1)*1.42,0.85),0.065,INK,false)
