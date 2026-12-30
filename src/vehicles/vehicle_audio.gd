class_name VehicleAudio
extends Node3D
## Sons de um veículo dirigível: motor em duas camadas (o tom acompanha o giro), rolagem, pneu cantando,
## sirene, buzina, batidas e, na moto caída, o metal raspando no chão.

const LOW_RPM := 1300.0              # giro em que cada gravação foi feita (tools/audio/gen_audio.py)
const HIGH_RPM := 3600.0
const MOTO := Vector2(3000.0, 7000.0)      # ... e as da moto
const MOTO_IDLE := 1500.0            # um cilindro só gira mais alto na marcha lenta

var _car: Vehicle
var _low: AudioStreamPlayer3D
var _high: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _siren: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _scrape: AudioStreamPlayer3D
var _made := Vector2(LOW_RPM, HIGH_RPM)      # giro das duas gravações do motor...
var _swap := Vector2(1500.0, 3400.0)         # ... e entre que giros uma dá lugar à outra
var _moto := false
var _skid_now := 0.0
var _hit_t := 0.0
var _off_t := 0.0


func setup(car: Vehicle) -> void:
	name = "Som"
	_car = car
	var nose := Vector3(0, 0.7, -car.dims.z * 0.3)
	var diesel := car.kind in ["van", "ambulancia", "picape", "picape_policia"]
	_moto = VehicleCatalog.is_moto(car.kind)
	if _moto:
		_made = MOTO
		_swap = Vector2(3600.0, 6200.0)
		_scrape = _loop("metal_arrasta", Vector3(0, 0.4, 0), 5.0, 70.0)
	_low = _loop("motor_moto" if _moto else ("motor_diesel" if diesel else "motor_baixo"), nose, 6.0, 80.0)
	_high = _loop("motor_moto_alto" if _moto else "motor_alto", nose, 6.0, 110.0)
	_roll = _loop("rodagem", Vector3(0, 0.3, 0), 4.0, 45.0)
	_skid = _loop("pneu_canta", Vector3(0, 0.1, car.dims.z * 0.3), 6.0, 90.0)
	_horn = _loop("buzina", nose, 9.0, 120.0)
	_horn.pitch_scale = 1.24 if _moto else 1.0
	if car.has_siren():
		_siren = _loop("sirene_longa", Vector3(0, car.dims.y + 0.2, 0), 14.0, 320.0)


func _loop(sound: String, at: Vector3, unit: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = AudioManager.get_stream(sound, true)
	p.bus = "SFX"
	p.position = at
	p.unit_size = unit
	p.max_distance = reach
	p.volume_db = -60.0
	add_child(p)
	return p


func on_engine(on: bool) -> void:
	if on:
		AudioManager.play_sfx_3d("partida", _car.global_position, -6.0, 1.3 if _moto else 1.0, 40.0)
		_off_t = 0.0
	_play(_low, on)
	_play(_high, on)
	_play(_roll, on)
	_play(_skid, on)
	if not on:
		honk(false)


func on_siren(mode: int) -> void:
	if _siren != null:
		_siren.volume_db = -2.0
		_play(_siren, mode == Vehicle.Siren.SOUND)


func honk(on: bool) -> void:
	_horn.volume_db = -2.0
	_play(_horn, on)


func is_honking() -> bool:
	return _horn.playing


func on_crash(strength: float) -> void:
	if _hit_t > 0.0:
		return
	_hit_t = 0.25
	var heavy := strength > 7.0
	AudioManager.play_sfx_3d("batida_forte" if heavy else "batida_leve", _car.global_position + Vector3(0, 0.6, 0),
		clampf(-12.0 + strength * 1.4, -12.0, 3.0), randf_range(0.9, 1.1), 90.0)


func _play(p: AudioStreamPlayer3D, on: bool) -> void:
	if p.stream == null or p.playing == on:
		return
	if on:
		p.play()
	else:
		p.stop()


func _process(delta: float) -> void:
	_hit_t = maxf(0.0, _hit_t - delta)
	if _scrape != null:
		var rub := _car.scraping()
		_play(_scrape, rub > 0.7)
		_scrape.volume_db = linear_to_db(clampf(rub / 8.0, 0.08, 1.0))
		_scrape.pitch_scale = clampf(0.72 + rub / 32.0, 0.72, 1.3)
	if not _car.engine_on:
		return
	var rpm := maxf(_car.engine.rpm, 500.0)
	if _moto:
		rpm = maxf(remap(rpm, Drivetrain.IDLE, _car.engine.redline, MOTO_IDLE, _car.engine.redline), 900.0)
	var load := _car.engine.load
	# do grave ao agudo conforme o giro; acelerando, mais alto
	var mix := smoothstep(_swap.x, _swap.y, rpm)
	_low.pitch_scale = clampf(rpm / _made.x, 0.4, 2.6)
	_high.pitch_scale = clampf(rpm / _made.y, 0.35, 2.0)
	_low.volume_db = linear_to_db(maxf(cos(mix * PI * 0.5) * lerpf(0.4, 0.8, load), 0.001))
	_high.volume_db = linear_to_db(maxf(sin(mix * PI * 0.5) * lerpf(0.28, 0.85, load), 0.001))
	var fast := absf(_car.speed)
	_roll.pitch_scale = clampf(0.6 + fast / 40.0, 0.5, 1.8)
	_roll.volume_db = linear_to_db(maxf(clampf(fast / 34.0, 0.0, 1.0) * (0.5 if _car.airborne <= 0.0 else 0.1), 0.001))
	var sliding := _car.slip if _car.surface in ["asfalto", "calcada"] else 0.0
	_skid_now = lerpf(_skid_now, smoothstep(0.25, 0.9, sliding), 1.0 - exp(-12.0 * delta))
	_skid.volume_db = linear_to_db(maxf(_skid_now * 0.7, 0.001))
	_skid.pitch_scale = clampf(0.85 + fast / 90.0, 0.8, 1.3)
