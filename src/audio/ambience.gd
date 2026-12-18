class_name Ambience
extends Node
## Ambiente sonoro em camadas (loops do barramento "Ambience"): cidade, praia, morro, noite e chuva.
## O volume de cada camada segue a posição do ouvinte (perto do mar, subindo o morro), a hora
## do dia e o clima, com transições suaves. Camadas mudas ficam pausadas para poupar CPU/bateria.

const LAYERS: Array[String] = ["amb_cidade", "amb_praia", "amb_morro", "amb_noite", "amb_chuva"]
const UPDATE := 0.2
const FADE_RATE := 0.8

var world: World
var listener: Node3D            # normalmente o jogador; sem ele, usa a câmera
var _players: Dictionary = {}   # nome -> AudioStreamPlayer
var _levels: Dictionary = {}    # nome -> volume linear atual
var _targets: Dictionary = {}
var _accum := 0.0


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


func _process(delta: float) -> void:
	if world == null or world.layout == null:
		return
	_accum += delta
	if _accum >= UPDATE:
		_accum = 0.0
		_compute_targets()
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
	var cidade := clampf(1.0 - praia * 0.55 - morro * 0.5, 0.15, 1.0) * lerpf(1.0, 0.55, night)
	_targets["amb_cidade"] = cidade * 0.9 * (1.0 - rain * 0.5)
	_targets["amb_praia"] = praia * (1.0 - rain * 0.3)
	_targets["amb_morro"] = morro * (1.0 - night * 0.8) * (1.0 - rain * 0.7)
	_targets["amb_noite"] = night * (0.35 + 0.65 * morro) * (1.0 - rain)
	_targets["amb_chuva"] = clampf(rain * 1.2, 0.0, 1.0)


func _listener_position() -> Vector3:
	if listener != null and is_instance_valid(listener):
		return listener.global_position
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var p := cam.global_position
		return Vector3(p.x, minf(p.y, 10.0), p.z)
	return Vector3.ZERO
