extends "res://tests/game_test.gd"
## Teste dos lugares que atendem Ventura (src/gameplay/health_care.gd): quem cai acorda no mais perto, e quem chega machucado
## sai inteiro. E da água da baía (src/gameplay/water_rescue.gd): quem cai do cais a pé volta pela escada, e a viatura, ao
## último chão firme.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/places_test.tscn [-- _socorro _curativo _nada ... moto]

const CASES := ["_socorro", "_curativo", "_nada", "_carro_na_agua"]
const EDGE_Z := -401.6                               # aqui a viatura vai reto até a água: entre a picape do peixe e um banco
const EDGES := [Vector3(997, 0.3, -610), Vector3(997, 0.3, EDGE_Z), Vector3(998, 0.3, -445), Vector3(998, 0.3, -349)]   # terminal, o vão entre os
                                                     # barcos e duas escadas: onde o cais não tem grade

var car: Vehicle


func _ready() -> void:
	tag = "lugares"
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("_"):
			only.append(a)
	if not await _start_shift(10.0):
		return
	car = session.entities.vehicle("moto_base_1" if "moto" in OS.get_cmdline_user_args() else GameSession.SHIFT_CAR)
	session.traffic.enabled = false
	session.traffic.restart()
	for test: String in CASES:
		if not only.is_empty() and not only.has(test):
			continue
		var t0 := Time.get_ticks_msec()
		await call(test)
		await _clean()
		print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


func _clean() -> void:
	police.reset()
	session.driving.abandon()
	car.reset()
	car.set_present(true)
	player.teleport(GameSession.SHIFT_START, PI)
	player.revive()
	await _seconds(0.6)


## Ventura cai: acorda diante da porta do atendimento mais perto de onde estava, de frente para a rua e inteiro.
func _socorro() -> void:
	for t: Array in [[Vector3(-60, 0.2, 110), "upa"], [Vector3(750, 0.2, -478), "hospital_porto"], [Vector3(978, 0.3, -420), "hospital_porto"], [Vector3(104, 5, -70), "upa"]]:
		player.teleport(t[0], 0.0)
		await _seconds(0.4)
		var place: Dictionary = session.care.places.filter(func(p: Dictionary) -> bool: return p.id == t[1])[0]
		player.damage(500.0, "teste")
		await _seconds(2.4)
		_check(player.global_position.distance_to(place.at) < 1.0 and player.is_on_floor(), "caiu em %s e acordou em %s, não em '%s'" % [t[0], player.global_position, t[1]])
		_check(player.health == Player.MAX_HEALTH and player.control_enabled, "acordou sem saúde ou sem controle")
		var ahead := player.global_position - player.global_transform.basis.z * 2.5
		_check(not world.layout.is_inside_building(ahead.x, ahead.z), "acordou de cara para a parede do '%s'" % t[1])


## Machucado, Ventura pede atendimento a quem está na porta: conversa, o relógio anda e ele sai inteiro. Inteiro, só conversa.
func _curativo() -> void:
	for place in session.care.places:
		var n := WorldRegistry.get_entity(place.npc) as NPC
		var out := -Basis(Vector3.UP, n.rotation.y).z
		player.teleport(n.global_position + out * 1.6 + Vector3(0, 0.05, 0), CityLayout.yaw_from_dir(-out))
		await _seconds(0.5)
		player.interactor.refresh()
		_check(player.interactor.current == n.interactable and n.interactable.get_prompt() == "Conversar com %s" % n.display_name,
			"%s: inteiro, o aviso é '%s'" % [place.id, n.interactable.get_prompt()])
		player.damage(35.0, "teste")
		await _seconds(0.4)
		player.interactor.refresh()
		if not _check(player.interactor.current == n.interactable and n.interactable.get_prompt() == "Pedir atendimento", "%s: machucado, o aviso é '%s'" % [place.id, n.interactable.get_prompt()]):
			continue
		var hour := world.time_of_day.hour
		player.interactor.try_interact()
		_check(DialogueManager.active_id == HealthCare.TALK, "%s: ninguém perguntou nada" % place.id)
		await _advance_to_end(9.0)
		await _seconds(0.1)
		_check(session.care.is_busy() and not player.control_enabled, "%s: a conversa acabou e nada aconteceu" % place.id)
		await _until(func() -> bool: return not session.care.is_busy(), 5.0)
		await _seconds(0.3)
		_check(player.health == Player.MAX_HEALTH and player.control_enabled, "%s: saiu com %.0f de saúde" % [place.id, player.health])
		_check(wrapf(world.time_of_day.hour - hour, 0.0, 24.0) > HealthCare.HOURS - 0.01, "%s: o relógio não andou" % place.id)
		_check(n.scene == null, "%s: quem atende continua ocupado" % place.id)


## Anda para fora do cais, em vários pontos dele: some na água, aparece no alto de uma escada, de costas para o mar e sem
## fôlego, e volta a andar.
func _nada() -> void:
	for from: Vector3 in EDGES:
		player.teleport(from, -PI * 0.5)
		player.stamina = Player.MAX_STAMINA
		await _seconds(0.5)
		if not _check(player.is_on_floor(), "não há chão na borda do cais em %s" % from):
			continue
		var before := session.water.rescues
		player.use_input_override = true
		player.camera_rig.yaw = -PI * 0.5
		player.input_override = Vector2(0, -1)
		await _until(func() -> bool: return session.water.is_busy(), 4.0)
		player.use_input_override = false
		player.input_override = Vector2.ZERO
		if not _check(session.water.is_busy(), "caiu do cais em %s e ninguém percebeu (está em %s)" % [from, player.global_position]):
			continue
		_check(not player.control_enabled, "na água, Ventura ainda obedece aos controles")
		await _until(func() -> bool: return not session.water.is_busy(), 4.0)
		await _seconds(0.3)
		var p := player.global_position
		_check(session.water.rescues == before + 1, "a volta da água não terminou")
		_check(player.is_on_floor() and p.y > 0.0 and p.x < 1000.0, "não voltou para o cais: está em %s" % p)
		_check(p.distance_to(from) < WaterRescue.LADDER_RANGE, "saiu da água longe demais: %.0f m" % p.distance_to(from))
		_check((-player.global_transform.basis.z).x < -0.7, "saiu da água de frente para o mar")
		_check(player.control_enabled and player.stamina < 25.0, "voltou sem controle ou descansado (fôlego %.0f)" % player.stamina)
		print("    caiu em %s, saiu em %s" % [Vector2(from.x, from.z), Vector2(p.x, p.z).round()])
	# no raso da praia dá pé: ninguém é resgatado
	var before := session.water.rescues
	player.teleport(Vector3(-100, 0.6, 262), PI)
	await _seconds(1.5)
	_check(session.water.rescues == before, "foi resgatado da praia, no raso")


## A viatura passa reto pelo cais: afunda, volta ao último chão firme com o motor ligado e mais gasta. Vazia, também volta.
func _carro_na_agua() -> void:
	player.teleport(Vector3(970, 0.3, EDGE_Z - 3.0), -PI * 0.5)
	await _seconds(0.6)
	car.place(Vector3(970, 0.3, EDGE_Z), -PI * 0.5)
	await _seconds(0.4)
	player.global_position = car.door_point(0) + Vector3(0, 0.05, -0.4)
	await _seconds(0.3)
	session.driving.enter(car)
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.DRIVING, 5.0)
	if not _check(session.driving.phase == Driving.Phase.DRIVING, "não assumiu o volante no cais (fase %d, %s)" % [session.driving.phase, session.driving.why_not(car)]):
		return
	var dunks := [0]
	car.dunked.connect(func() -> void: dunks[0] += 1)
	var worn := car.condition
	session.driving.autopilot = {"accel": 1.0, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return car.sunk > 0.0, 12.0)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	if not _check(car.sunk > 0.0, "a viatura não chegou à água: parou em %s" % car.global_position):
		return
	await _until(func() -> bool: return not session.water.is_busy(), 5.0)
	await _seconds(1.0)
	var p := car.global_position
	print("    a viatura voltou em %s, com %.0f de %.0f" % [p, car.condition, worn])
	_check(p.y > -0.5 and p.x < 1000.0 and car.global_transform.basis.y.y > 0.9, "a viatura não voltou para o cais: %s" % p)
	_check(dunks[0] == 1 and car.sunk == 0.0, "a viatura caiu %d vezes na água" % dunks[0])
	_check(car.condition < worn - 10.0 and car.condition > worn - 50.0, "o mergulho gastou %.0f de %.0f" % [worn - car.condition, worn])
	_check(player.ride == car and car.engine_on, "Ventura saiu do volante ou o motor não voltou")
	# vazia, empurrada para a água
	session.driving.abandon()
	await _seconds(0.3)
	player.teleport(Vector3(970, 0.3, EDGE_Z - 3.0), 0.0)
	car.place(Vector3(988, 0.3, EDGE_Z), -PI * 0.5)
	await _seconds(0.4)
	car.release()
	car.linear_velocity = Vector3(14, 0, 0)
	await _until(func() -> bool: return car.sunk > 0.0, 6.0)
	_check(car.sunk > 0.0, "vazia, a viatura não caiu na água: %s" % car.global_position)
	await _until(func() -> bool: return car.sunk == 0.0, 4.0)
	await _seconds(0.8)
	_check(car.global_position.y > -0.5 and car.global_position.x < 1000.0, "vazia, a viatura ficou na água: %s" % car.global_position)
	_check(not session.water.is_busy(), "a tela escureceu por um carro vazio")
	# com as rodas da frente para fora da borda, não sai sozinha: volta também
	car.place(Vector3(994.0, 0.3, EDGE_Z), -PI * 0.5)
	car.release()
	await _seconds(0.7)
	car.global_position = Vector3(999.2, 0.4, EDGE_Z)
	car.reset_physics_interpolation()
	await _seconds(7.0)
	_check(car.global_position.y > -0.5 and car.global_transform.basis.y.y > 0.9 and car.wheels[0].grounded and car.wheels[1].grounded,
		"pendurada na borda, a viatura ficou lá: %s, %s" % [car.global_position, car.global_transform.basis.y])
