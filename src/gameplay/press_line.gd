class_name PressLine
extends Node3D
## A prensa de um ferro-velho e a fila de carros que ela engole (peça "press" de um plano, com "line"): a tampa que desce, os
## carros que andam na esteira, a fumaça, o barulho e o botão que desliga. Parada, é só cenário. A história a liga, sabe
## por `advanced` quanto falta para a vez do carro que não pode entrar (o último: há alguém no porta-malas) e o que houve
## com ele: alguém desligou a tempo (`stopped`) ou a tampa chegou a descer (`too_late`; ela mesma para no susto, antes do
## pior). Parada, a esteira tira de baixo da tampa o carro que já tinha entrado, e o porta-malas se abre com E.

signal advanced(left: int)           # a fila andou: quantos carros ainda entram antes do último (0: é a vez dele)
signal stopped(by: String)           # quem desligou
signal too_late()
signal boot_opened()

enum Phase {IDLE, WAIT, MOVE, CRUSH, HOLD, RAISE, HALT}

const PITCH := 4.5                   # de um carro ao próximo, na esteira (m)
const FIRST := -4.95                 # o primeiro da fila; dentro da prensa é zero
const FACING := Basis(Vector3.UP, PI)      # entram de frente: o porta-malas do último fica na ponta da esteira
const BED := 0.6                     # altura da esteira (m)
const HINGE := Vector3(0.0, 1.98, 2.55)
const LID := 5.0
const OPEN := 1.1                    # quanto a tampa levanta (rad)
const FOOT := Vector3(1.72, 0.3, -1.1)     # onde nasce cada braço
const GRIP := 2.3                    # onde ele segura a tampa, a partir da dobradiça (m)
const TIMES := {Phase.MOVE: 4.2, Phase.CRUSH: 3.4, Phase.HOLD: 0.9, Phase.RAISE: 2.4}
const BACK := 1.1                    # a esteira de ré (m/s)
const SCARE := 0.42                  # até onde a tampa desce sobre o último carro
const KNOCK := Vector2(3.5, 6.5)     # de quanto em quanto tempo quem está preso bate na lataria (s)
const HEARD := 95.0                  # até onde se ouve (m)
const PANEL := Vector3(2.96, 1.05, 1.0)
const BOOT_HINGE := Vector3(0.0, 0.67, 1.2)       # no carro, perto do vidro de trás que não existe mais
const BOOT_OPEN := -1.25

var line_id := ""
var phase := Phase.IDLE
var held := false                    # o tempo parou (conversa, cena)
var rider := false                   # há alguém dentro do último carro
var sealed := false:                 # ainda não é hora de abrir o porta-malas (a operação não acabou)
	set(v):
		sealed = v
		_refresh_hatch()
var cars: Array[StaticBody3D] = []   # na ordem de entrada; o último é o que não pode entrar
var last: StaticBody3D
var switch: Interactable
var hatch: Interactable              # abrir o último carro

var _def: Dictionary = {}
var _wait := 9.0
var _spin := false                   # só a tampa sobe e desce: a fila não anda (o que se vê por cima do muro)
var _t := 0.0
var _limit := 0.0
var _lid: MeshInstance3D
var _arms: Array[Array] = []         # [camisa, haste] de cada lado
var _lamp: StandardMaterial3D
var _smoke: CPUParticles3D
var _motor: AudioStreamPlayer3D
var _swallowed: StaticBody3D         # o que está dentro da prensa
var _slots: PackedFloat32Array = []  # onde cada um estava ao começar a andar
var _boot: MeshInstance3D            # a tampa do porta-malas do último
var _boot_open := 0.0                # para onde ela vai (0 fechada, 1 aberta)
var _knock_t := 0.0
var _shake := 0.0
var _rng := RandomNumberGenerator.new()


## `piece`: a peça do mapa ({pos, yaw, color, line: {id, cars, rescue, prompt}}).
func setup(piece: Dictionary) -> void:
	_def = piece.line
	line_id = String(_def.id)
	name = "Prensa"
	transform = Transform3D(Basis(Vector3.UP, float(piece.yaw)), piece.pos)
	_rng.seed = hash(line_id)
	_build(Util.color(String(piece.color)))
	reset()


func _ready() -> void:
	set_physics_process(false)


# ------------------------------------------------------------------ comandos

## Fila completa, tampa no alto, motor desligado.
func reset() -> void:
	_quiet()
	phase = Phase.IDLE
	held = false
	rider = false
	_spin = false
	_t = 0.0
	_swallowed = null
	_shake = 0.0
	_boot_open = 0.0
	_boot.rotation.x = 0.0
	for k in cars.size():
		_put(cars[k], FIRST - k * PITCH)
	_set_lid(1.0)
	switch.enabled = false
	sealed = false
	set_physics_process(false)


## Liga: depois de `lead` segundos o primeiro carro entra, e entre um e outro passam `wait`. Com `idle`, só a tampa trabalha.
func run(lead: float, wait: float, idle: bool = false) -> void:
	reset()
	_wait = wait
	_spin = idle
	rider = not idle
	_knock_t = KNOCK.x
	switch.enabled = not idle
	_motor.play()
	_smoke.emitting = int(Settings.profile.get("rain_particles", 1000)) > 0
	_enter(Phase.WAIT, lead)
	set_physics_process(true)


## Desligada, com o último carro esperando na esteira (jogo continuado depois da operação).
func leave_stopped(entered: int, with_rider: bool) -> void:
	reset()
	for k in cars.size():
		if k < entered:
			cars[k].visible = false
			_set_solid(cars[k], false)
		else:
			_put(cars[k], FIRST - (k - entered) * PITCH)
	phase = Phase.HALT
	rider = with_rider
	_refresh_hatch()
	_knock_t = KNOCK.x
	if not with_rider:
		_boot_open = 1.0
		_boot.rotation.x = BOOT_OPEN
	set_physics_process(with_rider)


## Alguém desliga. Devolve false se já estava parada.
func stop(by: String) -> bool:
	if not is_running():
		return false
	_quiet()
	AudioManager.play_sfx_3d("prensa_para", global_position + Vector3.UP, 2.0, 1.0, HEARD)
	phase = Phase.HALT
	_t = 0.0
	_refresh_hatch()
	stopped.emit(by)
	return true


## O porta-malas se oferece com a prensa parada e o carro fora dela.
func _refresh_hatch() -> void:
	hatch.enabled = rider and not sealed and phase == Phase.HALT and last.position.z <= FIRST + 0.01


func is_running() -> bool:
	return phase not in [Phase.IDLE, Phase.HALT]


## Abre o porta-malas do último: quem estava lá dentro não bate mais.
func open_boot() -> void:
	if _boot_open > 0.0:
		return
	rider = false
	hatch.enabled = false
	last.basis = FACING
	_boot_open = 1.0
	AudioManager.play_sfx_3d("carro_porta_abre", _boot.global_position, 2.0, 0.8)
	set_physics_process(true)
	boot_opened.emit()


## Onde se senta quem estava no porta-malas: na beirada, com as pernas para o lado de fora da esteira.
func rider_spot() -> Transform3D:
	return last.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.26, 1.98))


## Quantos carros já entraram.
func entered() -> int:
	return cars.size() - 1 - left()


## Quantos carros ainda entram antes do último (0: é a vez dele).
func left() -> int:
	return maxi(0, _waiting().size() - 1)


## Segundos até a tampa descer sobre o último carro, se ninguém desligar.
func time_left() -> float:
	if not is_running() or _spin:
		return INF
	var cycle := 0.0
	for p: int in TIMES:
		cycle += float(TIMES[p])
	var rest := _limit - _t
	var ahead := left()
	match phase:
		Phase.MOVE:
			if _waiting().is_empty():
				return rest                      # é o último que está entrando
			rest += float(TIMES[Phase.CRUSH]) + float(TIMES[Phase.HOLD]) + float(TIMES[Phase.RAISE]) + _wait
		Phase.CRUSH:
			if _swallowed == last:
				return 0.0
			rest += float(TIMES[Phase.HOLD]) + float(TIMES[Phase.RAISE]) + _wait
		Phase.HOLD:
			rest += float(TIMES[Phase.RAISE]) + _wait
		Phase.RAISE:
			rest += _wait
	return maxf(rest, 0.0) + ahead * (cycle + _wait) + float(TIMES[Phase.MOVE])


## Onde fica o botão, para quem precisa chegar até ele.
func get_interaction_point() -> Vector3:
	return to_global(PANEL)


# ------------------------------------------------------------------ andamento

func _physics_process(delta: float) -> void:
	if held or DialogueManager.active_id != "" or phase != Phase.HALT and _is_someone_on():
		return
	_t += delta
	if rider:
		_knock(delta)
	if phase == Phase.HALT:
		_set_lid(move_toward(_lid_amount(), 1.0, delta * 0.45))
		_boot.rotation.x = move_toward(_boot.rotation.x, BOOT_OPEN * _boot_open, delta * 3.2)
		var out := last.position.z > FIRST
		if out and _lid_amount() > 0.85:
			_put(last, maxf(FIRST, last.position.z - BACK * delta))
		_refresh_hatch()
		if not rider and not out and _lid_amount() >= 1.0 and is_equal_approx(_boot.rotation.x, BOOT_OPEN * _boot_open):
			set_physics_process(false)
		return
	var k := clampf(_t / maxf(_limit, 0.01), 0.0, 1.0)
	match phase:
		Phase.WAIT:
			if k >= 1.0:
				_next()
		Phase.MOVE:
			_roll(smoothstep(0.0, 1.0, k))
			if k >= 1.0:
				_arrived()
		Phase.CRUSH:
			_set_lid(1.0 - k * k * (3.0 - 2.0 * k))
			_flatten(1.0 - _lid_amount())
			if _swallowed == last and _lid_amount() <= 1.0 - SCARE:
				_scare()
			elif k >= 1.0:
				_enter(Phase.HOLD)
		Phase.HOLD:
			if k >= 1.0:
				if _swallowed != null:
					_swallowed.visible = false
					_swallowed = null
				_enter(Phase.RAISE)
		Phase.RAISE:
			_set_lid(smoothstep(0.0, 1.0, k))
			if k >= 1.0:
				_enter(Phase.WAIT, _wait)
	_lamp.emission_energy_multiplier = 2.4 if fmod(Time.get_ticks_msec() * 0.001, 0.9) < 0.45 else 0.2


## Ventura subiu na esteira: ninguém desce a tampa com um policial ali em cima.
func _is_someone_on() -> bool:
	var who := WorldRegistry.player
	if who == null:
		return false
	var p := to_local(who.global_position)
	return absf(p.x) < 1.35 and p.y > BED * 0.5 and p.y < 3.0 and p.z < 2.7 and p.z > FIRST - cars.size() * PITCH


func _enter(p: Phase, seconds: float = -1.0) -> void:
	phase = p
	_t = 0.0
	_limit = seconds if seconds >= 0.0 else float(TIMES[p])
	if p == Phase.CRUSH:
		AudioManager.play_sfx_3d("prensa_fecha", global_position + Vector3.UP, 4.0, _rng.randf_range(0.95, 1.05), HEARD)


## Os carros que ainda estão na esteira.
func _waiting() -> Array[StaticBody3D]:
	return cars.filter(func(c: StaticBody3D) -> bool: return c.visible and c != _swallowed)


func _next() -> void:
	if _spin:
		_enter(Phase.CRUSH)
		return
	_slots.clear()
	for c in _waiting():
		_slots.append(c.position.z)
	_swallowed = _waiting()[0]
	_enter(Phase.MOVE)


func _roll(k: float) -> void:
	var on := cars.filter(func(c: StaticBody3D) -> bool: return c.visible)
	for i in on.size():
		var to := 0.0 if i == 0 else FIRST - (i - 1) * PITCH
		_put(on[i], lerpf(_slots[i], to, k))


func _arrived() -> void:
	if _swallowed != last:
		_set_solid(_swallowed, false)
	_enter(Phase.CRUSH)
	advanced.emit(left())


func _flatten(k: float) -> void:
	if _swallowed != null and _swallowed != last:
		_swallowed.get_child(0).scale.y = lerpf(1.0, 0.3, k)


## A tampa tocou o teto do carro em que há alguém: o grito, e quem está no comando desliga no susto.
func _scare() -> void:
	too_late.emit()
	stop("susto")


## De dentro do carro batem na lataria, e ele balança.
func _knock(delta: float) -> void:
	_knock_t -= delta
	if _knock_t <= 0.0:
		_knock_t = _rng.randf_range(KNOCK.x, KNOCK.y)
		_shake = 1.0
		AudioManager.play_sfx_3d("lata_batida", last.global_position + Vector3.UP * 0.8, 2.0, _rng.randf_range(0.92, 1.08), 40.0)
	_shake = maxf(0.0, _shake - delta * 0.8)
	last.basis = FACING * Basis(Vector3.BACK, sin(Time.get_ticks_msec() * 0.034) * 0.013 * _shake)


func _quiet() -> void:
	_motor.stop()
	_smoke.emitting = false
	switch.enabled = false
	_lamp.emission_energy_multiplier = 0.0


# ------------------------------------------------------------------ peças

func _put(c: StaticBody3D, z: float) -> void:
	c.visible = true
	c.get_child(0).scale.y = 1.0
	c.transform = Transform3D(FACING, Vector3(0.0, BED, z))
	_set_solid(c, true)


func _set_solid(c: StaticBody3D, on: bool) -> void:
	c.collision_layer = 1 if on else 0


func _lid_amount() -> float:
	return _lid.rotation.x / OPEN


## A tampa (0 fechada, 1 no alto) e os braços que a seguram.
func _set_lid(k: float) -> void:
	_lid.rotation.x = OPEN * k
	var tip := HINGE + Basis(Vector3.RIGHT, _lid.rotation.x) * Vector3(0.0, 0.0, -GRIP)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var a := Vector3(FOOT.x * side, FOOT.y, FOOT.z)
		var b := Vector3(1.5 * side, tip.y, tip.z)
		var turn := Basis(Quaternion(Vector3.UP, (b - a).normalized()))
		(_arms[i][0] as Node3D).transform = Transform3D(turn, a)
		(_arms[i][1] as Node3D).transform = Transform3D(turn, b - turn.y * 2.4)


func _build(col: Color) -> void:
	var paint := Color(col.darkened(0.1), Materials.K_PLASTIC)
	var mb := MeshBuilder.new()
	mb.add_box(Vector3(-1.42, 0.0, -LID), Vector3(1.42, 0.2, 0.0), paint, Vector2.ZERO, true)
	for x: float in [-1.05, -0.35, 0.35, 1.05]:
		mb.add_box(Vector3(x - 0.07, 0.2, -LID + 0.1), Vector3(x + 0.07, 0.36, -0.1), Color(col.darkened(0.25), Materials.K_PLASTIC))
	for z: float in [-4.4, -3.3, -1.2]:          # o lado que esmaga, de aço gasto
		mb.add_box(Vector3(-1.3, -0.07, z - 0.3), Vector3(1.3, 0.0, z + 0.3), PortProps.STEEL.darkened(0.25), Vector2.ZERO, true)
	for k in 8:                          # a beirada zebrada: é o que se vê subir e descer de longe
		var x0 := -1.42 + k * 0.355
		mb.add_box(Vector3(x0, -0.06, -LID - 0.03), Vector3(x0 + 0.355, 0.3, -LID + 0.06), PortProps.YELLOW if k % 2 == 0 else PortProps.DARK,
			Vector2.ZERO, true)
	mb.add_box(Vector3(-1.62, -0.16, -GRIP - 0.12), Vector3(1.62, 0.02, -GRIP + 0.12), PortProps.STEEL, Vector2.ZERO, true)
	_lid = _piece(mb, "Tampa")
	_lid.position = HINGE
	for i in 2:
		var sleeve := MeshBuilder.new()
		sleeve.add_cylinder(Vector3.ZERO, 0.12, 0.12, 2.1, 10, PortProps.DARK)
		var rod := MeshBuilder.new()
		rod.add_cylinder(Vector3.ZERO, 0.065, 0.065, 2.4, 8, PortProps.STEEL)
		_arms.append([_piece(sleeve, "Braco%d" % i), _piece(rod, "Haste%d" % i)])
	var panel := MeshBuilder.new()
	panel.add_box(Vector3(-0.02, -0.26, -0.22), Vector3(0.03, 0.26, 0.22), Color(0.2, 0.21, 0.22, Materials.K_PLASTIC), Vector2.ZERO, true)
	panel.add_tube(Vector3(0.03, -0.02, 0.0), Vector3(0.09, -0.02, 0.0), 0.05, 0.05, 12, Color(0.85, 0.07, 0.05, Materials.K_PLASTIC))
	panel.add_tube(Vector3(0.09, -0.02, 0.0), Vector3(0.12, -0.02, 0.0), 0.1, 0.085, 14, Color(0.85, 0.07, 0.05, Materials.K_PLASTIC))
	_piece(panel, "Painel").position = PANEL
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Color(0.9, 0.45, 0.05)
	_lamp.emission_enabled = true
	_lamp.emission = Color(1.0, 0.5, 0.05)
	_lamp.emission_energy_multiplier = 0.0
	var globe := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.12
	ball.height = 0.26
	ball.radial_segments = 12
	ball.rings = 6
	globe.mesh = ball
	globe.material_override = _lamp
	globe.position = Vector3(2.6, 1.62, 1.0)
	add_child(globe)
	var colors: Array = _def.cars
	for k in colors.size():
		cars.append(_car(Util.color(String(colors[k])), k, k == colors.size() - 1))
	last = cars[-1]
	var tint := YardProps.paint(Util.color(String(colors[-1])), Materials.K_MATTE)
	var cover := MeshBuilder.new()
	cover.add_box(Vector3(-0.83, -0.02, -0.02), Vector3(0.83, 0.02, 0.78), tint, Vector2.ZERO, true)
	cover.add_box(Vector3(-0.83, -0.14, 0.74), Vector3(0.83, 0.02, 0.78), tint, Vector2.ZERO, true)
	_boot = _piece(cover, "TampaDoPortaMalas")
	_boot.reparent(last, false)
	_boot.position = BOOT_HINGE
	hatch = Interactable.create(String(_def.rescue), String(_def.prompt), 1.0)
	hatch.position = Vector3(0.0, 0.75, 1.7)
	hatch.max_angle_deg = 100.0
	hatch.ignore_body = last
	hatch.interacted.connect(func(_by: Node) -> void: open_boot())
	last.add_child(hatch)
	WorldRegistry.register_entity(String(_def.rescue), last)
	switch = Interactable.create(line_id, "Desligar a prensa", 0.9)
	switch.position = PANEL + Vector3(0.1, 0.0, 0.0)
	switch.max_angle_deg = 100.0
	switch.interacted.connect(func(_by: Node) -> void: stop("ventura"))
	add_child(switch)
	WorldRegistry.register_entity(line_id, self)
	# ninguém entra na boca da prensa pela esteira
	var mouth := StaticBody3D.new()
	mouth.collision_layer = 1
	mouth.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.8, 1.6, 0.1)
	cs.shape = box
	cs.position = Vector3(0, 1.4, 2.4)
	mouth.add_child(cs)
	add_child(mouth)
	_smoke = Puff.emitter(Puff.material(), 60, 5.2, Color(0.13, 0.12, 0.115, 0.85))
	_smoke.position = Vector3(2.35, PortProps.PRESS_STACK + 0.1, 2.0)
	_smoke.direction = Vector3.UP
	_smoke.spread = 9.0
	_smoke.initial_velocity_min = 2.2
	_smoke.initial_velocity_max = 3.4
	_smoke.scale_amount_min = 1.2
	_smoke.scale_amount_max = 2.6
	add_child(_smoke)
	_motor = AudioStreamPlayer3D.new()
	_motor.stream = AudioManager.get_stream("prensa_motor", true)
	_motor.bus = "SFX"
	_motor.max_distance = HEARD
	_motor.unit_size = 9.0
	_motor.position = Vector3(2.35, 1.2, 1.4)
	add_child(_motor)


func _piece(mb: MeshBuilder, title: String) -> MeshInstance3D:
	var mi := mb.to_instance(Materials.get_material("prop"), title)
	CellBatcher.configure_instance(mi, "prop", clampf(float(Settings.profile.get("detail_distance", 200.0)) / 200.0, 0.3, 1.5))
	add_child(mi)
	return mi


## Uma carcaça de carro como as do pátio, solta para andar na esteira.
func _car(col: Color, k: int, fresh: bool) -> StaticBody3D:
	var b := CellBatcher.new()
	b.single = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([line_id, k])
	YardProps.shell(b, Transform3D.IDENTITY, col, rng, fresh)
	var data := b.extract()
	var body := StaticBody3D.new()
	body.name = "Carro%d" % k
	body.collision_layer = 1
	body.collision_mask = 0
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data.meshes["prop"][0])
	mesh.surface_set_material(0, Materials.get_material("prop"))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	CellBatcher.configure_instance(mi, "prop", clampf(float(Settings.profile.get("detail_distance", 200.0)) / 200.0, 0.3, 1.5))
	body.add_child(mi)
	for s: Array in CellBatcher.make_shapes(data.shapes):
		var cs := CollisionShape3D.new()
		cs.shape = s[0]
		cs.transform = s[1]
		body.add_child(cs)
	add_child(body)
	return body
