class_name VehicleVisual
extends Node3D
## A parte visível de um veículo dirigível: carroceria, portas que abrem, rodas que giram e esterçam, volante,
## luzes e amassados. Perto da câmera mostra a malha completa; de longe, as malhas leves da frota.

const DIAL_TOP := 55.6              # velocidade no fim do mostrador (200 km/h, em m/s)
const Detail := CarBody.Detail
const Part := CarShell.Part
const HERO_RANGE := 32.0             # até aqui, a malha completa (vezes a escala do perfil de qualidade)
const MID_RANGE := 100.0
const LOD_EVERY := 0.2
const DOOR_OPEN := 1.12              # rad
const DOOR_RATE := 3.6
const WINDOW_RATE := 1.1             # vidro da porta: desce em pouco menos de um segundo
const LEAF_RATE := 1.2               # portas do ônibus: abrem em menos de um segundo
const STEER_TURN := 1.5              # giro do volante com as rodas no batente (rad)
const MAX_DENTS := 8
const MAX_PUSH := 0.26               # o mais fundo que um amassado chega (m)

var lights := 0:
	set(v):
		if v != lights:
			lights = v
			_apply_lights()
var fx: VehicleFx

var _car: Vehicle
var _kit: Dictionary
var _paint: ShaderMaterial
var _glass: ShaderMaterial
var _hero := Node3D.new()
var _far := MeshInstance3D.new()
var _doors: Dictionary = {}          # Part -> {pivot, now, want, side, pane?, down, to}
var _wheels: Array[Node3D] = []
var _ring: Node3D
var _ring_basis := Basis.IDENTITY
var _spot: SpotLight3D
var _beacons: Array[OmniLight3D] = []
var _clock := 0.0
var _spin := 0.0
var _lod_t := 0.0
var _level := -1
var _dents: Array[Dictionary] = []   # {at, push, radius}
var _leaves := 0.0                   # portas do ônibus: quanto estão abertas e quanto deviam estar
var _leaves_to := 0.0

static var _plain: ShaderMaterial    # rodas e volante: sem amassado, igual para todos os carros


func setup(car: Vehicle, kit: Dictionary) -> void:
	name = "Visual"
	_car = car
	_kit = kit
	_paint = VehicleCatalog.paint_material(car.kind, car.color, car.plate)
	_glass = VehicleCatalog.glass_material()
	if _plain == null:
		_plain = ShaderMaterial.new()
		_plain.shader = _paint.shader
	_hero.name = "Perto"
	add_child(_hero)
	_far.name = "Longe"
	add_child(_far)
	_part(_hero, Part.BODY, Vector3.ZERO)
	for part: int in kit.hinges:
		var at: Vector3 = kit.hinges[part]
		var pivot := Node3D.new()
		pivot.name = CarShell.PART_NAMES[part].capitalize()
		pivot.position = at
		_hero.add_child(pivot)
		_doors[part] = {"pivot": pivot, "now": 0.0, "want": 0.0, "side": signf(at.x), "pane": _part(pivot, part, at), "down": 0.0, "to": 0.0}
	for hub: Vector3 in kit.hubs:
		var pivot := Node3D.new()
		pivot.name = "Roda%d" % _wheels.size()
		pivot.position = hub
		_hero.add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = kit.wheel
		mi.material_override = _plain
		mi.rotation.y = PI if hub.x < 0.0 else 0.0
		pivot.add_child(mi)
		_wheels.append(pivot)
	if kit.has("steering"):
		_ring = Node3D.new()
		_ring.name = "Volante"
		_ring.transform = kit.steering_xf
		_ring_basis = (kit.steering_xf as Transform3D).basis
		_hero.add_child(_ring)
		var mi := MeshInstance3D.new()
		mi.mesh = kit.steering
		mi.material_override = _plain
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.add_child(mi)
	_far.material_override = _paint
	_add_lamps()
	fx = VehicleFx.new()
	add_child(fx)
	fx.setup(car)
	_set_level(0)


## Uma peça da carroceria. Devolve o vidro dela, se tiver.
func _part(parent: Node3D, part: int, offset: Vector3) -> MeshInstance3D:
	var pane: MeshInstance3D = null
	for pair: Array in [[_kit.solid, _paint], [_kit.glass, _glass]]:
		var list: Dictionary = pair[0]
		if not list.has(part):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = list[part]
		mi.material_override = pair[1]
		if pair[1] == _glass:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pane = mi
		mi.set_instance_shader_parameter("part_offset", offset)
		parent.add_child(mi)
	return pane


## Luzes de verdade: um facho pelos dois faróis e, nas viaturas e ambulâncias, os lados do giroflex (escondido na grade,
## o clarão sai da frente do carro).
func _add_lamps() -> void:
	var nose := -_car.dims.z * 0.5
	_spot = SpotLight3D.new()
	_spot.position = Vector3(0, 0.78, nose + 0.05)
	_spot.rotation.x = deg_to_rad(-4.0)
	_spot.light_color = Color(1.0, 0.95, 0.86)
	_spot.spot_range = 42.0
	_spot.spot_angle = 38.0
	_spot.spot_angle_attenuation = 1.6
	_spot.spot_attenuation = 0.75
	_spot.light_specular = 0.4
	_spot.light_energy = 0.0
	_spot.visible = false
	add_child(_spot)
	if not _car.has_siren():
		return
	var trim: Dictionary = _car.model.trim
	var red := Color(1.0, 0.1, 0.08)
	for k in 2:
		var o := OmniLight3D.new()
		o.light_color = red if k == 0 or _car.kind == "ambulancia" else Color(0.12, 0.3, 1.0)
		o.omni_range = 17.0
		o.omni_attenuation = 1.3
		o.light_specular = 0.6
		o.visible = false
		o.position = Vector3(-0.5 if k == 0 else 0.5, _car.dims.y + 0.32, float(trim.beacon_z)) if trim.has("beacon_z") else Vector3(-0.45 if k == 0 else 0.45, 0.7, nose - 0.7)
		add_child(o)
		_beacons.append(o)


# ------------------------------------------------------------------ movimento

## Acompanha a física: rodas (curso, esterço e giro) e volante.
func follow(_delta: float) -> void:
	rotation = Vector3.ZERO
	var list := _car.wheels
	for i in list.size():
		var w := list[i]
		_place_wheel(i, w.compression, w.steer, w.spin)
	_spin = list[2].spin
	_turn_ring(list[0].steer)


## Parado: rodas retas no curso de repouso.
func settle() -> void:
	rotation = Vector3.ZERO
	for i in _wheels.size():
		var w := _car.wheels[i]
		w.compression = 0.0
		w.slip = 0.0
		w.turning = 0.0
		_place_wheel(i, 0.0, w.steer, w.spin)


## Rodou `distance` metros sem física. `lean`: quanto a carroceria deita (rad), para fora da curva e para trás; as rodas
## continuam no chão.
func roll(distance: float, steer: float = 0.0, lean: Vector2 = Vector2.ZERO) -> void:
	rotation = Vector3(lean.y, 0.0, -lean.x)
	for i in _wheels.size():
		var w := _car.wheels[i]
		w.spin = fposmod(w.spin - distance / w.radius, TAU)
		w.steer = steer if w.front else 0.0
		_place_wheel(i, w.at.x * lean.x + w.at.z * lean.y, w.steer, w.spin)
	_spin = _car.wheels[2].spin
	_turn_ring(steer)


func _place_wheel(i: int, rise: float, steer: float, spin: float) -> void:
	var pivot := _wheels[i]
	pivot.position.y = _car.wheels[i].at.y + rise
	pivot.basis = Basis(Vector3.UP, steer) * Basis(Vector3.RIGHT, spin)


func _turn_ring(steer: float) -> void:
	if _ring != null:
		_ring.basis = _ring_basis * Basis(Vector3.UP, steer_angle(steer))
	_paint.set_shader_parameter("spin", _spin)
	_paint.set_shader_parameter("steer", steer)


## Punhos de quem segura o volante, no espaço do carro: as mãos giram com ele, um pouco menos.
func grips() -> Dictionary:
	if _ring == null:
		return {}
	var xf: Transform3D = _kit.steering_xf
	var turn := Basis(Vector3.UP, steer_angle(_car.wheels[0].steer) * 0.8)
	var back := Vector3(0, -0.012, 0.075)       # do aro até o punho, na direção de quem dirige
	return {
		"mao_e": xf * (turn * Vector3(-0.185, 0.02, -0.05)) + back + Vector3(-0.01, 0, 0),
		"mao_d": xf * (turn * Vector3(0.185, 0.02, -0.05)) + back + Vector3(0.01, 0, 0),
	}


## Giro do volante (rad) para um esterço das rodas.
static func steer_angle(steer: float) -> float:
	return steer / Vehicle.MAX_STEER * STEER_TURN


# ------------------------------------------------------------------ portas

func set_door(part: int, open: bool) -> void:
	if _doors.has(part):
		_doors[part].want = 1.0 if open else 0.0


func is_door_shut(part: int) -> bool:
	return not _doors.has(part) or _doors[part].now < 0.02


func door_amount(part: int) -> float:
	return float(_doors[part].now) if _doors.has(part) else 0.0


## Abaixa ou levanta o vidro de uma porta.
func set_window(part: int, open: bool) -> void:
	if _doors.has(part) and _doors[part].pane != null:
		_doors[part].to = 1.0 if open else 0.0


func is_window_down(part: int) -> bool:
	return _doors.has(part) and float(_doors[part].down) > 0.98


## O meio do peitoril da janela de uma porta, no espaço do carro.
func sill_of(part: int) -> Vector3:
	var pane: MeshInstance3D = _doors[part].pane
	var box := pane.mesh.get_aabb()
	var hinge := pane.get_parent() as Node3D
	return hinge.position + Vector3(box.get_center().x, box.position.y, box.get_center().z)


## O vidro desce para dentro da porta: some de cima para baixo, até a linha do peitoril.
func _slide_pane(d: Dictionary) -> void:
	var pane: MeshInstance3D = d.pane
	var k := maxf(1.0 - float(d.down), 0.001)
	var sill := pane.mesh.get_aabb().position.y
	pane.visible = k > 0.02
	pane.transform = Transform3D(Basis.from_scale(Vector3(1.0, k, 1.0)), Vector3(0.0, sill * (1.0 - k), 0.0))


## Portas do ônibus (as folhas dobram no sombreador). `now`: já começam abertas isto.
func open_leaves(on: bool, now: float = -1.0) -> void:
	_leaves_to = 1.0 if on else 0.0
	if now >= 0.0:
		_leaves = now
		_paint.set_shader_parameter("leaves", now)


## Porta que serve o assento `i` (`left`: do banco de trás, a da esquerda).
func door_of(i: int, left: bool = false) -> int:
	if i >= Vehicle.REAR_RIGHT:
		return Part.DOOR_RL if left or i == Vehicle.REAR_LEFT else Part.DOOR_RR
	return Part.DOOR_FL if _car.seat(i).x <= 0.0 else Part.DOOR_FR


func _process(delta: float) -> void:
	for part: int in _doors:
		var d: Dictionary = _doors[part]
		if d.now != d.want:
			d.now = move_toward(d.now, d.want, delta * DOOR_RATE)
			var k: float = d.now
			(d.pivot as Node3D).rotation.y = float(d.side) * DOOR_OPEN * k * k * (3.0 - 2.0 * k)
		if d.down != d.to:
			d.down = move_toward(d.down, d.to, delta * WINDOW_RATE)
			_slide_pane(d)
	if _leaves != _leaves_to:
		_leaves = move_toward(_leaves, _leaves_to, delta * LEAF_RATE)
		_paint.set_shader_parameter("leaves", smoothstep(0.0, 1.0, _leaves))
	_lod_t -= delta
	if _lod_t <= 0.0:
		_lod_t = LOD_EVERY
		_pick_level()
	if _car.driver != null:
		_paint.set_shader_parameter("dials", Vector3(clampf(_car.engine.rpm / _car.engine.redline, 0.0, 1.0), clampf(absf(_car.speed) / DIAL_TOP, 0.0, 1.0), 0.7))
	if lights & (Vehicle.Light.SIREN | Vehicle.Light.LEFT | Vehicle.Light.RIGHT):
		_clock = fmod(_clock + delta, 1000.0)
		_paint.set_shader_parameter("clock", _clock)
		if lights & Vehicle.Light.SIREN:
			var e := lerpf(1.6, 5.0, TimeOfDay.night)
			for k in _beacons.size():
				_beacons[k].light_energy = e * _siren_flash(_clock, k)


## O mesmo pisca do sombreador (siren_flash, em vehicle.gdshaderinc).
static func _siren_flash(t: float, side: int) -> float:
	var c := fposmod(t * 1.35 + side * 0.5, 1.0)
	return 1.0 if c <= 0.42 and fposmod(c * 9.5, 1.0) >= 0.3 else 0.0


func _apply_lights() -> void:
	_paint.set_shader_parameter("lights", lights)
	var head := lights & Vehicle.Light.HEAD != 0
	var profile := Settings.profile
	_spot.visible = head
	if head != Vehicle.lit.has(_car):
		if head:
			Vehicle.lit.append(_car)
		else:
			Vehicle.lit.erase(_car)
	_spot.light_energy = lerpf(1.2, 5.5, TimeOfDay.night) if head else 0.0
	_spot.shadow_enabled = head and _car.driver == WorldRegistry.player and _car.driver != null and bool(profile.get("car_light_shadows", false))
	for o in _beacons:
		o.visible = lights & Vehicle.Light.SIREN != 0 and bool(profile.get("car_beacons", true))


# ------------------------------------------------------------------ nível de detalhe

func _pick_level() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_visible_in_tree():
		return
	# zoom conta como chegar perto
	var d := cam.global_position.distance_to(global_position) * tan(deg_to_rad(cam.fov) * 0.5) / 0.7
	var scale := clampf(float(Settings.profile.get("detail_distance", 120.0)) / 160.0, 0.55, 1.4)
	var keep := 1.1 if _level == 0 else 1.0
	_set_level(0 if d < HERO_RANGE * scale * keep or _car.driver == WorldRegistry.player and _car.driver != null else (1 if d < MID_RANGE * scale else 2))


func _set_level(level: int) -> void:
	if level == _level:
		return
	_level = level
	_hero.visible = level == 0
	_far.visible = level > 0
	if level > 0:
		_far.mesh = VehicleCatalog.kit(_car.kind, Detail.MID if level == 1 else Detail.FAR).body


func is_near() -> bool:
	return _level == 0


# ------------------------------------------------------------------ avarias

## Amassa a lataria em volta de `at` (coordenadas do carro). Batidas perto de uma antiga a aprofundam.
func dent(at: Vector3, push: Vector3, radius: float) -> void:
	var near: Dictionary = {}
	var best := INF
	for d in _dents:
		var gap: float = (d.at as Vector3).distance_to(at)
		if gap < best:
			best = gap
			near = d
	if best < 0.4 or (_dents.size() >= MAX_DENTS and not near.is_empty()):
		near.push = ((near.push as Vector3) + push * 0.7).limit_length(MAX_PUSH)
		near.radius = minf(maxf(near.radius, radius) + 0.04, 1.0)
	else:
		_dents.append({"at": at, "push": push.limit_length(MAX_PUSH), "radius": radius})
	_push_dents()


func clear_dents() -> void:
	_dents.clear()
	_push_dents()


func dent_count() -> int:
	return _dents.size()


func _push_dents() -> void:
	var spots: Array[Vector4] = []
	var pushes: Array[Vector4] = []
	for d in _dents:
		var a: Vector3 = d.at
		var p: Vector3 = d.push
		spots.append(Vector4(a.x, a.y, a.z, d.radius))
		pushes.append(Vector4(p.x, p.y, p.z, 0.0))
	spots.resize(MAX_DENTS)
	pushes.resize(MAX_DENTS)
	for m: ShaderMaterial in [_paint, _glass]:
		m.set_shader_parameter("dent_count", _dents.size())
		m.set_shader_parameter("dents", spots)
		m.set_shader_parameter("dent_push", pushes)


func set_condition(k: float) -> void:
	fx.set_condition(k)


func set_dirt(k: float) -> void:
	_paint.set_shader_parameter("dirt", k)


func dents_to_array() -> Array:
	var out: Array = []
	for d in _dents:
		var a: Vector3 = d.at
		var p: Vector3 = d.push
		out.append([snappedf(a.x, 0.001), snappedf(a.y, 0.001), snappedf(a.z, 0.001), snappedf(p.x, 0.001), snappedf(p.y, 0.001),
			snappedf(p.z, 0.001), snappedf(d.radius, 0.001)])
	return out


func dents_from_array(list: Variant) -> void:
	_dents.clear()
	if list is Array:
		for e: Variant in list:
			if e is Array and (e as Array).size() == 7 and _dents.size() < MAX_DENTS:
				_dents.append({"at": Vector3(e[0], e[1], e[2]), "push": Vector3(e[3], e[4], e[5]).limit_length(MAX_PUSH), "radius": clampf(float(e[6]), 0.1, 1.0)})
	_push_dents()
