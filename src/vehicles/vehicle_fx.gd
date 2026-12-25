class_name VehicleFx
extends Node3D
## Fumaça de pneu, poeira, motor quente e marcas de derrapagem no chão. Só trabalha com o carro em movimento.

const SKID_FROM := 0.42              # deslize do pneu a partir do qual marca o asfalto
const SMOKE_FROM := 0.62
const SMOKE := Color(0.84, 0.84, 0.84, 0.3)
const DUST := Color(0.72, 0.62, 0.45, 0.36)

var _car: Vehicle
var _tires: Array[CPUParticles3D] = []
var _hood: CPUParticles3D
var _marks: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]   # última marca de cada roda
var _tracks := PackedInt32Array()    # rodas que riscam o chão, da frente para trás (Vehicle.tracks)
var _rear := PackedInt32Array()      # ... e, dessas, as de trás: as que soltam fumaça e poeira
var _enabled := true
var _puffs := Puff.material()


func setup(car: Vehicle) -> void:
	name = "Efeitos"
	_car = car
	_enabled = int(Settings.profile.get("rain_particles", 1000)) > 0
	_tracks = car.tracks()
	for i in _tracks:
		if i >= 2:
			_rear.append(i)
	for i in _rear:
		var p := Puff.emitter(_puffs, 34, 1.4, SMOKE)
		p.position = car.wheels[i].at + Vector3(0, -car.wheels[i].radius + 0.05, 0)
		p.direction = Vector3(0, 0.6, 1)
		p.spread = 28.0
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.6
		p.scale_amount_min = 1.2
		p.scale_amount_max = 2.1
		add_child(p)
		_tires.append(p)
	_hood = Puff.emitter(_puffs, 30, 2.2, Color(0.75, 0.75, 0.75, 0.42))
	_hood.position = car.engine_spot()
	_hood.direction = Vector3.UP
	_hood.spread = 14.0
	_hood.initial_velocity_min = 0.7
	_hood.initial_velocity_max = 1.4
	_hood.scale_amount_min = 0.35
	_hood.scale_amount_max = 0.8
	add_child(_hood)


## Motor ferido: vapor claro e, no fim, fumaça escura.
func set_condition(k: float) -> void:
	_hood.emitting = _enabled and k < 0.38
	_hood.color = Color(0.8, 0.8, 0.8, 0.35).lerp(Color(0.13, 0.12, 0.12, 0.6), clampf((0.3 - k) / 0.25, 0.0, 1.0))


func _physics_process(_delta: float) -> void:
	if _car == null or _car.is_parked() and (not _car.led or _car.slip < 0.05 and _marks[0] == Vector3.INF):
		_stop()
		return
	var soft := _car.surface in ["terra", "areia"]
	_puffs.set_shader_parameter("ground", _car.global_position.y)
	for k in _rear.size():
		var w := _car.wheels[_rear[k]]
		var dust := soft and absf(_car.speed) > 4.0
		_tires[k].emitting = _enabled and w.grounded and (dust or w.slip > SMOKE_FROM)
		_tires[k].color = DUST if soft else SMOKE
	if soft:
		return
	for i in _tracks:
		var w := _car.wheels[i]
		if not w.grounded or w.slip < SKID_FROM:
			_marks[i] = Vector3.INF
			continue
		var from := _marks[i]
		if from.is_finite():
			if from.distance_to(w.contact) < 0.3:
				continue
			if from.distance_to(w.contact) < 3.0:
				SkidMarks.of(_car).add(from, w.contact, w.normal, float(_car.model.form.wheel[1]) * 0.8, clampf(w.slip, 0.0, 1.0))
		_marks[i] = w.contact


func _stop() -> void:
	for p in _tires:
		p.emitting = false
	_marks.fill(Vector3.INF)
