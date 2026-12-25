class_name NPC
extends CharacterBody3D
## Personagem não jogável. Dois modos:
##  STORY   — personagem da campanha: inicia o diálogo que a missão liberar (ou comenta algo).
##  AMBIENT — morador/pedestre: caminha por rotas ou fica num ponto com uma pose; comenta o dia.
## Movimento cinemático (posição direta + encaixe no chão): barato para dezenas de pessoas.
##
## Comando externo: abordagem, chamado, perseguição ou escolta assumem a pessoa com take_over().
## Enquanto `busy_by` existir, a multidão e a rotina não a reciclam nem a mandam andar, o aviso de
## interação e a resposta vêm de quem está no comando (npc_prompt / npc_interacted), e hold() para a
## caminhada sem apagar a rota (hand_back() deixa seguir de onde parou).

signal arrived()

enum Mode { STORY, AMBIENT }

const TURN_RATE := 6.0
const CROSS_PACE := 1.45           # passo mínimo de quem atravessa a rua (m/s)
const SIDE_PACE := 0.62            # quanto vai para o lado ao desviar de alguém (m/s)
const COMPANY_RANGE := 5.0         # quem está a esta distância entra na mesma conversa
const STANDING_POSES := ["idle", "arms_crossed", "phone", "talk", "radio", "point", "umbrella", "hands_up", "cuffed", "tired", "work"]

var npc_id := ""
var character_key := "pedestre"
var display_name := ""
var mode := Mode.STORY
var barks: Array[String] = []
var _remarks: Array = []         # frases de um personagem da história: "texto" ou ["texto", condição] (só depois de algo acontecer)
var district := ""
var rig: HumanoidRig
var interactable: Interactable
var home_pose := "idle"
var walk_speed := 1.3
var spot_index := -1            # ponto de ambiente ocupado (Crowd)
var talk_enabled := true
var appearance_row := -1        # aparência numerada da multidão (Crowd): vira figurante e volta igual
var route_loop := -1            # rota de calçada (layout.walk_loops) que está seguindo
var route_lane := 0.0           # e a que distância da linha dela anda, para o lado (m)
var citizen_id := -1            # morador da agenda (Citizens), ou −1
var person_seed := 0            # semente da ficha (PersonFile)
var person: PersonFile = null   # ficha de quem já foi abordado ou envolvido num chamado
var busy_by: Object = null      # sistema no comando (ver acima)
var scene: Object = null        # chamado que responde pela interação sem assumir a pessoa (ela segue livre)
var held := false               # parada por quem está no comando: a rota espera
var sway := 0.0                 # quanto quer andar à direita da linha do caminho, para passar por alguém (SidewalkSense)...
var pace := 1.0                 # ... e que parte do passo dele, enquanto não dá
var manners: SidewalkSense      # quem sabe das pessoas em volta (nulo: ninguém)
var seating: Seating = null     # no banco de um veículo (sit_in, get_out)
var ride: Vehicle:              # o veículo em que está
	get:
		return seating.car if seating != null and is_instance_valid(seating.car) else null
var umbrella_color: Color:      # cor do guarda-chuva (o figurante usa a mesma)
	get:
		return _umbrella.color if _umbrella != null else Color(0.1, 0.1, 0.12)

var _path := PackedVector3Array()
var _path_i := 0
var _path_closed := false
var _path_dir := 1
var _route_mode := false        # rota de ambiente sem fim (follow_route): não "chega"
var _sides := PackedVector3Array()  # em cada ponto da rota, um metro para o lado (Crowd.sides_of)
var _notice_timer := 0.0
var _notice_point := Vector3.ZERO
var _arrive_pose := ""
var _arrive_yaw := NAN
var _moving := false
var _wait := 0.0
var _blocked := 0.0             # há quanto tempo o jogador está no caminho
var _around := 0.0              # lado por onde o contorna (−1 ou 1; 0 = nenhum)
var _talk_timer := 0.0
var _bark_cooldown := 0.0
var _face_yaw := NAN
var _pending_place: Dictionary = {}
var _snap_pending := true
var _marker: ObjectiveMarker
var _umbrella: Umbrella
var _lod_timer := 0.0
var _speed := 0.0
var _base_y_offset := 0.0
var _casting := true
var _driven := false            # andou neste tique por drive()
var _way := Vector3.ZERO        # o rumo em que anda, e quanto está fora da linha dele (sway)
var _off := Vector3.ZERO
var _dodge := {}                # saindo da frente de um carro: {to, pace, from}
var _cars: Array[RoadMover] = []  # veículos por perto (para contornar os parados)
var _curb: Crosswalks.Walk = null  # esperando a vez de atravessar esta faixa de pedestres
var _curb_t := 0.0
var _curb_ask := 0.0
var _crossing := false          # na pista: anda mais depressa e não para no meio
var _seat := {}                 # de onde levantou (volta a sentar quando for liberada)
var _capsule: CapsuleShape3D
var _shape: CollisionShape3D


# ------------------------------------------------------------------ criação
func setup_story(def: Dictionary) -> void:
	mode = Mode.STORY
	npc_id = str(def.get("id", ""))
	name = npc_id
	character_key = str(def.get("character", "pedestre"))
	display_name = DialogueManager.speaker_name(character_key)
	_remarks = def.get("barks", [])
	home_pose = str(def.get("pose", "idle"))
	_init_body(Appearance.for_character(character_key))
	rig.pose = home_pose
	_marker = ObjectiveMarker.new()
	_marker.base_height = 2.15
	add_child(_marker)


func setup_ambient(a: Dictionary, bark_lines: Array[String], district_id: String) -> void:
	mode = Mode.AMBIENT
	character_key = "pedestre" if district_id != "sabia" else "morador"
	display_name = DialogueManager.speaker_name(character_key)
	barks = bark_lines
	district = district_id
	if rig == null:
		_init_body(a)
	else:
		rig.set_appearance(a)


func _init_body(a: Dictionary) -> void:
	collision_layer = 4
	collision_mask = 0
	_shape = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.28
	_capsule.height = 1.7
	_shape.shape = _capsule
	_shape.position = Vector3(0, 0.85, 0)
	add_child(_shape)
	rig = HumanoidRig.new()
	rig.name = "Visual"
	add_child(rig)
	rig.setup(a)
	interactable = Interactable.create(npc_id, "", 0.85)
	interactable.position = Vector3(0, 1.15, 0)
	interactable.prompt_provider = _prompt
	interactable.available_provider = func() -> bool: return talk_enabled and visible and _prompt() != ""
	interactable.idle_provider = func() -> bool: return mode != Mode.STORY and _in_charge() == null
	interactable.interacted.connect(_on_interacted)
	add_child(interactable)


# ------------------------------------------------------------------ comandos
func place(pos: Vector3, yaw: float, snap: bool = true) -> void:
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	rotation = Vector3(0, yaw, 0)
	_face_yaw = NAN
	_way = Vector3.ZERO
	_off = Vector3.ZERO
	sway = 0.0
	pace = 1.0
	_snap_pending = snap
	if is_inside_tree():
		reset_physics_interpolation()


## Reposiciona quando o jogador não estiver vendo (evita "teleporte" na frente dele).
func place_when_hidden(pos: Vector3, yaw: float, pose: String = "") -> void:
	_pending_place = {"pos": pos, "yaw": yaw, "pose": pose}


func set_pose(p: String) -> void:
	home_pose = p
	rig.pose = p


## Em cena ou fora dela (sem corpo, sem colisão, sem conversa).
func set_present(on: bool) -> void:
	visible = on
	collision_layer = 4 if on else 0


## O mesmo, mas só quando ninguém está olhando.
func set_present_unseen(on: bool) -> void:
	if visible != on and _is_hidden():
		set_present(on)


## Caminha pelos pontos; ao chegar adota a pose/direção dadas.
func walk_path(points: PackedVector3Array, closed: bool = false, speed: float = 1.3,
		arrive_pose: String = "", arrive_yaw: float = NAN) -> void:
	_path = points
	_path_closed = closed
	_path_i = 0
	_path_dir = 1
	_route_mode = false
	_sides = PackedVector3Array()
	_curb = null
	walk_speed = speed
	_arrive_pose = arrive_pose
	_arrive_yaw = arrive_yaw
	_moving = points.size() > 0
	if _moving:
		rig.pose = "umbrella" if _umbrella != null and _umbrella.visible else "idle"
		if is_inside_tree():
			_reach_curb()


func walk_to(target: Vector3, speed: float = 1.3, arrive_pose: String = "", arrive_yaw: float = NAN) -> void:
	walk_path(PackedVector3Array([target]), false, speed, arrive_pose, arrive_yaw)


## Segue uma rota de ambiente a partir do ponto mais próximo (pedestres), `lane` metros para o lado da linha dela.
func follow_route(points: PackedVector3Array, closed: bool, start_index: int, direction: int, speed: float,
		sides: PackedVector3Array = PackedVector3Array(), lane: float = 0.0) -> void:
	_path = points
	_sides = sides
	route_lane = lane
	_path_closed = closed
	_path_i = clampi(start_index, 0, points.size() - 1)
	_path_dir = 1 if direction >= 0 else -1
	_route_mode = true
	_curb = null
	walk_speed = speed
	_arrive_pose = ""
	_arrive_yaw = NAN
	_moving = points.size() > 1


## Pula para o primeiro ponto do próprio caminho longe de todos os `points` (num corte de câmera).
func walk_past(points: Array[Vector3], radius: float) -> bool:
	if _path.is_empty():
		return false
	var i := _path_i
	var dir := _path_dir
	var from := global_position
	for k in 60:
		var to := _path[i]
		var steps := maxi(1, int(from.distance_to(to) / 0.6))
		for s in range(1, steps + 1):
			var p := from.lerp(to, float(s) / steps)
			if points.all(func(c: Vector3) -> bool: return Vector2(p.x - c.x, p.z - c.z).length() > radius):
				global_position = p
				_path_i = i
				_path_dir = dir
				_blocked = 0.0
				_around = 0.0
				rotation.y = CityLayout.yaw_from_dir(to - from) if to.distance_to(from) > 0.1 else rotation.y
				_face_yaw = NAN
				reset_physics_interpolation()
				return true
		from = to
		var next := i + dir
		if _path_closed:
			next = posmod(next, _path.size())
		elif next < 0 or next >= _path.size():
			if not _route_mode:
				return false              # chega antes de sair de perto: o lugar dela é ali
			dir = -dir
			next = i + dir
		i = clampi(next, 0, _path.size() - 1)
	return false


func stop_walking() -> void:
	_moving = false
	_wait = 0.0
	_path = PackedVector3Array()


func is_walking() -> bool:
	return _moving


## Senta no banco `seat` do veículo e passa a acompanhá-lo. `settled`: já vinha no carro.
func sit_in(car: Vehicle, seat: int, settled: bool = false) -> void:
	stop_walking()
	_dodge = {}
	_face_yaw = NAN
	_snap_pending = false
	set_umbrella(false)
	seating = car.take_seat(seat, self, settled)
	collision_layer = 0
	_shape.disabled = true


## Desce para `spot` (chão, no mundo) e fica de pé lá.
func get_out(spot: Vector3) -> void:
	seating.leave(spot)


## De pé, fora do carro, onde estiver.
func stand_free() -> void:
	var helmet := seating != null and seating.keeps_helmet()
	seating = null
	_shape.disabled = false
	collision_layer = 4 if visible else 0
	Seating.stand(rig, helmet)
	reset_physics_interpolation()


func _ride_along(delta: float) -> void:
	if ride == null:
		stand_free()                 # o carro sumiu
		return
	seating.step(self, rig, delta)
	_speed = 0.0
	_bark_cooldown = maxf(0.0, _bark_cooldown - delta)
	_talk_timer = maxf(0.0, _talk_timer - delta)
	rig.listening = is_in_dialogue()
	if seating.is_out():
		var yaw := rotation.y
		stand_free()
		rotation = Vector3(0, yaw, 0)
	_update_lod(delta)


# ------------------------------------------------------------------ comando externo

## O corpo do pool passa a ser outra pessoa.
func new_identity(p_seed: int) -> void:
	citizen_id = -1
	person_seed = p_seed
	person = null
	busy_by = null
	scene = null
	held = false
	if seating != null:
		stand_free()
	_seat = {}
	_dodge = {}
	_curb = null
	_crossing = false
	rig.strafe = Vector2(0, 1)
	_talk_timer = 0.0
	_notice_timer = 0.0
	set_low(false)


## Um sistema assume esta pessoa. Falso se outro já estiver com ela.
func take_over(by: Object) -> bool:
	if busy_by != null and busy_by != by and is_instance_valid(busy_by):
		return false
	busy_by = by
	return true


## Devolve a pessoa à vida dela: volta a sentar, ou segue a rota de onde parou.
func hand_back() -> void:
	busy_by = null
	held = false
	rig.look_target = null
	rig.mood = ""
	if not _seat.is_empty():
		var seat := _seat
		_seat = {}
		walk_to(seat.pos, 1.1, seat.pose, seat.yaw)
	elif has_umbrella():
		rig.pose = "umbrella"
	else:
		rig.pose = "idle" if _moving else home_pose


func is_busy() -> bool:
	return busy_by != null or is_in_dialogue()


## Para onde está (a rota fica guardada) e olha para um ponto.
func hold(face: Variant = null) -> void:
	held = true
	_wait = 0.0
	if rig.pose in ["phone", "talk", "umbrella", "dance"] and not has_umbrella():
		rig.pose = "idle"
	if face is Vector3 and not is_seated():
		face_point(face)


func is_seated() -> bool:
	return rig.pose.begins_with("sit")


## Abaixa atrás de alguma coisa (o corpo físico encolhe junto) ou volta a ficar de pé.
func set_low(on: bool) -> void:
	if _capsule == null or on == is_low():
		return
	_capsule.height = 1.1 if on else 1.7
	_shape.position.y = _capsule.height * 0.5
	rig.crouch = 1.0 if on else 0.0


func is_low() -> bool:
	return _capsule != null and _capsule.height < 1.4


## Levanta do banco ou da mesa para um ponto livre ao lado (volta a sentar em hand_back).
func stand_up() -> void:
	if not is_seated():
		return
	var yaw := rotation.y
	_seat = {"pos": global_position, "yaw": yaw, "pose": rig.pose}
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var target := global_position
	for d: Vector3 in [fwd * 0.6, (fwd + right).normalized() * 0.8, (fwd - right).normalized() * 0.8, right * 0.8, -right * 0.8]:
		if fits_at(global_position + d):
			target = global_position + d
			break
	rig.pose = "idle"
	var q := PhysicsRayQueryParameters3D.create(target + Vector3(0, 1.0, 0), target + Vector3(0, -1.5, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		target.y = (hit["position"] as Vector3).y
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(self, "global_position", target, 0.45).set_trans(Tween.TRANS_SINE)


## Cabe uma pessoa em pé neste ponto? (parede, carro ou objeto no caminho)
func fits_at(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.4
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.05, 0))
	q.collision_mask = Vehicle.MASK
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Anda em linha reta até um ponto, comandada de fora (escolta, fuga, cena). Devolve quanto falta.
## A altura acompanha a do ponto, proporcional ao que ainda falta andar.
func drive(point: Vector3, speed: float, delta: float, face_move: bool = true) -> float:
	_driven = true
	var pos := global_position
	var flat := Vector3(point.x - pos.x, 0.0, point.z - pos.z)
	var dist := flat.length()
	_speed = move_toward(_speed, speed, delta * (7.0 if speed > _speed else 12.0))
	if dist < 0.0001:
		return 0.0
	var k := minf(_speed * delta / dist, 1.0)
	global_position = pos + flat * k + Vector3(0.0, (point.y - pos.y) * k, 0.0)
	_way = flat / dist
	if face_move and dist > 0.05:
		_face_yaw = CityLayout.yaw_from_dir(flat / dist)
	return dist * (1.0 - k)


## Velocidade atual (m/s).
func current_speed() -> float:
	return _speed


## Rota de calçada em andamento: [índice do ponto-alvo, direção, velocidade]; vazio se não estiver
## numa (parado num banco, indo a um lugar da agenda).
func route_state() -> Array:
	if not (_route_mode and _moving) or route_loop < 0 or _path.is_empty():
		return []
	return [_path_i, _path_dir, walk_speed]


## Já sai andando nessa velocidade (quem vem da figuração de fundo não para para "arrancar").
func set_current_speed(v: float) -> void:
	_speed = v


## Entra no meio da passada, na fase dada (0..1), sem a transição de "começar a andar".
func sync_walk(phase: float) -> void:
	rig.speed = _speed
	rig.snap_walk(phase)


func walk_phase() -> float:
	return rig.walk_phase()


## Para e olha para um ponto por alguns segundos (sirene, confusão na rua). Sentado, só vira a
## cabeça.
func notice(point: Vector3, seconds: float) -> void:
	_notice_timer = seconds
	_notice_point = point
	if _moving and not _crossing:
		_wait = maxf(_wait, seconds)
	if rig.pose in STANDING_POSES or rig.pose == "stand":
		face_point(point)


## Sai da frente de um carro: passo rápido para o lado, sem perder o caminho que fazia.
func dodge(to: Vector3, pace: float, car_at: Vector3) -> void:
	if is_seated():
		stand_up()
	_dodge = {"to": to, "pace": pace, "from": car_at}
	_face_yaw = NAN


func is_dodging() -> bool:
	return not _dodge.is_empty()


## Empurrão: sai do lugar na hora.
func shove(by: Vector3) -> void:
	var p := global_position + by
	var y: Variant = WalkProbe.ground_y(get_world_3d().direct_space_state, p)
	global_position = Vector3(p.x, float(y) if y != null else p.y, p.z)
	rig.flinch(by.normalized(), 0.8)
	_wait = maxf(_wait, 0.8)


func is_noticing() -> bool:
	return _notice_timer > 0.0


func face_point(p: Vector3) -> void:
	if seating != null:
		return                       # preso ao banco: só a cabeça vira
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.05:
		_face_yaw = CityLayout.yaw_from_dir(d)


## Volta-se para onde estava virado antes de alguém chamar. Durante a conversa ou o susto, fica como está.
func turn_back(yaw: float) -> void:
	if seating == null and _talk_timer <= 0.0 and _notice_timer <= 0.0 and not is_in_dialogue() \
			and absf(angle_difference(rotation.y, yaw)) > 0.02:
		_face_yaw = yaw


func set_mission_marker(on: bool) -> void:
	if _marker != null and _marker.active != on:
		_marker.active = on


func set_umbrella(on: bool, col: Color = Color(0.1, 0.1, 0.12)) -> void:
	if on and _umbrella == null:
		_umbrella = Umbrella.create(col)
		_umbrella.set_shadow(_casting)
		rig.add_child(_umbrella)
	elif on and not _umbrella.color.is_equal_approx(col):
		_umbrella.set_color(col)
	if _umbrella != null:
		_umbrella.visible = on
	if on and rig.pose in ["idle", "phone"]:
		rig.pose = "umbrella"
	elif not on and rig.pose == "umbrella":
		rig.pose = home_pose if home_pose != "umbrella" else "idle"


# ------------------------------------------------------------------ conversa
func _prompt() -> String:
	var who := _in_charge()
	if who != null:
		return str(who.call("npc_prompt", self)) if who.has_method("npc_prompt") else ""
	if mode == Mode.STORY:
		return "Conversar com %s" % display_name
	var p := WorldRegistry.player as Player
	return "" if p != null and p.urgent else "Cumprimentar"


## Quem responde pela interação: o sistema no comando ou o chamado de que a pessoa faz parte.
func _in_charge() -> Object:
	if busy_by != null and is_instance_valid(busy_by):
		return busy_by
	return scene if scene != null and is_instance_valid(scene) else null


func _on_interacted(by: Node) -> void:
	var who := _in_charge()
	if who != null:
		if who.has_method("npc_interacted"):
			who.call("npc_interacted", self, by)
		return
	if mode == Mode.STORY:
		var dlg := MissionManager.get_dialogue_for(npc_id)
		if dlg != "" and DialogueManager.has_dialogue(dlg):
			start_story_talk(dlg, by)
			return
	say_bark(by as Node3D)


## Conversa da missão com esta pessoa.
func start_story_talk(dialogue: String, by: Node) -> void:
	var parts := {character_key: self}
	if by is Node3D:
		parts["ventura"] = by
	_add_company(dialogue, parts)
	DialogueManager.start(dialogue, parts)


## Quem mais da história fala nesta conversa e está ao lado participa dela: a câmera acompanha.
func _add_company(dialogue: String, parts: Dictionary) -> void:
	var lines: Dictionary = DialogueManager.dialogues[dialogue].get("lines", {})
	for id: String in WorldRegistry.entities:
		var n := WorldRegistry.entities[id] as NPC
		if n == null or not n.visible or n.busy_by != null and not n.busy_by is Partner or parts.has(n.character_key) \
				or n.global_position.distance_to(global_position) > COMPANY_RANGE:
			continue
		if lines.values().any(func(l: Dictionary) -> bool: return l.get("speaker", "") == n.character_key):
			parts[n.character_key] = n


func say_bark(listener: Node3D = null) -> void:
	if not _remarks.is_empty():
		barks.assign(_remarks_now())
	if barks.is_empty() or _bark_cooldown > 0.0:
		return
	_bark_cooldown = 2.5
	DialogueManager.bark_as(DialogueManager.speaker_name(character_key), barks[randi() % barks.size()], self)
	_talk_timer = 2.6
	_wait = maxf(_wait, 3.0)
	if listener != null:
		face_point(listener.global_position)
		rig.look_target = listener.global_position + Vector3(0, 1.6, 0)


## O que ele tem a dizer agora: o que depende do que já aconteceu toma o lugar das frases de sempre.
func _remarks_now() -> Array:
	var due := _remarks.filter(func(b: Variant) -> bool: return b is Array and Util.check_condition(b[1], GameState.flags))
	if not due.is_empty():
		return due.map(func(b: Array) -> String: return str(b[0]))
	return _remarks.filter(func(b: Variant) -> bool: return b is String)


## Diz uma frase dada (legenda com "Morador", "Pedestre" ou o nome, se já souber).
func comment(text: String, speaker: String = "") -> void:
	if text == "":
		return
	var who := speaker
	if who == "":
		who = person.label() if person != null else display_name
	DialogueManager.bark_as(who, text, self)
	_talk_timer = 2.4


func head_position() -> Vector3:
	return rig.head_position()


func is_in_dialogue() -> bool:
	return DialogueManager.is_active() and DialogueManager.participants.values().has(self)


# ------------------------------------------------------------------ ciclo
func _physics_process(delta: float) -> void:
	if seating != null:
		_ride_along(delta)
		return
	if _snap_pending:
		_snap_pending = false
		_snap_to_floor()
	if not _pending_place.is_empty() and _is_hidden():
		var pp := _pending_place
		_pending_place = {}
		stop_walking()
		place(pp["pos"], pp["yaw"])
		if str(pp.get("pose", "")) != "":
			set_pose(str(pp["pose"]))
	_bark_cooldown = maxf(0.0, _bark_cooldown - delta)
	var in_dialogue := is_in_dialogue()
	var player := WorldRegistry.player
	if in_dialogue:
		if player != null and busy_by == null:
			rig.look_target = player.global_position + Vector3(0, 1.62, 0)
			if rig.pose in STANDING_POSES:
				face_point(player.global_position)
		_speed = 0.0
	elif not _dodge.is_empty():
		_step_dodge(delta)
	else:
		_talk_timer = maxf(0.0, _talk_timer - delta)
		_notice_timer = maxf(0.0, _notice_timer - delta)
		if _talk_timer <= 0.0 and busy_by == null:
			rig.look_target = _notice_point + Vector3(0, 1.0, 0) if _notice_timer > 0.0 else _ambient_look(player)
		_wait = maxf(0.0, _wait - delta)
		if _driven:
			_driven = false      # quem está no comando já moveu a pessoa neste tique
		elif _moving and _wait <= 0.0 and not held:
			_step_path(delta, player)
		else:
			_speed = move_toward(_speed, 0.0, delta * (4.0 if not held else 7.0))
	if not is_nan(_face_yaw):
		rotation.y = Util.damp_angle(rotation.y, _face_yaw, TURN_RATE, delta)
		if absf(angle_difference(rotation.y, _face_yaw)) < 0.01:
			_face_yaw = NAN
	rig.speed = _speed
	rig.listening = in_dialogue
	_update_lod(delta)


func _step_dodge(delta: float) -> void:
	var to: Vector3 = _dodge.to
	var d := to - global_position
	var flat := Vector3(d.x, 0.0, d.z)
	_speed = move_toward(_speed, float(_dodge.pace), delta * 16.0)
	var step := _speed * delta
	if flat.length() > step:
		var way := flat.normalized()
		global_position += way * step + Vector3(0.0, d.y * step / flat.length(), 0.0)
		var local := global_transform.basis.inverse() * way
		rig.strafe = Vector2(local.x, -local.z)      # de lado, de olho no carro
		return
	global_position = to
	var from: Vector3 = _dodge.from
	_dodge = {}
	rig.strafe = Vector2(0, 1)
	notice(from, 1.2)


func _step_path(delta: float, player: Node3D) -> void:
	if _path.is_empty():
		_moving = false
		return
	var target := _path[_path_i]
	if not _sides.is_empty():
		target += _sides[_path_i] * route_lane
	var pos := global_position
	var to := target - (pos - _off)
	var flat := Vector3(to.x, 0.0, to.z)
	var dist := flat.length()
	# Cede passagem ao jogador; se ele continua parado no caminho, contorna
	if player != null:
		var pd := player.global_position - pos
		pd.y = 0.0
		if pd.length() < 1.15 and dist > 0.01 and pd.normalized().dot(flat / dist) > 0.45:
			_blocked += delta
			if _blocked >= 0.8 and dist < 1.2 and _path_i < _path.size() - 1:
				_advance_point()         # ele está em cima deste ponto: segue para o próximo
			elif _blocked < 0.8 or not _go_around(delta, flat / dist, pd):
				_speed = move_toward(_speed, 0.0, delta * 6.0)
				if _blocked > 1.6 and _bark_cooldown <= 0.0 and mode == Mode.AMBIENT:
					_bark_cooldown = 9.0       # sem espaço para passar
					face_point(player.global_position)
					comment(["Com licença...", "Dá licença, por favor?", "Posso passar?"][randi() % 3])
			return
		_blocked = maxf(0.0, _blocked - delta)
		if _blocked <= 0.0:
			_around = 0.0
	if dist < 0.25:
		if not _is_aside(target):
			_advance_point()
			return
		# desviou de alguém na chegada: ainda falta o passo de lado até o lugar
		_speed = move_toward(_speed, SIDE_PACE, delta * 2.5)
		var rest := _off.move_toward(Vector3.ZERO, _speed * delta)
		global_position += rest - _off
		_off = rest
		return
	if _curb != null and not _may_cross(delta):
		_speed = move_toward(_speed, 0.0, delta * 6.0)
		return
	if _crossing and pos.y > 0.12 and target.y > 0.1:
		_crossing = false
	_speed = move_toward(_speed, maxf(walk_speed, CROSS_PACE) if _crossing else walk_speed * pace, delta * 2.5)
	if not _cars.is_empty() and _pass_car(delta, target, dist):
		return
	var step := minf(_speed * delta, dist)
	var dir := flat / dist
	var next := pos - _off + dir * step
	# altura: interpola entre o ponto anterior e o alvo (indo para o primeiro ponto, de onde está)
	var prev := _prev_point()
	var seg := Vector2(target.x - prev.x, target.z - prev.z)
	if seg.length() > 0.01:
		var t := clampf(Vector2(next.x - prev.x, next.z - prev.z).dot(seg) / seg.length_squared(), 0.0, 1.0)
		next.y = lerpf(prev.y, target.y, t)
	else:
		next.y = pos.y + (target.y - pos.y) * step / dist
	_way = dir
	_shift(delta, dir, dist)
	global_position = next + _off
	_face_yaw = CityLayout.yaw_from_dir(global_position - pos if step > 0.004 else dir)


## Chegou ao fim do caminho, mas ao lado do lugar, e o lugar está livre?
func _is_aside(target: Vector3) -> bool:
	return _off.length() > 0.1 and not _route_mode and _path_i == _path.size() - 1 and (manners == null or not manners.is_taken(target, self))


## Sai da linha para passar por alguém, e volta a ela; quem está chegando aonde ia já não desvia.
func _shift(delta: float, dir: Vector3, dist: float) -> void:
	var arriving := not _route_mode and _path_i == _path.size() - 1 and dist < 1.6
	if sway == 0.0 and _off == Vector3.ZERO:
		return
	_off = _off.move_toward(Vector3.ZERO if arriving else Vector3(-dir.z, 0.0, dir.x) * sway, SIDE_PACE * clampf(_speed, 0.3, 1.5) * delta)


## Anda por conta própria agora, e pode desviar de quem encontrar?
func is_strolling() -> bool:
	return _moving and not held and _wait <= 0.0 and _curb == null and _dodge.is_empty() and not _driven


## O rumo em que anda, ou para onde está virado.
func heading() -> Vector3:
	return _way if _way != Vector3.ZERO else -global_transform.basis.z


## A quantos metros à direita da linha do caminho está agora.
func off_line() -> float:
	return _off.dot(Vector3(-_way.z, 0.0, _way.x))


## O ponto da linha do caminho `ahead` metros adiante, sem passar do próximo ponto dela.
func on_line(ahead: float) -> Vector3:
	var from := global_position - _off
	if _path.is_empty():
		return from
	var to := _path[_path_i] + (_sides[_path_i] * route_lane if not _sides.is_empty() else Vector3.ZERO)
	var d := Vector2(to.x - from.x, to.z - from.z).length()
	return from.lerp(to, clampf(ahead / maxf(d, 0.01), 0.0, 1.0))


## O próximo passo é descer para a pista numa faixa de pedestres? Então espera a vez na calçada.
func _reach_curb() -> void:
	_curb = null
	if mode != Mode.AMBIENT or busy_by != null or Traffic.current == null or not _moving or _path.is_empty():
		return
	var to := _path[_path_i]
	if to.y > 0.08 or global_position.y < 0.08 or absf(global_position.y) > 0.6:
		return
	_curb = Traffic.current.crosswalks.at(to)
	_curb_t = 0.0
	_curb_ask = randf_range(0.0, 0.5)


## Na beira da calçada: olha o sinal e os carros de tempos em tempos. Verdadeiro quando já dá para ir.
func _may_cross(delta: float) -> bool:
	_curb_t += delta
	_curb_ask -= delta
	if _curb_ask > 0.0:
		return false
	_curb_ask = randf_range(0.18, 0.4)
	var t := Traffic.current
	if t != null and not t.may_cross(_curb, self, maxf(walk_speed, CROSS_PACE), _curb_t):
		var car := t.nearest_coming(_curb)
		_face_yaw = CityLayout.yaw_from_dir(Vector3(_path[_path_i].x - global_position.x, 0.0, _path[_path_i].z - global_position.z))
		if car.is_finite() and _notice_timer <= 0.0:
			rig.look_target = car + Vector3(0, 1.0, 0)
		return false
	_curb = null
	_crossing = true
	return true


func is_waiting_to_cross() -> bool:
	return _curb != null


func is_crossing() -> bool:
	return _crossing


## Carro parado no caminho: dá a volta por ele. Falso se o caminho está livre.
func _pass_car(delta: float, target: Vector3, dist: float) -> bool:
	if dist < 3.0 and _path_i < _path.size() - 1 and _cars.any(func(m: RoadMover) -> bool: return m.covers(target)):
		_advance_point()                 # o carro parou em cima deste ponto: segue para o próximo
		return true
	var via := RoadMover.way_round(_cars, global_position, target)
	if via == target:
		return false
	var d := Vector3(via.x - global_position.x, 0.0, via.z - global_position.z)
	if d.length() < 0.01:
		return false
	var p := global_position + d.limit_length(_speed * delta)
	var y: Variant = WalkProbe.ground_y(get_world_3d().direct_space_state, p)
	global_position = Vector3(p.x, float(y) if y != null else p.y, p.z)
	_face_yaw = CityLayout.yaw_from_dir(d.normalized())
	return true


## Um passo para o lado de quem está no caminho. Escolhe o lado mais livre e fica nele até passar.
func _go_around(delta: float, dir: Vector3, blocker: Vector3) -> bool:
	var side := Vector3(-dir.z, 0.0, dir.x)
	if _around == 0.0:
		_around = -1.0 if side.dot(blocker) > 0.0 else 1.0
		if not fits_at(global_position + side * (_around * 1.0)) and fits_at(global_position - side * (_around * 1.0)):
			_around = -_around
	if not fits_at(global_position + side * (_around * 0.35)):
		_around = -_around
		if not fits_at(global_position + side * (_around * 0.35)):
			return false
	_speed = move_toward(_speed, minf(walk_speed, 1.1), delta * 2.5)
	global_position += side * (_around * _speed * delta)
	_face_yaw = CityLayout.yaw_from_dir((dir + side * (_around * 1.5)).normalized())
	return true


func _prev_point() -> Vector3:
	if _path.size() < 2:
		return global_position
	var i := _path_i - _path_dir
	if _path_closed:
		i = posmod(i, _path.size())
	else:
		i = clampi(i, 0, _path.size() - 1)
	return _path[i]


func _advance_point() -> void:
	var n := _path.size()
	if mode == Mode.AMBIENT and _route_mode:
		if _path_closed:
			_path_i = posmod(_path_i + _path_dir, n)
		else:
			var ni := _path_i + _path_dir
			if ni < 0 or ni >= n:
				_path_dir = -_path_dir
				ni = _path_i + _path_dir
			_path_i = clampi(ni, 0, n - 1)
		# pausas ocasionais (vitrine, celular)
		if randf() < 0.12 and (manners == null or manners.has_room(self)):
			_wait = randf_range(1.5, 4.0)
		return
	_path_i += 1
	if _path_i >= n:
		_moving = false
		_path = PackedVector3Array()
		_speed = 0.0
		if _arrive_pose != "":
			set_pose(_arrive_pose)
		if not is_nan(_arrive_yaw):
			_face_yaw = _arrive_yaw
		arrived.emit()
	else:
		_reach_curb()


func _ambient_look(player: Node3D) -> Variant:
	if player == null:
		return null
	var d := player.global_position - global_position
	if d.length() < 4.0 and mode == Mode.STORY:
		return player.global_position + Vector3(0, 1.6, 0)
	if d.length() < 2.6:
		return player.global_position + Vector3(0, 1.6, 0)
	return null


func _snap_to_floor() -> void:
	if not is_inside_tree():
		return
	var p := global_position
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p + Vector3(0, -2.5, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = Vector3(p.x, (hit["position"] as Vector3).y, p.z)
		reset_physics_interpolation()


func _is_hidden() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return true
	var d := cam.global_position.distance_to(global_position)
	if d > 45.0:
		return true
	return d > 12.0 and not cam.is_position_in_frustum(global_position + Vector3(0, 1.0, 0))


func has_umbrella() -> bool:
	return _umbrella != null and _umbrella.visible


## Nível de detalhe conforme a distância da câmera: animação mais espaçada e, nos perfis mais
## leves, sem sombra de longe (npc_shadow_distance; 0 = sempre).
func _update_lod(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer > 0.0:
		return
	_lod_timer = 0.3
	_cars = RoadMover.near(global_position, 5.0)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(global_position)
	var far_rate := int(Settings.profile.get("anim_far_rate", 2))
	if d < 14.0:
		rig.update_interval = 1
	elif d < 32.0:
		rig.update_interval = 2
	else:
		rig.update_interval = maxi(far_rate, 3)
	rig.visible = d < 140.0
	var sd := float(Settings.profile.get("npc_shadow_distance", 0.0))
	var cast := sd <= 0.0 or d < sd
	if cast != _casting:
		_casting = cast
		rig.mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _umbrella != null:
			_umbrella.set_shadow(cast)


func to_dict() -> Dictionary:
	var p := global_position
	return {"pos": [p.x, p.y, p.z], "yaw": rotation.y, "pose": home_pose, "visible": visible,
		"talk": talk_enabled}


func from_dict(d: Dictionary) -> void:
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		stop_walking()
		place(Vector3(p[0], p[1], p[2]), float(d.get("yaw", rotation.y)), false)
	set_pose(str(d.get("pose", home_pose)))
	set_present(bool(d.get("visible", true)))
	talk_enabled = bool(d.get("talk", true))
	_pending_place = {}
