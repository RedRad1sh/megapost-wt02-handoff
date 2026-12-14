extends RefCounted
## Short, deterministic work sounds. One acoustic source in the common vent.
const RATE := 16000
var clips := {}

func sound(id: String) -> AudioStreamWAV:
	if clips.has(id):
		return clips[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	var data := PackedByteArray()
	var length := 2.0 if id=="pump" else 1.24
	data.resize(int(length * RATE) * 2)
	var lo := 0.0
	for i in int(RATE*length):
		var t := float(i)/RATE
		var noise := rng.randf_range(-1.0,1.0)
		lo = lerpf(lo,noise,0.25)
		var sample := 0.0
		match id:
			"key","wheel":
				for start in [0.0,0.235]:
					var a: float = t-start
					if a>0:
						sample += exp(-14*a)*(0.6*sin(TAU*1284*a)+0.3*sin(TAU*2761*a)+lo*0.5)
				if t>0.54:
					var u := (t-0.54)/0.70
					sample += sin(PI*u)*(lo*0.55 if id=="wheel" else 0.24*sin(TAU*(1420*t+3*sin(u*11))))
			"scan":
				sample = 0.39*exp(-9*t)*sin(TAU*(494*t+57*t*t))
				if t>0.145:
					sample += 0.26*exp(-12*(t-0.145))*sin(TAU*741*(t-0.145))
			"cup":
				# Enamel scraping, then a short ring as the rim settles.
				var a := t-0.51
				if a<0:
					sample = sin(PI*t/0.51)*(0.65*lo+0.07*sin(TAU*(390*t+94*t*t)))
				else:
					sample = exp(-24*a)*(0.40*sin(TAU*1140*a)+0.21*sin(TAU*2661*a)+0.22*noise)
			"paper":
				for start in [0.0,0.12,0.31]:
					var a: float = t-start
					if a>=0:
						sample += exp(-16*a)*(0.52*lo+0.28*noise)*(0.69+0.31*cos(181*a))
			"tape":
				sample = noise*maxf(0,sin(PI*minf(1,t*1.9)))*(0.42+0.25*sin(320*t*t))
			"thud","crush":
				sample = (0.65*sin(TAU*103*t)+lo)*exp(-14*t) if id=="thud" else lo*(0.7+0.29*sin(t*35))*exp(-2*t)
			"shutter":
				var brake := exp(-18.0*absf(t-1.13))
				sample = sin(PI*t/1.24)*(0.16*sin(TAU*88*t)+lo*0.54)+brake*(0.45*sin(TAU*132*t)+lo)
			"drop":
				for start in [0.0,0.71,0.84]:
					var a: float = t-start
					if a>0:
						sample += exp(-24*a)*(0.38*sin(TAU*(769+400*a)*a)+lo*0.24)
			"rubber":
				var pressure := sin(PI*t/1.24)
				sample = pressure*(0.54*lo+0.11*sin(TAU*(67*t+2.4*sin(6*t))))*(0.7+0.26*sin(t*27))
			"clamp":
				sample = exp(-9*t)*(0.5*sin(TAU*94*t)+0.24*sin(TAU*314*t)+lo)
			"pump":
				sample = 0.26*sin(TAU*52*t)*(0.75+0.2*sin(TAU*t))+0.12*sin(TAU*79*t)+lo*0.1
			"rail":
				sample = exp(-14*fmod(t,0.31))*(lo+0.36*sin(TAU*269*t))
		data.encode_s16(i*2,clampi(int(sample*28500),-32767,32767))
	wav.data = data
	if id=="pump" or id=="rail":
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = data.size()/2
	clips[id] = wav
	return wav

func play(parent: Node3D, p: Vector3, id: String, volume := -6.0, reach := 15.0) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = sound(id)
	a.bus = &"Ambience" if id in ["pump","rail"] else &"SFX"
	a.position = p
	a.volume_db = volume
	a.max_distance = reach
	a.unit_size = maxf(2.5,reach*0.3)
	a.finished.connect(a.queue_free)
	parent.add_child(a)
	a.play()
	return a
