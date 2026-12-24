class_name StoryWatch
extends Node
## Vigia de uma missão (objetivo "watch", data/police/vigias.json): de longe e sem ser notado, ver o que acontece num
## lugar na hora em que acontece. O relógio da cena só anda com Ventura no ponto combinado, a pé e sem conversa aberta;
## quando não há nada para ver, anda mais depressa.
##
## Observar é manter o olhar em quem interessa até completar; um fato não termina no meio disso. O que passou sem ser
## visto se perdeu, menos os fatos essenciais, que o parceiro conta. Quem chega perto demais é notado: o portão se
## fecha antes da hora, o que faltava ver não se vê mais, e a história continua dali.

const DATA_PATH := "res://data/police/vigias.json"
const HURRY := 2.4                  # passo do relógio quando não há nada para ver nem ouvir
const SLACK := Vector2(0.9, 0.03)   # folga do olhar: fixa (m) e por metro de distância
const FORGET := 0.35                # o que se perde do já observado, por segundo, olhando para outro lado
const GRACE := 0.6                  # desviar o olhar por menos que isto não deixa o fato terminar (s)
const CALM := 0.08                  # quanto a atenção deles baixa, por segundo
const WHISPER := 0.4                # daqui em diante o parceiro avisa
const XP := 5

static var _data: Dictionary = {}

var id := ""
var def: Dictionary = {}
var t := 0.0                        # segundos da cena
var wary := 0.0                     # atenção de quem é observado (0..1)
var noticed := false                # perceberam a polícia
var focus := ""                     # o fato que Ventura observa agora
var director: MissionDirector
var police: PoliceDirector
var cast: Dictionary = {}           # chave → NPC

var _yard: YardLayout
var _seen: Dictionary = {}          # fato → segundos observados
var _done: Array[String] = []       # fatos anotados
var _lost: Array[String] = []       # fatos que passaram
var _next := 0                      # próximo momento
var _lines: Array = []              # [quem, fala] esperando a vez
var _leaving: Array[NPC] = []       # somem ao chegar
var _eyes := 0.0                    # há quanto tempo o olhar saiu do que estava observando (s)
var _warned := false
var _begun := false
var _over := false
var _moving_player := false


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA_PATH)
		if d is Dictionary:
			_data = d
	return _data


## Começa a vigia `p_id`. Nulo se ela não existir.
static func start(p_director: MissionDirector, p_id: String) -> StoryWatch:
	if not data().has(p_id):
		push_error("[StoryWatch] vigia inexistente: %s" % p_id)
		return null
	var s := StoryWatch.new()
	s.name = "Vigia"
	s.id = p_id
	s.def = data()[p_id]
	s.director = p_director
	s.police = p_director.police
	s._yard = p_director.world.layout.yard(String(s.def.patio))
	p_director.add_child(s)
	return s


# ------------------------------------------------------------------ consultas (HUD, robô e testes)

func is_running() -> bool:
	return _begun and not _over


## Ventura está no ponto combinado, em condição de olhar?
func in_place() -> bool:
	var p := police.player
	return p.ride == null and _flat(p.global_position, _spot()) <= float(def.lugar.raio)


func facts() -> Array:
	return def.fatos


## Dá para observar este fato agora?
func is_open(f: Dictionary) -> bool:
	return t >= float(f.de) and t < float(f.ate) and not f.id in _done and not f.id in _lost and (not noticed or f.has("onde"))


func is_noted(fact: String) -> bool:
	return fact in _done


func is_lost(fact: String) -> bool:
	return fact in _lost


## Quanto do fato já foi observado (0..1).
func progress(f: Dictionary) -> float:
	return 1.0 if f.id in _done else clampf(float(_seen.get(f.id, 0.0)) / float(f.segundos), 0.0, 1.0)


## Para onde olhar.
func point_of(f: Dictionary) -> Vector3:
	if f.has("onde"):
		return _at(f.onde)
	return (cast[f.quem] as NPC).global_position + Vector3(0, 1.35, 0)


func clock() -> String:
	var m := int(hour_at(t) * 60.0 + 0.01)
	return "%02d:%02d" % [floori(m / 60.0), m % 60]


## Que horas são no segundo `s` da cena ("relogio": [[segundo, hora], ...]).
func hour_at(s: float) -> float:
	var marks: Array = def.relogio
	for i in range(1, marks.size()):
		if s <= float(marks[i][0]) or i == marks.size() - 1:
			var a: Array = marks[i - 1]
			var b: Array = marks[i]
			return lerpf(float(a[1]), float(b[1]), clampf(inverse_lerp(float(a[0]), float(b[0]), s), 0.0, 1.0))
	return float(marks[0][1])


# ------------------------------------------------------------------ andamento

func _physics_process(delta: float) -> void:
	if _over or _moving_player:
		return
	if not _begun:
		if police.is_idle() and not DialogueManager.is_active():
			_begin()
		return
	for i in range(_leaving.size() - 1, -1, -1):
		if not _leaving[i].is_walking():
			_leaving[i].set_present(false)
			_leaving.remove_at(i)
	_speak()
	var here := in_place()
	_guide()
	if DialogueManager.is_active() or not police.is_idle():
		focus = ""
		return
	_suspicion(delta)
	if _over or not here:
		focus = ""
		return
	_look(delta)
	_advance(delta)


func _begin() -> void:
	_begun = true
	director.world.time_of_day.paused = true
	director.run_action({"action": "door", "id": String(def.portao), "locked": false, "open": true, "instant": true})
	for k: String in def.elenco:
		var e: Dictionary = def.elenco[k]
		var n: NPC
		if e.has("npc"):
			n = director.entities.npc(String(e.npc))
			n.take_over(self)
		else:
			n = police.crowd.borrow(Appearance.for_character(String(e.personagem)), String(def.bairro))
			n.busy_by = self
			n.display_name = DialogueManager.speaker_name(String(e.personagem))
			n.character_key = String(e.personagem)
		cast[k] = n
		if e.has("posto"):
			_place(n, e)
			n.set_present(true)
			n.set_pose(String(e.get("pose", "idle")))
		else:
			n.set_present(false)
	_clock()
	_guide()


## O que a HUD pede: observar, ou voltar para o lugar de onde se vê.
func _guide() -> void:
	var here := in_place()
	MissionManager.set_hint(String(def.lugar.texto if here else def.lugar.volta), "" if here else String(def.lugar.alvo))


## Um passo do relógio, e o que acontece até lá.
func _advance(delta: float) -> void:
	var open := facts().filter(is_open)
	var rate := 1.0
	if open.is_empty() and _lines.is_empty() and not DialogueManager.is_barking() and (noticed or cast.values().all(func(n: NPC) -> bool: return not n.is_walking())):
		rate = HURRY
	var to := t + delta * rate
	for f: Dictionary in open:
		if to >= float(f.ate) and (f.id == focus or _eyes < GRACE and float(_seen.get(f.id, 0.0)) > 0.0):
			return                               # não termina enquanto ele olha
	t = to
	_clock()
	var beats: Array = def.momentos
	while _next < beats.size() and float(beats[_next].em) <= t:
		_beat(beats[_next])
		_next += 1
	for f: Dictionary in facts():
		if t >= float(f.ate) and not f.id in _done and not f.id in _lost:
			_miss(f)
	if t >= float(def.fim) and _lines.is_empty() and not DialogueManager.is_barking():
		_finish()


func _clock() -> void:
	director.world.time_of_day.hour = hour_at(t)


# ------------------------------------------------------------------ olhar

func _look(delta: float) -> void:
	var before := focus
	focus = ""
	if police.aiming and not police.gunplay.drawn:
		var ray := police.camera_rig.view_ray()
		var best := INF
		for f: Dictionary in facts():
			if not is_open(f):
				continue
			var to := point_of(f) - (ray[0] as Vector3)
			if to.dot(ray[1]) <= 0.0:
				continue
			var off := to.length() * sin(minf((ray[1] as Vector3).angle_to(to), PI * 0.5)) / (SLACK.x + SLACK.y * to.length())
			if off < minf(1.0, best) and _is_clear(point_of(f)):
				best = off
				focus = f.id
	_eyes = 0.0 if focus != "" else _eyes + delta
	for f: Dictionary in facts():
		if f.id == focus:
			_seen[f.id] = float(_seen.get(f.id, 0.0)) + delta
			if float(_seen[f.id]) >= float(f.segundos):
				_note(f)
		elif _seen.has(f.id) and f.id != before:
			_seen[f.id] = maxf(0.0, float(_seen[f.id]) - FORGET * delta)


func _is_clear(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(police.player.global_position + Vector3(0, 1.65, 0), p, 1)
	return police.player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _note(f: Dictionary) -> void:
	_done.append(f.id)
	focus = ""
	GameState.set_flag(String(f.flag))
	GameState.add_xp(XP)
	EventBus.notify("Anotado: " + String(f.nota), "positive")
	AudioManager.play_ui("anotar")
	for l: Array in f.get("ao_notar", []):
		_lines.append(l)


## Passou sem ser visto. O que a história precisa saber, o parceiro conta.
func _miss(f: Dictionary) -> void:
	_lost.append(f.id)
	if f.has("contado"):
		GameState.set_flag(String(f.flag), "contado")
		for l: Array in f.contado:
			_lines.append(l)


# ------------------------------------------------------------------ ser notado

func _suspicion(delta: float) -> void:
	var p := police.player.global_position
	var inside := _yard.inner.has_point(Vector2(p.x, p.z))
	if noticed:
		if inside:
			_pull_back()
		return
	var d := _flat(p, _at(def.atencao.centro))
	var up := 0.0
	if d < float(def.atencao.perto):
		up = 0.5
	elif d < float(def.atencao.longe) and not in_place():
		up = 0.12
	if police.gunplay.drawn and d < 40.0:
		up = maxf(up, 0.6)
	wary = clampf(wary + (up if up > 0.0 else -CALM) * delta, 0.0, 1.0)
	if wary >= WHISPER and not _warned:
		_warned = true
		_lines.push_front(def.atencao.aviso)
	if wary >= 1.0 or inside:
		_spotted()
		if inside:
			_pull_back()


## Viram a polícia: quem está à vista entra e o portão se fecha. O resto se sabe de ouvido.
func _spotted() -> void:
	noticed = true
	focus = ""
	GameState.set_flag(String(def.atencao.flag))
	_lines.clear()
	for m: Dictionary in def.atencao.notado:
		_beat(m, true)
	for f: Dictionary in facts():
		if not f.id in _done and not f.id in _lost and not f.has("contado"):
			_lost.append(f.id)


## Ventura entrou sem plano: o parceiro o tira de lá.
func _pull_back() -> void:
	_moving_player = true
	_lines.push_front(def.atencao.dentro)
	EventBus.fade_requested.emit(true, 0.4)
	await get_tree().create_timer(0.6, false).timeout
	if _over:
		return
	var at := _spot()
	police.player.put(at, CityLayout.yaw_from_dir(_at(def.atencao.centro) - at))
	police.partner.regroup()
	EventBus.fade_requested.emit(false, 0.5)
	_moving_player = false


# ------------------------------------------------------------------ cena

## Um momento da cena: {em, quem + (posto, olhar, anda, pose, leva, some), falas, som + onde, acoes, sempre}. Depois que a
## polícia é notada, só acontece o que não depende de ninguém à vista ("sempre").
func _beat(m: Dictionary, forced: bool = false) -> void:
	if noticed and not forced and not m.get("sempre", false):
		return
	var n: NPC = cast.get(m.get("quem", ""))
	if n != null:
		if m.has("posto"):
			_place(n, m)
		n.set_present(true)
		_leaving.erase(n)
		if m.has("leva"):
			n.rig.set_prop(String(m.leva), true)
		if m.has("solta"):
			n.rig.set_prop(String(m.solta), false)
		if m.has("anda"):
			var path := PackedVector3Array([n.global_position])
			for uv: Array in m.anda:
				path.append(_at(uv))
			var yaw := NAN
			if m.has("olhar"):
				yaw = CityLayout.yaw_from_dir(_at(m.olhar) - path[-1])
			n.stop_walking()
			n.set_pose(String(m.get("andando", "idle")))
			n.walk_path(path.slice(1), false, float(m.get("passo", 1.3)), String(m.get("pose", "idle")), yaw)
			if m.get("some", false):
				_leaving.append(n)
		else:
			if m.has("olhar"):
				n.face_point(_at(m.olhar))
			if m.has("pose"):
				n.set_pose(String(m.pose))
	for l: Array in m.get("falas", []):
		if not noticed or forced or m.get("sempre", false):
			_lines.append(l)
	if m.has("som"):
		AudioManager.play_sfx_3d(String(m.som), _at(m.onde), float(m.get("volume", 0.0)), 1.0, float(m.get("alcance", 60.0)))
	for a: Dictionary in m.get("acoes", []):
		director.run_action(a)


## Uma fala de cada vez, na ordem.
func _speak() -> void:
	if _lines.is_empty() or DialogueManager.is_barking() or DialogueManager.is_active():
		return
	var l: Array = _lines.pop_front()
	if cast.has(l[0]):
		(cast[l[0]] as NPC).comment(String(l[1]))
	else:
		DialogueManager.bark(String(l[0]), String(l[1]))


func _place(n: NPC, e: Dictionary) -> void:
	var p := _at(e.posto)
	var ahead: Array = e.anda[0] if e.has("anda") else e.olhar
	n.stop_walking()
	n.place(p, CityLayout.yaw_from_dir(_at(ahead) - p))


## [u, v] ou [u, v, altura] do pátio, no mundo.
func _at(uv: Array) -> Vector3:
	return _yard.to_world(float(uv[0]), float(uv[1]), float(uv[2]) if uv.size() > 2 else 0.0)


func _spot() -> Vector3:
	return WorldRegistry.get_target_position(String(def.lugar.alvo))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# quem está em cena não conversa com ninguém
func npc_prompt(_n: NPC) -> String:
	return ""


func npc_interacted(_n: NPC, _by: Node) -> void:
	pass


# ------------------------------------------------------------------ fim

func _finish() -> void:
	t = float(def.relogio[-1][0])
	_clock()
	_clean_up()
	EventBus.watch_finished.emit(id)


## Desfaz sem consequências (fim da partida).
func cancel() -> void:
	if not _over:
		_clean_up()


func _clean_up() -> void:
	_over = true
	for k: String in cast:
		var n: NPC = cast[k]
		if not is_instance_valid(n):
			continue
		for m: Dictionary in def.momentos:
			if m.has("leva"):
				n.rig.set_prop(String(m.leva), false)
		if (def.elenco[k] as Dictionary).has("npc"):
			n.stop_walking()
			n.set_present(false)
			n.hand_back()
		else:
			police.crowd.dismiss(n)
	cast.clear()
	queue_free()
