class_name StoryFight
extends Node
## Operação de uma missão (objetivo "confront"): monta o confronto descrito em
## data/police/operacoes.json (lugar, envolvidos, quem trabalha ali, o que muda com cada plano), diz à
## HUD o que fazer a cada momento, traz o parceiro na hora certa e, no fim, conta à história como
## terminou. A situação em si é do Confrontation.
##
## Começa antes de alguém perceber: Ventura escolhe por onde entrar, qualquer que seja o plano. O plano
## muda onde cada um está, o que Pacheco faz e com quanta tensão a polícia se anuncia.
##
## Com "perigo", algo corre por fora enquanto isso (StoryDanger), e a operação só acaba quando ele também acabou.

const DATA_PATH := "res://data/police/operacoes.json"
const WHISPER_RANGE := 4.6

static var _data: Dictionary = {}

var id := ""
var def: Dictionary = {}
var plan: Dictionary = {}           # variante em vigor
var fight: Confrontation
var danger: StoryDanger             # o que corre por fora, se houver
var director: MissionDirector
var police: PoliceDirector

var _yard: YardLayout
var _foes: Dictionary = {}          # chave → Opponent
var _partner: NPC
var _partner_name := ""
var _join := -1.0                   # segundos até o parceiro entrar (−1: ainda não foi chamado)
var _posted := false                # o parceiro já foi mandado para onde espera
var _civis: Dictionary = {}         # quem está ali sem ter nada com isso → o que sussurra a Ventura
var _gone: Array[NPC] = []          # quem correu no primeiro grito
var _said: Array[String] = []
var _how := ""
var _closing := false               # ninguém mais ameaça ninguém, mas o perigo ainda corre
var _over := false


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA_PATH)
		if d is Dictionary:
			_data = d
	return _data


## Começa a operação `p_id`. Nulo se ela não existir.
static func start(p_director: MissionDirector, p_id: String) -> StoryFight:
	if not data().has(p_id):
		push_error("[StoryFight] operação inexistente: %s" % p_id)
		return null
	var s := StoryFight.new()
	s.name = "Operacao"
	s.id = p_id
	s.def = data()[p_id]
	s.director = p_director
	s.police = p_director.police
	for y in p_director.world.layout.yards:
		if y.id == String(s.def.patio):
			s._yard = y
	p_director.add_child(s)
	return s


## Variante do plano escolhido (a primeira, se a história não escolheu nenhuma).
static func plan_of(d: Dictionary) -> Dictionary:
	var all: Dictionary = d.variantes
	var chosen := str(GameState.get_flag(String(d.variante), ""))
	return all[chosen] if all.has(chosen) else all.values()[0]


## Ponto do pátio [u, v] no mundo.
func at(uv: Array) -> Vector3:
	return _yard.to_world(float(uv[0]), float(uv[1]))


func _physics_process(delta: float) -> void:
	if _over:
		return
	if _closing:
		if danger.is_running():
			MissionManager.set_hint(danger.hint(), danger.target())
		else:
			_close()
		return
	if fight == null:
		if police.is_idle() and not DialogueManager.is_active():
			_begin()
		else:
			MissionManager.set_hint("Termine o que está fazendo e comece a operação")
		return
	_watch_partner(delta)
	if fight.phase == Confrontation.Phase.SNEAK:
		_approach()
	if not _over:
		_hint()


# ------------------------------------------------------------------ montagem

func _begin() -> void:
	plan = plan_of(def)
	police.gunplay.restock()        # cada tentativa começa com o equipamento completo
	var foes: Array = []
	for e: Dictionary in def.envolvidos:
		foes.append(_cast(e))
	var civilians: Array[NPC] = []
	_civis = plan.get("civis", def.get("civis", {}))
	for k: String in _civis:
		var n := director.entities.npc(k)
		if n != null and n.visible:
			civilians.append(n)
	var exits: Array[Vector3] = []
	for a: String in def.saidas:
		exits.append(_anchor(a))
	var ways := {}
	for k: String in def.get("jeitos", {}):
		var w: Dictionary = def.jeitos[k]
		if Util.check_condition(w.get("se"), GameState.flags):
			ways[k] = w
	var half := Util.vec2(def.meia)
	fight = police.start_confrontation({
		"id": id, "center": at(def.centro), "half": half, "phase": Confrontation.Phase.SNEAK, "tension": 0.4,
		"leader": String(def.lider), "foes": foes, "civilians": civilians, "exits": exits, "ways": ways, "waits": true, "flat": true,
		"aftermath": {"access": _anchor(String(def.acesso)), "inside": true, "patrol_delay": float(def.get("espera_viatura", 14.0))},
	})
	for o in fight.foes:
		_foes[o.key] = o
		o.nerve = clampf(o.nerve + float(plan.get("nervo", 0.0)), 0.05, 1.0)
	fight.alarmed.connect(_on_alarmed)
	fight.ended.connect(_on_ended)
	fight.phase_changed.connect(_on_phase)
	if def.has("perigo"):
		danger = StoryDanger.start(self)
	for d: String in def.get("portas", []):
		var door := director.entities.door(d)
		if door != null:
			door.moved.connect(_on_door_moved.bind(door))
	_partner = director.entities.npc(String(def.parceiro.npc))
	_partner_name = String(def.parceiro.nome)
	if police.partner.npc == _partner:
		police.partner.leave(true)          # daqui até o fim, quem o conduz é a operação
	if _partner != null and bool(plan.get("junto", false)):
		_join_partner()
	elif _partner != null:
		_partner.take_over(self)


## Um envolvido: aparência e ficha escritas, no lugar que o plano pede.
func _cast(e: Dictionary) -> Dictionary:
	var here := e.duplicate()
	here.merge((plan.get("lugares", {}) as Dictionary).get(e.chave, {}), true)
	var look := Appearance.for_character(String(e.personagem))
	var n := police.crowd.borrow(look, String(def.bairro))
	var pos := at(here.posto)
	var yaw := CityLayout.yaw_from_dir(at(here.olhar) - pos)
	n.place(pos, yaw)
	var p := PersonFile.passerby(hash([id, e.chave]), look, String(def.bairro), police.layout)
	p.first_name = String(e.nome)
	p.last_name = String(e.get("sobrenome", p.last_name))
	p.gender = String(e.get("genero", "m"))
	p.age = int(e.idade)
	p.fear = float(e.medo)
	p.pride = float(e.orgulho)
	p.issue = {}
	p.name_known = bool(e.get("conhecido", false))
	n.person = p
	n.display_name = p.label()
	var beat: Array[Vector3] = []
	for uv: Array in here.get("ronda", []):
		beat.append(at(uv))
	return {"role": String(e.papel), "key": String(e.chave), "npc": n, "person": p, "posto": pos, "yaw": yaw,
		"pose": String(here.get("pose", "idle")), "ronda": beat}


func _anchor(key: String) -> Vector3:
	return (police.layout.anchors[key] as Transform3D).origin


# ------------------------------------------------------------------ antes de alguém perceber

func _approach() -> void:
	var p := police.player.global_position
	if fight.is_far():
		fight.cancel()          # desistiu de entrar: _on_ended volta ao ponto de reagrupar
		return
	var cue: Dictionary = plan.get("anuncio", {})
	if not cue.is_empty() and p.distance_to(at(cue.em)) < float(cue.raio):
		_announce(cue)
		return
	for k: String in _civis:
		var n := director.entities.npc(k)
		var line := String(_civis[k])
		if line != "" and n in fight.civilians and not k in _said and n.global_position.distance_to(p) < WHISPER_RANGE:
			_said.append(k)
			n.face_point(p)
			DialogueManager.bark(n.character_key, line)


## Ventura se anuncia e o impasse começa.
func _announce(cue: Dictionary) -> void:
	fight.announce(float(plan.get("tensao", 0.4)))
	DialogueManager.bark("ventura", String(cue.fala))
	if cue.has("abre"):
		_open(String(cue.abre))
	var o: Opponent = _foes.get(String(cue.get("responde", def.lider)))
	if o != null and o.is_active():
		var line := String(cue.get("resposta", ""))
		get_tree().create_timer(2.6, false).timeout.connect(func() -> void:
			if not _over and is_instance_valid(fight) and fight.phase == Confrontation.Phase.STANDOFF and not DialogueManager.is_active():
				o.npc.comment(line))


func _on_alarmed(_by: Opponent) -> void:
	_send_away()
	if _partner != null and _join < 0.0 and not _is_joined():
		_join = float(plan.get("entra", 3.0))


## Quem combinou correr no primeiro grito ("correm": {npc: {por: [[u, v], ...], passo}}) larga o que leva e corre.
func _send_away() -> void:
	var list: Dictionary = plan.get("correm", {})
	for k: String in list:
		var n := director.entities.npc(k)
		if n == null or not n in fight.civilians:
			continue
		fight.civilians.erase(n)
		_gone.append(n)
		n.busy_by = self
		n.rig.clear_props()
		n.set_pose("idle")
		var way := PackedVector3Array()
		for uv: Array in list[k].por:
			way.append(at(uv))
		n.walk_path(way, false, float(list[k].get("passo", 3.8)))


## Portão que alguém abre (quem ouviu a polícia se anunciar) ou que precisa estar aberto para o socorro entrar.
func _open(door: String) -> void:
	director.run_action({"action": "door", "id": door, "locked": false, "open": true})


func _on_phase(p: Confrontation.Phase) -> void:
	if p == Confrontation.Phase.AFTERMATH:
		for d: String in def.get("abre_depois", []):
			_open(d)


## Fala de alguém da operação: do parceiro, de Ventura, ou de um envolvido que ainda está de pé (`standing`) ou que, pelo
## menos, está ali e consciente. Falso se não dá.
func speak(who: String, text: String, standing: bool = true) -> bool:
	var o: Opponent = _foes.get(who)
	if o == null:
		DialogueManager.bark(who, text)
		return true
	if not is_instance_valid(o.npc) or not (o.is_active() or not standing and o.state in [Opponent.State.SURRENDER, Opponent.State.CUFFED]):
		return false
	o.npc.comment(text)
	return true


func _on_door_moved(_open_now: bool, door: Door) -> void:
	if is_instance_valid(fight) and not _over:
		fight.grid.refresh(fight.space(), door.global_position + door.global_transform.basis.x * door.width * 0.5, door.width * 0.5 + 1.2)


# ------------------------------------------------------------------ parceiro

func _is_joined() -> bool:
	return fight.allies.any(func(a: Ally) -> bool: return a.npc == _partner)


func _join_partner() -> void:
	_join = -1.0
	_partner.stop_walking()
	fight.add_ally(_partner, _partner_name)


## Quem espera do lado de fora vai para o lugar combinado; quando a situação abre, entra.
func _watch_partner(delta: float) -> void:
	if _partner == null or _is_joined() or fight.phase == Confrontation.Phase.OVER:
		return
	if not _posted and fight.grid.is_ready() and plan.has("espera"):
		_posted = true
		_walk(_partner, at(plan.espera), at(plan.espera_olhar), "idle", 2.2)
	if _join >= 0.0:
		_join -= delta
		if _join <= 0.0:
			_join_partner()


## Manda alguém a pé pela malha do lugar.
func _walk(n: NPC, to: Vector3, face: Vector3, pose: String, speed: float) -> void:
	var path := fight.grid.path(n.global_position, to)
	var yaw := CityLayout.yaw_from_dir(face - to)
	if path.is_empty():
		n.place_when_hidden(to, yaw, pose)
		return
	path.append(to)
	n.walk_path(path, false, speed, pose, yaw)


func npc_prompt(_n: NPC) -> String:
	return ""


# ------------------------------------------------------------------ o que a HUD pede

func _hint() -> void:
	var texts: Dictionary = def.avisos
	var text := ""
	var target := ""
	match fight.phase:
		Confrontation.Phase.SNEAK:
			var p := police.player.global_position
			if _yard.inner.has_point(Vector2(p.x, p.z)):
				text = String(texts.espreita)
			else:
				text = String(plan.aviso)
				target = String(plan.alvo)
		Confrontation.Phase.STANDOFF:
			text = String(texts.impasse) if danger == null or not danger.is_running() else danger.plea()
		Confrontation.Phase.SHOOTOUT:
			text = String(texts.tiros)
		Confrontation.Phase.AFTERMATH:
			text = String(texts.depois)
			if danger != null and danger.is_running():
				text = danger.hint()
				target = danger.target()
	var done := fight.foes.size() - fight.active_foes().size()
	MissionManager.set_hint(text.replace("{count}", str(done)).replace("{total}", str(fight.foes.size())), target)


# ------------------------------------------------------------------ fim

func _on_ended(r: Dictionary) -> void:
	_how = String(r.how)
	if _how != "":
		_tell_story(r)
		_settle()
		_closing = danger != null and danger.is_running()
		if _closing:
			return
	elif _partner != null and _partner.busy_by == self:
		_partner.hand_back()
	_close()


func _close() -> void:
	_over = true
	_let_go()
	if danger != null:
		if _how == "":
			danger.cancel()
		else:
			danger.finish()
	EventBus.operation_finished.emit(id, _how)
	queue_free()
	# desfeita sem Ventura cair (ele se afastou): volta ao ponto de reagrupar
	if _how == "" and police.player.health > 0.0 and MissionManager.can_regroup():
		MissionManager.regroup.call_deferred()


## O que a história lembra: como terminou, o que houve com cada um e o que Ventura prometeu.
func _tell_story(r: Dictionary) -> void:
	GameState.set_flag(String(def.flag), String(r.how))
	GameState.set_flag(String(def.flag) + "_mentiu", bool(r.lied))
	for k: String in _foes:
		var o: Opponent = _foes[k]
		var word := "fugiu"
		if o.state == Opponent.State.CUFFED:
			word = "preso"
		elif o.state in [Opponent.State.WOUNDED, Opponent.State.AIDED]:
			word = "ferido"
		GameState.set_flag("%s_%s" % [def.flag, k], word)


## Cada um para o seu lugar depois do fim; quem foi preso e tem o que dizer espera a conversa.
func _settle() -> void:
	var spots: Dictionary = def.get("depois", {})
	for k: String in spots:
		var n := director.entities.npc(k)
		var s: Dictionary = spots[k]
		if n == null or not n.visible:
			continue
		if n.busy_by == self:
			n.hand_back()
		_walk(n, at(s.posto), at(s.olhar), String(s.get("pose", "idle")), 1.7)
	if fight.after == null:
		return
	var talks: Dictionary = def.get("conversas", {})
	for k: String in talks:
		var o: Opponent = _foes.get(k)
		if o == null or o.state != Opponent.State.CUFFED:
			continue
		var npc := o.npc
		var who := police.player
		var dialogue := String(talks[k].dialogo)
		fight.after.offer_talk(npc, String(talks[k].aviso), func() -> void:
			DialogueManager.start(dialogue, {String(talks[k].personagem): npc, "ventura": who}))


func _let_go() -> void:
	for n in _gone:
		if n.busy_by == self:
			n.hand_back()


## Desfaz sem consequências (fim da partida).
func cancel() -> void:
	if _over:
		return
	_over = true
	_let_go()
	if is_instance_valid(fight) and police.confrontation == fight:
		fight.ended.disconnect(_on_ended)
		fight.cancel()
	if danger != null:
		danger.cancel()
	if _partner != null and _partner.busy_by == self:
		_partner.hand_back()
	queue_free()
