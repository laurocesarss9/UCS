extends "res://tools/shot_stage.gd"
## Fotos dos chamados da Central (validação visual):
##   xvfb-run godot --fixed-fps 20 --path . res://tools/call_shots.tscn -- <pasta> <tipo>[:<caso>] ...
##   tipo: som_alto discussao furto perdida mal_subito ronda denuncia assalto batida; caso: id do sorteio do tipo
##   ("retrovisor", "leite", "fotos"...); o que tem lugar certo ("fila", "ala"...) é fotografado lá. Vários tipos na mesma
##   execução montam o mundo uma vez só. HORA (variável de ambiente) muda a hora da cena. O chamado do carro furtado é
##   fotografado ao volante, em traffic_shots.

const HOURS := {"som_alto": 21.0, "discussao": 16.0, "furto": 10.5, "perdida": 9.0, "mal_subito": 12.0, "ronda": 17.0, "denuncia": 14.0, "assalto": 15.5, "batida": 16.0}
const TOPICS := {"som_alto": "festa", "discussao": "pretextos", "furto": "variantes", "denuncia": "situacoes", "assalto": "variantes", "batida": "casos"}

var scene: CallScene
var kind := ""
var _name := ""                        # como começa o nome das fotos: o tipo, ou o tipo e o caso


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
	_name = what.replace(":", "_")
	var id := what.get_slice(":", 1) if what.contains(":") else ""
	var list: Array = CallBook.type(kind)[TOPICS[kind]] if id != "" else []
	var one: Array = list.filter(func(v: Dictionary) -> bool: return v.id == id)
	var hour := float((one[0] as Dictionary).horas[0]) + 1.5 if not one.is_empty() and one[0].has("horas") else float(HOURS[kind])
	world.time_of_day.set_hour(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else hour)
	if not one.is_empty() and one[0].has("em"):
		_go_near(one[0])
	await _seconds(0.5)                    # a cidade sabe que anoiteceu
	CallBook.forced = {TOPICS[kind]: id} if id != "" else {}
	police.calls.offer(kind)
	scene = police.calls.scene
	if scene == null:
		print("[fotos] nenhum lugar para ", kind)
		return
	await _seconds(1.2)
	await _shot(kind + "_1_oferta")
	police.calls.accept()
	if scene is CallCrash:                 # os carros surgem na rua enquanto Ventura ainda está longe
		await _until(func() -> bool: return not (scene as CallCrash).cars.is_empty(), 20.0)
	_stand(scene.place, scene.place + Vector3.FORWARD)
	await _until(func() -> bool: return scene.entered, 6.0)
	_view(7.5 if kind != "assalto" else 16.0)
	await _seconds(2.5)
	await _shot(kind + "_2_chegada")
	await call("_" + kind)


## Ventura na calçada, a uns cem metros da quadra em que o caso acontece.
func _go_near(v: Dictionary) -> void:
	var at := world.layout.yard(String(v.lugar)).to_world(float(v.em[0][0]), float(v.em[0][1]))
	var ped := world.layout.ped
	var ids := ped.nodes_near(at, 110.0)
	ids.reverse()
	for id in ids:
		if ped.kinds[id] == PedGraph.Kind.WALK:
			_stand(ped.position(id), at)
			return


func _shot(id: String) -> void:
	await super(id.replace(kind, _name))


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


## Os carros onde pararam, as duas versões, as pistas, a decisão e cada um indo embora.
func _batida() -> void:
	var s := scene as CallCrash
	var ends: Array = [s.cars.a.position(), s.cars.b.position()]
	var mid: Vector3 = (ends[0] + ends[1]) * 0.5
	var ahead: Vector3 = s._lane.dir
	session.camera_rig.set_shot(mid + s.curb * 5.6 + ahead * 5.4 + Vector3(0, 2.5, 0), mid - s.curb * 0.8 + Vector3(0, 0.6, 0), 0.0, true, 54.0)
	await _seconds(0.5)
	await _shot(kind + "_3_carros")
	var hit: Vector3 = (ends[0] - ahead * s.cars.a.half.y if String(s._case.frente) == "a" else ends[1] - ahead * s.cars.b.half.y)
	session.camera_rig.set_shot(hit + s.curb * 3.4 + ahead * 1.2 + Vector3(0, 1.5, 0), hit + Vector3(0, 0.55, 0), 0.0, true, 48.0)
	await _seconds(0.3)
	await _shot(kind + "_3b_amassado")
	session.camera_rig.release_shot()
	for k: String in ["a", "b"]:
		await _until(func() -> bool: return s.prompt_for(k) != "", 6.0)
		await _talk_to(k)
		await _shot("%s_4_conta_%s" % [kind, k])
		await _to_choice()
		await _seconds(0.4)
		await _shot("%s_5_escolhas_%s" % [kind, k])
		await _leave_talk()
	for id: String in s._clues.keys():
		var it: Interactable = s._clues[id]
		var side: Vector3 = s.vehicle("a").global_transform.basis.x if it.ignore_body != null else -ahead
		_stand(it.global_position + side * 0.8, it.global_position)
		await _seconds(0.6)
		await _shot("%s_6_pista_%s" % [kind, id])
		it.interact(player)
		await _seconds(1.2)
	await _until(func() -> bool: return s.prompt_for("a") != "", 6.0)
	await _talk_to("a")
	await _to_choice()
	await _follow("decide")
	await _to_choice()
	await _seconds(0.5)
	await _shot(kind + "_7_decide")
	_choose("culpa:" + String(s._case.culpa))
	await _seconds(1.5)
	await _shot(kind + "_8_fala")
	DialogueManager.advance()
	await _seconds(1.5)
	await _shot(kind + "_9_reage")
	await _to_end()
	_stand(s.place - s._lane.dir * 13.0, s.place)
	for i in 4:
		await _seconds(2.6)
		await _shot("%s_10_vai_%d" % [kind, i])


## Escolhe a resposta que leva à fala `next`.
func _follow(next: String) -> void:
	var list: Array = DialogueManager.current_line.get("choices", [])
	var i := list.find_custom(func(c: Dictionary) -> bool: return String(c.get("next", "")) == next)
	if i < 0:
		print("[fotos] nenhuma escolha leva a ", next)
		return
	DialogueManager.choose(i)
	await get_tree().process_frame


## Encerra a conversa pela última resposta, que é sempre a de sair.
func _leave_talk() -> void:
	DialogueManager.choose((DialogueManager.current_line.choices as Array).size() - 1)
	await _to_end()
	await _seconds(0.4)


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
