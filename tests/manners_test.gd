extends "res://tests/road_test.gd"
## Teste de quem se cruza a pé (SidewalkSense): cada um chega para o lado, passa e volta à sua linha, sem entrar em
## parede nem descer do meio-fio.
##   _frente      duas pessoas na mesma linha, em sentidos opostos
##   _parado      alguém parado no meio do caminho, sozinho ou num grupo
##   _ao_lado     duas pessoas saindo juntas, quase no mesmo passo
##   _beco        de frente num beco estreito do morro
##   _meio_fio    contornar alguém na calçada sem pisar na rua
##   _centro      a rua cheia do Centro: ninguém passa muito tempo por dentro de outro, nem trava
##   _robo        Ventura guiado por um robô (BotStick) encosta em duas pessoas paradas ao mesmo tempo, e sai dali
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/manners_test.tscn -- [casos] [detalhes]

const CASES := ["_frente", "_parado", "_ao_lado", "_beco", "_meio_fio", "_centro", "_robo"]
const PIER := Vector3(-60.0, 0.0, 225.0)      # no calçadão, que é largo
const CROWDED := Vector3(-245.0, 0.0, -418.0)
const TOUCH := 0.42                          # mais perto que isto, um corpo entra no outro (m, de meio a meio)

var _walkers: Array[NPC] = []


func _ready() -> void:
	tag = "calcada"
	await _run_cases(CASES)


## Um lugar vazio, com Ventura a poucos metros para o lado.
func _stage_at(p: Vector3, aside: Vector3) -> Vector3:
	session.crowd.enabled = false
	p.y = world.layout.surface_height(p.x, p.z)
	world.streamer.ensure_loaded(p)
	player.teleport(p + aside + Vector3(0, 0.3, 0), 0.0)
	session.crowd.clear()
	session.crowd.enabled = false
	await _seconds(0.3)
	return p


func _person(at: Vector3, yaw: float = 0.0) -> NPC:
	var n := session.crowd.borrow(session.crowd.appearance_of_row(_walkers.size() * 5 % session.crowd.appearance_rows()), "praia")
	n.place(at, yaw, false)
	_walkers.append(n)
	return n


func _dismiss() -> void:
	for n in _walkers:
		session.crowd.dismiss(n, false)
	_walkers.clear()
	session.crowd.enabled = true


## Deixa todos andarem até chegarem. Devolve {perto: menor distância entre dois, fora: o mais que alguém saiu da linha,
## tempo, baixo: a menor altura, preso: quem não chegou, parede: passos dentro de alguma coisa}.
func _let_walk(limit: float) -> Dictionary:
	var out := {"perto": INF, "fora": 0.0, "tempo": 0.0, "baixo": INF, "preso": 0, "parede": 0}
	while out.tempo < limit and _walkers.any(func(n: NPC) -> bool: return n.is_walking()):
		await get_tree().physics_frame
		out.tempo += STEP
		for i in _walkers.size():
			var a := _walkers[i]
			out.fora = maxf(out.fora, absf(a.off_line()))
			out.baixo = minf(out.baixo, a.global_position.y)
			if a.is_walking() and not a.fits_at(a.global_position):
				out.parede += 1
			for k in range(i + 1, _walkers.size()):
				out.perto = minf(out.perto, a.global_position.distance_to(_walkers[k].global_position))
	out.preso = _walkers.filter(func(n: NPC) -> bool: return n.is_walking()).size()
	if verbose:
		print("  %s" % out)
	return out


func _passed(r: Dictionary, what: String, straight: float) -> void:
	_check(r.perto >= TOUCH, "%s: passaram a %.2f m um do outro" % [what, r.perto])
	_check(r.preso == 0 and r.tempo < straight + 5.0, "%s: %d não chegaram, em %.1f s (reto daria %.1f)" % [what, r.preso, r.tempo, straight])
	_check(r.parede == 0, "%s: %d passos dentro de alguma coisa" % [what, r.parede])


func _frente() -> void:
	for off: float in [0.0, 0.06, -0.06, 0.3, -0.3]:
		var p := await _stage_at(PIER, Vector3(0, 0, -5))
		var a := _person(p + Vector3(-7, 0, 0))
		var b := _person(p + Vector3(7, 0, off))
		a.walk_to(p + Vector3(7, 0, 0), 1.3)
		b.walk_to(p + Vector3(-7, 0, off), 1.2)
		var r := await _let_walk(30.0)
		_passed(r, "de frente (%.2f m)" % off, 14.0 / 1.2)
		_check(r.fora < 0.7, "de frente (%.2f m): saiu %.2f m da linha" % [off, r.fora])
		_check(a.global_position.distance_to(p + Vector3(7, 0, 0)) < 0.35 and b.global_position.distance_to(p + Vector3(-7, 0, off)) < 0.35, "não chegaram aonde iam")
		_dismiss()


func _parado() -> void:
	for group: Array in [[0.0], [0.15], [-0.35, 0.35], [-0.7, 0.0, 0.7]]:
		var p := await _stage_at(PIER, Vector3(0, 0, -5))
		for z: float in group:
			_person(p + Vector3(0, 0, z), PI * 0.5)
		var a := _person(p + Vector3(-7, 0, 0))
		a.walk_to(p + Vector3(7, 0, 0), 1.3)
		var r := await _let_walk(30.0)
		_passed(r, "%d parados" % group.size(), 14.0 / 1.3)
		_check(a.global_position.distance_to(p + Vector3(7, 0, 0)) < 0.35, "não chegou aonde ia")
		_dismiss()


func _ao_lado() -> void:
	var p := await _stage_at(PIER, Vector3(0, 0, -5))
	var a := _person(p + Vector3(-7, 0, 0))
	var b := _person(p + Vector3(-7.3, 0, 0.12))
	a.walk_to(p + Vector3(7, 0, 0), 1.25)
	b.walk_to(p + Vector3(7, 0, 0.12), 1.35)
	var close := INF
	var t := 0.0
	while t < 9.0:
		await get_tree().physics_frame
		t += STEP
		if t > 1.6:
			close = minf(close, a.global_position.distance_to(b.global_position))
	_check(close > TOUCH, "andaram colados, a %.2f m" % close)
	_dismiss()


## O beco mais estreito do morro com espaço para dois se verem de longe: um sobe, o outro desce.
func _beco() -> void:
	var best: Dictionary = {}
	for path: Dictionary in world.layout.favela.paths:
		if PedGraph.length_of(path.points) > 16.0 and (best.is_empty() or float(path.width) < float(best.width)):
			best = path
	if not _check(not best.is_empty(), "nenhum beco comprido"):
		return
	var there: PackedVector3Array = best.points
	var back := there.duplicate()
	back.reverse()
	session.crowd.enabled = false
	world.streamer.ensure_loaded(there[0])
	player.teleport(there[0] + Vector3(5.0, 14.0, 5.0), 0.0)        # olhando de cima, fora do caminho
	player.set_physics_process(false)
	session.crowd.clear()
	await _seconds(0.4)
	var a := _person(there[0])
	var b := _person(back[0])
	a.walk_path(there, false, 1.3)
	b.walk_path(back, false, 1.2)
	var r := await _let_walk(90.0)
	print("  beco %s, de %.1f m de largura: a %.2f m um do outro" % [best.name, best.width, r.perto])
	_passed(r, "no beco", PedGraph.length_of(there) / 1.2)
	_dismiss()
	player.set_physics_process(true)


func _meio_fio() -> void:
	var lane: RoadNetwork.Lane = traffic.net.nearest(AVENUE).lane
	var way := lane.dir
	var out := Vector3(-way.z, 0.0, way.x)
	var p := Vector3.INF
	world.streamer.ensure_loaded(lane.at(lane.length * 0.5))
	await _seconds(0.3)
	var probe := _person(player.global_position + Vector3(0, 0, 1))
	for k in range(12, int(lane.length) - 12):
		var at := Curb.sidewalk(world.layout, lane, k, false)
		if range(-6, 7).all(func(i: int) -> bool: return probe.fits_at(at + way * i) and probe.fits_at(at + way * i + out * 0.6) and probe.fits_at(at + way * (i + 0.5))):
			p = at
			break
	_dismiss()
	if not _check(p.is_finite(), "nenhum trecho livre de calçada"):
		return
	for d: float in [0.0, 0.25, -0.25]:
		var at := await _stage_at(p, way * 9.0 + out * 0.6)
		_person(at + out * d, 0.0)
		var a := _person(at - way * 6.0)
		a.walk_to(at + way * 6.0, 1.3)
		var r := await _let_walk(30.0)
		_passed(r, "na calçada (%.2f m)" % d, 12.0 / 1.3)
		_check(r.baixo > 0.1, "na calçada (%.2f m): desceu para a rua (%.2f m)" % [d, r.baixo])
		_dismiss()


## Tempo que as pessoas passam por dentro umas das outras, e o passo delas, em volta de Ventura.
func _centro() -> void:
	var p := CROWDED
	p.y = world.layout.surface_height(p.x, p.z)
	player.teleport(p + Vector3(0, 0.1, 0), 0.0)
	await _seconds(4.0)
	var inside := 0
	var walking := 0
	var pace := 0.0
	var ground := {}
	for k in 400:
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
		var all := session.crowd.people_near(p, 38.0)
		for i in all.size():
			var a := all[i]
			if not a.is_walking():
				continue
			walking += 1
			if a.is_strolling():
				pace += a.current_speed() / a.walk_speed
				ground[a] = int(ground.get(a, 0)) + 1
			for b in all:
				if b != a and (not b.is_walking() or b.get_instance_id() > a.get_instance_id()) and a.global_position.distance_to(b.global_position) < 0.36:
					inside += 1
	var strolling := 0
	for n: NPC in ground:
		strolling += int(ground[n])
	var share := 100.0 * inside / maxf(walking, 1.0)
	print("  Centro: %.0f pessoas andando por vez; %.2f%% do tempo por dentro de outra; passo médio %.0f%% do normal" % [walking / 400.0, share, 100.0 * pace / maxf(strolling, 1.0)])
	_check(walking > 400 * 8, "pouca gente na rua (%.1f por vez)" % (walking / 400.0))
	_check(share < 1.0, "%.2f%% do tempo por dentro de outra pessoa" % share)
	_check(pace / maxf(strolling, 1.0) > 0.85, "a rua anda devagar demais (%.0f%%)" % (100.0 * pace / maxf(strolling, 1.0)))


## Encostado em duas pessoas, o motor ainda diz que ele anda (0,7 m/s), sem sair do lugar: quem mede é a distância andada.
func _robo() -> void:
	var p := await _stage_at(PIER, Vector3.ZERO)
	for side: float in [1.0, -1.0]:
		player.teleport(p + Vector3(0, 0.05, 0), 0.0)
		_person(p + Vector3(-0.055, 0.0, -0.61 * side))
		_person(p + Vector3(0.52, 0.0, 0.32 * side))
		await _seconds(0.3)
		var stick := BotStick.new(player)
		var t := 0.0
		while t < 8.0 and player.global_position.x < p.x + 3.0:
			player.camera_rig.yaw = -PI * 0.5
			stick.push(Vector3(1.0, 0.0, -0.05 * side), STEP)
			await get_tree().physics_frame
			t += STEP
		stick.drop()
		_check(player.global_position.x >= p.x + 3.0, "preso entre duas pessoas, em %s, com o motor a %.2f m/s" % [player.global_position - p, player.velocity.length()])
		_dismiss()
