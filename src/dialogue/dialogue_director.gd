class_name DialogueDirector
extends Node
## Encena os diálogos: trava o controle do jogador, vira os personagens um para o outro e
## escolhe planos de câmera (plano geral na abertura, contraplano sobre o ombro de quem ouve).
## Diálogos com "mode": "radio" não mexem na câmera nem no controle.
## Quem conversa de longe (um impasse) ganha planos próprios: por cima do ombro de Ventura, com
## lente longa, e depois um de cada vez, de perto.

const FAR := 4.2                     # além disso, os dois não cabem juntos num plano de conversa
const STAGE := 2.3                   # em volta de quem conversa, ninguém da multidão para no quadro

var player: Player
var camera_rig: CameraRig
var cinematics: CinematicPlayer
var crowd: Crowd
var _conversation := false
var _partner: Node3D
var _shot_count := 0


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
	if not _conversation:
		return
	player.set_control(false)
	player.velocity = Vector3.ZERO
	player.face_towards(_partner.global_position)
	if _partner is NPC:
		(_partner as NPC).face_point(player.global_position)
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
	var p_head := player.head_position()
	var n_head := _head(_partner)
	var dir := n_head - p_head
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = -player.global_transform.basis.z
		dir.y = 0.0
	var dist := dir.length()
	dir = dir.normalized()
	var right := dir.cross(Vector3.UP).normalized()
	var mid := (p_head + n_head) * 0.5
	var candidates: Array[Vector3] = []
	var look: Vector3
	var exclude: Array[RID] = []
	var must_see: Array[Vector3] = []
	var wide := str(line.get("shot", "")) == "wide"
	var fov := 0.0
	if dist > FAR and not wide:
		exclude.append(player.get_rid())
		if _partner is CollisionObject3D:
			exclude.append((_partner as CollisionObject3D).get_rid())
		if _shot_count == 0:
			look = p_head.lerp(n_head, 0.8) - Vector3(0, 0.25, 0)
			fov = clampf(rad_to_deg(atan(3.4 / (dist + 3.0))) * 2.0, 20.0, 44.0)
			for s: float in [0.62, -0.62, 0.95, -0.95]:
				candidates.append(p_head - dir * 2.9 + right * s + Vector3(0, 0.12, 0))
			must_see.append(n_head)
		else:
			# de frente para quem fala; com escolhas na tela, a cabeça sobe para não ficar atrás delas
			var ventura := speaker == "ventura"
			var subject := p_head if ventura else n_head
			var fwd := -dir if ventura else dir
			var r := fwd.cross(Vector3.UP).normalized()
			look = subject - Vector3(0, 0.16 if (line.get("choices", []) as Array).is_empty() else 0.62, 0)
			fov = 46.0
			for s: float in [0.75, -0.75, 1.3, -1.3]:
				candidates.append(subject - fwd * (2.5 if absf(s) < 1.0 else 2.0) + r * s + Vector3(0, -0.12, 0))
	elif wide:
		# Plano aberto de ação (revista, algemas, socorro): os dois de corpo inteiro, juntos de quem
		# recebe a ação, do ângulo em que nada (poste, árvore, carro) fica na frente
		mid = n_head - dir * minf(dist * 0.5, 0.4)
		look = mid - Vector3(0, 0.45, 0)
		for reach: float in [2.5, 3.1]:
			for deg: float in [90.0, -90.0, 62.0, -62.0, 118.0, -118.0, 40.0, -40.0, 140.0, -140.0]:
				candidates.append(mid + dir.rotated(Vector3.UP, deg_to_rad(deg)) * reach + Vector3(0, 0.05, 0))
		for p: Vector3 in [n_head, p_head]:
			must_see.append(p)
			must_see.append(p - Vector3(0, 0.75, 0))
		exclude.append(player.get_rid())
		if _partner is CollisionObject3D:
			exclude.append((_partner as CollisionObject3D).get_rid())
	elif _shot_count == 0:
		# Plano de abertura: lateral (ou diagonal, em cômodos apertados), os dois no quadro
		look = mid - Vector3(0, 0.12, 0)
		var side := 1.6 + dist * 0.9
		for s: float in [1.0, -1.0]:
			candidates.append(mid + right * side * s + Vector3(0, 0.15, 0) - dir * 0.2)
		for s: float in [1.0, -1.0]:
			candidates.append(mid + (right * s - dir * 0.7).normalized() * side + Vector3(0, 0.25, 0))
			candidates.append(mid + (right * s + dir * 0.7).normalized() * side + Vector3(0, 0.25, 0))
		must_see.append(n_head)
		must_see.append(p_head)
		exclude.append(player.get_rid())
		if _partner is CollisionObject3D:
			exclude.append((_partner as CollisionObject3D).get_rid())
	else:
		# Contraplano sobre o ombro de quem ouve; se o ombro tapar o rosto, abre o ângulo
		var ventura := speaker == "ventura"
		var subject := p_head if ventura else n_head
		var other := n_head if ventura else p_head
		var fwd := -dir if ventura else dir          # de quem ouve para quem fala
		var r := fwd.cross(Vector3.UP).normalized()
		look = subject - Vector3(0, 0.12, 0)
		fov = 40.0
		if other.y - subject.y > 0.45:
			# quem fala está sentado ou abaixado: a câmera desce para perto, em vez de olhar das costas de quem está em pé
			for lateral: float in [0.5, -0.5, 0.9, -0.9]:
				candidates.append(subject - fwd * (1.55 if absf(lateral) < 0.6 else 1.3) + r * lateral + Vector3(0, 0.22, 0))
		for lateral: float in [0.5, -0.5, 0.85, -0.85]:
			var back := 0.95 if absf(lateral) < 0.6 else 0.75
			candidates.append(other - fwd * back + r * lateral + Vector3(0, 0.08, 0))
		for s: float in [1.0, -1.0]:
			candidates.append(mid + r * s * (1.3 + dist * 0.6) + Vector3(0, 0.1, 0))
		if ventura:
			exclude.append(player.get_rid())
		elif _partner is CollisionObject3D:
			exclude.append((_partner as CollisionObject3D).get_rid())
	var from := _choose_shot(look, candidates, exclude, must_see)
	if wide:
		camera_rig.set_shot(from, look, 2.0, _shot_count > 0, 50.0)
	elif dist > FAR:
		camera_rig.set_shot(from, look, 1.6, true, fov)
	else:
		camera_rig.set_shot(from, look, 4.5 if _shot_count > 0 else 3.0, _shot_count > 0, fov)
	camera_rig.light_face(p_head if speaker == "ventura" else n_head)
	_shot_count += 1
	if speaker == "ventura":
		player.rig.talking = true
	else:
		player.rig.talking = false
	player.rig.look_target = n_head


func _on_finished(_id: String) -> void:
	player.rig.talking = false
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


## Escolhe, entre os candidatos (em ordem de preferência), a posição de câmera que vê o alvo
## sem paredes nem corpos no caminho e que menos precisou ser recuada por causa de paredes. Cada
## ponto de `must_see` tapado pesa contra (plano aberto: cabeça e tronco dos dois).
func _choose_shot(look: Vector3, candidates: Array[Vector3], exclude: Array[RID], must_see: Array[Vector3] = []) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var best_score := -INF
	for i in candidates.size():
		var c := _pull_in(space, look, candidates[i])
		var want := look.distance_to(candidates[i])
		var got := look.distance_to(c)
		var score := got / maxf(want, 0.01) * 2.0 - float(i) * (0.3 if must_see.is_empty() else 0.06)
		for p in must_see:
			if not _line_clear(space, c, p, exclude):
				score -= 1.0
		if got >= 0.7 and _line_clear(space, c, look, exclude):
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
	q.motion = d * ((length - 0.25) / length)
	q.collision_mask = 1 | 2 | 4 | 32
	q.exclude = exclude
	var res := space.cast_motion(q)
	return not res.is_empty() and res[0] >= 1.0
