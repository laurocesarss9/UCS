class_name Pursuit
extends Node
## Uma perseguição a pé, da fuga ao desfecho.
##
##   CORRIDA → quem fugiu (Runner) corre por calçadas, becos e escadarias; a multidão abre caminho
##   BUSCA   → sumiu de vista: ela diminui o passo e se mistura; vale a descrição da roupa e o que
##             contam as pessoas que estavam por perto (contam mais onde a polícia é respeitada)
##   CAPTURA → alcançada, encurralada, sem fôlego ou convencida a parar; a conversa vem depois
##             (Encounter.begin_held, aberta pelo PoliceDirector)
##
## O parceiro, se houver, corta o caminho: quem foge desvia dele, e fica encurralado se ele fechar a passagem. São também
## mais dois olhos: enquanto ele vir a pessoa, ela não some.
##
## O botão de ordem é um só: de perto segura, de longe manda parar. Correr não prova nada: quem
## corre pode estar só com medo.

signal ended(outcome: String, how: String)     # "alcancada" (e como), "escapou" ou "" (desfeita)

enum Phase { RUN, SEARCH, CATCH, OVER }

const MARKER := "fuga"
const SIGHT := 80.0
const LOSE_TIME := 6.5                   # segundos sem ver até virar busca
const LOSE_NEAR := 16.0                  # mais perto que isso, os passos entregam o caminho
const LOSE_DIST := 95.0
const SEARCH_TIME := 80.0
const SEARCH_RADIUS := [24.0, 52.0]      # a área cresce enquanto o tempo passa
const GRAB := 2.5                        # dá para segurar (botão de ordem)
const TOUCH := 1.1                       # encostou: segura sozinho
const LEAP := 1.2                        # o arranque: neste instante (s) não dá para segurar quem saiu do lado
const SHOUT_RANGE := 26.0
const SHOUT_EVERY := 3.0
const NOTICE := 9.0                      # na busca: percebe a polícia chegando a esta distância
const SAW_RANGE := 13.0                  # quem estava a esta distância viu passar
const EFFORT := 0.72                     # adrenalina: o disparo de Ventura gasta menos fôlego
const HOLD_TIME := 1.7

var director: PoliceDirector
var npc: NPC
var person: PersonFile
var player: Player
var runner: Runner
var parter: CrowdParter
var phase := Phase.RUN
var how := ""                            # segurada | rendeu | cansou | encurralada
var last_seen := Vector3.ZERO
var unseen := 0.0                        # segundos sem ver
var time := 0.0
var search_time := 0.0
var forced_answer := -1                  # testes: 1 sempre para quando ouve a ordem, 0 nunca

var _look_t := 0.0
var _seen := true                        # por Ventura ou pelo parceiro...
var _mine := true                        # ... e só por Ventura
var _spent := 0.0
var _shout_cd := 1.5
var _saw: Dictionary = {}                # id da instância → já respondeu
var _center := Vector3.ZERO
var _radius := 30.0
var _talk_t := 1.2
var _hold_t := 0.0
var _hold_dir := Vector3.FORWARD
var _rng := RandomNumberGenerator.new()


func begin(p_director: PoliceDirector, p_npc: NPC, p_person: PersonFile) -> void:
	name = "Perseguicao"
	director = p_director
	npc = p_npc
	person = p_person
	player = director.player
	_rng.randomize()
	person.fled = true
	npc.busy_by = self
	npc.held = false
	npc.stop_walking()
	npc.set_umbrella(false)
	npc.rig.look_target = null
	npc.rig.pose = "idle"
	npc.rig.footstep.connect(_on_step)
	runner = Runner.new(npc, director.layout, person)
	parter = CrowdParter.new(director.crowd)
	parter.bumped.connect(_on_bumped)
	last_seen = npc.global_position
	player.effort = EFFORT
	director.camera_rig.chase = true
	AudioManager.play_music("perseguicao", 0.8)
	_say_radio("inicio")
	_mark_runner()


func _physics_process(delta: float) -> void:
	if phase == Phase.OVER:
		return
	if not is_instance_valid(npc) or npc.busy_by != self:
		_end("")
		return
	time += delta
	_shout_cd = maxf(0.0, _shout_cd - delta)
	_talk_t -= delta
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.15
		_mine = _sees()
		_seen = _mine or director.partner.sees(npc)
	unseen = 0.0 if _seen else unseen + delta
	if _seen:
		last_seen = npc.global_position
	match phase:
		Phase.RUN:
			_run(delta)
		Phase.SEARCH:
			_search(delta)
		Phase.CATCH:
			_hold(delta)


# ------------------------------------------------------------------ corrida

func _run(delta: float) -> void:
	runner.tick(delta, player.global_position, director.partner.blocks_at())
	parter.tick(delta, [[npc, runner.direction * npc.current_speed()], [player, player.velocity]])
	_remember_witnesses()
	_mark_runner()
	var d := distance()
	var either := minf(d, npc.global_position.distance_to(director.partner.blocks_at()))
	if _within(TOUCH) and player.velocity.length() > 1.0 and player.ride == null:
		_catch("segurada")
	elif runner.cornered and either < 8.0 and time > LEAP:
		_catch("encurralada")
	elif runner.is_spent():
		_spent += delta
		if _spent > 4.0 and _seen and either < 15.0:
			_catch("cansou")
	if phase == Phase.RUN and ((unseen > LOSE_TIME and d > LOSE_NEAR) or d > LOSE_DIST):
		_lose_sight()


func distance() -> float:
	return player.global_position.distance_to(npc.global_position)


## Só o parceiro está vendo a pessoa?
func is_his_to_tell() -> bool:
	return phase == Phase.RUN and _seen and not _mine


## Ao alcance da mão, passado o arranque? Sem ele, quem se solta da algema seria segurado antes do primeiro passo.
func _within(reach: float) -> bool:
	return time > LEAP and distance() < reach


## Ventura consegue ver a pessoa? (perto, conta mesmo fora do campo de visão)
func _sees() -> bool:
	var d := distance()
	if d > SIGHT:
		return false
	var cam := WorldRegistry.camera
	var head := npc.global_position + Vector3(0, 1.4, 0)
	if d > 14.0 and cam != null and not cam.is_position_in_frustum(head):
		return false
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.6, 0), head, 1)
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _mark_runner() -> void:
	WorldRegistry.set_marker(MARKER, npc.global_position if _seen else last_seen,
		{"color": UITheme.DANGER, "label": "Em fuga" if _seen else "Visto aqui"})


func _on_step(_left: bool) -> void:
	if phase == Phase.RUN:
		AudioManager.play_sfx_3d("passo_concreto", npc.global_position, -1.0, randf_range(0.95, 1.12))


func _on_bumped(n: NPC) -> void:
	runner.stumble()
	AudioManager.play_sfx_3d("roupa", n.global_position, 1.0, 0.8)
	n.comment(PoliceText.line("perseguicao/esbarrao"))
	_talk_t = 3.0


## Quem estava na calçada comenta e guarda para onde a pessoa foi.
func _remember_witnesses() -> void:
	if Engine.get_physics_frames() % 15 != 0:
		return
	for n in director.crowd.people_near(npc.global_position, SAW_RANGE):
		if n == npc or n.mode != NPC.Mode.AMBIENT:
			continue
		if not _saw.has(n.get_instance_id()):
			_saw[n.get_instance_id()] = false
			if not n.is_busy():
				n.notice(npc.global_position, 1.6)
		if _talk_t <= 0.0 and not director.radio_net.is_busy():
			_talk_t = _rng.randf_range(4.0, 7.0)
			n.comment(PoliceText.line("perseguicao/povo"))


# ------------------------------------------------------------------ busca

func _lose_sight() -> void:
	phase = Phase.SEARCH
	search_time = 0.0
	runner.stroll()
	parter.release()
	director.camera_rig.chase = false
	_center = last_seen
	AudioManager.stop_music(4.0)
	_say_radio("perdeu")


func _search(delta: float) -> void:
	runner.tick(delta, player.global_position)
	search_time += delta
	_radius = lerpf(SEARCH_RADIUS[0], SEARCH_RADIUS[1], clampf(search_time / SEARCH_TIME, 0.0, 1.0))
	WorldRegistry.set_marker(MARKER, _center, {"kind": "area", "radius": _radius, "color": UITheme.DANGER, "label": "Procurar"})
	if Engine.get_physics_frames() % 30 == 0:
		_offer_answers()
	var d := distance()
	if d < TOUCH + 0.3 and director.target == npc:
		return                        # Ventura decide: segura (botão) ou deixa passar
	if d < NOTICE and _seen and search_time > 3.0 and _notices(delta, d):
		_run_again()
	elif search_time > SEARCH_TIME or d > 150.0:
		_say_radio("escapou")
		_end("escapou")


## Percebe a polícia: de frente, quase sempre; de costas, só se Ventura vier correndo.
func _notices(delta: float, d: float) -> bool:
	var to := (player.global_position - npc.global_position).normalized()
	var facing := (-npc.global_transform.basis.z).dot(to)
	var rate := 1.1 if facing > 0.2 else (0.9 if player.velocity.length() > 3.0 else 0.06)
	return _rng.randf() < rate * delta * (1.5 - d / NOTICE)


func _run_again() -> void:
	phase = Phase.RUN
	unseen = 0.0
	_spent = 0.0
	_seen = true
	last_seen = npc.global_position
	runner.run_again()
	director.camera_rig.chase = true
	AudioManager.play_music("perseguicao", 0.4)
	npc.comment(PoliceText.line("perseguicao/de_novo", person))
	_clear_answers()


## Quem viu passar pode dizer para onde foi (npc.scene aponta para cá).
func _offer_answers() -> void:
	for n in director.crowd.people_near(player.global_position, 12.0):
		if n != npc and n.scene == null and _saw.get(n.get_instance_id(), true) == false:
			n.scene = self


func _clear_answers() -> void:
	for n in director.crowd.people_near(player.global_position, 200.0):
		if n.scene == self:
			n.scene = null


func npc_prompt(n: NPC) -> String:
	if n == npc or phase != Phase.SEARCH:
		return ""
	return "Perguntar para onde foi"


func npc_interacted(n: NPC, _by: Node) -> void:
	if n == npc or phase != Phase.SEARCH:
		return
	_saw[n.get_instance_id()] = true
	n.scene = null
	n.hold(player.global_position)
	n.notice(player.global_position, 2.6)
	n.held = false
	var will := clampf(0.62 + float(GameState.reputation.get("comunidade", 0)) / 220.0, 0.25, 0.95)
	if _rng.randf() > will:
		n.comment(PoliceText.line("perseguicao/nao_viu"))
		return
	n.notice(npc.global_position, 2.6)
	n.rig.pose = "point"
	n.comment(PoliceText.line("perseguicao/viu"))
	_narrow_down()
	await get_tree().create_timer(2.2, false).timeout
	if is_instance_valid(n) and n.busy_by == null and n.rig.pose == "point":
		n.rig.pose = "idle"


## A área da busca passa para perto de onde a pessoa está, e o tempo rende.
func _narrow_down() -> void:
	_center = npc.global_position + Vector3(_rng.randf_range(-9.0, 9.0), 0.0, _rng.randf_range(-9.0, 9.0))
	search_time = maxf(0.0, search_time - 22.0)


# ------------------------------------------------------------------ o parceiro

## Ele chegou na frente: acabou a rua.
func cut_off() -> bool:
	if phase != Phase.RUN or time < LEAP:
		return false
	_catch("encurralada")
	return true


## Onde ele procura: do outro lado da área em que Ventura está.
func search_point() -> Vector3:
	var out := (_center - player.global_position) * Vector3(1, 0, 1)
	var p := _center + (out.normalized() if out.length() > 1.0 else Vector3.RIGHT) * _radius * 0.45
	return Vector3(p.x, director.layout.surface_height(p.x, p.z), p.z)


## Ele reconheceu a pessoa e avisa onde ela está.
func point_out() -> void:
	if phase == Phase.SEARCH:
		_narrow_down()


# ------------------------------------------------------------------ ordem de Ventura

## O verbo do botão de ordem agora ("" = nada).
func verb() -> String:
	if player.ride != null:
		return ""
	if phase == Phase.RUN:
		return "Segurar" if _within(GRAB) else ("Mandar parar" if distance() < SHOUT_RANGE and _seen else "")
	if phase == Phase.SEARCH and director.target != null:
		return "Segurar" if director.target == npc and distance() < GRAB else "Mandar parar"
	return ""


func can_shout() -> bool:
	return _shout_cd <= 0.0


func order() -> void:
	if phase == Phase.SEARCH:
		var t := director.target
		if t == npc:
			if distance() < GRAB:
				_catch("segurada")
			else:
				_shout()
				if phase == Phase.SEARCH:
					_run_again()
		elif t != null:
			_wrong_person(t)
		return
	if phase != Phase.RUN:
		return
	if _within(GRAB):
		_catch("segurada")
	elif _seen and distance() < SHOUT_RANGE and _shout_cd <= 0.0:
		_shout()


func _shout() -> void:
	_shout_cd = SHOUT_EVERY
	DialogueManager.bark("ventura", PoliceText.line("perseguicao/grito", person))
	if player.velocity.length() < 3.0:
		player.gesture("halt", 0.9)
	if _rng.randf() < surrender_chance() if forced_answer < 0 else forced_answer == 1:
		_catch("rendeu")


## Chance de a pessoa parar quando ouve a ordem: pesa o cansaço, o medo e a fama de Ventura no
## bairro. Quem ainda tem fôlego e distância quase nunca para.
func surrender_chance() -> float:
	var tired := 1.0 - runner.breath
	var near := clampf(1.0 - distance() / SHOUT_RANGE, 0.0, 1.0)
	var rep := clampf(float(GameState.reputation.get("comunidade", 0)) / 100.0, -1.0, 1.0)
	return clampf(0.02 + tired * (0.22 + 0.3 * person.calm + 0.25 * person.fear) + near * 0.12 + rep * 0.12, 0.02, 0.85)


## Na busca, mandou parar quem não tinha nada com isso.
func _wrong_person(n: NPC) -> void:
	if _shout_cd > 0.0:
		return
	_shout_cd = SHOUT_EVERY
	DialogueManager.bark("ventura", PoliceText.line("perseguicao/grito", person))
	n.notice(player.global_position, 3.5)
	await get_tree().create_timer(1.6, false).timeout
	if is_instance_valid(n) and phase == Phase.SEARCH:
		n.comment(PoliceText.line("perseguicao/engano", director.person_for(n)))


# ------------------------------------------------------------------ captura

func _catch(p_how: String) -> void:
	phase = Phase.CATCH
	how = p_how
	_hold_t = 0.0
	_hold_dir = runner.direction
	parter.release()
	_clear_answers()
	_stop_effects()
	WorldRegistry.clear_marker(MARKER)
	GameState.service_count("alcancados")
	npc.rig.look_target = player.head_position()
	if how == "segurada":
		player.set_control(false)
		player.gesture("grab", 1.2)
		AudioManager.play_sfx_3d("roupa", npc.global_position, 3.0, 0.85)
		TimeWarp.pulse(0.4, 0.55)
		director.camera_rig.shake(0.5)
	else:
		npc.comment(PoliceText.line("perseguicao/" + how, person))


## Encenação curta: os dois perdem velocidade juntos; a pessoa para, curvada, sem ar.
func _hold(delta: float) -> void:
	_hold_t += delta
	var slow := clampf(1.0 - _hold_t / 0.75, 0.0, 1.0)
	if slow > 0.0:
		npc.drive(npc.global_position + _hold_dir * 0.6, 3.4 * slow, delta, false)
		runner._to_ground(delta)
	elif npc.rig.pose == "idle":
		npc.rig.pose = "hands_up" if how in ["rendeu", "encurralada"] else "tired"
	if how == "segurada":
		player.glide_to(npc.global_position - _hold_dir * 0.72, 4.5)
		player.face_towards(npc.global_position)
	else:
		npc.face_point(player.global_position)
	if _hold_t >= HOLD_TIME or (how != "segurada" and _hold_t >= 0.9):
		_say_radio("fim")
		_end("alcancada")


# ------------------------------------------------------------------ fim

func _say_radio(key: String) -> void:
	var where := {"na_rua": director.where(player.global_position), "Descricao": _describe()}
	director.radio("perseguicao_" + key, [
		["ventura", PoliceText.line("perseguicao/radio_" + key, person, where)],
		["central", PoliceText.line("perseguicao/central_" + key, person, where)]])


## Como descrever quem corre: "um rapaz de camiseta azul e boné".
func description() -> String:
	return Descriptor.person_text(npc.rig.appearance, person.gender)


func _describe() -> String:
	var t := description()
	return t.left(1).to_upper() + t.substr(1)


func _stop_effects() -> void:
	player.effort = 1.0
	director.camera_rig.chase = false
	AudioManager.stop_music(2.5)


func _end(outcome: String) -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	parter.release()
	_clear_answers()
	_stop_effects()
	WorldRegistry.clear_marker(MARKER)
	player.glide_to(null)
	if how == "segurada":
		player.set_control(player.health > 0.0)
	if is_instance_valid(npc):
		if npc.rig.footstep.is_connected(_on_step):
			npc.rig.footstep.disconnect(_on_step)
		if npc.busy_by == self:
			npc.busy_by = null
	ended.emit(outcome, how)


## Interrompe sem consequências (teletransporte, cinemática, fim da partida).
func cancel() -> void:
	TimeWarp.reset()
	if is_instance_valid(npc) and npc.busy_by == self:
		npc.rig.pose = "idle"
	person.fled = false
	_end("")
