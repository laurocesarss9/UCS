class_name DialogueDirector
extends Node
## Encena os diálogos: trava o controle do jogador, vira os personagens um para o outro e corta para
## quem fala. Os planos (abertura, por cima do ombro, fechado, aberto, de longe) são do
## DialogueShots; aqui se escolhe, de cada um, o lugar de onde nada tapa o rosto. A fala pode pedir
## um plano ("shot"): "wide", aberto, para uma ação de corpo inteiro; "close", fechado no rosto,
## para o que pesa na história.
## Diálogos com "mode": "radio" não mexem na câmera nem no controle.

const STAGE := 2.3                   # em volta de quem conversa, ninguém da multidão para no quadro
const ELBOW_ROOM := 0.2              # folga entre a câmera e o corpo de quem está perto dela (m)

var player: Player
var camera_rig: CameraRig
var cinematics: CinematicPlayer
var crowd: Crowd
var _conversation := false
var _partner: Node3D
var _shot_count := 0
var _side := 1.0                     # lado da conversa em que a câmera está (ver DialogueShots)


func setup(p: Player, cam: CameraRig, cin: CinematicPlayer, people: Crowd = null) -> void:
	name = "DiretorDeDialogo"
	player = p
	camera_rig = cam
	cinematics = cin
	crowd = people
	DialogueManager.started.connect(_on_started)
	DialogueManager.line_started.connect(_on_line)
	DialogueManager.finished.connect(_on_finished)
	DialogueManager.stopped.connect(_on_finished)


func _on_started(id: String) -> void:
	var def: Dictionary = DialogueManager.dialogues.get(id, {})
	_partner = null
	for key: String in DialogueManager.participants.keys():
		var n: Variant = DialogueManager.participants[key]
		if key != "ventura" and n is Node3D and is_instance_valid(n):
			_partner = n
			break
	_conversation = str(def.get("mode", "conversation")) != "radio" and _partner != null
	_shot_count = 0
	_side = 1.0
	if not _conversation:
		return
	player.set_control(false)
	player.velocity = Vector3.ZERO
	player.face_towards(_partner.global_position)
	if _partner is NPC:
		(_partner as NPC).face_point(player.global_position)
		(_partner as NPC).rig.wear_helmet(false)       # quem largou a moto e correu: ninguém conversa de capacete
	EventBus.letterbox_requested.emit(true)


func _on_line(line: Dictionary) -> void:
	if not _conversation:
		return
	var speaker := str(line.get("speaker", ""))
	# conversa com mais de uma pessoa: a câmera e Ventura acompanham quem fala
	var who: Variant = DialogueManager.participants.get(speaker)
	if speaker != "ventura" and who is Node3D and is_instance_valid(who) and who != _partner:
		_partner = who
		player.face_towards(_partner.global_position)
	if _partner == null or not is_instance_valid(_partner):
		return
	if crowd != null:
		crowd.clear_stage([player.global_position, _partner.global_position], STAGE)
	var pair := DialogueShots.Pair.new(player.head_position(), _head(_partner), -player.global_transform.basis.z, speaker == "ventura")
	pair.side = _side
	pair.lap = DialogueShots.LAP if pair.ventura_speaks and _partner is NPC and (_partner as NPC).is_seated() else 0.0
	_show(_shot_for(line, pair), pair)
	camera_rig.light_face(pair.subject, player if pair.ventura_speaks else _partner)
	player.rig.listening = speaker != "ventura"
	player.rig.look_target = pair.other


func _shot_for(line: Dictionary, p: DialogueShots.Pair) -> DialogueShots.Shot:
	var choices := not (line.get("choices", []) as Array).is_empty()
	var car := (_partner as NPC).ride if _partner is NPC else null
	if car != null and player.ride == null:
		return DialogueShots.window(p, car.global_transform, car.dims, _shot_count == 0, choices)
	match str(line.get("shot", "")):
		"wide":
			return DialogueShots.wide(p)
		"close":
			return DialogueShots.close(p, choices)
	if p.dist > DialogueShots.FAR:
		return DialogueShots.far_opening(p) if _shot_count == 0 else DialogueShots.far(p, choices)
	return DialogueShots.opening(p) if _shot_count == 0 else DialogueShots.over_shoulder(p)


## Leva a câmera ao melhor lugar do plano. O primeiro plano da conversa decide o lado da câmera.
func _show(shot: DialogueShots.Shot, p: DialogueShots.Pair) -> void:
	var exclude: Array[RID] = []
	if p.ventura_speaks or not shot.listener_blocks:
		exclude.append(player.get_rid())
	if _partner is CollisionObject3D and not (p.ventura_speaks and shot.listener_blocks):
		exclude.append((_partner as CollisionObject3D).get_rid())
	var from := _choose(shot, exclude)
	if _shot_count == 0:
		_side = p.side_of(from)
	var cut := _shot_count > 0 or not shot.fly_in
	if shot.push > 0.0:
		# corta um pouco atrás e chega devagar
		camera_rig.set_shot(from + (from - shot.look).normalized() * shot.push, shot.look, shot.rate, cut, shot.fov)
		cut = false
	camera_rig.set_shot(from, shot.look, shot.rate, cut, shot.fov, shot.focus)
	_shot_count += 1


func _on_finished(_id: String) -> void:
	player.rig.listening = false
	player.rig.look_target = null
	if _conversation and player.rig.pose != "idle":
		player.rig.pose = "idle"
	if not _conversation:
		return
	_conversation = false
	# Se a missão encadeou outro diálogo ou uma cinemática, eles assumem a câmera.
	await get_tree().process_frame
	if DialogueManager.is_active() or (cinematics != null and cinematics.is_playing()):
		return
	EventBus.letterbox_requested.emit(false)
	camera_rig.release_shot()
	player.set_control(player.health > 0.0)


func _head(n: Node3D) -> Vector3:
	if n.has_method("head_position"):
		return n.call("head_position")
	if n is NPC:
		return (n as NPC).rig.head_position()
	return n.global_position + Vector3(0, 1.6, 0)


## Escolhe, entre os lugares do plano (em ordem de preferência), o que vê o alvo sem paredes nem
## corpos no caminho e que menos precisou ser recuado por causa de paredes. Cada ponto de `must_see`
## tapado pesa contra (plano aberto: cabeça e tronco dos dois).
func _choose(shot: DialogueShots.Shot, exclude: Array[RID]) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var best_score := -INF
	for i in shot.from.size():
		var c := _pull_in(space, shot.look, shot.from[i])
		var want := shot.look.distance_to(shot.from[i])
		var got := shot.look.distance_to(c)
		var score := got / maxf(want, 0.01) * 2.0 - float(i) * (0.3 if shot.must_see.is_empty() else 0.06)
		for p in shot.must_see:
			if not _line_clear(space, c, p, exclude):
				score -= 1.0
		if got >= 0.7 and _line_clear(space, c, shot.look, exclude):
			score += 10.0
		if score > best_score:
			best_score = score
			best = c
	return best


## Recua a câmera para o lado de dentro de paredes e objetos (varredura de esfera a partir do alvo).
func _pull_in(space: PhysicsDirectSpaceState3D, look: Vector3, from: Vector3) -> Vector3:
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.2
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, look)
	q.motion = from - look
	q.collision_mask = 1 | 32
	var res := space.cast_motion(q)
	if res.is_empty() or res[0] >= 1.0:
		return from
	return look + (from - look) * maxf(res[0] - 0.02, 0.0)


## Verdadeiro se nada (mundo, objetos, personagens) tapa a linha entre a câmera e o rosto.
func _line_clear(space: PhysicsDirectSpaceState3D, from: Vector3, look: Vector3, exclude: Array[RID]) -> bool:
	var d := look - from
	var length := d.length()
	if length < 0.3:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.12
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.exclude = exclude
	# a varredura não vê quem já encosta na câmera (numa roda de gente, ela pode cair dentro de alguém)
	sphere.radius = ELBOW_ROOM
	q.collision_mask = 2 | 4
	if not space.intersect_shape(q, 1).is_empty():
		return false
	sphere.radius = 0.12
	q.motion = d * ((length - 0.25) / length)
	q.collision_mask = 1 | 2 | 4 | 32
	var res := space.cast_motion(q)
	return not res.is_empty() and res[0] >= 1.0
