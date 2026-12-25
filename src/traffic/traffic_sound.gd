class_name TrafficSound
extends Node3D
## O som dos carros do trânsito: motor e pneus dos que passam mais perto de quem ouve, tantos quantos o perfil de
## qualidade permite (`car_voices`). O tom do motor segue as marchas e cai quando o carro passa, como na rua.

const REACH := 62.0
const CHOOSE_EVERY := 0.2
const FADE := 3.2
const IDLE := 780.0
const RECORDED := VehicleAudio.LOW_RPM
const FLAT_OUT := Vector2(2650.0, 6400.0)      # o giro mais alto a que chegam: carro e moto
const GEARS := [0.0, 4.6, 9.4, 15.0, 22.0]     # a que velocidade entra cada marcha (m/s)
const SOUND_SPEED := 343.0


## Um par de alto-falantes emprestado ao carro que está passando.
class Voice:
	var car: TrafficCar = null
	var motor := AudioStreamPlayer3D.new()
	var roll := AudioStreamPlayer3D.new()
	var heavy := false
	var bike := false
	var rpm := IDLE
	var k := 0.0
	var gone := false
	var away := 0.0                             # distância até quem ouve no quadro anterior


var traffic: Traffic
var voices: Array[Voice] = []

var _t := 0.0


func setup(t: Traffic) -> void:
	name = "SomDoTransito"
	traffic = t
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	EventBus.settings_changed.connect(_apply_profile)
	_apply_profile()


func _apply_profile() -> void:
	var n := int(Settings.profile.get("car_voices", 6))
	while voices.size() > n:
		var v: Voice = voices.pop_back()
		v.motor.queue_free()
		v.roll.queue_free()
	while voices.size() < n:
		var v := Voice.new()
		_speaker(v.motor, 5.0)
		_speaker(v.roll, 4.0)
		v.roll.stream = AudioManager.get_stream("rodagem", true)
		voices.append(v)


func _speaker(p: AudioStreamPlayer3D, unit: float) -> void:
	p.bus = "SFX"
	p.unit_size = unit
	p.max_distance = REACH + 8.0
	p.volume_db = -60.0
	add_child(p)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or voices.is_empty():
		return
	var ear := cam.global_position
	_t -= delta
	if _t <= 0.0:
		_t = CHOOSE_EVERY
		_choose(ear)
	for v in voices:
		if v.car != null:
			_play(v, ear, delta)


## Quem está mais perto ganha voz. Ônibus se ouve de mais longe; quem foi solto na física já tem o som dele.
func _choose(ear: Vector3) -> void:
	var near: Array = []
	for c in traffic.cars:
		if c.body.awake != null:
			continue
		var d := c.position().distance_to(ear) * (0.7 if c.long else 1.0)
		if d < REACH:
			near.append([d, c])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), voices.size()))
	var want := near.map(func(e: Array) -> TrafficCar: return e[1])
	for v in voices:
		v.gone = not want.has(v.car)
		if v.car != null and not v.gone:
			want.erase(v.car)
	for v in voices:
		if v.car == null and not want.is_empty():
			_lend(v, want.pop_front(), ear)


func _lend(v: Voice, c: TrafficCar, ear: Vector3) -> void:
	v.car = c
	v.gone = false
	v.k = 0.0
	v.rpm = _rpm_of(c)
	v.away = c.position().distance_to(ear)
	v.heavy = c.long
	v.bike = c.bike
	v.motor.stream = AudioManager.get_stream("motor_diesel" if c.long or c.kind in ["van", "picape", "ambulancia"] else ("motor_moto" if c.bike else "motor_baixo"), true)
	for p: AudioStreamPlayer3D in [v.motor, v.roll]:
		if p.stream != null:
			p.global_position = c.position() + Vector3(0, 0.6, 0)
			p.play(randf() * p.stream.get_length())


## O giro que o motor teria: sobe dentro de cada marcha e cai na troca; em ponto morto, quando parado.
static func _rpm_of(c: TrafficCar) -> float:
	var g := 0
	while g < GEARS.size() - 2 and c.v >= GEARS[g + 1]:
		g += 1
	var k := clampf((c.v - GEARS[g]) / (GEARS[g + 1] - GEARS[g]), 0.0, 1.0)
	var pull := clampf(c.a / 1.4, 0.0, 1.0)
	var low := IDLE if g == 0 else lerpf(1120.0, 1500.0, pull)
	var rpm := lerpf(low, lerpf(1750.0, FLAT_OUT.x, pull), k)
	return remap(rpm, IDLE, FLAT_OUT.x, VehicleAudio.MOTO_IDLE, FLAT_OUT.y) if c.bike else rpm


func _play(v: Voice, ear: Vector3, delta: float) -> void:
	var c := v.car
	v.k = move_toward(v.k, 0.0 if v.gone else 1.0, delta * FADE)
	if v.gone and v.k <= 0.0:
		v.motor.stop()
		v.roll.stop()
		v.car = null
		return
	var at := c.position() + Vector3(0, 0.6, 0)
	var d := at.distance_to(ear)
	# chegando, mais agudo; indo embora, mais grave (um corte de câmera não conta)
	var closing := (v.away - d) / maxf(delta, 0.001)
	var shift := 1.0 + closing / SOUND_SPEED if absf(closing) < 70.0 else 1.0
	v.away = d
	v.rpm = lerpf(v.rpm, _rpm_of(c), 1.0 - exp(-7.0 * delta))
	var pull := clampf(c.a / 1.4, 0.0, 1.0)
	v.motor.global_position = at
	v.motor.pitch_scale = clampf(v.rpm / (VehicleAudio.MOTO.x if v.bike else RECORDED) * (0.62 if v.heavy else 1.0) * shift, 0.3, 2.4)
	v.motor.volume_db = linear_to_db(maxf(v.k * lerpf(0.2, 0.5, pull) * (1.7 if v.heavy else (1.3 if v.bike else 1.0)), 0.001))
	var wet := Weather.wet_at(at)
	v.roll.global_position = at
	v.roll.pitch_scale = clampf((0.6 + c.v / 38.0) * (1.0 + wet * 0.25) * shift, 0.4, 2.0)
	v.roll.volume_db = linear_to_db(maxf(v.k * clampf(c.v / 24.0, 0.0, 1.0) * (0.5 + wet * 0.35), 0.001))
