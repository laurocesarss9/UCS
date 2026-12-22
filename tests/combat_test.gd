extends "res://tests/game_test.gd"
## Teste do confronto (src/combat): equipamento e balística, malha e cobertura, espreita, impasse
## conversado, tiroteio com um robô no lugar do jogador, parceiro, feridos e socorro, e o que acontece
## quando Ventura usa a arma sem motivo. O tiroteio corre numa arena montada na areia da praia.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/combat_test.tscn [-- _shootout ... vezes=N detalhes]

const CASES := ["_equipment", "_grid_and_cover", "_player_cover", "_gunplay", "_sneak", "_seen", "_parley", "_blowup",
	"_shootout", "_with_partner", "_player_falls", "_stun", "_breaks_free", "_worsen", "_pickup", "_walk_away", "_street", "_no_reason"]
const ARENA := Vector3(60, 0, 252)      # longe do meio-fio do calçadão, que apertaria a passagem

var arena: Node3D
var base := Vector3.ZERO
var _details := false


func _ready() -> void:
	tag = "combate"
	var only: Array = []
	var times := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("vezes="):
			times = a.trim_prefix("vezes=").to_int()
		elif a == "detalhes":
			_details = true
		elif a.begins_with("_"):
			only.append(a)
	if not await _start_shift(15.0):
		return
	base = ARENA
	base.y = world.layout.surface_height(ARENA.x, ARENA.z)
	player.teleport(base + Vector3(0, 0, 13), 0.0)
	await _seconds(1.0)
	_build_arena()
	for k in times:
		for test: String in CASES:
			if not only.is_empty() and not only.has(test):
				continue
			var t0 := Time.get_ticks_msec()
			var f0 := Engine.get_physics_frames()
			await call(test)
			await _clean(test)
			print("· %s: %.1f s (%.0f s de jogo)" % [test, (Time.get_ticks_msec() - t0) / 1000.0, (Engine.get_physics_frames() - f0) / 60.0])
	_finish()


# ------------------------------------------------------------------ arena

## Um terreno plano com caixotes baixos e paredes altas: quem ameaça ao norte (−z), Ventura ao sul.
func _build_arena() -> void:
	arena = Node3D.new()
	add_child(arena)
	arena.global_position = base
	_box(Vector3(0, 0.05, 0), Vector3(44, 0.3, 44))
	for p: Vector3 in [Vector3(-5, 0, -4), Vector3(1, 0, -7), Vector3(6, 0, -4), Vector3(-1, 0, 5), Vector3(5, 0, 7), Vector3(-6, 0, 8), Vector3(0, 0, 0)]:
		_box(p + Vector3(0, 0.75, 0), Vector3(1.8, 1.1, 0.9))
	for p: Vector3 in [Vector3(-9, 0, -8), Vector3(9, 0, -9), Vector3(-3, 0, -12), Vector3(10, 0, 5), Vector3(-10, 0, 3)]:
		_box(p + Vector3(0, 1.4, 0), Vector3(2.0, 2.4, 0.4))
	base.y += 0.2


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	arena.add_child(b)
	b.position = at


func _foe(role: String, at: Vector3, extra: Dictionary = {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var f := PersonFile.passerby(int(rng.randi()), Appearance.random(rng, "centro"), "centro", world.layout)
	var n := police.crowd.borrow(f.appearance, "centro")
	n.person = f
	n.person_seed = f.seed
	n.place(base + at, float(extra.get("yaw", PI)))
	n.take_over(self)
	n.hold()
	var d := {"role": role, "npc": n, "person": f, "posto": base + at, "yaw": PI}
	d.merge(extra, true)
	return d


func _fight(foes: Array, extra: Dictionary = {}) -> Confrontation:
	var spec := {
		"id": "teste", "center": base, "half": Vector2(18, 18), "foes": foes, "phase": Confrontation.Phase.STANDOFF,
		"exits": [base + Vector3(0, 0, -17), base + Vector3(-17, 0, -10)],
	}
	spec.merge(extra, true)
	var c := police.start_confrontation(spec)
	_check(c != null, "o confronto começa")
	return c


func _partner(at: Vector3) -> Dictionary:
	var n := police.crowd.borrow(Appearance.for_character("pacheco"), "centro")
	n.place(base + at, 0.0)
	n.take_over(self)
	return {"npc": n, "name": "Pacheco"}


func _put(p: Vector3, yaw: float = 0.0) -> void:
	player.teleport(base + p, yaw)
	await _seconds(0.3)


func _clean(test: String) -> void:
	police.reset()
	player.use_input_override = false
	player.input_override = Vector2.ZERO
	Input.action_release("sprint")
	police.gunplay.bot_aim = false
	police.gunplay.bot_fire = false
	police.gunplay.bot_point = null
	police.begin_duty()
	player.revive()
	player.rig.pose = "idle"
	player.crouching = false
	await _seconds(0.4)
	_check(police.is_idle(), "%s: nada pendente no fim" % test)
	_check(is_equal_approx(Engine.time_scale, 1.0), "%s: o tempo volta ao normal" % test)
	_check(player.rig.arms == "" and not police.gunplay.drawn, "%s: arma guardada" % test)


# ------------------------------------------------------------------ equipamento

func _equipment() -> void:
	for id: String in Arsenal.data().equipamentos:
		var d := Arsenal.item(id)
		for k: String in ["nome", "classe", "modelo", "descricao", "carregador", "reserva", "dano", "alcance", "queda", "intervalo", "recarga", "precisao", "coice"]:
			_check(d.has(k), "%s tem %s" % [id, k])
		_check(HandProp.mesh_for(String(d.modelo)) != null, "%s tem modelo" % id)
		if String(d.classe) == "tiro":
			_check(AudioManager.get_stream(String(d.som)) != null and AudioManager.get_stream(String(d.som_recarga)) != null, "%s tem som" % id)
	var w := Firearm.create("arara9")
	_check(w.damage_at(5.0) > w.damage_at(60.0), "o dano cai com a distância")
	_check(w.spread(1.0, false) > w.spread(0.0, false) and w.spread(0.0, true) < w.spread(0.0, false), "andar abre a mira; agachar fecha")
	var before := w.spread(0.0, false)
	w.fire()
	_check(w.spread(0.0, false) > before and w.loaded == int(w.def.carregador) - 1, "disparar abre a mira e gasta munição")
	_check(not w.can_fire(), "há um intervalo entre disparos")
	for i in 90:
		w.tick(1.0 / 60.0)
	_check(is_equal_approx(w.spread(0.0, false), before), "a mira fecha de novo")
	w.start_reload()
	_check(w.is_reloading() and not w.can_fire(), "recarregando não dispara")
	for i in 200:
		w.tick(1.0 / 60.0)
	_check(w.loaded == int(w.def.carregador) and w.reserve == int(w.def.reserva) - 1, "a recarga completa o carregador e desconta da reserva")
	_check(not Firearm.create("brinquedo").can_fire(), "a de brinquedo não dispara")
	var rng := RandomNumberGenerator.new()
	var worst := 0.0
	for i in 400:
		worst = maxf(worst, rad_to_deg(Ballistics.scatter(Vector3.FORWARD, 3.0, rng).angle_to(Vector3.FORWARD)))
	_check(worst <= 3.02 and worst > 1.5, "o disparo fica dentro do cone (%.2f°)" % worst)
	for role: String in PoliceText.node("confronto/perfis"):
		var p: Dictionary = PoliceText.node("confronto/perfis/" + role)
		for k: String in ["nome", "arma", "coragem", "vida", "pontaria", "rajada", "pausa", "reacao"]:
			_check(p.has(k), "perfil %s tem %s" % [role, k])
		for g: String in p.arma:
			_check(Arsenal.has(g), "perfil %s: %s existe" % [role, g])


func _grid_and_cover() -> void:
	var g := WalkGrid.new()
	g.begin(base, Vector2(18, 18))
	var ticks := 0
	while not g.build(player.get_world_3d().direct_space_state):
		ticks += 1
	_check(ticks > 3, "a malha é montada aos poucos (%d tiques)" % ticks)
	_check(g.is_free(g.cell_of(base + Vector3(0, 0, 12))) and not g.is_free(g.cell_of(base)), "terreno livre e caixote ocupado")
	var path := g.path(base + Vector3(0, 0, 4), base + Vector3(0, 0, -5))
	_check(path.size() >= 2, "o caminho contorna o caixote (%d pontos)" % path.size())
	var space := player.get_world_3d().direct_space_state
	var prev := base + Vector3(0, 0, 4)
	for p in path:
		_check(WalkProbe.clear(space, prev, p), "trecho livre até %s" % str(p - base))
		prev = p
	_check(g.path(base + Vector3(0, 0, 4), base + Vector3(400, 0, 0)).is_empty(), "fora da malha não há caminho")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var threat := base + Vector3(0, 0, 12)
	var low := 0
	var high := 0
	for i in 24:
		var from := base + Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-11, -2))
		var s := CoverFinder.search(space, g, from, [threat] as Array[Vector3], {"reach": 14.0, "near": 7.0, "far": 24.0}, rng)
		if s.is_empty():
			continue
		if s.low:
			low += 1
		else:
			high += 1
		var pos: Vector3 = s.pos
		var out: Vector3 = s.out
		_check(not Ballistics.open(space, threat + Vector3(0, 1.45, 0), pos + Vector3(0, 0.72, 0)), "a cobertura protege quem está abaixado")
		_check(Ballistics.open(space, threat + Vector3(0, 1.45, 0), out + Vector3(0, 1.45, 0)), "dali dá para enfrentar")
	_check(low + high >= 20 and low > 0, "há cobertura na arena (%d baixas, %d altas)" % [low, high])


# ------------------------------------------------------------------ Ventura: cobertura e arma

func _player_cover() -> void:
	player.use_input_override = true
	# caixote baixo
	await _put(Vector3(-1, 0, 6.3))
	_check(player.take_cover(), "encosta no caixote")
	await _seconds(0.8)
	_check(player.cover.active and not player.cover.high, "o caixote é cobertura baixa")
	_check(player.is_low() and player._capsule.height < 1.3, "encostado, Ventura fica agachado")
	var gap := player.global_position.z - (base.z + 5.45)
	_check(gap > 0.25 and gap < 0.7, "encosta de verdade (%.2f m da face)" % gap)
	var x0 := player.global_position.x
	player.input_override = Vector2(1, 0)
	await _seconds(0.3)
	_check(player.global_position.x > x0 + 0.3, "desliza ao longo do caixote")
	await _seconds(2.0)
	_check(player.cover.active and player.global_position.x < base.x - 1 + 1.4, "não desliza para fora dele (%.2f)" % (player.global_position.x - base.x))
	player.input_override = Vector2.ZERO
	await _seconds(0.2)
	police.gunplay.draw()
	_check(police.gunplay.drawn, "saca atrás da cobertura")
	police.gunplay.bot_aim = true
	await _seconds(0.6)
	_check(player.aiming and not player.is_low(), "mirando, levanta por cima")
	police.gunplay.bot_aim = false
	await _seconds(0.6)
	_check(player.is_low(), "e volta a se abaixar")
	player.input_override = Vector2(0, 1)
	await _seconds(0.6)
	_check(not player.cover.active, "andar para longe solta da cobertura")
	player.input_override = Vector2.ZERO
	# parede alta: espia pela quina
	await _put(Vector3(10.4, 0, 6.0))
	_check(player.take_cover(), "encosta na parede")
	await _seconds(0.8)
	_check(player.cover.high and not player.is_low(), "a parede é cobertura alta")
	var space := player.get_world_3d().direct_space_state
	var foe := base + Vector3(10, 1.2, -8.0)
	_check(not Ballistics.open(space, player.global_position + Vector3(0, 1.4, 0), foe), "a parede protege")
	police.gunplay.draw()          # o teletransporte guarda a arma
	police.gunplay.bot_aim = true
	await _seconds(0.7)
	_check(Ballistics.open(space, police.gunplay.shoulder(), foe), "mirando, sai pela quina e enxerga (%s, quina %s, lado %.0f, câmera %.2f)" % [
		str(player.global_position - base), player.cover.angle_ok, player.cover.side, player.camera_rig.yaw])
	_check(player.cover.active, "continua na cobertura enquanto espia")
	police.gunplay.bot_aim = false
	await _seconds(0.7)
	_check(not Ballistics.open(space, player.global_position + Vector3(0, 1.4, 0), foe), "e volta para trás dela")
	player.cover.leave()
	await _put(Vector3(0, 0, 14))
	_check(not player.take_cover(), "sem nada por perto, não encosta")


func _gunplay() -> void:
	var g := police.gunplay
	player.use_input_override = true
	await _put(Vector3(0, 0, 13))
	_check(g.draw() and player.rig.has_prop("pistola"), "saca a Arara 9")
	await _seconds(0.4)
	g.swap()
	await _seconds(0.5)
	_check(g.slot == "enguia" and player.rig.has_prop("enguia") and not player.rig.has_prop("pistola"), "troca para a Enguia")
	g.swap()
	await _seconds(0.6)
	# mirando em quem não tem nada com isso: a arma abaixa e não dispara
	var d := _foe("olheiro", Vector3(0, 0, 9))
	var n: NPC = d.npc
	g.bot_point = n.global_position + Vector3(0, 1.2, 0)
	g.bot_aim = true
	await _seconds(0.6)
	_check(g.aim_node == n and not g.safe and g.hint != "", "com uma pessoa comum na mira, a arma abaixa (%s)" % g.hint)
	var ammo := g.weapon().loaded
	g.bot_fire = true
	await _seconds(0.5)
	g.bot_fire = false
	_check(g.weapon().loaded == ammo and n.rig.pose != "wounded", "e não dispara")
	police.crowd.dismiss(n, false)
	# disparo que sai sem mirar antes
	g.bot_aim = false
	g.bot_point = base + Vector3(1.0, 0.1, 9.5)
	await _seconds(0.8)
	g.bot_fire = true
	await _seconds(0.06)
	g.bot_fire = false
	await _seconds(0.5)
	_check(g.weapon().loaded == ammo - 1, "um toque no gatilho sem mirar levanta a arma e dispara uma vez (%d de %d; livre %s, '%s', mirando %s, %.2f)" % [
		g.weapon().loaded, ammo, g.safe, g.hint, player.aiming, g._raise])
	g.reload()
	await _seconds(0.3)
	_check(player.rig.arms == "reload", "anima a recarga")
	await _seconds(1.8)
	_check(g.weapon().loaded == ammo, "e recarrega")
	player.damage(60.0, "teste")
	_check(g.heal() and player.slowed, "usa o kit")
	await _seconds(3.2)
	_check(player.health > 80.0 and g.kits == int(Arsenal.kit().quantidade) - 1 and not player.slowed, "o kit cura e acaba (%.0f)" % player.health)
	g.holster()
	await _seconds(0.2)
	_check(not player.rig.has_prop("pistola"), "guarda a arma")


# ------------------------------------------------------------------ espreita e impasse

func _sneak() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, -8.5), PI)
	var c := _fight([_foe("seguranca", Vector3(0, 0, -5), {"yaw": PI}), _foe("olheiro", Vector3(9, 0, 2), {"yaw": PI})], {"phase": Confrontation.Phase.SNEAK, "tension": 0.3})
	if c == null:
		return
	var o := c.foes[0]
	player.crouching = true
	await _seconds(0.5)
	_check(c.phase == Confrontation.Phase.SNEAK, "ninguém percebeu")
	player.global_position = o.position() + Vector3(0, 0.05, -1.6)
	await _seconds(0.4)
	_check(c.npc_prompt(o.npc) == "Render em silêncio", "por trás, dá para render em silêncio (%s, desconfiança %.2f)" % [c.npc_prompt(o.npc), o.aware])
	c.npc_interacted(o.npc, player)
	await _seconds(4.0)
	_check(o.state == Opponent.State.CUFFED and c.phase == Confrontation.Phase.SNEAK, "rendido sem alarme (%d, fase %d)" % [o.state, c.phase])
	_check(player.control_enabled, "o controle volta")
	# o outro vê o companheiro algemado?
	c.foes[1].npc.place(o.position() + Vector3(0, 0, 9), 0.0)
	await _until(func() -> bool: return c.phase != Confrontation.Phase.SNEAK, 6.0)
	_check(c.phase == Confrontation.Phase.STANDOFF, "quem vê um companheiro algemado dá o alarme")


func _seen() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 9))
	var c := _fight([_foe("seguranca", Vector3(2.4, 0, -5))], {"phase": Confrontation.Phase.SNEAK})
	if c == null:
		return
	var t := c.time
	await _until(func() -> bool: return c.phase != Confrontation.Phase.SNEAK, 12.0)
	_check(c.phase == Confrontation.Phase.STANDOFF, "de frente e de pé, o vigia percebe")
	_check(c.time - t > 0.8, "mas não na hora (%.1f s)" % (c.time - t))
	_check(c.foes[0].has_gun_out(), "e saca a arma")
	_check(police.order_verb() == "Conversar", "dá para conversar (%s)" % police.order_verb())


## A melhor resposta para cada temperamento: ninguém dispara.
func _parley() -> void:
	player.use_input_override = true
	for temper: String in ["medo", "orgulho", "calmo"]:
		await _put(Vector3(0, 0, 7))
		var a := _foe("encarregado", Vector3(0, 0, -4))
		var p: PersonFile = a.person
		p.fear = 0.9 if temper == "medo" else 0.2
		p.pride = 0.9 if temper == "orgulho" else 0.2
		var c := _fight([a, _foe("seguranca", Vector3(-4, 0, -5.5)), _foe("olheiro", Vector3(4, 0, -6))], {"leader": "encarregado", "tension": 0.4})
		if c == null:
			return
		await _seconds(1.0)
		_check(c.parley != null and c.parley.temper == temper, "temperamento %s" % temper)
		police.give_order()
		await _seconds(0.2)
		_check(DialogueManager.active_id == "impasse", "a conversa abre")
		for i in 7:
			if not DialogueManager.is_active():
				break
			await _advance_to_choice_or_end()
			if not DialogueManager.is_active():
				break
			var acts := _acts()
			_check(acts.size() >= 3 and acts.has("parar"), "há escolhas (%s)" % str(acts))
			var best := ""
			for w: String in acts:
				if w != "parar" and (best == "" or c.parley._gain(w) > c.parley._gain(best)):
					best = w
			await _choose(best)
		await _seconds(0.6)
		_check(c.foes[0].state == Opponent.State.SURRENDER, "%s: conversando direito, larga a arma em %d falas (tensão %.2f)" % [temper, c.parley.rounds, c.tension])
		_check(c.parley.rounds <= 5, "%s: não demora demais (%d)" % [temper, c.parley.rounds])
		var got: Array = []
		c.ended.connect(func(r: Dictionary) -> void: got.append(r))
		var bot := FightBot.new(c)
		await _run_bot(c, bot, 60.0)
		_check(got.size() == 1 and String(got[0].how) in ["conversa"], "%s: resolvido na conversa (%s)" % [temper, str(got)])
		_check(police.last_outcome == "conversa", "%s: consequência registrada" % temper)
		police.reset()
		await _seconds(0.3)


func _advance_to_choice_or_end() -> void:
	await _advance(8.0, func() -> bool: return not DialogueManager.is_active() or DialogueManager.is_awaiting_choice())


## Falar do jeito errado estoura.
func _blowup() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 7))
	var a := _foe("encarregado", Vector3(0, 0, -4))
	(a.person as PersonFile).pride = 0.9
	(a.person as PersonFile).fear = 0.1
	var c := _fight([a], {"tension": 0.7})
	if c == null:
		return
	await _seconds(0.5)
	c.parley.apply("endurecer")
	_check(c.tension > 0.95, "endurecer com quem tem orgulho piora tudo (%.2f)" % c.tension)
	await _until(func() -> bool: return c.phase == Confrontation.Phase.SHOOTOUT, 6.0)
	_check(c.phase == Confrontation.Phase.SHOOTOUT and not c.first_shot, "a tensão no máximo vira tiroteio, e não foi a polícia que começou")


# ------------------------------------------------------------------ tiroteio

func _run_bot(c: Confrontation, bot: RefCounted, limit: float) -> float:
	var t := 0.0
	var over := [false]
	var last := ""
	c.ended.connect(func(_r: Dictionary) -> void: over[0] = true)
	while t < limit and not over[0]:
		bot.tick(1.0 / 60.0)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if _details and int(t * 60.0) % 30 == 0 and not over[0]:
			var s := " fase %d vida %.0f robô %d em (%.0f, %.0f) arma %d |" % [c.phase, player.health, bot.doing, player.global_position.x - base.x,
				player.global_position.z - base.z, police.gunplay.weapon().loaded]
			for o in c.foes:
				s += " %s %.2f/%.0f (%.0f, %.0f)" % [Opponent.State.keys()[o.state], o.nerve, o.health, o.position().x - base.x, o.position().z - base.z] if is_instance_valid(o.npc) else " foi"
			if s != last:
				last = s
				print("    %5.1f" % t, s)
	bot.stop()
	var why := ""
	if not over[0]:
		why = "robô em %s, controle %s, cena %s, alvo %s, caminho %d/%d;" % [str(player.global_position - base), player.control_enabled, c.hands._now, bot._foe != null, bot._i, bot._path.size()]
		for o in c.foes:
			if is_instance_valid(o.npc):
				why += " %s em %s, espera %.0f, '%s'" % [Opponent.State.keys()[o.state], str(o.position() - base), o.waited, c.npc_prompt(o.npc)]
	_check(over[0], "o confronto termina (%.0f s, fase %d) %s" % [t, c.phase if is_instance_valid(c) else -1, why])
	return t


func _shootout() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 12))
	var c := _fight([_foe("seguranca", Vector3(-3, 0, -7)), _foe("seguranca", Vector3(3, 0, -9)), _foe("encarregado", Vector3(0, 0, -10))], {"tension": 0.5})
	if c == null:
		return
	var got: Array = []
	c.ended.connect(func(r: Dictionary) -> void: got.append(r))
	await _seconds(1.0)
	c.open_fire(false)
	await _seconds(0.1)
	for o in c.foes:
		_check(o.state in [Opponent.State.MOVE, Opponent.State.COVER], "quem está armado procura proteção")
	var bot := FightBot.new(c, randi())
	var t := await _run_bot(c, bot, 180.0)
	if got.is_empty():
		return
	var r: Dictionary = got[0]
	print("  tiroteio: %.0f s, %s, algemados %d, feridos %d, fugiram %d, disparos %d (acertos %d), deles %d, atingido %d vezes, vida %.0f (mínima %.0f), caiu %d, coberturas %d (falhas %d), kits %d" % [
		t, r.how, r.cuffed, r.wounded, r.fled, r.shots, r.hits, r.foe_shots, bot.hits_taken, player.health, bot.lowest, r.fell, bot.covers, bot.fails, police.gunplay.kits])
	_check(int(r.fell) > 0 or int(r.cuffed) + int(r.wounded) + int(r.fled) == 3, "todos têm um destino")
	_check(String(r.how) in ["feridos", "rendicao", "fugiram"], "desfecho de quem trocou tiros (%s)" % r.how)
	_check(bot.fails <= bot.covers / 2, "o robô encosta nas coberturas que a IA encontra (%d falhas em %d)" % [bot.fails, bot.covers])


func _with_partner() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 12))
	var c := _fight([_foe("seguranca", Vector3(-3, 0, -7)), _foe("assaltante", Vector3(4, 0, -9))], {"allies": [_partner(Vector3(2, 0, 13))], "tension": 0.5})
	if c == null:
		return
	var got: Array = []
	c.ended.connect(func(r: Dictionary) -> void: got.append(r))
	await _seconds(0.5)
	c.open_fire(false)
	var bot := FightBot.new(c, randi())
	bot.finish_work = false          # o parceiro cuida de quem sobrou
	var t := await _run_bot(c, bot, 200.0)
	if got.is_empty():
		return
	print("  com o parceiro: %.0f s, %s" % [t, str(got[0])])
	_check(int(got[0].cuffed) + int(got[0].wounded) + int(got[0].fled) == 2, "o parceiro algema e socorre quem ficou")


func _player_falls() -> void:
	player.use_input_override = true
	await _put(Vector3(-1, 0, 6.5))
	var c := _fight([_foe("seguranca", Vector3(1, 0, -9))], {"allies": [_partner(Vector3(3, 0, 11))]})
	if c == null:
		return
	c.open_fire(false)
	await _seconds(0.5)
	player.damage(500.0, "teste")
	_check(player.downed and player.health > 0.0 and player.rig.pose == "wounded", "com o parceiro por perto, Ventura cai mas não morre")
	_check(not player.control_enabled, "sem controle enquanto está no chão")
	await _until(func() -> bool: return not player.downed, 16.0)
	_check(not player.downed and player.health >= 45.0 and player.control_enabled, "o parceiro o levanta (%.0f)" % player.health)
	var died := [false]
	player.died.connect(func() -> void: died[0] = true, CONNECT_ONE_SHOT)
	player.damage(500.0, "teste")
	_check(died[0] or player.health <= 0.0, "só uma vez por confronto")
	await _seconds(6.0)            # Ventura é socorrido e acorda na UPA
	_check(police.confrontation == null, "a derrota desfaz o confronto")
	_check(player.health > 50.0 and player.control_enabled, "e o jogo segue (vida %.0f)" % player.health)


func _stun() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 0.8 + 1.2))
	var c := _fight([_foe("seguranca", Vector3(3.2, 0, -3.5))], {"tension": 0.4})
	if c == null:
		return
	var g := police.gunplay
	g.draw()
	await _seconds(0.4)
	if not g.weapon().is_stun():
		g.swap()
	await _seconds(0.6)
	var o := c.foes[0]
	for i in 200:
		g.bot_point = c.body_of(o.npc)
		player.camera_rig.yaw = CityLayout.yaw_from_dir(o.position() - player.global_position)
		g.bot_aim = true
		if g.is_ready_to_fire() and g.aim_node == o.npc:
			g.bot_fire = true
		await get_tree().physics_frame
		g.bot_fire = false
		if o.state == Opponent.State.STUNNED:
			break
	_check(o.state == Opponent.State.STUNNED and o.npc.rig.pose == "stunned", "a Enguia atordoa (%s)" % Opponent.State.keys()[o.state])
	_check(c.phase != Confrontation.Phase.SHOOTOUT, "sem virar tiroteio")
	_check(c.npc_prompt(o.npc).begins_with("Algemar"), "atordoado, dá para algemar")
	Struggle.forced = 1
	c.npc_interacted(o.npc, player)
	Struggle.forced = 0
	await _until(func() -> bool: return police.struggle != null, 4.0)
	var s := police.struggle
	_check(s != null, "e às vezes resiste")
	for i in 900:
		if police.struggle == null:
			break
		if s.in_zone():
			s.attempt()
		await get_tree().process_frame
	await _seconds(2.0)
	_check(o.state == Opponent.State.CUFFED or police.confrontation == null, "e algema")


## Quem se solta na hora da algema fica sem a arma e corre.
func _breaks_free() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 0.8 + 1.2))
	var c := _fight([_foe("seguranca", Vector3(2.0, 0, -1.5)), _foe("seguranca", Vector3(3.2, 0, -7.0))],
		{"phase": Confrontation.Phase.SNEAK, "exits": [Vector3(0, 0, -16)]})
	if c == null:
		return
	var o := c.foes[0]
	player.global_position = o.position() + o.npc.global_transform.basis.z * 1.2
	await get_tree().physics_frame
	Struggle.forced = 1
	c.hands.start("render", o)
	Struggle.forced = 0
	await _until(func() -> bool: return police.struggle != null, 4.0)
	var s := police.struggle
	_check(s != null, "pego de surpresa, resiste")
	for i in 900:
		if police.struggle == null:
			break
		if not s.in_zone() and s.flash <= 0.0:
			s.attempt()
		await get_tree().process_frame
	_check(not c.is_staging() and player.control_enabled, "solto, o jogador volta ao controle")
	_check(not o.is_armed() and o.state in [Opponent.State.FLEE, Opponent.State.SURRENDER, Opponent.State.GONE], "e a pessoa corre sem a arma (%s)" % Opponent.State.keys()[o.state])
	_check(c.phase == Confrontation.Phase.STANDOFF, "e os outros percebem")


## Ferido sem socorro piora; socorrido, a ambulância leva.
func _worsen() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 9))
	var c := _fight([_foe("seguranca", Vector3(0, 0, -4))], {})
	if c == null:
		return
	c.open_fire(true)
	await _seconds(0.3)
	var o := c.foes[0]
	o.hurt(500.0, Vector3.FORWARD)
	_check(o.state == Opponent.State.WOUNDED and o.npc.rig.pose == "wounded", "ferido, não morto")
	await _seconds(0.5)
	_check(c.phase == Confrontation.Phase.AFTERMATH, "sem mais ameaça, o tiroteio acaba")
	o.worse = 0.995
	await _seconds(1.5)
	_check(o.grave, "sem socorro, piora")
	_check(c.outcome() == "grave", "e isso conta no desfecho")
	player.global_position = o.position() + Vector3(1.2, 0.05, 0)
	await _seconds(0.3)
	_check(c.npc_prompt(o.npc) == "Socorrer", "dá para socorrer")
	c.npc_interacted(o.npc, player)
	await _seconds(5.0)
	_check(o.state == Opponent.State.AIDED, "socorrido")
	_check(police.confrontation == null and police.last_outcome == "grave", "desfecho registrado (%s)" % police.last_outcome)


## Depois do confronto, a ambulância busca o ferido e a viatura leva quem foi algemado, sozinhas.
func _pickup() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 9))
	var c := _fight([_foe("seguranca", Vector3(0, 0, -4)), _foe("seguranca", Vector3(4, 0, -6))])
	if c == null:
		return
	c.open_fire(true)
	await _seconds(0.3)
	var gone: Array[NPC] = [c.foes[0].npc, c.foes[1].npc]
	c.foes[0].hurt(500.0, Vector3.FORWARD)
	c.foes[0].aid()
	c.foes[1].surrender()
	c.foes[1].cuff()
	await _seconds(1.0)
	_check(police.confrontation == null and police.is_idle(), "Ventura fica livre assim que todos estão sob controle")
	var jobs := get_tree().get_nodes_in_group(Aftermath.GROUP)
	_check(jobs.size() == 1, "o socorro vem sozinho")
	var t := 0.0
	while t < 240.0 and not get_tree().get_nodes_in_group(Aftermath.GROUP).is_empty():
		await _seconds(1.0)
		t += 1.0
		if _details and int(t) % 20 == 0:
			for j: Dictionary in (jobs[0] as Aftermath)._jobs:
				var u: SupportUnit = j.unit
				print("      %.0f s: %s %s, para em %s, agente %s, indo %d" % [t, u.kind, SupportUnit.Phase.keys()[u.phase], str(u.stop_point - base),
					str(u.officer.global_position - base) if u.officer != null and is_instance_valid(u.officer) else "-", u._passengers.size()])
	print("  busca: %.0f s" % t)
	_check(get_tree().get_nodes_in_group(Aftermath.GROUP).is_empty(), "a ambulância e a viatura levam todos e vão embora")
	for n in gone:
		_check(not is_instance_valid(n) or not n.visible or not police.crowd.guests.has(n), "ninguém fica esquecido no lugar")


func _walk_away() -> void:
	player.use_input_override = true
	await _put(Vector3(0, 0, 12))
	var c := _fight([_foe("assaltante", Vector3(0, 0, -6))])
	if c == null:
		return
	var got: Array = []
	c.ended.connect(func(r: Dictionary) -> void: got.append(r))
	await _seconds(0.5)
	player.global_position = base + Vector3(-110, 0.05, 10)
	await _seconds(0.5)
	_check(got.size() == 1 and got[0].how == "fugiram", "Ventura foi embora: quem ameaçava some (%s)" % str(got))


## Um tiroteio em ruas de verdade, com carros, postes e gente em volta: tudo acaba e ninguém de fora
## se machuca.
func _street() -> void:
	player.use_input_override = true
	for at: Vector3 in [Vector3(-20, 0, 110), Vector3(-60, 0, -150), Vector3(238, 0, -20)]:
		var g := world.layout.ped
		var here := g.position(g.nearest(at, 40.0))
		world.streamer.ensure_loaded(here)
		player.teleport(here, 0.0)
		await _seconds(2.0)
		var q := here + Vector3(14, 0, 0)
		q.y = world.layout.surface_height(q.x, q.z)
		var ahead := g.position(g.nearest(q, 20.0))
		var spots: Array[Vector3] = [ahead - base, ahead + Vector3(1.5, 0, 1.5) - base]
		for i in spots.size():
			spots[i].y = world.layout.surface_height(spots[i].x + base.x, spots[i].z + base.z) - base.y
		var c := _fight([_foe("assaltante", spots[0]), _foe("encarregado", spots[1])], {"center": (here + ahead) * 0.5, "exits": []})
		if c == null:
			return
		var got: Array = []
		c.ended.connect(func(r: Dictionary) -> void: got.append(r))
		police.gunplay.restock()
		await _seconds(1.0)
		c.open_fire(false)
		var bot := FightBot.new(c, randi())
		var t := await _run_bot(c, bot, 180.0)
		if not got.is_empty():
			print("  na rua (%.0f, %.0f): %.0f s, %s, coberturas %d (falhas %d), vida mínima %.0f" % [here.x, here.z, t, str(got[0]), bot.covers, bot.fails, bot.lowest])
		police.reset()
		player.revive()
		await _seconds(0.5)


## Arma na rua sem motivo: assusta, pesa na reputação e acaba recolhida.
func _no_reason() -> void:
	player.use_input_override = true
	player.teleport(Vector3(-20, world.layout.surface_height(-20, 110), 110), 0.0)
	await _seconds(5.0)
	var g := police.gunplay
	var near := police.crowd.people_near(player.global_position, 30.0)
	_check(near.size() > 2, "há gente na rua (%d)" % near.size())
	if not near.is_empty():
		player.teleport(near[0].global_position + Vector3(2.5, 0.1, 0), 0.0)
	await _seconds(1.0)
	var rep := int(GameState.reputation.comunidade)
	_check(g.draw(), "dá para sacar na rua")
	await _seconds(3.5)
	_check(int(GameState.reputation.comunidade) < rep, "arma na mão perto das pessoas pesa na reputação")
	var scared := police.crowd.people_near(player.global_position, 30.0).filter(func(n: NPC) -> bool: return n.busy_by is Panic)
	_check(scared.size() > 0, "e elas se afastam (%d)" % scared.size())
	g.bot_point = player.global_position + Vector3(3, 14, -6)
	for i in 3:
		g.bot_aim = true
		await _seconds(0.5)
		g.bot_fire = true
		await _seconds(0.05)
		g.bot_fire = false
		await _seconds(0.5)
	_check(g.locked != "" and not g.drawn, "no terceiro disparo sem motivo, a arma é recolhida (%d munições)" % g.weapon().loaded)
	_check(not g.draw(), "e não dá mais para sacar")
	await _seconds(30.0)
	var still := police.crowd.active.filter(func(n: NPC) -> bool: return n.busy_by is Panic)
	_check(still.is_empty(), "depois de um tempo, a rua volta ao normal (%d ainda assustados)" % still.size())
