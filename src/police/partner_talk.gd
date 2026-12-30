class_name PartnerTalk
extends RefCounted
## O que o parceiro diz, e quando: o que acha da direção e da rua, o conselho que Ventura pede, a opinião depois de cada
## ocorrência e as conversas de viatura. Uma voz por vez: espera o rádio e a legenda dos outros. A conversa que um
## acontecimento corta volta depois, de onde parou, e nenhuma se repete antes de os dois terem tido todas.
## Textos em data/police/parceiro.json (PoliceText).

const FLAG := "conversas_pacheco"       # as que os dois já tiveram, guardadas com a carreira
const TICK := 0.25
const GAP := 3.0                        # entre uma fala dele e outra (s)
const EARSHOT := 24.0
const JUDGE := Vector2(2.4, 14.0)       # a opinião vem tanto depois do desfecho; passou do limite, não vem mais (s)
const CALM := Vector2(14.0, 40.0)       # calmaria até puxar conversa: na viatura e a pé (s)
const PAUSE := Vector2(50.0, 90.0)      # entre uma conversa e outra
const RESUME := 6.0                     # calmaria até retomar a que foi cortada
const STALE := 240.0                    # cortada há mais tempo que isto, fica para outro dia
const CLOSE := 16.0                     # numa perseguição de carro: colado (m)
const STORY_CALM := 2.5                 # a conversa que a missão pede começa logo (s)
const NEW_LOOK := 1500.0                # por quanto tempo ele ainda repara num corte ou numa barba nova (s)

var partner: Partner
var director: PoliceDirector
var watch: RideWatch
var said: Array[String] = []            # chaves ditas, da mais antiga à mais nova (testes)

var _now := 0.0
var _air := 0.0                         # segundos até a legenda de agora acabar...
var _air_all := 1.0                     # ... e quanto ela dura
var _since := INF                       # segundos desde que ele começou a última fala
var _mine := false
var _until: Dictionary = {}             # chave → quando pode dizer de novo
var _waiting: Array[Dictionary] = []    # {key, at, until, calm, extra}
var _tick := 0.0
var _calm := 0.0
var _call := CallDirector.State.QUIET
var _arrived := false
var _chase := -1                        # fase da perseguição de carro (−1: nenhuma)
var _on_tail := 0.0
var _rain := false
var _dark := false
var _places: Array[String] = []         # bairros já comentados neste plantão
var _miss := {}                         # {at, pos}: vai chamar no rádio, porque ficou para trás
var _topic := {}                        # conversa em andamento
var _line := 0                          # próxima fala dela
var _telling := false                   # a legenda de agora é dela
var _cut := -1.0                        # quando foi cortada (−1: não foi)
var _story: Array[Dictionary] = []      # conversas que a missão pediu, na ordem
var _next_topic := 0.0


func _init(p: Partner) -> void:
	partner = p
	director = p.director
	watch = RideWatch.new(director)
	watch.noticed.connect(_on_noticed)


func begin() -> void:
	_waiting.clear()
	_until.clear()
	_places.clear()
	said.clear()
	_topic = {}
	_cut = -1.0
	_miss = {}
	_calm = 0.0
	_call = director.calls.state
	_chase = -1
	_rain = _is_raining()
	_dark = _is_dark()
	_next_topic = _now + PAUSE.x * 0.6
	var known := heard()
	if _topics().all(func(t: Dictionary) -> bool: return known.has(t.id) or t.has("onde") or t.has("quando")):
		GameState.set_flag(FLAG, [])         # já teve todas: num plantão novo, dá para ouvir de novo
	EventBus.subtitle_bark.connect(_on_subtitle)
	EventBus.district_entered.connect(_on_district)
	director.judged.connect(_on_judged)
	director.calls.closed.connect(_on_call_closed)
	director.crowd.sense.scared.connect(_on_scared)


func stop() -> void:
	watch.end()
	_waiting.clear()
	drop_story()
	_topic = {}
	EventBus.subtitle_bark.disconnect(_on_subtitle)
	EventBus.district_entered.disconnect(_on_district)
	director.judged.disconnect(_on_judged)
	director.calls.closed.disconnect(_on_call_closed)
	director.crowd.sense.scared.disconnect(_on_scared)


func tick(delta: float) -> void:
	_now += delta
	_since += delta
	_air = maxf(0.0, _air - delta)
	if _is_quiet():
		_calm += delta
	else:
		_calm = 0.0
		_interrupt()
	if partner.is_riding():
		watch.tick(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_watch_calls()
		_watch_chase()
		_watch_sky()
	_call_from_behind()
	_say_waiting()
	_converse()


# ------------------------------------------------------------------ falar

## Está falando agora?
func is_speaking() -> bool:
	return _air > 0.3 and _since < _air_all


## Uma linha do arquivo. A pé, vale a versão "_a_pe" da chave, se houver.
func line(key: String, extra: Dictionary = {}) -> String:
	var path := "parceiro/" + key
	if not partner.is_riding() and PoliceText.node(path + "_a_pe") != null:
		path += "_a_pe"
	return PoliceText.line(path, null, extra)


## Diz agora, se der. `cooldown`: segundos até poder repetir o assunto; `urgent`: por cima do que os outros dizem.
func say(key: String, cooldown: float = 25.0, urgent: bool = false, extra: Dictionary = {}) -> bool:
	if not can_speak() or _now < float(_until.get(key, -INF)) or DialogueManager.is_active():
		return false
	if not urgent and (_air > 0.0 or _since < GAP or director.radio_net.is_busy()):
		return false
	_until[key] = _now + cooldown
	said.append(key)
	_speak(partner.npc.character_key, line(key, _about().merged(extra, true)))
	return true


## As palavras do carro, ou da moto, que Ventura mandou encostar ou persegue.
func _about() -> Dictionary:
	var s := director.road.stop
	return s.file.words() if s != null and s.file != null else {}


## O mesmo, para o que Ventura precisa saber: de longe, vai pelo rádio.
func tell(key: String, cooldown: float, extra: Dictionary = {}) -> bool:
	if can_speak() or _now < float(_until.get(key, -INF)) or director.radio_net.is_busy():
		return say(key, cooldown, false, extra)
	_until[key] = _now + cooldown
	said.append(key)
	director.radio("parceiro", [[partner.npc.character_key, line(key, extra)]])
	return true


## Diz daqui a `delay` segundos, na primeira brecha; se não houver nenhuma em `within`, deixa para lá. `calm`: só com
## tudo quieto em volta.
func later(key: String, delay: float, within: float = 10.0, calm: bool = false) -> void:
	_waiting = _waiting.filter(func(w: Dictionary) -> bool: return w.key != key)
	_waiting.append({"key": key, "at": _now + delay, "until": _now + delay + within, "calm": calm, "extra": _about()})


## Está esperando a brecha para dizer isto?
func is_about_to(key: String) -> bool:
	return _waiting.any(func(w: Dictionary) -> bool: return w.key == key)


## Está perto o bastante para Ventura ouvir?
func can_speak() -> bool:
	return partner.npc != null and partner.npc.visible and partner.distance() < EARSHOT \
		and partner.state not in [Partner.State.BASE, Partner.State.HOME, Partner.State.LIFT]


func _speak(who: String, text: String) -> void:
	_mine = true
	DialogueManager.bark(who, text)
	_mine = false


func _on_subtitle(speaker: String, text: String, duration: float) -> void:
	if text == "":
		return
	if not _mine:
		_lose_line()                         # falaram por cima da conversa
	_telling = false
	_air_all = duration + 0.25
	_air = _air_all
	if speaker == partner.npc.display_name:
		_since = 0.0


func _say_waiting() -> void:
	if _waiting.is_empty():
		return
	_waiting = _waiting.filter(func(w: Dictionary) -> bool: return _now <= float(w.until))
	for w in _waiting:
		if _now >= float(w.at) and (not w.calm or _calm > 1.0) and say(w.key, 25.0, false, w.extra):
			_waiting.erase(w)
			return


func _is_quiet() -> bool:
	return partner.state in [Partner.State.RIDE, Partner.State.WALK] and director.is_idle() and director.confrontation == null \
		and director.calls.state == CallDirector.State.QUIET and not director.radio_net.is_busy() \
		and not DialogueManager.is_active() and not partner.player.urgent


# ------------------------------------------------------------------ ao volante e na rua

func on_board(car: Vehicle) -> void:
	watch.begin(car)
	later("carro/entrou", 0.4, 4.0)


func on_leave(_car: Vehicle) -> void:
	watch.end()


func _on_noticed(what: String) -> void:
	if director.road.accident != null or director.road.is_scripted():
		return
	if what.begins_with("batida") and director.road.chase() != null:
		say("perseguicao/tranco", 18.0, true)
	elif what == "batida_forte":
		say("direcao/" + what, 8.0, true)
	else:
		later("direcao/" + what, 0.3, 4.0)


func _on_scared(n: NPC, car: Vehicle, _speed: float) -> void:
	if n == partner.npc:
		say("pe/quase", 12.0, true)
	elif partner.is_riding() and car == partner.npc.ride and director.road.chase() == null:
		say("direcao/susto", 14.0, true)


func _on_district(id: String, _title: String, _subtitle: String) -> void:
	if not _places.has(id) and PoliceText.node("parceiro/lugar/" + id) != null:
		_places.append(id)
		later("lugar/" + id, 2.5, 30.0, true)


func _watch_sky() -> void:
	var rain := _is_raining()
	var dark := _is_dark()
	if rain and not _rain:
		later("clima/chuva", 3.0, 40.0, true)
	if dark and not _dark:
		later("clima/noite", 1.0, 60.0, true)
	_rain = rain
	_dark = dark


func _is_raining() -> bool:
	return director.world.weather.rain > 0.3


static func _is_dark() -> bool:
	return TimeOfDay.night > 0.6


## Ficou para trás: chama Ventura pelo rádio.
func miss_ride(at: Vector3) -> void:
	_miss = {"at": _now + 4.0, "pos": at}


func _call_from_behind() -> void:
	if _miss.is_empty() or _now < float(_miss.at):
		return
	var where := {"na_rua": director.where(_miss.pos)}
	_miss = {}
	if partner.state == Partner.State.LOST:
		said.append("carro/esquecido")
		director.radio("parceiro", [[partner.npc.character_key, line("carro/esquecido", where)], ["ventura", line("carro/ventura")]])


# ------------------------------------------------------------------ o trabalho

## Tomou posição numa ocorrência, há `still` segundos.
func on_post(still: float) -> void:
	if director.struggle != null:
		if still < 0.5:
			later("pe/resiste", 0.6, 3.0)
	elif director.encounter != null and still > 2.5 and director.witnesses.count >= 3:
		say("pe/plateia", 90.0)


func _watch_calls() -> void:
	var calls := director.calls
	if calls.state != _call:
		_call = calls.state
		_arrived = false
		if _call == CallDirector.State.ACTIVE:
			later("chamado/aceitou", 0.5, 9.0)
	if _call == CallDirector.State.ACTIVE and calls.scene.entered and not _arrived:
		_arrived = true
		later("chamado/chegou", 0.0, 8.0)


func _watch_chase() -> void:
	if director.road.is_scripted():
		_chase = -1                          # o que ele diz nesta fuga, a história já escreveu
		return
	var c := director.road.chase()
	var phase := int(c.phase) if c != null else -1
	if phase != _chase:
		var before := _chase
		_chase = phase
		_on_tail = 0.0
		if phase == CarChase.Phase.SEARCH:
			later("perseguicao/busca", 1.5, 14.0)
		elif phase < 0 and before >= 0 and director.road.stop != null and director.road.stop.fled:
			later("perseguicao/parou", 0.5, 9.0)
	if phase != CarChase.Phase.RUN:
		return
	_on_tail = _on_tail + TICK if c.gap() < CLOSE else 0.0
	if c.is_risky():
		say("perseguicao/risco", 45.0)
	elif _on_tail > 3.0:
		say("perseguicao/perto", 40.0)


## A opinião sobre o que acabou de acontecer; a mais nova toma o lugar da anterior. Sem brecha em `within`, passou.
func judge(key: String, within: float = JUDGE.y - JUDGE.x) -> void:
	if director.road.is_scripted():
		return
	_waiting = _waiting.filter(func(w: Dictionary) -> bool: return not String(w.key).begins_with("desfecho/"))
	if PoliceText.node("parceiro/desfecho/" + key) != null:
		later("desfecho/" + key, JUDGE.x, within)


func _on_judged(outcome: String) -> void:
	if director.on_duty() and not partner.has_walked_out():
		judge(outcome.get_slice("/", outcome.get_slice_count("/") - 1))


## Ventura mudou de cabelo ou de barba: ele repara na primeira calmaria dos dois juntos, e só no que está valendo.
func notice_look(kind: String, id: String) -> void:
	for it: Dictionary in Wardrobe.data()[kind]:
		_waiting = _waiting.filter(func(w: Dictionary) -> bool: return w.key != "visual/" + str(it.id))
	later("visual/" + id, 3.0, NEW_LOOK, true)


func _on_call_closed(kind: String, outcome: String) -> void:
	if outcome != "":
		judge("chamados/%s/%s" % [kind, outcome])


## O conselho quando Ventura pergunta: sobre o que está acontecendo ou, se não há nada, sobre a missão ("dica" do
## objetivo) ou sobre o ofício.
func advice() -> String:
	var about := _subject()
	var tip := str(MissionManager.current_objective().get("dica", ""))
	return tip if about == "livre" and tip != "" else line("dica/" + about)


func _subject() -> String:
	var road := director.road
	if director.confrontation != null:
		return "confronto"
	if road.accident != null:
		return "acidente"
	if road.crash != null:
		return "bateu"
	if director.custody != null:
		return "custodia"
	if director.pursuit != null:
		return "fuga_a_pe"
	if road.stop != null and not road.stop.is_handed_over():
		if road.stop.fled:
			return "parada_fugiu"
		return "parada_queixa" if road.stop.checked and road.stop.file.complaint != "" else "parada"
	var calls := director.calls
	if calls.state == CallDirector.State.ACTIVE and PoliceText.node("parceiro/dica/" + calls.scene.kind) != null:
		return calls.scene.kind
	return "abordagem" if director.encounter != null else "livre"


# ------------------------------------------------------------------ conversas

## Conversa em andamento ("" = nenhuma).
func topic() -> String:
	return String(_topic.get("id", ""))


func heard() -> Array:
	var list: Variant = GameState.flags.get(FLAG, [])
	return list if list is Array else []


## Conversa da história, que passa na frente das outras: `lines` traz [quem, fala, condição (opcional)].
func tell_story(id: String, lines: Array) -> void:
	var said_now := lines.filter(func(l: Array) -> bool: return l.size() < 3 or Util.check_condition(l[2], GameState.flags))
	if not said_now.is_empty():
		_story.append({"id": id, "falas": said_now, "historia": true})


## A missão seguiu em frente: o que faltava dizer fica por dizer.
func drop_story() -> void:
	_story.clear()
	if _topic.has("historia"):
		_topic = {}
		_telling = false


func _converse() -> void:
	if partner.has_walked_out():
		return                                   # está de saída, e sem vontade de conversa
	if _topic.is_empty() and not _story.is_empty():
		if _calm < STORY_CALM or _air > 0.0:
			return
		_topic = _story.pop_front()
		_line = 0
		_cut = -1.0
	if _topic.is_empty():
		if MissionManager.is_active():
			return                               # numa missão, só o que ela pede
		if _now < _next_topic or _calm < (CALM.x if partner.is_riding() else CALM.y) or _air > 0.0:
			return
		_topic = _pick_topic()
		_line = 0
		_cut = -1.0
		if _topic.is_empty():
			_next_topic = _now + 20.0
			return
	if _cut >= 0.0:
		_resume()
		return
	if _air > 0.0 or _calm <= 0.0 or not can_speak():
		return
	var lines: Array = _topic.falas
	if _line >= lines.size():
		if not _topic.has("historia"):
			_remember(topic())
		_topic = {}
		_next_topic = _now + randf_range(PAUSE.x, PAUSE.y)
		return
	_speak(String(lines[_line][0]), String(lines[_line][1]))
	_line += 1
	_telling = true


## Aconteceu alguma coisa: a conversa fica para depois.
func _interrupt() -> void:
	if _topic.is_empty() or _cut >= 0.0:
		return
	_lose_line()
	_cut = _now
	if _line >= (_topic.falas as Array).size():
		_cut = -1.0                          # já tinha acabado
	elif _line > 0 and director.calls.state == CallDirector.State.OFFER:
		later("corta", 0.2, 6.0)


## A fala cortada logo no começo será repetida.
func _lose_line() -> void:
	if _telling and _air > _air_all * 0.35:
		_line -= 1
	_telling = false


func _resume() -> void:
	if _now - _cut > STALE or not _fits(_topic):
		_topic = {}
		return
	if _calm < RESUME or _air > 0.0 or not can_speak():
		return
	_cut = -1.0
	if _line > 0:
		_speak(partner.npc.character_key, line("retoma"))


static func _topics() -> Array:
	return PoliceText.node("parceiro/conversas")


func _pick_topic() -> Dictionary:
	var known := heard()
	var fresh := _topics().filter(func(t: Dictionary) -> bool: return not known.has(t.id) and _fits(t))
	# o que tem a ver com o lugar ou com a hora vem primeiro
	var apt := fresh.filter(func(t: Dictionary) -> bool: return t.has("onde") or t.has("quando"))
	var list := apt if not apt.is_empty() and randf() < 0.7 else fresh
	return list[randi() % list.size()] if not list.is_empty() else {}


func _fits(t: Dictionary) -> bool:
	if t.has("onde") and director.world.district_at(partner.npc.global_position) != String(t.onde):
		return false
	if t.has("quando") and not (_is_raining() if t.quando == "chuva" else _is_dark()):
		return false
	return not t.has("depois") or heard().has(t.depois)


func _remember(id: String) -> void:
	var list := heard().duplicate()
	if not list.has(id):
		list.append(id)
	GameState.set_flag(FLAG, list)
