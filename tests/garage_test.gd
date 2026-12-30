extends "res://tests/game_test.gd"
## Garagem das bases: o quadro de chaves na parede, a vaga de saída, o que cada patente libera, o plantão que começa com o
## último escolhido, a missão que cuida da própria viatura e o conserto valendo nas duas bases.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/garage_test.tscn [-- _quadro _chaves ...]

const CASES := ["_quadro", "_oficina", "_fichas", "_chaves", "_vaga", "_patente", "_plantao", "_disfarce", "_missao"]
const FREE := ["viatura", "moto"]                   # sempre livres; os outros pedem patente
const YARD_CAR := "viatura_base_2"

var garage: Garage
var notices: Array[String] = []


func _ready() -> void:
	tag = "garagem"
	var only := OS.get_cmdline_user_args()
	if not await _start_shift(9.0):
		return
	garage = session.garage
	session.traffic.set_physics_process(false)
	EventBus.notification_requested.connect(func(text: String, _kind: String) -> void: notices.append(text))
	for test: String in CASES:
		if only.is_empty() or only.has(test):
			var t0 := Time.get_ticks_msec()
			notices.clear()
			await call(test)
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


# ------------------------------------------------------------------ gestos

func _base(id: String) -> Dictionary:
	return Garage.bases().filter(func(b: Dictionary) -> bool: return b.id == id)[0]


func _slot(base: Dictionary) -> Transform3D:
	return world.layout.anchors[base.saida]


func _ride(id: String) -> Vehicle:
	return garage.vehicle(Garage.item(id))


func _yard_car(id: String = YARD_CAR) -> Vehicle:
	return session.entities.vehicle(id)


## Ventura de frente para o quadro, a `away` metros da parede e `side` para o lado.
func _face_board(base: Dictionary, away: float = 1.2, side: float = 0.0) -> void:
	var board: Transform3D = world.layout.anchors[base.quadro]
	var at := board * Vector3(side, 0.05, -away)
	player.teleport(at, CityLayout.yaw_from_dir(board.origin - at))
	await _seconds(0.5)


func _offer() -> String:
	var it := player.interactor.current
	return it.interact_id if it != null else ""


## Alguém da rua, trazido para dentro do pátio.
func _visitor(at: Vector3) -> NPC:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var f := PersonFile.passerby(int(rng.randi()), Appearance.random(rng, "centro"), "centro", world.layout)
	var n := police.crowd.borrow(f.appearance, "centro")
	n.person = f
	n.person_seed = f.seed
	n.place(at, 0.0)
	return n


func _rank(xp: int) -> void:
	GameState.xp = xp


## Só este veículo do quadro está fora, na vaga desta base, inteiro e virado para a saída?
func _is_ready(id: String, base: Dictionary) -> void:
	var v := _ride(id)
	var slot := _slot(base)
	_check(v.visible and v.global_position.distance_to(slot.origin) < 0.2, "%s: fora da vaga da base %s (%s)" % [id, base.id, v.global_position])
	_check((-v.global_transform.basis.z).dot(-slot.basis.z) > 0.99, "%s: não está virado para a saída" % id)
	_check(v.condition >= Vehicle.MAX_CONDITION and v.locked == "", "%s: não saiu consertado e aberto (%.0f)" % [id, v.condition])
	for it: Dictionary in Garage.fleet():
		_check(it.id == id or not garage.is_out(it), "%s: ficou fora junto com %s" % [it.id, id])


# ------------------------------------------------------------------ o quadro

## Um objeto de verdade: a pé, de frente ou de lado, o aviso aparece nas duas bases. De longe, de costas, ao volante ou no
## meio de uma ocorrência, não.
func _quadro() -> void:
	var seen: Array = []
	var note := func(base: Dictionary) -> void: seen.append(base.id)
	garage.opened.connect(note)
	for base: Dictionary in Garage.bases():
		for side: float in [0.0, -1.1, 1.1]:
			await _face_board(base, 1.2, side)
			_check(_offer() == "quadro_" + str(base.id), "%s: sem aviso a %.1f m do meio do quadro ('%s')" % [base.id, side, _offer()])
		await _face_board(base, 5.0)
		_check(_offer() == "", "%s: o aviso apareceu a 5 m do quadro" % base.id)
		await _face_board(base)
		player.rotation.y += PI
		await _seconds(0.3)
		_check(_offer() == "", "%s: o aviso apareceu de costas para o quadro" % base.id)
		await _face_board(base)
		var who := _visitor(player.global_position + player.global_transform.basis.z * 2.5)
		await _seconds(0.2)
		police.start_encounter(who)
		await _seconds(0.3)
		_check(police.encounter != null and _offer() != "quadro_" + str(base.id), "%s: o quadro se abre no meio de uma abordagem" % base.id)
		police.encounter.cancel()
		who.set_present(false)
		await _face_board(base)                    # na abordagem, Ventura tinha se virado para a pessoa
		_check(_offer() == "quadro_" + str(base.id), "%s: encerrada a abordagem, o aviso não voltou ('%s', a sós %s, no controle %s)" % [
			base.id, _offer(), police.is_idle(), player.control_enabled])
		player.interactor.try_interact()
		_check(not seen.is_empty() and seen.back() == base.id, "%s: o quadro não se abriu (%s)" % [base.id, seen])
	garage.opened.disconnect(note)


## As duas bases consertam e repõem munição e curativos para quem chega a pé no pátio, e nenhuma o faz de longe.
func _oficina() -> void:
	var car := _yard_car()
	var yards := Garage.yards(world.layout)
	if not _check(yards.size() == Garage.bases().size(), "%d pátios para %d bases" % [yards.size(), Garage.bases().size()]):
		return
	for base: Dictionary in Garage.bases():
		var yard: Vector3 = yards[Garage.bases().find(base)]
		car.place(_slot(base) * Vector3(0, 0, 12.0), 0.0)
		car.condition = 30.0
		police.gunplay.weapon().loaded = 1
		player.teleport(yard + Vector3(0, 0.1, PoliceDirector.BASE_RANGE + 6.0), 0.0)
		await _seconds(0.6)
		_check(car.condition < 31.0 and not police.gunplay.weapon().is_full(), "%s: consertou ou repôs de longe" % base.id)
		player.teleport(yard + Vector3(2.0, 0.1, 2.0), 0.0)
		await _until(func() -> bool: return car.condition > 99.0, 3.0)
		_check(car.condition > 99.0, "%s: a oficina não consertou a viatura (%.0f)" % [base.id, car.condition])
		_check(police.gunplay.weapon().is_full(), "%s: a munição não foi reposta" % base.id)
		var watch := RideWatch.new(police)
		_check(watch._at_base(_slot(base).origin), "%s: o parceiro reclama de quem manobra dentro do pátio" % base.id)
	car.reset()


## A ficha diz a verdade: lugares, detido, corredor, estado, onde está, o que muda se as chaves saírem.
func _fichas() -> void:
	_rank(400)
	GameState.garagem = "descaracterizada"
	var base := _base("porto")
	for it: Dictionary in Garage.fleet():
		_ride(it.id).reset()
	var moto := _ride("moto")
	moto.set_present(true)
	moto.condition = 50.0
	var by := {}
	for s in garage.sheets(base):
		by[s.id] = s
	_check(by.viatura.seats == 4 and by.viatura.prisoner and not by.viatura.lanes, "viatura: %s" % by.viatura)
	_check(by.moto.seats == 1 and not by.moto.prisoner and by.moto.lanes, "moto: %s" % by.moto)
	_check(by.descaracterizada.chosen and by.descaracterizada.rank == "" and by.descaracterizada.place == "Na garagem", "descaracterizada: %s" % by.descaracterizada)
	_check(by.descaracterizada.note.contains("A moto volta para a garagem"), "a ficha não avisa que a moto é recolhida: '%s'" % by.descaracterizada.note)
	_check(by.picape.rank == "3º Sargento" and by.picape.why_not != "", "picape, para um Cabo: %s" % by.picape)
	_check(by.moto.place.begins_with("Na rua: ") and by.moto.condition == 50.0 and by.moto.note.contains("consertada"), "moto na rua e avariada: %s" % by.moto)
	garage.take("moto", base)
	for s in garage.sheets(base):
		if s.id == "moto":
			_check(s.place == "Na vaga de saída da Base Avançada do Porto" and s.condition == 100.0 and s.chosen, "moto na vaga: %s" % s)


# ------------------------------------------------------------------ pegar as chaves

## De cada base sai cada veículo: na vaga, inteiro, virado para o portão, com o caminho livre. O anterior volta para a garagem,
## esteja onde estiver.
func _chaves() -> void:
	_rank(1000)
	for base: Dictionary in Garage.bases():
		for it: Dictionary in Garage.fleet():
			await _face_board(base)
			_check(garage.why_not(it, base) == "", "%s: %s não sai: %s" % [base.id, it.id, garage.why_not(it, base)])
			_check(garage.take(it.id, base), "%s: %s não saiu do quadro" % [base.id, it.id])
			_is_ready(it.id, base)
			_check(GameState.garagem == it.id and Garage.chosen().id == it.id, "%s não ficou como o escolhido" % it.id)
			_check(notices.any(func(n: String) -> bool: return n.begins_with(Garage.subject(it))), "%s: ninguém avisou onde ele está" % it.id)
			_check(WorldRegistry.markers.has(Garage.MARKER), "%s: sem marca no mapa" % it.id)
			notices.clear()
			await _drive_out(it.id, base)
			_ride(it.id).condition = 40.0
	await _seconds(0.3)
	var saved: Dictionary = SaveSystem.read_save(SaveSystem.SHIFT).get("game_state", {})
	_check(saved.get("garagem", "") == Garage.fleet().back().id, "a escolha não foi salva na hora ('%s')" % saved.get("garagem", ""))


## Entra e sai da vaga em linha reta, sem esbarrar em nada.
func _drive_out(id: String, base: Dictionary) -> void:
	var v := _ride(id)
	var hits: Array = []
	var note := func(strength: float, _p: Vector3, what: Node) -> void: hits.append("%s (%.1f m/s)" % [what, strength])
	player.teleport(v.door_point(0) + Vector3(0, 0.05, 0), v.rotation.y)
	await _seconds(0.3)
	_check(session.driving.can_enter(v), "%s: não dá para entrar: %s" % [id, session.driving.why_not(v)])
	session.driving.enter(v)
	await _until(func() -> bool: return session.driving.is_driving(), 8.0)
	_check(player.ride == v, "%s: Ventura não está nele" % id)
	_check(not WorldRegistry.markers.has(Garage.MARKER), "%s: a marca ficou no mapa depois de entrar" % id)
	v.crashed.connect(note)
	session.driving.autopilot = {"accel": 0.5, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return v.global_position.distance_to(_slot(base).origin) > 9.0, 6.0)
	_check(v.global_position.distance_to(_slot(base).origin) > 9.0 and hits.is_empty(), "%s: a saída da base %s não está livre: %s" % [id, base.id, hits])
	v.crashed.disconnect(note)
	session.driving.autopilot = {}
	session.driving.abandon()
	await _seconds(0.3)


## Vaga ocupada: a viatura do pátio volta sozinha para o lugar dela. Se há outra lá, o quadro diz por que não dá, e nada muda.
func _vaga() -> void:
	_rank(0)
	var base := _base("carcara")
	var slot := _slot(base)
	var car := _yard_car()
	var other := _yard_car("viatura_base_3")
	await _face_board(base)
	garage.take("moto", base)
	car.place(slot.origin + Vector3(0.6, 0, 1.0), 0.4)
	other.place(car.home() + Vector3(0.4, 0, 0.3), PI)
	var why := garage.why_not(Garage.item("viatura"), base)
	_check(why != "", "a vaga está ocupada e ninguém disse nada")
	_check(not garage.take("viatura", base) and GameState.garagem == "moto" and garage.is_out(Garage.item("moto")), "a troca recusada mudou alguma coisa")
	other.reset()
	_check(garage.why_not(Garage.item("viatura"), base) == "", "com a vaga da viatura do pátio livre, a troca devia sair")
	_check(garage.take("viatura", base) and car.global_position.distance_to(car.home()) < 0.2, "a viatura do pátio não voltou para a vaga dela")
	_is_ready("viatura", base)
	car.place(slot.origin + Vector3(3.2, 0, 0.0), slot.basis.get_euler().y)
	_check(garage.why_not(Garage.item("moto"), base) == "" and garage.take("moto", base) and car.global_position.distance_to(slot.origin) < 4.0,
		"um carro ao lado da vaga não a ocupa")
	car.reset()


## Viatura e moto saem com qualquer patente; as outras, só a partir da delas. A promoção avisa o que liberou.
func _patente() -> void:
	var base := _base("porto")
	await _face_board(base)
	for it: Dictionary in Garage.fleet():
		var need := 0
		for r: Dictionary in GameState.RANKS:
			if r.name == it.patente:
				need = int(r.xp)
		_check((it.id in FREE) == (need == 0), "%s: patente '%s'" % [it.id, it.patente])
		if need == 0:
			continue
		GameState.garagem = "moto"
		_rank(need - 1)
		_check(garage.why_not(it, base).contains(it.patente), "%s: não diz de que patente precisa ('%s')" % [it.id, garage.why_not(it, base)])
		_check(not garage.take(it.id, base) and GameState.garagem == "moto", "%s: saiu sem a patente" % it.id)
		notices.clear()
		GameState.add_xp(1)
		_check(garage.why_not(it, base) == "", "%s: a promoção não liberou: %s" % [it.id, garage.why_not(it, base)])
		_check(notices.any(func(n: String) -> bool: return n.begins_with(Garage.subject(it))), "%s: a promoção não avisou (%s)" % [it.id, notices])
	for id: String in ["viatura_base_1", "moto_base_1", "viatura_porto_1", "moto_porto_1"]:
		_rank(0)
		_check(session.entities.vehicle(id).drivable and session.entities.vehicle(id).visible, "%s deixou de estar livre no pátio" % id)


# ------------------------------------------------------------------ plantão e missão

## O plantão começa com o último escolhido no meio-fio, e a escolha vem com a carreira. Sem patente, ou com uma escolha que
## não existe mais, é a viatura.
func _plantao() -> void:
	for step: Array in [["picape", 1000, "picape"], ["moto", 0, "moto"], ["picape", 0, "viatura"], ["", 0, "viatura"], ["carroca", 0, "viatura"]]:
		_rank(1000)
		garage.take("moto", _base("carcara"))         # chaves na mão e o plantão acaba antes de entrar nela
		_rank(step[1])
		GameState.garagem = step[0]
		SaveSystem.save_game()
		notices.clear()
		session.new_shift()
		_check(not WorldRegistry.markers.has(Garage.MARKER), "a marca do veículo ficou no mapa de um plantão para o outro")
		police.calls.enabled = false
		var want: Dictionary = Garage.item(step[2])
		var v := garage.vehicle(want)
		_check(GameState.garagem == step[0], "a escolha '%s' se perdeu com o plantão novo ('%s')" % [step[0], GameState.garagem])
		_check(v.visible and v.global_position.distance_to(v.home()) < 0.2, "escolha '%s': %s não está no meio-fio" % [step[0], step[2]])
		_check(Garage.fleet().filter(garage.is_out).size() == 1, "escolha '%s': há mais de um veículo no meio-fio" % step[0])
		_check(v.global_position.distance_to(player.global_position) < 8.0, "%s: longe de onde o plantão começa" % step[2])
		_check(notices.any(func(n: String) -> bool: return n.contains(Garage.subject(want))), "o aviso não fala de %s: %s" % [step[2], notices])
	await _seconds(1.0)


## Na porta de um assalto, a viatura, a moto e a picape espantam quem está lá. A descaracterizada, não: só quando acende as
## luzes. E o que a tela manda fazer muda com ela.
func _disfarce() -> void:
	for it: Dictionary in Garage.fleet():
		var v := _ride(it.id)
		player.teleport(GameSession.SHIFT_START, PI)
		if not _check(police.calls.offer("assalto"), "%s: sem lugar para o assalto" % it.id):
			continue
		police.calls.accept()
		var s := police.calls.scene as CallRobbery
		var spot := world.layout.streets.nearest(s.place)
		var lane: RoadNetwork.Lane = spot.lane
		v.set_present(true)
		v.place(lane.at(float(spot.s)) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(lane.dir))
		_check(v.global_position.distance_to(s.place) < CallRobbery.CAR_SEEN, "%s: a rua fica longe demais da porta" % it.id)
		session.driving.start_at_wheel(v, 0.0)
		session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
		var hides: bool = it.id == "descaracterizada"
		await _until(func() -> bool: return s.how != "", 4.0)
		_check((s.how == "") == hides, "%s, sem luzes, na porta do assalto: '%s'" % [it.id, s.how])
		if hides:
			_check(s.entered and police.calls.status_text().contains("ninguém sabe"), "%s: ao volante, a tela diz '%s'" % [it.id, police.calls.status_text()])
			v.set_siren_mode(Vehicle.Siren.LIGHTS)
			_check(police.calls.status_text().contains("eles correm"), "%s, de luzes acesas: a tela diz '%s'" % [it.id, police.calls.status_text()])
			await _until(func() -> bool: return s.how != "", 4.0)
		_check(s.how == "fugiram", "%s: ninguém correu da polícia (%s)" % [it.id, s.how])
		police.calls.cancel()
		session.driving.autopilot = {}
		session.driving.abandon()
		v.reset()
		await _seconds(0.3)


## Uma missão que põe, tranca e espera pela viatura do plantão cuida dela sozinha: o quadro não troca nada. As outras não
## mudam a garagem.
func _missao() -> void:
	var base := _base("carcara")
	for mission: String in MissionManager.missions:
		var uses := JSON.stringify(MissionManager.missions[mission]).contains(GameSession.SHIFT_CAR)
		session.play_chapter(mission)
		police.calls.enabled = false
		await _until(func() -> bool: return session.cinematics.is_playing(), 2.0)
		if session.cinematics.is_playing():
			session.cinematics.skip()
		await _seconds(0.5)
		_rank(1000)
		_check(garage.mission_drives() == uses, "%s: cuida da viatura? %s" % [mission, garage.mission_drives()])
		for it: Dictionary in Garage.fleet():
			_check((garage.why_not(it, base) != "") == uses, "%s: %s: '%s'" % [mission, it.id, garage.why_not(it, base)])
		var car := _ride("viatura")
		var was := [car.global_position, car.visible, car.locked]
		if uses:
			_check(not garage.take("picape", base) and [car.global_position, car.visible, car.locked] == was, "%s: a garagem mexeu na viatura da missão" % mission)
			_check(car.global_position.distance_to(_slot(base).origin) > 8.0, "%s: a viatura da missão fica na vaga de saída" % mission)
		session.end_session()
	_check(not garage.mission_drives(), "sem missão, a garagem é livre")
	session.new_shift()
	police.calls.enabled = false
	await _seconds(0.5)
