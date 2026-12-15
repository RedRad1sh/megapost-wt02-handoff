extends RefCounted
## Original short phrase on a worn transport. Build in small slices only
## while someone is close enough to approach a source. Mono for 3D panning.
const RATE:=8000
const NOTES:=[69,72,76,0,74,72,67,0,65,69,72,0,71,0,0,0,
	69,72,76,79,77,76,74,0,72,67,71,0,69,0,0,0]
const BASS:=[45,48,41,43,45,50,43,45]
const BEAT:=0.465
static var _cache:Dictionary={}
var _buffer:=PackedByteArray()
var _random:=RandomNumberGenerator.new()
var _at:=0
var _kind:StringName
var _pop:=0.0
var _low:=0.0
var _last:=0.0
var _hz:=0.0
var _bass:=0.0

func _init(kind:StringName) -> void:
	_kind=kind
	_random.seed=11608

func step() -> AudioStreamWAV:
	if _cache.has(_kind): return _cache[_kind]
	if _buffer.is_empty():
		_buffer.resize(2*roundi(RATE*(BEAT*NOTES.size() if _kind==&"tape" else 4.0)))
	var limit:=mini(_at+1024,_buffer.size()/2)
	for i in range(_at,limit):
		var t:=float(i)/RATE
		var noise:=_random.randf_range(-1,1)
		var v:=_music(i,t,noise) if _kind==&"tape" else _embers(noise)
		_buffer.encode_s16(2*i,clampi(roundi(31000*v),-32767,32767))
	_at=limit
	if _at*2<_buffer.size(): return null
	var clip:=AudioStreamWAV.new()
	clip.mix_rate=RATE
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.data=_buffer
	if _kind==&"coals":
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=limit
	_cache[_kind]=clip
	_buffer.clear()
	return clip

func _music(i:int,t:float,noise:float) -> float:
	const SAMPLES:=3720
	var beat:=i/SAMPLES
	var u:=float(i%SAMPLES)/RATE
	var b:=float(i%(SAMPLES*4))/RATE
	if i%SAMPLES==0:
		var n:int=NOTES[beat]
		_hz=440*pow(2.0,(n-69)/12.0) if n else 0.0
		_bass=440*pow(2.0,(BASS[beat/4]-69)/12.0)
	var drift:=0.00083*sin(t*5.3)+0.00016*sin(t*21.6)
	var a:=TAU*_hz*(u+drift)
	var chord:=TAU*_bass*(b+drift)
	var bell:=(sin(a)+0.39*sin(2.01*a)+0.19*sin(3.99*a))*0.37*exp(-4.7*u)
	bell*=smoothstep(0,0.006,u)*(1.0-smoothstep(BEAT-0.034,BEAT,u))
	var pad:=(0.24*sin(chord)+0.09*sin(chord*1.5))*exp(-1.65*b)
	pad*=smoothstep(0,0.05,b)*(1.0-smoothstep(1.76,1.86,b))
	# Duct reflection, two short dropouts and the recorder spinning down.
	var echo:=_buffer.decode_s16((i-1192)*2)/32768.0 if i>=1192 else 0.0
	var level:=0.23+0.77*smoothstep(0.01,0.09,minf(absf(t-4.04),absf(t-9.76)))
	var v:=(bell+pad+0.27*echo)*level+0.022*(noise-_last)
	_last=noise
	return v*smoothstep(0,0.025,t)*(1.0-smoothstep(13.52,14.88,t))

func _embers(noise:float) -> float:
	if _random.randf()<0.0011: _pop=_random.randf_range(0.18,0.75)
	_low=0.94*_low+0.06*noise
	_pop*=0.975
	return _low*0.54+noise*(_pop+0.018)
