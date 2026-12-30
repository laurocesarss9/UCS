extends "res://tools/shot_stage.gd"
## Fotos da economia (validação visual): o soldo que entra no fim do turno, a carteira no caderno, as compras e a devolução de
## dinheiro no balcão da Distrital (a oferta em si está em traffic_shots, "suborno").
##   xvfb-run -s "-screen 0 2400x1200x24" godot --fixed-fps 20 --path . res://tools/economy_shots.tscn -- <pasta> soldo lojas rua historia mao propina
## HORA (variável de ambiente) muda a cena.

const CAREER_TAB := 4


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 10.0)
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


## O aviso e o rádio no fim do turno, e a aba da carreira em monitor, celular e 4:3.
func _soldo() -> void:
	GameState.xp = 1250
	GameState.money = 1180
	GameState.duty_time = Payroll.SHIFT
	await _until(func() -> bool: return GameState.money > 1180, 5.0)
	await _seconds(0.8)
	await _shot("soldo_turno")
	await _notebook("soldo_caderno")


## A aba da carreira, no caderno.
func _notebook(id: String) -> void:
	var tabs: TabContainer = ui.mission_log.find_children("*", "TabContainer", true, false)[0]
	for s: Vector2i in [Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(1200, 900)]:
		get_window().size = s
		ui.push(ui.mission_log)
		tabs.current_tab = CAREER_TAB
		await _seconds(0.4)
		await _shot("%s_%dx%d" % [id, s.x, s.y])
		ui.clear_menus()
		await _seconds(0.2)
	get_window().size = Vector2i(1280, 720)


## Dinheiro de motorista, e nem todo ele ainda na carteira: o aviso da Corregedoria, o caderno e a conversa com Telma.
func _propina() -> void:
	session.affairs.take(150)
	session.affairs.take(180)
	session.affairs._known = 0.0
	await _seconds(1.2)
	await _shot("propina_aviso")
	GameState.money = 210
	GameState.spare_kits = 1
	await _notebook("propina_caderno")
	var telma := police.desk.clerk()
	_stand(police.desk.at("atendimento"), telma.global_position)
	await _seconds(1.5)
	await _shot("propina_convite")
	telma._on_interacted(player)
	await _to_choice()
	await _seconds(0.6)
	await _shot("propina_quanto")
	DialogueManager.choose(0)
	await _seconds(1.2)
	await _shot("propina_escreve")
	await _until(func() -> bool: return not DialogueManager.is_active(), 10.0, true)
	await _seconds(0.8)
	await _shot("propina_devolvido")


func _lojas() -> void:
	await _buying({"padaria": "pao_na_chapa", "botequim": "agua_mineral", "farmacia": "isotonico"})


func _rua() -> void:
	await _buying({"trailer": "pastel_de_queijo", "feirante": "banana", "birosca": "refresco_de_caju", "jornaleiro": "jornal_do_dia"})


func _historia() -> void:
	await _buying({"nonato": "cafe", "cida": "bolo_de_fuba", "marlene": "pastel_de_carne"})


## O que se come, se bebe e se lê, de frente e de perto, na hora em que chega à boca.
func _mao() -> void:
	var cam := Camera3D.new()
	cam.fov = 32.0
	add_child(cam)
	cam.make_current()
	ui.hud.visible = false
	for kind: String in HandProp.FOOD + ["jornal"]:
		player.rig.set_prop(kind, true)
		player.rig.pose = "read" if kind == "jornal" else "snack"
		await _seconds(1.0)
		for side: Array in [["frente", Vector3(0.35, 0.0, -1.5)], ["lado", Vector3(1.5, 0.0, -0.35)]]:
			await _until(func() -> bool: return kind == "jornal" or sin(player.rig._time * 3.1) > 0.97, 4.0)
			for n in police.crowd.people_near(player.global_position, 6.0):     # ninguém na frente da câmera
				n.visible = false
			var reading := kind == "jornal"
			var at := player.global_position + Vector3(0.0, 1.3 if reading else 1.47, 0.0)
			cam.global_position = at + player.global_basis * (side[1] as Vector3) * (1.7 if reading else 1.0) + Vector3(0.0, 0.35 if reading else 0.08, 0.0)
			cam.look_at(at)
			await _shot("mao_%s_%s" % [kind, side[0]])
		player.rig.set_prop(kind, false)
	player.rig.pose = "idle"


## Em cada balcão: o convite, a conversa com preço e carteira, e o que fica na mão.
func _buying(list: Dictionary) -> void:
	for key: String in list:
		var n: NPC = await StallFinder.open(session, key)
		if n == null:
			print("[fotos] ninguém atendendo em ", key)
			continue
		await _shot("compra_%s_convite" % key)
		session.shopping.npc_interacted(n, player)
		await _to_choice()
		await _seconds(0.6)
		await _shot("compra_%s_conversa" % key)
		_choose(list[key])
		await _until(func() -> bool: return not DialogueManager.is_active(), 8.0, true)
		await _seconds(1.6)
		await _shot("compra_%s_mao" % key)
		await _until(func() -> bool: return player.rig.pose == "idle", 12.0)
