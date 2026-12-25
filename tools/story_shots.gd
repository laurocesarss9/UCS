extends "res://tools/shot_stage.gd"
## Revisão da história em foto, sem jogar a missão: abre cada objetivo pedido direto no lugar dele, com o cenário dele, e
## fotografa os planos da cinemática (no começo e no fim de cada um) e as primeiras falas da conversa.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/story_shots.tscn -- <pasta> <missão> <objetivo>[:falas] ... [flag=valor ...]
## Sem ser cinemática nem conversa, sai uma foto de como Ventura vê o lugar. Começar pelo meio também confere os cenários
## da missão: cada um precisa bastar sozinho, porque um jogo salvo abre neles.

const EDGES := {"a": 0.12, "b": 0.9}      # em que pontos do plano se fotografa
const FACE_TO_FACE := 1.5                 # m


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(9.0)
	police.partner.leave()
	var wanted: Array[String] = []
	for a in args.slice(2):
		if "=" in a:
			var v := a.get_slice("=", 1)
			GameState.set_flag(a.get_slice("=", 0), v == "true" if v in ["true", "false"] else v)
		else:
			wanted.append(a)
	var objectives: Array = MissionManager.missions[args[1]].objectives
	for w in wanted:
		var id := w.get_slice(":", 0)
		var at := -1
		for i in objectives.size():
			if objectives[i].id == id:
				at = i
		if at < 0:
			print("[fotos] objetivo inexistente: ", id)
			continue
		MissionManager.start_mission(args[1], at)
		await get_tree().process_frame
		var count := int(w.get_slice(":", 1)) if ":" in w else 0
		if objectives[at].type == "cinematic":
			await _film(id)
			await _lines(id, count)          # a conversa que ela abre
		elif objectives[at].type == "talk":
			await _listen(id, objectives[at], count if count > 0 else 3)
		else:
			await _seconds(1.5)
			await _shot(id)
		DialogueManager.stop()
		MissionManager.reset()
	get_tree().quit()


func _film(id: String) -> void:
	var cin := session.cinematics
	var done := {}
	while cin.is_playing():
		var p := cin.progress()
		for e: String in EDGES:
			var key := "%s_%02d%s" % [id, p.i, e]
			if not done.has(key) and float(p.k) >= float(EDGES[e]):
				done[key] = true
				await _shot(key)
		await get_tree().process_frame


func _listen(id: String, obj: Dictionary, count: int) -> void:
	var n := session.entities.npc(String(obj.target))
	if not DialogueManager.is_active():
		var ahead := Vector3.FORWARD.rotated(Vector3.UP, n.rotation.y)
		_stand(n.global_position + ahead * FACE_TO_FACE, n.global_position)
		await _seconds(0.6)
		n.start_story_talk(String(obj.dialogue), player)
	await _lines(id, count)


func _lines(id: String, count: int) -> void:
	for i in count:
		await _seconds(1.1)
		if not DialogueManager.is_active():
			return
		await _shot("%s_f%02d" % [id, i])
		if DialogueManager.is_awaiting_choice():
			DialogueManager.choose(0)
		else:
			DialogueManager.advance()
			DialogueManager.advance()
