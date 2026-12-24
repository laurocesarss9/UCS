class_name Ambience
extends Node
## Ambiente sonoro em camadas (loops do barramento "Ambience"): cidade, praia, morro, noite, chuva, túnel, cais e gente.
## O volume de cada camada segue a posição do ouvinte (perto do mar, subindo o morro, dentro do túnel, na beira do cais),
## quem está em volta dele, a hora do dia e o clima, com transições suaves. Camadas mudas ficam pausadas para poupar
## CPU/bateria. Os sons que vêm de um lugar de tempos em tempos são de SpotSounds.
## Dentro do túnel, os efeitos (barramento "SFX") ganham eco; fora dele o efeito fica desligado.

const LAYERS: Array[String] = ["amb_cidade", "amb_praia", "amb_morro", "amb_noite", "amb_chuva", "amb_tunel", "amb_porto",
	"amb_gente"]
const UPDATE := 0.2
const FADE_RATE := 0.8
const ECHO_WET := 0.34
const EARSHOT := 22.0           # até onde uma conversa entra no burburinho (m)
const COMPANY := Vector2(2.0, 11.0)     # quanta gente começa a fazer burburinho, e com quanta ele é o maior (de perto)

var world: World
var listener: Node3D            # normalmente o jogador; sem ele, usa a câmera
var crowd: Crowd
var _players: Dictionary = {}   # nome -> AudioStreamPlayer
var _levels: Dictionary = {}    # nome -> volume linear atual
var _targets: Dictionary = {}
var _accum := 0.0
var _echo := AudioEffectReverb.new()
var _echo_to := 0.0


func setup(w: World) -> void:
	name = "AmbienteSonoro"
	world = w
	for layer in LAYERS:
		var stream := AudioManager.get_stream(layer, true)
		if stream == null:
			continue
		var p := AudioStreamPlayer.new()
		p.name = layer
		p.stream = stream
		p.bus = "Ambience"
		p.volume_db = -60.0
		add_child(p)
		_players[layer] = p
		_levels[layer] = 0.0
		_targets[layer] = 0.0
	_echo.room_size = 0.82
	_echo.damping = 0.38
	_echo.predelay_msec = 45.0
	_echo.hipass = 0.12
	_echo.wet = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), _echo)
	_set_echo(0.0)


## O barramento é do jogo todo: o efeito sai junto com o mundo que o pôs.
func _exit_tree() -> void:
	var i := _echo_slot()
	if i >= 0:
		AudioServer.remove_bus_effect(AudioServer.get_bus_index("SFX"), i)


func _echo_slot() -> int:
	var bus := AudioServer.get_bus_index("SFX")
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == _echo:
			return i
	return -1


func _set_echo(wet: float) -> void:
	_echo.wet = wet
	_echo.dry = 1.0 - wet * 0.3
	var i := _echo_slot()
	if i >= 0:
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("SFX"), i, wet > 0.004)


func _process(delta: float) -> void:
	if world == null or world.layout == null:
		return
	_accum += delta
	if _accum >= UPDATE:
		_accum = 0.0
		_compute_targets()
	if _echo.wet != _echo_to:
		_set_echo(move_toward(_echo.wet, _echo_to, ECHO_WET * 1.6 * delta))
	for layer: String in _players:
		var lv := move_toward(float(_levels[layer]), float(_targets[layer]), FADE_RATE * delta)
		_levels[layer] = lv
		var p: AudioStreamPlayer = _players[layer]
		if lv <= 0.005:
			if p.playing:
				p.stream_paused = true
			continue
		if not p.playing:
			p.play(randf() * maxf(0.0, p.stream.get_length() - 1.0))
		p.stream_paused = false
		p.volume_db = linear_to_db(lv)


func _compute_targets() -> void:
	var pos := _listener_position()
	var layout := world.layout
	var night := world.time_of_day.night_factor if world.time_of_day != null else 0.0
	var rain := world.weather.rain if world.weather != null else 0.0
	# Praia: quanto mais perto da linha d'água (sul), mais mar.
	var shore := float(layout.coast.get("shore_base", 290.0))
	var praia := clampf(1.0 - (shore - pos.z - 30.0) / 170.0, 0.0, 1.0)
	# Morro: dentro da comunidade ou acima de 12 m de altitude.
	var district := world.district_at(pos)
	var morro := 1.0 if district == "sabia" else clampf((pos.y - 12.0) / 30.0, 0.0, 1.0)
	# Cais: a água da baía na pedra, com o trabalho do porto ao fundo.
	var cais := clampf(1.0 - (layout.terrain.bay_x(pos.z) - pos.x - 25.0) / 130.0, 0.0, 1.0)
	var cidade := clampf(1.0 - praia * 0.55 - morro * 0.5 - cais * 0.4, 0.15, 1.0) * lerpf(1.0, 0.55, night)
	_targets["amb_cidade"] = cidade * 0.9 * (1.0 - rain * 0.5)
	_targets["amb_praia"] = praia * (1.0 - rain * 0.3)
	_targets["amb_morro"] = morro * (1.0 - night * 0.8) * (1.0 - rain * 0.7)
	_targets["amb_noite"] = night * (0.35 + 0.65 * morro) * (1.0 - rain)
	_targets["amb_chuva"] = clampf(rain * 1.2, 0.0, 1.0)
	_targets["amb_porto"] = cais * lerpf(0.95, 0.8, night) * (1.0 - rain * 0.4)
	_targets["amb_gente"] = _company(pos) * 0.75
	# Túnel: a cidade fica lá fora e entra o ronco dele
	var inside := layout.cover_at(pos)
	for layer: String in _targets:
		_targets[layer] = float(_targets[layer]) * (1.0 - inside * 0.93)
	_targets["amb_tunel"] = inside * 0.85
	_echo_to = ECHO_WET * inside


## Quanta gente há em volta para fazer burburinho, de 0 a 1. Com menos gente na rua (perfil leve), cada um conta por mais.
func _company(pos: Vector3) -> float:
	if crowd == null:
		return 0.0
	var sum := 0.0
	for n in crowd.people_near(pos, EARSHOT):
		sum += 1.0 - n.global_position.distance_to(pos) / EARSHOT * 0.7
	sum /= clampf(float(Settings.profile.get("npc_density", 1.0)), 0.4, 1.0)
	return smoothstep(COMPANY.x, COMPANY.y, sum)


## Quanto se ouve de uma camada agora (0 a 1).
func level(layer: String) -> float:
	return float(_levels.get(layer, 0.0))


func _listener_position() -> Vector3:
	if listener != null and is_instance_valid(listener):
		return listener.global_position
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var p := cam.global_position
		return Vector3(p.x, minf(p.y, 10.0), p.z)
	return Vector3.ZERO
