extends "res://tools/shot_stage.gd"
## Revisão dos diálogos em foto, sem jogar a missão: põe o elenco da conversa em volta de Ventura,
## num lugar aberto, e fotografa as falas pedidas (ou, sem pedir nenhuma, as que têm plano próprio).
##   xvfb-run godot --fixed-fps 20 --path . res://tools/talk_shots.tscn -- <pasta> <hora> <diálogo>[:fala,fala] ... [opções]
## Opções: em=x,z,giro (onde Ventura fica; giro em graus) · bira=sit_cuffed (pose de um personagem) ·
## dist=1.6 (distância entre os dois) · espera=0.9 (segundos de fala antes da foto).

const DEFAULT_AT := Vector3(-252.0, 0.0, -205.0)      # pátio da base

var at := DEFAULT_AT
var yaw := 0.0
var gap := 1.6
var wait := 0.9
var poses := {}
var cast: Array[NPC] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	var talks: Array[PackedStringArray] = []
	for a in args.slice(2):
		if a.begins_with("em="):
			var p := a.trim_prefix("em=").split_floats(",")
			at = Vector3(p[0], 0.0, p[1])
			yaw = deg_to_rad(p[2]) if p.size() > 2 else 0.0
		elif a.begins_with("dist="):
			gap = a.trim_prefix("dist=").to_float()
		elif a.begins_with("espera="):
			wait = a.trim_prefix("espera=").to_float()
		elif "=" in a:
			poses[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			talks.append(a.split(":"))
	await _start_shift(float(args[1]) if args.size() > 1 else 16.0)
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	_stand(at, at + ahead * 5.0)
	await _seconds(1.0)
	for t in talks:
		await _talk(t[0], Array(t[1].split(",", false)) if t.size() > 1 else [], ahead)
	get_tree().quit(0)


func _talk(id: String, wanted: Array, ahead: Vector3) -> void:
	var def: Dictionary = DialogueManager.dialogues.get(id, {})
	if def.is_empty():
		print("[fotos] diálogo inexistente: ", id)
		return
	var parts := {"ventura": player}
	for lid: String in def.lines:
		var line: Dictionary = def.lines[lid]
		var who := str(line.get("speaker", ""))
		if who != "" and not parts.has(who):
			parts[who] = _actor(who, parts.size() - 1, ahead)
	if wanted.is_empty():
		wanted = def.lines.keys().filter(func(l: String) -> bool: return str(def.lines[l].get("shot", "")) != "")
	await _seconds(0.4)
	DialogueManager.start(id, parts)
	for lid: String in wanted:
		DialogueManager._goto(lid)
		await _seconds(wait)
		await _shot("%s_%s" % [id.trim_prefix("dlg_"), lid])
	DialogueManager.stop()
	for n in cast:
		n.queue_free()
	cast.clear()
	await _seconds(0.3)


## Alguém do elenco: a primeira pessoa fica de frente para Ventura; as outras, em volta.
func _actor(who: String, i: int, ahead: Vector3) -> NPC:
	var n := NPC.new()
	n.setup_story({"id": "foto_" + who, "character": who, "pose": String(poses.get(who, "idle"))})
	add_child(n)
	var dir := ahead.rotated(Vector3.UP, [0.0, 0.9, -0.9, 1.6][mini(i, 3)])
	n.place(player.global_position + dir * gap, CityLayout.yaw_from_dir(-dir))
	cast.append(n)
	return n
