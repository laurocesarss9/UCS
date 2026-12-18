extends Node
## Reprodução de áudio global: interface, efeitos posicionais, vozes e música.
## Sons ausentes são ignorados em silêncio para permitir dublagem incremental.

const AUDIO_DIR := "res://assets/audio"
const VO_DIR := "res://assets/audio/vo/pt_BR"

var _cache: Dictionary = {}
var _ui: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _music_name := ""
var _music_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = _make_player("UI")
	_voice = _make_player("Voice")
	_music = _make_player("Music")


func _make_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


## Procura assets/audio/<nome>.ogg ou .wav (com cache). Retorna null se não existir.
func get_stream(sound_name: String, loop: bool = false) -> AudioStream:
	var key := "%s|%s" % [sound_name, loop]
	if _cache.has(key):
		return _cache[key]
	var stream: AudioStream = null
	for ext in [".ogg", ".wav"]:
		var path := AUDIO_DIR.path_join(sound_name + ext)
		if ResourceLoader.exists(path):
			stream = load(path)
			break
	if stream != null and loop:
		stream = stream.duplicate()
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamWAV:
			var wav := stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_cache[key] = stream
	return stream


func play_ui(sound_name: String, volume_db: float = 0.0) -> void:
	var s := get_stream("ui_" + sound_name)
	if s == null:
		return
	_ui.stream = s
	_ui.volume_db = volume_db
	_ui.play()


func play_sfx_3d(sound_name: String, position: Vector3, volume_db: float = 0.0,
		pitch: float = 1.0, max_distance: float = 45.0) -> void:
	var s := get_stream(sound_name)
	var scene := get_tree().current_scene
	if s == null or scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = max_distance
	p.unit_size = 4.0
	scene.add_child(p)
	p.global_position = position
	p.finished.connect(p.queue_free)
	p.play()


func play_sfx(sound_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := get_stream(sound_name)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = "SFX"
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# --- Vozes (dublagem futura: assets/audio/vo/pt_BR/<chave>.ogg) ---
func voice_stream(vo_key: String) -> AudioStream:
	if vo_key == "":
		return null
	var path := VO_DIR.path_join(vo_key + ".ogg")
	return load(path) if ResourceLoader.exists(path) else null


func play_voice(stream: AudioStream) -> void:
	_voice.stream = stream
	_voice.play()


func stop_voice() -> void:
	_voice.stop()


# --- Música ---
func play_music(music_name: String, fade: float = 2.0) -> void:
	if music_name == _music_name and _music.playing:
		return
	var s := get_stream("music_" + music_name, true)
	if s == null:
		return
	_music_name = music_name
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	_fade_music(0.0, fade)


func stop_music(fade: float = 2.0) -> void:
	_music_name = ""
	_fade_music(-40.0, fade, true)


func _fade_music(target_db: float, duration: float, stop_after: bool = false) -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", target_db, maxf(duration, 0.01))
	if stop_after:
		_music_tween.tween_callback(_music.stop)
