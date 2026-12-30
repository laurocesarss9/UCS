class_name PoliceRadio
extends Node
## Rádio do Grupamento: falas curtas em sequência, na legenda, com chiado. Não prende o jogador
## (ao contrário de um diálogo); se uma conversa começa no meio, a fila espera ela acabar. Com Ventura ao volante,
## quem fala pela viatura é o parceiro, se houver um no banco do carona. De folga, o rádio ficou no armário da base: é pelo
## celular.

signal finished(id: String)

const GAP := 0.35
const PHONE := "telefonema"

var player: Player
var partner: Partner
var _queue: Array[Dictionary] = []      # {id, who, text, last}
var _timer := 0.0
var _phoning := false                   # Ventura está com o celular na mão por causa daqui


func setup(p: Player) -> void:
	name = "Radio"
	player = p


## `lines`: [[orador, texto], ...]; oradores do characters.json ("ventura", "central").
func say(id: String, lines: Array) -> void:
	for i in lines.size():
		var text := String(lines[i][1])
		if text != "":
			_queue.append({"id": id, "who": String(lines[i][0]), "text": text, "last": i == lines.size() - 1})


## Tira da fila o que ainda não foi dito de uma conversa (apareceu coisa mais urgente).
func drop(id: String) -> void:
	_queue = _queue.filter(func(l: Dictionary) -> bool: return l.id != id)


func is_busy() -> bool:
	return not _queue.is_empty() or _timer > 0.0


func clear() -> void:
	_queue.clear()
	_timer = 0.0
	_hold_phone(false)
	if player.rig.pose in ["radio", "call"]:
		player.rig.pose = "idle"


func _process(delta: float) -> void:
	_timer = maxf(0.0, _timer - delta)
	if _timer <= GAP:
		_hold_phone(false)
	if _timer > 0.0 or _queue.is_empty() or DialogueManager.is_active():
		return
	var l: Dictionary = _queue.pop_front()
	var t := DialogueManager.reading_time(l.text)
	_timer = t + GAP
	if l.who != "ventura":
		DialogueManager.bark(l.who, l.text)
		if not GameState.off_duty:
			AudioManager.play_sfx("radio_chiado", -9.0)
	elif partner != null and partner.is_riding():
		DialogueManager.bark(partner.npc.character_key, l.text)
		partner.hold_radio(t)
	else:
		DialogueManager.bark("ventura", l.text)
		player.gesture("call" if GameState.off_duty else "radio", t)
		_hold_phone(GameState.off_duty and player.ride == null)      # ao volante, no viva-voz
	if l.last:
		finished.emit(l.id)


func _hold_phone(on: bool) -> void:
	if on != _phoning:
		_phoning = on
		player.rig.set_prop(PHONE, on)
