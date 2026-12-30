extends "res://tools/shot_stage.gd"
## Fotos do carro de Ventura (validação visual): a vaga nas duas bases, o carro lavado, usado e coberto de poeira, a tela ao
## volante, a batida de folga, que ele paga do bolso, o celular no lugar do rádio e a oficina do Pilha, da rua ao conserto.
##   xvfb-run -s "-screen 0 2400x1200x24" godot --fixed-fps 20 --path . res://tools/workshop_shots.tscn -- <pasta> vaga poeira volante batida celular oficina conserto
## HORA (variável de ambiente) muda a cena.

const SUNNY := Vector3(-30, 0, 228)            # no calçadão, ao sol

var cam: Camera3D
var car: Vehicle


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 10.0)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	ui.hud_hidden = true
	ui.hud.visible = false
	car = session.own_car.car
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


func _frame(at: Transform3D, from: Vector3, look: Vector3) -> void:
	cam.global_position = at * from
	cam.look_at(at * look)
	cam.make_current()


func _off_duty() -> void:
	GameState.off_duty = true
	GameState.look = {"roupas": "camiseta_jeans", "cabelos": "curto", "barbas": "feita", "armario": ["camiseta_jeans"]}
	session.wardrobe.dress()
	session.police.change_duty()


## O carro esperando na vaga pintada, de perto e com o pátio em volta.
func _vaga() -> void:
	_off_duty()
	for base: Dictionary in Garage.bases():
		var slot: Transform3D = world.layout.anchors[base.particular]
		player.teleport(slot * Vector3(-3.4, 0.05, 0.6), slot.basis.get_euler().y - 1.2)
		await _seconds(1.5)
		car.place(Vector3(0, 0, 500), 0.0)
		session.own_car.come()
		await _seconds(1.0)
		_frame(slot, Vector3(-5.6, 2.3, -5.2), Vector3(0.2, 0.7, 0.3))
		await _shot("vaga_%s" % base.id)
		_frame(slot, Vector3(-11.0, 6.5, -13.0), Vector3(0, 0.6, 1.0))
		await _shot("vaga_%s_patio" % base.id)


## Lavado, com a poeira de quem roda, e coberto dela; e amassado.
func _poeira() -> void:
	_off_duty()
	player.teleport(SUNNY + Vector3(6, 0.05, 0), 0.0)
	await _seconds(1.5)
	car.place(SUNNY + Vector3(0, 0.2, 0), 0.6)
	await _seconds(0.6)
	for dirt: float in [0.0, 0.35, 0.65, 1.0]:
		car.dirt = dirt
		await _seconds(0.3)
		_frame(car.global_transform, Vector3(-3.6, 1.5, -3.9), Vector3(0, 0.62, 0))
		await _shot("poeira_%d" % int(dirt * 100))


## Ao volante, com a tela do jogo: os comandos de quem dirige um carro sem sirene.
func _volante() -> void:
	_off_duty()
	player.teleport(SUNNY + Vector3(6, 0.05, 0), 0.0)
	await _seconds(1.5)
	car.dirt = 0.5
	var l: RoadNetwork.Lane = session.traffic.net.nearest(Vector3(-60, 0, 208)).lane
	car.place(l.at(12.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	session.driving.start_at_wheel(car, 9.0)
	ui.hud_hidden = false
	ui.hud.visible = true
	await _seconds(1.2)
	await _shot("volante")


## Bateu num carro parado: quem dirige desce, e assumir a culpa sai da carteira de Ventura.
func _batida() -> void:
	_off_duty()
	var traffic := session.traffic
	traffic.enabled = false
	traffic.restart()
	var l: RoadNetwork.Lane = traffic.net.nearest(Vector3(-60, 0, -152)).lane
	player.teleport(l.at(4.0), 0.0)
	await _seconds(1.5)
	car.dirt = 0.5
	car.place(l.at(4.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	session.driving.start_at_wheel(car, 9.0)
	var o := traffic.spawn("sedan", l, 24.0)
	o.v = 0.0
	o.alarm = 60.0
	o.alarm_at = o.position() + o.forward() * 5.0
	session.driving.autopilot = {"accel": 0.5, "steer": 0.0, "handbrake": false}
	await _until(func() -> bool: return police.road.crash != null, 6.0)
	session.driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
	await _until(func() -> bool: return police.road.crash.phase == CarCrash.Phase.WAITING, 15.0)
	session.driving.autopilot = {}
	session.driving.leave()
	await _until(func() -> bool: return session.driving.phase == Driving.Phase.ON_FOOT, 8.0)
	var n := police.road.crash.npc
	player.global_position = n.global_position - l.dir * 1.7 + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	await _seconds(0.4)
	ui.hud_hidden = false
	ui.hud.visible = true
	session.camera_rig.camera.make_current()
	n._on_interacted(player)
	await _seconds(1.6)
	await _shot("batida_1_conversa")
	await _until(func() -> bool: return DialogueManager.is_awaiting_choice(), 20.0, true)
	await _seconds(0.6)
	await _shot("batida_2_escolha")
	for i in DialogueManager.current_line.choices.size():
		if DialogueManager.current_line.choices[i].act == "assumir":
			DialogueManager.choose(i)
			break
	await _until(func() -> bool: return not DialogueManager.is_active(), 20.0, true)
	await _seconds(0.8)
	await _shot("batida_3_pagou")


## Saiu de serviço: quem fala com a Central é o celular.
func _celular() -> void:
	var door: Transform3D = world.layout.anchors[Garage.bases()[0].vestiario]
	_stand(door * Vector3(0.0, 0, -1.7), door * Vector3(0, 0, -8.0))
	await _seconds(1.0)
	GameState.look.armario = ["camiseta_jeans"]
	await session.wardrobe.change("camiseta_jeans")
	await _seconds(1.2)
	_frame(player.global_transform, Vector3(1.0, 1.55, -1.9), Vector3(0, 1.35, 0))
	await _shot("celular")


## A oficina vista da rua, da avenida e por dentro, com o mecânico no posto e o carro no pátio.
func _oficina() -> void:
	await _park_at_shop()
	var shop: Transform3D = Transform3D(Basis.IDENTITY, Vector3(879.8, 0.16, -524.0))
	player.teleport(shop * Vector3(-14.0, 0.05, -9.0), PI)
	await _seconds(2.0)
	for v: Array in [["rua", Vector3(-8.5, 2.2, -18.5), Vector3(0.5, 2.1, 0)], ["avenida", Vector3(24.0, 2.8, -11.0), Vector3(1.5, 2.2, 0)],
			["mecanico", Vector3(-1.6, 1.7, -6.4), Vector3(-5.0, 1.15, 0.2)], ["dentro", Vector3(3.6, 1.9, -2.7), Vector3(-4.6, 1.0, 1.8)]]:
		_frame(shop, v[1], v[2])
		await _seconds(0.3)
		await _shot("oficina_" + v[0])


## Do botão ao carro pronto, como quem joga vê.
func _conserto() -> void:
	await _park_at_shop()
	var n: NPC = await StallFinder.open(session, "oficina")
	GameState.money = 430
	ui.hud_hidden = false
	ui.hud.visible = true
	session.camera_rig.camera.make_current()
	session.camera_rig.snap_behind(player.rotation.y)
	await _seconds(0.8)
	await _shot("conserto_1_botao")
	n._on_interacted(player)
	await _until(func() -> bool: return DialogueManager.is_awaiting_choice(), 20.0, true)
	await _seconds(0.6)
	await _shot("conserto_2_preco")
	DialogueManager.choose(0)
	await _until(func() -> bool: return not DialogueManager.is_active(), 20.0, true)
	await _until(func() -> bool: return not player.control_enabled, 5.0)
	await _until(func() -> bool: return player.control_enabled, 10.0)
	await _seconds(1.0)
	await _shot("conserto_3_pronto")
	ui.hud_hidden = true
	ui.hud.visible = false
	_frame(car.global_transform, Vector3(-3.6, 1.5, -3.9), Vector3(0, 0.62, 0))
	await _shot("conserto_4_carro")


## De folga, com o carro batido e sujo no pátio da oficina, e ela à vista.
func _park_at_shop() -> void:
	_off_duty()
	player.teleport(Vector3(866.0, 0.21, -533.5), PI)
	await _seconds(1.0)
	GameState.own_car = {"condition": 45.0, "dirt": 0.7, "dents": [[0.45, 0.6, -1.9, 0.0, 0.0, 0.12, 0.6], [-0.7, 0.7, 0.5, 0.1, 0.0, 0.0, 0.5]]}
	session.own_car.restore()
	car.place(Vector3(881.0, 0.2, -529.9), PI * 0.5)
	await _seconds(0.6)
