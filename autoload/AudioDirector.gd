extends Node
## Процедурный генератор звуковых сигналов (тоны, шелест, стук).
## Фоновая музыка: первый .ogg/.mp3/.wav из `res://assets/audio/music/` играет на шине Music.
## Шины: Master · Music · SFX · Voice · Ambience — громкости задаёт меню (GameSettings).

const MUSIC_DIR := "res://assets/audio/music/"

var music_player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer
var voice_player: AudioStreamPlayer
var voice_playback: AudioStreamGeneratorPlayback
var voice_text: String = ""
var voice_speaker: String = ""
var voice_index: int = 0
var voice_char_frames: int = 0
var voice_pause_frames: int = 0
var voice_phase: float = 0.0
var voice_noise_phase: float = 0.0
var voice_frequency: float = 150.0
var voice_seed: int = 1

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Звуки меню продолжают звучать на паузе.
	process_mode = Node.PROCESS_MODE_ALWAYS

	sfx_player = AudioStreamPlayer.new()
	sfx_player.bus = &"SFX"
	var sfx_gen := AudioStreamGenerator.new()
	sfx_gen.mix_rate = 22050.0
	sfx_gen.buffer_length = 0.15
	sfx_player.stream = sfx_gen
	sfx_player.volume_db = -8.0
	add_child(sfx_player)
	sfx_player.play()

	voice_player = AudioStreamPlayer.new()
	voice_player.bus = &"Voice"
	var voice_gen := AudioStreamGenerator.new()
	voice_gen.mix_rate = 22050.0
	voice_gen.buffer_length = 0.35
	voice_player.stream = voice_gen
	voice_player.volume_db = -15.0
	add_child(voice_player)
	voice_player.play()
	voice_playback = voice_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_start_music()
	tree_exiting.connect(_stop_audio)


func _start_music() -> void:
	var dir := DirAccess.open(MUSIC_DIR)
	if dir == null:
		return
	var files := dir.get_files()
	files.sort()
	for file in files:
		var file_name := String(file).trim_suffix(".import")
		if not (file_name.ends_with(".ogg") or file_name.ends_with(".mp3") or file_name.ends_with(".wav")):
			continue
		var stream := load(MUSIC_DIR + file_name) as AudioStream
		if stream == null:
			continue
		if "loop" in stream:
			stream.set("loop", true)
		music_player = AudioStreamPlayer.new()
		music_player.bus = &"Music"
		music_player.volume_db = -6.0
		music_player.stream = stream
		add_child(music_player)
		music_player.play()
		return


func _process(delta: float) -> void:
	_fill_voice_buffer()


func _stop_audio() -> void:
	for player in [sfx_player, voice_player, music_player]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	voice_playback = null


func play_voice_line(speaker: String, text: String) -> void:
	if text.is_empty():
		return
	voice_speaker = speaker
	voice_text = text
	voice_index = 0
	voice_char_frames = 0
	voice_pause_frames = 0
	voice_phase = 0.0
	voice_noise_phase = 0.0
	voice_seed = absi(hash(speaker + text)) + 1
	voice_frequency = 115.0 + float(voice_seed % 95)

func _fill_voice_buffer() -> void:
	if voice_playback == null or voice_text.is_empty():
		return
	var available := voice_playback.get_frames_available()
	var rate := 22050.0
	for _i in range(available):
		if voice_pause_frames > 0:
			voice_playback.push_frame(Vector2.ZERO)
			voice_pause_frames -= 1
			continue
		if voice_index >= voice_text.length() and voice_char_frames <= 0:
			voice_playback.push_frame(Vector2.ZERO)
			voice_text = ""
			continue
		if voice_char_frames <= 0:
			var code := voice_text.unicode_at(voice_index)
			voice_index += 1
			if code == 32 or code == 10 or code == 9:
				voice_pause_frames = int(rate * 0.035)
				voice_playback.push_frame(Vector2.ZERO)
				continue
			if code == 46 or code == 44 or code == 33 or code == 63 or code == 45:
				voice_pause_frames = int(rate * 0.07)
				voice_playback.push_frame(Vector2.ZERO)
				continue
			voice_char_frames = int(rate * (0.028 + float((code + voice_seed) % 4) * 0.008))
			voice_frequency = 105.0 + float((code * 7 + voice_seed) % 145)
		var progress := 1.0 - float(voice_char_frames) / (rate * 0.06)
		var envelope := minf(progress * 8.0, 1.0) * minf(float(voice_char_frames) / (rate * 0.012), 1.0)
		var carrier := sin(voice_phase * TAU) * 0.18
		var formant := sin(voice_phase * TAU * 2.35 + 0.4) * 0.08
		var grit := sin(voice_noise_phase * TAU * 19.0) * 0.035
		var sample := (carrier + formant + grit) * envelope
		voice_playback.push_frame(Vector2(sample, sample))
		voice_phase = fmod(voice_phase + voice_frequency / rate, 1.0)
		voice_noise_phase = fmod(voice_noise_phase + 0.0137, 1.0)
		voice_char_frames -= 1

func play_tone_burst(freq: float, duration: float = 0.12) -> void:
	if sfx_player == null:
		return
	var pb := sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames: int = mini(int(duration * 22050.0), pb.get_frames_available())
	var local_phase: float = 0.0
	var inc: float = freq / 22050.0
	for i in range(frames):
		var env: float = 1.0 - (float(i) / float(maxi(frames, 1)))
		var sample: float = sin(local_phase * TAU) * 0.35 * env
		pb.push_frame(Vector2(sample, sample))
		local_phase = fmod(local_phase + inc, 1.0)

## Шелест открываемой записки или перелистывания страницы блокнота.
func play_paper_rustle(turn_page: bool = false) -> void:
	if sfx_player == null:
		return
	var pb := sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var duration := 0.068 if turn_page else 0.095
	var frames := mini(int(duration * 22050.0), pb.get_frames_available())
	if frames <= 0:
		return
	var seed_val := Time.get_ticks_usec() | 1
	var prev_raw := 0.0
	var prev_lp := 0.0
	for i in range(frames):
		var t := float(i) / float(maxi(frames, 1))
		seed_val = (seed_val * 1664525 + 1013904223) & 0x7fffffff
		var raw := (float(seed_val & 0xffff) / 32767.5) - 1.0
		var hp := raw - prev_raw * 0.72
		prev_raw = raw
		prev_lp = lerpf(prev_lp, hp, 0.42 if turn_page else 0.32)
		var env := sin(t * PI) * pow(1.0 - t, 0.55)
		var crisp := sin(t * TAU * (4.5 if turn_page else 2.2)) * 0.25 + 0.75
		var sample := clampf(prev_lp * 0.28 * env * crisp, -0.5, 0.5)
		pb.push_frame(Vector2(sample * 0.94, sample))

## Глухой резиновый стук печати / карандашной отметки на полях блокнота.
func play_stamp_thud() -> void:
	if sfx_player == null:
		return
	var pb := sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames := mini(int(0.072 * 22050.0), pb.get_frames_available())
	if frames <= 0:
		return
	var p := 0.0
	for i in range(frames):
		var t := float(i) / float(maxi(frames, 1))
		var freq := lerpf(135.0, 52.0, minf(t * 2.4, 1.0))
		p = fmod(p + freq / 22050.0, 1.0)
		var env := pow(1.0 - t, 2.2)
		var click := (1.0 - minf(t / 0.10, 1.0)) * 0.14
		var sample := clampf((sin(p * TAU) * 0.36 + click) * env, -0.5, 0.5)
		pb.push_frame(Vector2(sample, sample))
