extends Node
## Base dos testes que jogam de verdade: monta o mundo sem janela, começa um plantão livre e traz os
## gestos de quem testa (esperar, chegar perto, conversar, andar). O salvamento vai para uma pasta à
## parte, apagada no fim.

const SUPPORT := SupportUnit.LATE + 45.0     # quanto esperar pelo apoio (s): o trânsito o segura, e só depois de LATE vem outro

var tag := "teste"
var failures: PackedStringArray = []
var checks := 0
var ui: UIRoot
var ui_host: Node             # onde a interface fica (padrão: o próprio teste); outra janela, para testar formatos de tela
var world: World
var session: GameSession
var police: PoliceDirector
var player: Player
var partnered := false        # patrulha com o parceiro (partner_test); os outros testes são só de Ventura


## Mundo montado e plantão livre em andamento, com o relógio parado e sem sorteio de chamados. Falso
## se não montar.
func _start_shift(hour: float = -1.0) -> bool:
	Struggle.forced = 0          # ninguém resiste à algema, a não ser no teste da disputa
	SaveSystem.save_dir = "user://teste_%s_%d" % [tag, OS.get_process_id()]     # dois testes podem rodar juntos
	SaveSystem.delete_save(SaveSystem.SHIFT)
	ui = UIRoot.new()
	(ui_host if ui_host != null else self).add_child(ui)
	world = World.new()
	add_child(world)
	if not await world.build_async():
		_fail("o mundo não montou")
		_finish()
		return false
	session = GameSession.new()
	add_child(session)
	session.setup(world, ui)
	police = session.police
	player = session.player
	if not partnered:
		session.partner_id = ""
	session.new_shift()
	police.calls.enabled = false
	if hour >= 0.0:
		world.time_of_day.set_hour(hour)
	world.time_of_day.paused = true
	await _seconds(2.5)
	return true


func _near(n: NPC) -> void:
	var dir := player.global_position - n.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3(0, 0, 1)
	player.global_position = n.global_position + dir * 1.7 + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO


## Ventura de frente para o que está na parede de uma base (âncora do mapa), a `away` metros dela e `side` para o lado.
func _face_wall(anchor: String, away: float = 1.2, side: float = 0.0) -> void:
	var wall: Transform3D = world.layout.anchors[anchor]
	var at := wall * Vector3(side, 0.05, -away)
	player.teleport(at, CityLayout.yaw_from_dir(wall.origin - at))
	await _seconds(0.5)


## O que o botão de interagir faria agora ("": nada).
func _offer() -> String:
	var it := player.interactor.current
	return it.interact_id if it != null else ""


## Alguém da rua, trazido até aqui.
func _visitor(at: Vector3) -> NPC:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var f := PersonFile.passerby(int(rng.randi()), Appearance.random(rng, "centro"), "centro", world.layout)
	var n := police.crowd.borrow(f.appearance, "centro")
	n.person = f
	n.person_seed = f.seed
	n.place(at, 0.0)
	return n


## Aborda, chega perto e abre a conversa, até as escolhas.
func _stop(n: NPC) -> Encounter:
	_near(n)
	await _seconds(0.2)
	var e := police.start_encounter(n)
	if e == null:
		_fail("a abordagem não começou")
		return null
	e.forced_reaction = "coopera"
	await _until(func() -> bool: return e.phase == Encounter.Phase.HELD, 4.0)
	_near(n)
	await _seconds(0.3)
	n._on_interacted(player)
	await _advance_to_choice()
	return e


func _acts() -> Array:
	var out: Array = []
	for c: Dictionary in DialogueManager.current_line.get("choices", []):
		out.append(String(c.get("act", "")))
	return out


func _choose(act: String) -> void:
	var i := _acts().find(act)
	if i < 0:
		_fail("escolha '%s' não está entre %s" % [act, str(_acts())])
		return
	DialogueManager.choose(i)
	await get_tree().physics_frame


## Conversa um impasse até o fim, escolhendo sempre o jeito que mais convence.
func _talk_down(c: Confrontation) -> void:
	for i in 8:
		await _advance(8.0, func() -> bool: return not DialogueManager.is_active() or DialogueManager.is_awaiting_choice())
		if not DialogueManager.is_active():
			return
		var best := ""
		for w: String in _acts():
			if w != "parar" and (best == "" or c.parley._gain(w) > c.parley._gain(best)):
				best = w
		await _choose(best)


func _advance_to_choice(limit: float = 6.0) -> void:
	await _advance(limit, func() -> bool: return DialogueManager.is_awaiting_choice())


func _advance_to_end(limit: float = 6.0) -> void:
	await _advance(limit, func() -> bool: return not DialogueManager.is_active())


func _advance(limit: float, done: Callable) -> void:
	var t := 0.0
	while t < limit:
		if done.call():
			return
		DialogueManager.advance()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_fail("a conversa não avançou em %.0f s (fala '%s')" % [limit, DialogueManager.active_id])


## Anda com o jogador em linha reta (sem colisão com muros: só para a custódia acompanhar).
func _walk_player(to: Vector3, limit: float) -> void:
	var t := 0.0
	while t < limit:
		var d := to - player.global_position
		d.y = 0.0
		if d.length() < 0.3:
			return
		var step := d.normalized() * minf(2.4 * get_physics_process_delta_time(), d.length())
		var p := player.global_position + step
		p.y = world.layout.surface_height(p.x, p.z)
		player.global_position = p
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


## `n` saiu de cena? Quem é guardado pode virar outra pessoa, na rua, no mesmo instante (a multidão reaproveita os corpos):
## `who` é a identidade (person_seed) de quem devia ir embora.
func _is_gone(n: NPC, who: int) -> bool:
	return not n.visible or n.person_seed != who


func _until(cond: Callable, limit: float) -> void:
	var t := 0.0
	while t < limit and not cond.call():
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


## Espera a viatura de apoio de `custody`. Se não vier, a falha conta onde ela ficou.
func _support_here(custody: Custody) -> bool:
	await _until(func() -> bool: return custody.support != null, 4.0)
	custody.call_support()          # perto da delegacia ou de uma viatura, o apoio só vem se Ventura pedir pelo rádio
	await _until(func() -> bool: return custody.support != null and custody.support.is_ready(), SUPPORT)
	var u := custody.support
	var car: TrafficCar = u.trip.car if u != null and u.trip != null else null
	return _check(u != null and u.is_ready(), "a viatura não chegou: %s" % ("ninguém pediu" if u == null else "%s há %.0f s, saída %d, faltam %.0f m até %s%s" % [
		SupportUnit.Phase.keys()[u.phase], u._t, u._tries, u.distance_left(), u.stop_point,
		"" if car == null else ", em %s, parada há %.0f s (%s)" % [car.position(), car.waiting, car.why]]))


## Instante do ciclo em que o sinal desta faixa acabou de fechar e fica fechado por `left` segundos; −1 se não tem.
func _red_for(l: RoadNetwork.Lane, left: float) -> float:
	if l.to == null or not l.to.lights:
		return -1.0
	var plan := session.traffic.plan
	var was := plan.time
	var out := -1.0
	var t := 0.0
	while t < SignalPlan.CYCLE and out < 0.0:
		plan.time = t
		if plan.red_left(l.to, l.group) > left:
			out = t
		t += 0.5
	plan.time = was
	return out


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func _check(cond: bool, msg: String) -> bool:
	checks += 1
	if not cond:
		_fail(msg)
	return cond


func _fail(msg: String) -> void:
	failures.append(msg)
	print("  FALHA: ", msg)


func _finish() -> void:
	print("[%s] %d verificações, %d falhas" % [tag, checks, failures.size()])
	SaveSystem.delete_save(SaveSystem.CAMPAIGN)
	SaveSystem.delete_save(SaveSystem.SHIFT)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveSystem.save_dir))
	get_tree().quit(0 if failures.is_empty() else 1)
