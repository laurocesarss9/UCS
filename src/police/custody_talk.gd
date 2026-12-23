class_name CustodyTalk
extends RefCounted
## O que se diz com alguém sob custódia: o resmungo a pé, as conversas no banco de trás, o susto de uma batida. Uma
## voz por vez, e só quando o rádio e os outros estão calados. Textos em data/police/distrital.json (PoliceText).
##
## Uma conversa é {falas: [[quem, texto], ...]}, em que quem é "pessoa", "ventura" ou "parceiro", com as condições
## opcionais `se` (como a condução começou: Custody.standing()) e `quando` ("noite", "chuva", "ferida").

const ON_FOOT := Vector2(16.0, 28.0)   # entre um resmungo e outro (s)
const FIRST := 5.0                     # com o carro andando, até a primeira conversa
const PAUSE := Vector2(9.0, 17.0)      # e entre uma e outra
const EARSHOT := 7.0
const GAP := 0.4

var custody: Custody
var director: PoliceDirector
var said: Array[String] = []           # conversas que já houve (testes)

var _queue: Array = []                 # [quem, texto] por dizer
var _t := 14.0
var _gap := 0.0


func _init(c: Custody) -> void:
	custody = c
	director = c.director


func tick(delta: float) -> void:
	_t -= delta
	_gap = _gap - delta if not DialogueManager.is_barking() else GAP
	if DialogueManager.is_active() or director.radio_net.is_busy() or _gap > 0.0:
		return
	if not _queue.is_empty():
		var l: Array = _queue.pop_front()
		_speak(l[0], l[1])
	elif _t <= 0.0:
		_start()


## Diz isto a seguir, no lugar do que estava por dizer.
func say(lines: Array) -> void:
	_queue = lines.filter(func(l: Array) -> bool: return String(l[1]) != "")


## O mesmo, por cima de quem estiver falando.
func shout(lines: Array) -> void:
	say(lines)
	if not _queue.is_empty() and not DialogueManager.is_active():
		var l: Array = _queue.pop_front()
		_speak(l[0], l[1])


func line(key: String, extra: Dictionary = {}) -> String:
	return PoliceText.line("distrital/" + key, custody.person, extra)


func on_board() -> void:
	_t = FIRST
	_queue.clear()


func on_foot() -> void:
	_t = randf_range(ON_FOOT.x, ON_FOOT.y)
	_queue.clear()


func _speak(who: String, text: String) -> void:
	match who:
		"pessoa":
			custody.npc.comment(text, custody.person.first_name)
		"parceiro":
			DialogueManager.bark(director.partner.npc.character_key, text)
		_:
			DialogueManager.bark(who, text)


func _start() -> void:
	if not custody.ride.is_aboard():
		_t = randf_range(ON_FOOT.x, ON_FOOT.y)
		if custody.npc.global_position.distance_to(custody.player.global_position) < EARSHOT and not custody.ride.is_busy():
			say([["pessoa", PoliceText.line("conducao", custody.person)]])
		return
	# no carro, só com ele andando: parado, Ventura está para descer
	if custody.player.ride != custody.ride.car or custody.ride.car.linear_velocity.length() < 2.0:
		_t = 1.0
		return
	var t := _pick()
	_t = randf_range(PAUSE.x, PAUSE.y)
	if t.is_empty():
		return
	said.append(String(t.id))
	say((t.falas as Array).map(func(l: Array) -> Array: return [l[0], custody.person.format(l[1], PoliceText.clock_words())]))


## Uma conversa que ainda não houve e cabe agora.
func _pick() -> Dictionary:
	var fit: Array = (PoliceText.node("distrital/viagem") as Array).filter(func(t: Dictionary) -> bool: return not said.has(t.id) and _fits(t))
	# as que são só deste caso têm preferência sobre as de sempre
	var own := fit.filter(func(t: Dictionary) -> bool: return t.has("se") or t.has("quando"))
	if not own.is_empty() and randf() < 0.65:
		fit = own
	return fit[randi() % fit.size()] if not fit.is_empty() else {}


func _fits(t: Dictionary) -> bool:
	if t.has("se") and String(t.se) != custody.standing():
		return false
	if not director.partner.is_riding() and (t.falas as Array).any(func(l: Array) -> bool: return l[0] == "parceiro"):
		return false
	match String(t.get("quando", "")):
		"noite":
			return TimeOfDay.night > 0.6
		"chuva":
			return director.world.weather.rain > 0.3
		"ferida":
			return custody.hurt
	return true
