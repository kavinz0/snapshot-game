extends Node
## One-shot sounds, the park ambience and the editing music. Clips come from tools/make_audio.py.

const DIR := "res://assets/audio/"
const VOICES := 10
const LOOPS := ["ambience", "edit_calm", "edit_pulse", "edit_rush"]
const LAYERS := {"edit_calm": -15.0, "edit_pulse": -11.0, "edit_rush": -17.0}

var _clips := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _ambience: AudioStreamPlayer
var _music := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_voices.append(p)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Ambience"
	add_child(_ambience)
	for id: String in LAYERS:
		var m := AudioStreamPlayer.new()
		m.bus = "Ambience"
		add_child(m)
		_music[id] = m
	Settings.changed.connect(_apply_volume)
	_apply_volume()


func play(clip: String, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := _load(clip)
	if stream == null:
		return
	var p := _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func start_ambience() -> void:
	_ambience.volume_db = -9.0
	if _ambience.playing:
		return
	_ambience.stream = _load("ambience")
	_ambience.play()


## Three layers in step. set_tension() decides how much of the second and third is heard.
func start_music() -> void:
	_ambience.volume_db = -24.0
	for id: String in _music:
		_music[id].stream = _load(id)
		_music[id].stream_paused = false
		_music[id].play()
	set_tension(0.0, 0.0)


func set_tension(pulse: float, rush: float) -> void:
	var share := {"edit_calm": 1.0, "edit_pulse": pulse, "edit_rush": rush}
	for id: String in _music:
		_music[id].volume_db = LAYERS[id] + linear_to_db(maxf(share[id], 0.0001))


func stop_music() -> void:
	_ambience.volume_db = -9.0
	for m: AudioStreamPlayer in _music.values():
		m.stop()


func hold_music(on: bool) -> void:
	for m: AudioStreamPlayer in _music.values():
		m.stream_paused = on


func prepare(clip: String) -> void:
	_load(clip)


func names() -> Array:
	return StepLoader.files_in(DIR.trim_suffix("/")).map(func(f: String) -> String: return f.get_file().get_basename())


func _load(clip: String) -> AudioStream:
	if not _clips.has(clip):
		var path := DIR + clip + ".wav"
		_clips[clip] = load(path) if ResourceLoader.exists(path) else null
		var wav := _clips[clip] as AudioStreamWAV
		if wav and clip in LOOPS:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	return _clips[clip]


func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.volume, 0.0001)))
	AudioServer.set_bus_mute(0, Settings.volume <= 0.001)
	for pair: Array in [["Effects", Settings.effects_volume], ["Ambience", Settings.music_volume]]:
		var bus := AudioServer.get_bus_index(pair[0])
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(pair[1], 0.0001)))
