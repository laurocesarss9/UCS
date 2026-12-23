extends "res://tools/shot_stage.gd"
## Fotos dos chamados da Central (validação visual):
##   xvfb-run godot --fixed-fps 20 --path . res://tools/call_shots.tscn -- <pasta> <tipo>[:<caso>] ...
##   tipo: som_alto discussao furto perdida mal_subito ronda denuncia assalto; caso: id do sorteio do tipo
##   ("retrovisor", "leite", "fotos"...). Vários tipos na mesma execução montam o mundo uma vez só.

const HOURS := {"som_alto": 21.0, "discussao": 16.0, "furto": 10.5, "perdida": 9.0, "mal_subito": 12.0, "ronda": 17.0, "denuncia": 14.0, "assalto": 15.5}
const TOPICS := {"som_alto": "festa", "discussao": "pretextos", "furto": "variantes", "denuncia": "situacoes", "assalto": "variantes"}

var scene: CallScene
var kind := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(12.0)
	for a in args.slice(1):
		await _shoot(a)
		police.reset()
		await _seconds(0.5)
	get_tree().quit(0)


func _shoot(what: String) -> void:
	kind = what.get_slice(":", 0)
	world.time_of_day.set_hour(float(HOURS[kind]))
	CallBook.forced = {TOPICS[kind]: what.get_slice(":", 1)} if what.contains(":") else {}
	police.calls.offer(kind)
	scene = police.calls.scene
	if scene == null:
		print("[fotos] nenhum lugar para ", kind)
		return
	await _seconds(1.2)
	await _shot(kind + "_1_oferta")
	police.calls.accept()
	_stand(scene.place, scene.place + Vector3.FORWARD)
	await _until(func() -> bool: return scene.entered, 6.0)
	_view(7.5 if kind != "assalto" else 16.0)
	await _seconds(2.5)
	await _shot(kind + "_2_chegada")
	await call("_" + kind)


## Ventura na calçada, a `d` m da cena, olhando para ela (do lado que tiver mais espaço).
func _view(d: float) -> void:
	var side := scene.along if scene.room_to(scene.place, scene.along, d) >= scene.room_to(scene.place, -scene.along, d) else -scene.along
	_stand(scene.place + side * d + scene.curb * 1.2, scene.place)


func _talk_to(key: String) -> void:
	var n: NPC = scene.people[key]
	var dir := player.global_position - n.global_position
	dir.y = 0.0
	_stand(n.global_position + dir.normalized() * 1.6, n.global_position)
	await _seconds(0.5)
	n._on_interacted(player)
	await _seconds(0.8)


func _som_alto() -> void:
	await _talk_to("vizinho")
	await _shot(kind + "_3_vizinho")
	await _to_choice()
	_choose("marca:ouviu")
	await _to_end()
	await _seconds(0.5)
	await _talk_to("dono")
	await _to_choice()
	await _seconds(0.5)
	await _shot(kind + "_4_dono")


func _discussao() -> void:
	(scene as CallDispute).quarrel.tension = 0.99
	await _until(func() -> bool: return (scene as CallDispute).quarrel.shoving > 0.0, 4.0)
	await _seconds(0.5)
	await _shot(kind + "_3_empurrao")
	await _seconds(1.5)
	await _talk_to("a")
	await _to_choice()
	await _seconds(0.4)
	await _shot(kind + "_4_escolhas")


func _furto() -> void:
	await _talk_to("vitima")
	await _to_choice()
	await _seconds(0.4)
	await _shot(kind + "_3_vitima")
	DialogueManager.choose(1)
	await _to_end()
	await _seconds(0.6)
	var n: NPC = scene.people.suspeito
	var back := n.global_position + n.global_transform.basis.z * 9.0
	_stand(back, n.global_position)
	Input.action_press("aim")
	await _seconds(1.2)
	await _shot(kind + "_4_procura")
	Input.action_release("aim")


func _perdida() -> void:
	await _talk_to("idoso")
	await _shot(kind + "_3_encontro")
	await _to_choice()
	DialogueManager.choose(0)
	await _to_end()
	await _seconds(0.5)
	var goal := scene.along_path(player.global_position, scene.along, 12.0)
	var t := 0.0
	while t < 5.0:
		var d := goal - player.global_position
		session.camera_rig.yaw = CityLayout.yaw_from_dir(d)
		player.use_input_override = true
		player.input_override = Vector2(0, -0.35)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	player.use_input_override = false
	session.camera_rig.yaw += PI
	await _seconds(0.4)
	await _shot(kind + "_4_caminho")


func _mal_subito() -> void:
	await _talk_to("acomp")
	await _to_choice()
	await _seconds(0.3)
	await _shot(kind + "_3_escolhas")
	_choose("bom:espaco")
	await _to_choice()
	await _seconds(1.6)
	_choose("bom:conversa")
	await _seconds(1.0)
	await _shot(kind + "_4_amparo")
	await _to_choice()
	_choose("bom:mao")
	await _to_end()
	var m := scene as CallMedical
	await _until(func() -> bool: return m._unit.phase == SupportUnit.Phase.COMING and m._unit.distance_left() < 6.0, 30.0)
	session.camera_rig.yaw = CityLayout.yaw_from_dir(m._unit.stop_point - player.global_position)
	await _seconds(0.4)
	await _shot(kind + "_5_ambulancia")
	await _until(func() -> bool: return DialogueManager.is_active(), 20.0)
	await _seconds(1.0)
	await _shot(kind + "_6_socorrista")


func _ronda() -> void:
	await _talk_to("local0")
	await _to_choice()
	await _seconds(0.4)
	await _shot(kind + "_3_conversa")


func _denuncia() -> void:
	var n: NPC = scene.people.pessoa
	session.camera_rig.yaw = CityLayout.yaw_from_dir(n.global_position - player.global_position)
	Input.action_press("aim")
	await _seconds(4.5)
	await _shot(kind + "_3_observa")
	Input.action_release("aim")
	var dir := player.global_position - n.global_position
	_stand(n.global_position + dir.normalized() * 1.6, n.global_position)
	await _seconds(0.4)
	n._on_interacted(player)
	await _to_choice()
	await _seconds(0.4)
	await _shot(kind + "_4_conversa")


func _to_end() -> void:
	await _until(func() -> bool: return not DialogueManager.is_active(), 20.0, true)


## Espreita, impasse, conversa a distância, rendição, algema e a conversa com quem foi ameaçado.
func _assalto() -> void:
	var s: CallRobbery = scene
	if s.fight == null:
		print("[fotos] nenhum lugar para o confronto")
		return
	s.fight.alarm(s.fight.foes[0])
	await _seconds(1.4)
	var l := s.fight.leader()
	_stand(l.position() + (player.global_position - l.position()).normalized() * 10.0, l.position())
	await _seconds(0.8)
	await _shot(kind + "_3_impasse")
	police.give_order()
	await _seconds(1.0)
	await _shot(kind + "_4_conversa")
	await _to_choice()
	await _seconds(0.4)
	await _shot(kind + "_5_jeitos")
	for i in 7:
		if not DialogueManager.is_active():
			break
		await _until(func() -> bool: return not DialogueManager.is_active() or DialogueManager.is_awaiting_choice(), 12.0, true)
		if not DialogueManager.is_awaiting_choice():
			break
		var best := ""
		for c: Dictionary in DialogueManager.current_line.choices:
			var w := String(c.act)
			if w != "parar" and (best == "" or s.fight.parley._gain(w) > s.fight.parley._gain(best)):
				best = w
		_choose(best)
		await _seconds(0.9)
		if i == 0:
			await _shot(kind + "_6_ventura")
	await _seconds(1.0)
	await _shot(kind + "_7_rende")
	_stand(l.position() + (player.global_position - l.position()).normalized() * 1.7, l.position())
	await _seconds(0.3)
	if l.npc._prompt() != "":
		l.npc._on_interacted(player)
		await _seconds(1.5)
		await _shot(kind + "_8_algema")
	await _until(func() -> bool: return s.how != "" or s.fight.count_state([Opponent.State.SURRENDER]) == 0, 6.0)
	if s.how != "":
		await _talk_to("vitima")
		await _seconds(1.0)
		await _shot(kind + "_9_vitima")
