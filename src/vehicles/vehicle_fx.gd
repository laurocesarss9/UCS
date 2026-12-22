class_name VehicleFx
extends Node3D
## Fumaça de pneu, poeira, motor quente e marcas de derrapagem no chão. Só trabalha com o carro em movimento.

const SKID_FROM := 0.42              # deslize do pneu a partir do qual marca o asfalto
const SMOKE_FROM := 0.62

var _car: Vehicle
var _tires: Array[CPUParticles3D] = []
var _hood: CPUParticles3D
var _marks: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]   # última marca de cada roda
var _enabled := true

static var _puff: GradientTexture2D


func setup(car: Vehicle) -> void:
	name = "Efeitos"
	_car = car
	_enabled = int(Settings.profile.get("rain_particles", 1000)) > 0
	for i: int in [2, 3]:
		var p := _emitter(26, 1.1, Color(0.82, 0.82, 0.82, 0.5))
		p.position = car.wheels[i].at + Vector3(0, -car.wheels[i].radius + 0.05, 0)
		p.direction = Vector3(0, 0.6, 1)
		p.spread = 28.0
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.6
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.0
		_tires.append(p)
	_hood = _emitter(30, 2.2, Color(0.75, 0.75, 0.75, 0.42))
	_hood.position = Vector3(0, 0.95, -car.dims.z * 0.5 + 0.5)
	_hood.direction = Vector3.UP
	_hood.spread = 14.0
	_hood.initial_velocity_min = 0.7
	_hood.initial_velocity_max = 1.4
	_hood.scale_amount_min = 0.35
	_hood.scale_amount_max = 0.8


func _emitter(amount: int, life: float, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.gravity = Vector3(0, 0.7, 0)
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.color = tint
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_texture()
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static func _puff_texture() -> GradientTexture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.75))
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.45, Color(1, 1, 1, 0.4))
		_puff = GradientTexture2D.new()
		_puff.gradient = g
		_puff.width = 64
		_puff.height = 64
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
	return _puff


## Motor ferido: vapor claro e, no fim, fumaça escura.
func set_condition(k: float) -> void:
	_hood.emitting = _enabled and k < 0.38
	_hood.color = Color(0.8, 0.8, 0.8, 0.35).lerp(Color(0.13, 0.12, 0.12, 0.6), clampf((0.3 - k) / 0.25, 0.0, 1.0))


func _physics_process(_delta: float) -> void:
	if _car == null or _car.is_parked():
		_stop()
		return
	var soft := _car.surface in ["terra", "areia"]
	for k in 2:
		var w := _car.wheels[2 + k]
		var dust := soft and absf(_car.speed) > 4.0
		_tires[k].emitting = _enabled and w.grounded and (dust or w.slip > SMOKE_FROM)
		_tires[k].color = Color(0.72, 0.62, 0.45, 0.45) if soft else Color(0.84, 0.84, 0.84, 0.42)
	if soft:
		return
	for i in 4:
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
