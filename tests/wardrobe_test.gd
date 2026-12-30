extends "res://tests/game_test.gd"
## Vestiário das bases: a porta na parede, a troca de roupa, o que a folga desliga e a farda liga de volta, o cabelo e a
## barba que valem nas duas, a partida salva e a missão que chama Ventura de farda. O parceiro na folga é do partner_test.
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/wardrobe_test.tscn [-- _porta _folga ...]

const CASES := ["_porta", "_troca", "_folga", "_aparencia", "_salvo", "_missao"]
const CIVIL := "camiseta_jeans"
const CHAPTER := "m02_dois_pesos"

var closet: Wardrobe
var notices: Array[String] = []


func _ready() -> void:
	tag = "vestiario"
	var only := OS.get_cmdline_user_args()
	if not await _start_shift(9.0):
		return
	closet = session.wardrobe
	session.traffic.set_physics_process(false)
	EventBus.notification_requested.connect(func(text: String, _kind: String) -> void: notices.append(text))
	for test: String in CASES:
		if only.is_empty() or only.has(test):
			var t0 := Time.get_ticks_msec()
			_fresh()
			await call(test)
			print("· %s: %.1f s" % [test, (Time.get_ticks_msec() - t0) / 1000.0])
	_finish()


## Carreira nova, de farda, sem ninguém no rádio.
func _fresh() -> void:
	police.reset()
	GameState.reset()
	closet.dress()
	notices.clear()


func _wear(clothes: String) -> void:
	await closet.change(clothes)


func _body() -> HumanoidRig:
	return player.rig


func _act(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		get_viewport().push_input(e)
	await _seconds(0.1)


# ------------------------------------------------------------------ a porta

## Uma porta de verdade nas duas bases: de frente ou um pouco de lado, o aviso aparece, e dá para chegar perto dela. De
## longe, de costas, no meio de uma ocorrência ou de uma missão, não.
func _porta() -> void:
	var seen: Array = []
	var note := func(place: Dictionary) -> void: seen.append(place.where)
	closet.opened.connect(note)
	for base: Dictionary in Garage.bases():
		var id := "vestiario_" + str(base.id)
		for spot: Vector2 in [Vector2(0.0, 2.0), Vector2(0.0, 1.0), Vector2(-0.9, 1.9), Vector2(0.9, 1.9)]:
			await _face_wall(base.vestiario, spot.y, spot.x)
			_check(_offer() == id, "%s: sem aviso a %s da porta ('%s')" % [base.id, spot, _offer()])
			var wall: Transform3D = world.layout.anchors[base.vestiario]
			_check(player.global_position.distance_to(wall * Vector3(spot.x, 0.0, -spot.y)) < 0.3, "%s: algo ocupa o lugar a %s da porta" % [base.id, spot])
		player.interactor.try_interact()
		_check(not seen.is_empty() and seen.back() == base.nome, "%s: a porta não abriu (%s)" % [base.id, seen])
		await _face_wall(base.vestiario, 6.0)
		_check(_offer() == "", "%s: o aviso apareceu a 6 m da porta" % base.id)
		await _face_wall(base.vestiario, 1.6)
		player.rotation.y += PI
		await _seconds(0.3)
		_check(_offer() == "", "%s: o aviso apareceu de costas para a porta" % base.id)
		await _face_wall(base.vestiario, 1.6)
		var who := _visitor(player.global_position + player.global_transform.basis.z * 2.5)
		await _seconds(0.2)
		police.start_encounter(who)
		await _seconds(0.3)
		_check(police.encounter != null and _offer() != id, "%s: dá para trocar de roupa no meio de uma abordagem" % base.id)
		police._on_custody_requested(true)
		await _seconds(0.8)                          # ao algemar, Ventura se vira para a pessoa
		player.rotation.y = CityLayout.yaw_from_dir((world.layout.anchors[base.vestiario] as Transform3D).origin - player.global_position)
		await _seconds(0.2)
		_check(police.custody != null and _offer() != id, "%s: dá para trocar de roupa com alguém algemado ao lado ('%s')" % [base.id, _offer()])
		police.reset()
		who.set_present(false)
		await _face_wall(base.vestiario, 1.6)
		_check(_offer() == id, "%s: encerrada a abordagem, o aviso não voltou ('%s')" % [base.id, _offer()])
	closet.opened.disconnect(note)


# ------------------------------------------------------------------ trocar

## A troca acontece no escuro, leva uns minutos do relógio, avisa a Central e não aceita duas de uma vez. O que não dá
## para vestir diz por quê.
func _troca() -> void:
	await _face_wall(Garage.bases()[0].vestiario, 1.6)
	var black: Array = []
	var dark := func(on: bool, _s: float) -> void: black.append(on)
	EventBus.fade_requested.connect(dark)
	var hour := world.time_of_day.hour
	_check(Wardrobe.worn() == Wardrobe.UNIFORM and closet.why_not(Wardrobe.UNIFORM) != "" and closet.why_not(CIVIL) == "", "de farda, só dá para vestir outra coisa")
	closet.change(CIVIL)
	closet.change(CIVIL)
	await _seconds(0.3)
	_check(not GameState.off_duty and not player.control_enabled, "trocou de roupa com a tela clara")
	await _seconds(2.0)
	_check(black == [true, false], "a tela devia escurecer uma vez, e fez %s" % [black])
	_check(GameState.off_duty and Wardrobe.worn() == CIVIL and player.control_enabled, "não saiu à paisana (%s)" % Wardrobe.worn())
	_check(is_equal_approx(fposmod(world.time_of_day.hour - hour, 24.0), Wardrobe.CHANGE), "o relógio andou %.2f h" % (world.time_of_day.hour - hour))
	_check(police.radio_net.is_busy() and notices.any(func(t: String) -> bool: return t.begins_with("De folga")), "a Central não soube (%s)" % [notices])
	_check(closet.why_not(CIVIL) != "" and closet.why_not(Wardrobe.UNIFORM) == "", "à paisana, só dá para vestir outra coisa")
	var sheets := closet.sheets({})
	_check(sheets.map(func(s: Dictionary) -> String: return s.id) == [Wardrobe.UNIFORM, CIVIL], "o armário de quem começou tem %s" % [sheets.map(func(s: Dictionary) -> String: return s.id)])
	_check(sheets[1].chosen and not sheets[0].chosen and sheets[1].why_not != "" and sheets[0].why_not == "", "a tela não sabe o que ele está vestindo")
	await _seconds(8.0)
	police.radio_net.clear()
	GameState.look[Wardrobe.CLOSET].append("moletom_cinza")
	notices.clear()
	await _wear("moletom_cinza")
	_check(Wardrobe.worn() == "moletom_cinza" and not police.radio_net.is_busy() and notices.is_empty(), "de uma roupa para outra, ninguém precisa saber (%s)" % [notices])
	await _wear(Wardrobe.UNIFORM)
	_check(not GameState.off_duty and notices.has("De serviço"), "a farda não o pôs de serviço (%s)" % [notices])
	_check(Wardrobe.chosen(Wardrobe.CLOTHES).id == "moletom_cinza", "a última roupa não ficou como a dele")
	EventBus.fade_requested.disconnect(dark)
	# com um chamado oferecido ou em andamento, ninguém larga o serviço
	_check(police.calls.offer(), "não houve chamado")
	_check(closet.why_not(CIVIL).contains("chamado"), "saiu de folga com um chamado tocando ('%s')" % closet.why_not(CIVIL))
	await _wear(CIVIL)
	_check(not GameState.off_duty, "a recusa mudou a roupa")
	police.calls.cancel()


# ------------------------------------------------------------------ a folga

## De folga não há ordem, chamado, arma, viatura, garagem, munição nem soldo correndo; comprar e conversar continuam. De
## farda, tudo volta.
func _folga() -> void:
	var base: Dictionary = Garage.bases()[0]
	var yard: Vector3 = Garage.yards(world.layout)[0]
	var car := session.entities.vehicle("viatura_base_2")
	for off: bool in [true, false]:
		var how := "de folga" if off else "de farda"
		var passing := session.crowd.active + session.crowd.routine.npcs()
		await _wear(CIVIL if off else Wardrobe.UNIFORM)
		passing = passing.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.visible)
		_check(passing.size() > 3 and passing.any(func(n: NPC) -> bool: return n.barks.any(func(t: String) -> bool: return t.contains(Crowd.TO_POLICE))) != off,
			"%s: entre %d pessoas que já estavam na rua, alguém o chama de policial?" % [how, passing.size()])
		await _until(func() -> bool: return not police.radio_net.is_busy(), 20.0)
		notices.clear()
		# ordem a quem está na frente
		await _face_wall(base.vestiario, 8.0)
		player.rotation.y += PI
		session.camera_rig.snap_behind(player.rotation.y)
		var who := _visitor(player.global_position - player.global_transform.basis.z * 3.0)
		await _seconds(0.4)
		_check((police.target != null) != off, "%s: alguém na mira de uma ordem: %s" % [how, police.target != null])
		await _act("order")
		_check((police.encounter != null) != off, "%s: a ordem começou uma abordagem? %s" % [how, police.encounter != null])
		_check(notices.any(func(t: String) -> bool: return t.contains("vestiário")) == off, "%s: avisos %s" % [how, notices])
		police.reset()
		who.set_present(false)
		# rádio
		notices.clear()
		await _seconds(PoliceDirector.REMIND / 1000.0)
		await _act("radio")
		_check((police.calls.state != CallDirector.State.QUIET or police.radio_net.is_busy()) != off, "%s: pediu chamado, e a Central respondeu? %s" % [
			how, police.radio_net.is_busy()])
		police.calls.cancel()
		_check(police.calls.offer() != off, "%s: a Central ofereceu um chamado? %s" % [how, police.calls.state != CallDirector.State.QUIET])
		police.calls.cancel()
		police.radio_net.clear()
		police.calls.enabled = true
		police.calls._next = 0.05
		await _seconds(0.5)
		_check((police.calls.state != CallDirector.State.QUIET) != off and (police.calls._next == 0.05) == off,
			"%s: o próximo chamado veio? %s (faltando %.2f s)" % [how, police.calls.state != CallDirector.State.QUIET, police.calls._next])
		police.calls.enabled = false
		police.calls.cancel()
		police.radio_net.clear()
		# arma
		police.gunplay.toggle()
		_check(police.gunplay.drawn != off and (police.why_not_draw() != "") == off, "%s: arma na mão? %s ('%s')" % [how, police.gunplay.drawn, police.why_not_draw()])
		police.gunplay.holster(true)
		# viatura e chaves
		_check((session.driving.why_not(car) != "") == off, "%s: viatura: '%s'" % [how, session.driving.why_not(car)])
		var fine := closet.session.garage.why_not(Garage.item("moto"), base)
		_check((fine != "") == off, "%s: chaves: '%s'" % [how, fine])
		# munição e oficina no pátio
		police.gunplay.weapon().loaded = 1
		player.teleport(yard + Vector3(2.0, 0.1, 2.0), 0.0)
		await _seconds(0.8)
		_check(police.gunplay.weapon().is_full() != off, "%s: munição reposta? %s" % [how, police.gunplay.weapon().is_full()])
		# soldo
		var before := GameState.duty_time
		await _seconds(1.0)
		_check((GameState.duty_time > before + 0.5) != off, "%s: o tempo de serviço andou %.1f s" % [how, GameState.duty_time - before])
		GameState.duty_time = Payroll.SHIFT + 1.0
		var money := GameState.money
		await _seconds(1.5)
		_check((GameState.money > money) != off, "%s: recebeu? %s" % [how, GameState.money > money])
		GameState.duty_time = 0.0
		police.radio_net.clear()
		await get_tree().process_frame
		_check(ui.hud._rank.text.contains("DE FOLGA") == off, "%s: na tela, '%s'" % [how, ui.hud._rank.text])
		_check(police.is_idle() and session.shopping.can_shop(), "%s: não dá para comprar" % how)
		# quem chegou depois
		passing = session.crowd.active + session.crowd.routine.npcs()
		_check(passing.size() > 3 and passing.any(func(n: NPC) -> bool: return n.barks.any(func(t: String) -> bool: return t.contains(Crowd.TO_POLICE))) != off,
			"%s: entre %d pessoas na rua, alguém o chama de policial?" % [how, passing.size()])


# ------------------------------------------------------------------ a aparência

## Cabelo e barba valem com qualquer roupa, a farda não muda, o nome nas costas é só dela, e o boneco do jogo é o mesmo
## que a tela mostra.
func _aparencia() -> void:
	var plain := Appearance.for_character("ventura")
	_check(Appearance.key(Wardrobe.look()) == Appearance.key(plain), "quem nunca mudou nada devia ser o Ventura de sempre")
	_check(_body()._back_text != null and _body()._back_text.text == "POLÍCIA", "de farda, sem o nome nas costas")
	GameState.look[Wardrobe.HAIR] = "crespo"
	GameState.look[Wardrobe.BEARD] = "cheia"
	closet.dress()
	var a := _body().appearance
	_check(a.hair == "curly" and a.facial_hair == "beard" and a.outfit == "tactical" and a.extras == plain.extras and a.skin == plain.skin, "de farda, com cabelo e barba novos: %s" % a)
	_body().wear_helmet(true)
	_check(_body().mesh_instance.mesh == HumanoidMesh.get_mesh(Appearance.helmeted(a)), "de capacete, é outra pessoa")
	await _wear(CIVIL)
	a = _body().appearance
	_check(a.hair == "curly" and a.facial_hair == "beard" and a.outfit == "casual" and (a.extras as Array).is_empty() and a.hero and a.height == plain.height, "à paisana: %s" % a)
	_check(not _body().has_helmet() and _body()._back_text == null, "à paisana, com capacete ou com o nome da polícia nas costas")
	for id: String in ["", CIVIL]:
		_check(Appearance.key(Wardrobe.look({Wardrobe.CLOTHES: id})) == Appearance.key(closet.sheets({}).filter(func(s: Dictionary) -> bool: return s.id == id)[0].look), "a tela mostra outra roupa para '%s'" % id)
	_check(Wardrobe.look({Wardrobe.HAIR: "navalha"}).hair == "bald" and Wardrobe.look().hair == "curly", "provar um corte mudou o cabelo dele")
	await _wear(Wardrobe.UNIFORM)
	_check(_body()._back_text != null and _body().appearance.outfit == "tactical", "a farda voltou sem o nome nas costas")
	await _seconds(0.5)
	var kept := HumanoidMesh._fixed.size()
	for cut: String in ["maquina", "navalha", "curto"]:
		GameState.look[Wardrobe.HAIR] = cut
		closet.dress()
		await _seconds(1.0)
		_check(HumanoidMesh._fixed.has(Appearance.key(Appearance.helmeted(Wardrobe.look()))), "%s: a malha de capacete não ficou pronta" % cut)
	_check(HumanoidMesh._fixed.size() == kept, "cada corte deixou malhas guardadas (%d, eram %d)" % [HumanoidMesh._fixed.size(), kept])


# ------------------------------------------------------------------ a partida salva

## O armário vai com a carreira. A campanha volta como estava, à paisana; o plantão livre começa sempre de farda. Partida de
## antes, ou com lixo no lugar, abre com o Ventura de sempre.
func _salvo() -> void:
	GameState.look = {"roupas": "moletom_cinza", "cabelos": "maquina", "barbas": "bigode", "armario": ["moletom_cinza"]}
	GameState.off_duty = true
	var was := GameState.look.duplicate(true)
	SaveSystem.save_game(SaveSystem.SHIFT)
	SaveSystem.save_game(SaveSystem.CAMPAIGN)
	session.new_shift()
	world.time_of_day.paused = true
	_check(not GameState.off_duty and GameState.look == was, "plantão novo: de folga %s, armário %s" % [GameState.off_duty, GameState.look])
	_check(_body().appearance.outfit == "tactical" and _body().appearance.hair == "buzz" and _body().appearance.facial_hair == "mustache", "plantão novo: %s" % _body().appearance)
	_check(session.continue_game(), "a campanha não abriu")
	await _seconds(0.3)
	_check(GameState.off_duty and GameState.look == was and _body().appearance.outfit == "hoodie", "campanha: de folga %s, %s" % [GameState.off_duty, _body().appearance])
	for old: Variant in [null, "camiseta", {}, {"roupas": 3, "cabelos": "topete", "barbas": null, "armario": "tudo"}, {"roupas": "capa", "armario": ["capa"]}]:
		GameState.from_dict({"xp": 100, "look": old, "off_duty": old is Dictionary})
		_check(Wardrobe.chosen(Wardrobe.CLOTHES).id == CIVIL and Wardrobe.chosen(Wardrobe.HAIR).id == "curto" and Wardrobe.chosen(Wardrobe.BEARD).id == "feita",
			"partida com %s: %s" % [old, GameState.look])
		closet.dress()
		_check(closet.sheets({}).size() == 2, "partida com %s: %d linhas no armário" % [old, closet.sheets({}).size()])
	GameState.from_dict({"xp": 100})
	_check(not GameState.off_duty and GameState.look[Wardrobe.CLOSET].is_empty(), "partida de antes da folga: %s" % GameState.look)
	GameState.look[Wardrobe.CLOSET].append("camisa_azul")
	GameState.off_duty = true
	GameState.reset()
	_check(GameState.look[Wardrobe.CLOSET].is_empty() and not GameState.off_duty, "a carreira nova herdou o armário ou a folga")
	session.new_shift()
	world.time_of_day.paused = true
	police.calls.enabled = false


# ------------------------------------------------------------------ a história

## Uma missão chama Ventura de farda, com o cabelo que ele tiver, e nela não há folga.
func _missao() -> void:
	GameState.look[Wardrobe.HAIR] = "crespo"
	await _wear(CIVIL)
	_check(GameState.off_duty, "não saiu de folga")
	MissionManager.start_mission(CHAPTER)
	await _seconds(0.2)
	_check(not GameState.off_duty and _body().appearance.outfit == "tactical" and _body().appearance.hair == "curly", "na missão: de folga %s, %s" % [GameState.off_duty, _body().appearance])
	_check(closet.why_not(CIVIL).contains("missão"), "dá para sair de folga numa missão ('%s')" % closet.why_not(CIVIL))
	await _wear(CIVIL)
	_check(not GameState.off_duty, "saiu de folga numa missão")
	if session.cinematics.is_playing():
		session.cinematics.skip()
	for base: Dictionary in Garage.bases():
		await _face_wall(base.vestiario, 1.6)
		_check(_offer() != "vestiario_" + str(base.id), "%s: a porta se oferece numa missão" % base.id)
	session.end_session()
	session.new_shift()
	world.time_of_day.paused = true
	police.calls.enabled = false
