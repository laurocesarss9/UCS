class_name InternalAffairs
extends Node
## Dinheiro aceito numa parada e a conta dele. Aceitar o que um motorista oferece (StopTalk) põe o valor na carteira na
## hora. O resto vem depois: se alguém viu, ou se não foi a primeira vez, a Corregedoria segura o pagamento de um turno
## (Payroll), e o parceiro que vê acontecer de novo larga a patrulha (Partner). A saída é contar: à escrivã da Distrital ou
## a quem a história puser na frente dele. Ventura devolve o que recebeu, e a conta fecha.
##
## O que se deve fica nos contadores da folha de serviço; o que a história lembra, nas marcas de data/economy/propina.json,
## onde estão também os valores e tudo o que se diz.

const TOOK := "transito/suborno_aceitou"
const RETURNED := "propina/devolveu"
const TALK := "propina"                # a conversa no balcão, e o aviso no rádio
const TIMES := "propinas"              # contadores da folha: em quantas paradas aceitou, sem ter contado...
const OWED := "propina_valor"          # ... quanto recebeu nelas (R$)...
const HELD := "soldos_retidos"         # ... e quantos pagamentos a Corregedoria ainda segura
const LOOK := 0.25                     # de quanto em quanto tempo se olha o balcão e o rádio (s)
const WORD_GETS_OUT := 40.0            # o que se fez numa parada demora isto para chegar à Corregedoria (s)

var session: GameSession

var _look := 0.0
var _warn := false                     # o soldo foi retido, e a Central ainda não avisou...
var _known := 0.0                      # ... porque ainda falta isto para saberem (s)


func setup(s: GameSession) -> void:
	name = "Corregedoria"
	session = s
	s.police.judged.connect(_on_judged)
	DialogueManager.finished.connect(_on_talked)
	DialogueManager.stopped.connect(_on_talked)


func _physics_process(delta: float) -> void:
	if not session.playing:
		return
	_known = maxf(0.0, _known - delta)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK
	_attend()
	if GameState.service_total(HELD) == 0:
		_warn = false
	elif _warn and _known == 0.0 and session.payroll.is_free():
		_warn = false
		_announce()


## Quanto Ventura recebeu e ainda não devolveu (R$).
static func owed() -> int:
	return GameState.service_total(OWED)


static func _data() -> Dictionary:
	return PoliceText.node("propina")


# ------------------------------------------------------------------ aceitar

func _on_judged(outcome: String) -> void:
	var stop := session.police.road.stop
	if outcome == TOOK and stop != null and stop.file != null:
		take(stop.file.bribe)


## O dinheiro vai para a carteira, e a conta começa a correr. Numa missão, o parceiro fica: a história precisa dele.
func take(amount: int) -> void:
	var police := session.police
	GameState.earn(amount)
	GameState.service_count(TIMES)
	GameState.service_count(OWED, amount)
	GameState.set_flag(_data().flag)
	GameState.flags.erase(_data().balcao.flag)
	EventBus.notify("Dinheiro da parada: %s" % Util.money(amount), "money")
	var again := GameState.service_total(TIMES) > 1
	if again or police.witnesses.had_audience() or police.witnesses.filmed:
		GameState.service_count(HELD)
		_warn = true
		_known = WORD_GETS_OUT
	if again and police.partner.is_around() and not MissionManager.is_active():
		police.partner.walk_out()


func _announce() -> void:
	session.police.radio(TALK, [["central", PoliceText.line("propina/corregedoria/central")],
		["ventura", PoliceText.line("propina/corregedoria/ventura")]])
	EventBus.notify("Corregedoria: o próximo soldo está retido", "negative")
	EventBus.notify("Para fechar a conta, conte à escrivã Telma, na Delegacia Distrital, e devolva", "info")


# ------------------------------------------------------------------ contar

## A escrivã ouve o que Ventura tem para contar, quando não está com outra coisa no balcão (StationDesk).
func _attend() -> void:
	var n := session.police.desk.clerk()
	if n == null:
		return
	var open := owed() > 0 and session.police.is_idle() and MissionManager.get_dialogue_for(n.npc_id) == ""
	if open and n.scene == null:
		n.scene = self
	elif not open and n.scene == self:
		n.scene = null


func npc_prompt(_n: NPC) -> String:
	return String(_data().balcao.pedir) if session.police.can_act() else ""


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) == "":
		return
	var who := n.character_key
	var words := {"valor": Util.money(owed())}
	var short := GameState.money < owed()
	var ask := _line(who, "quanto", "", words)
	ask["choices"] = [
		{"text": PoliceText.line("propina/balcao/" + ("falta" if short else "tudo"), null, words), "set": {_data().balcao.flag: true}, "next": "escreve"},
		{"text": PoliceText.line("propina/balcao/nada"), "next": "desiste"},
	]
	session.player.face_towards(n.global_position)
	DialogueManager.start_inline(TALK, {"start": "chega", "lines": {
		"chega": _line(who, "chega", "conta", words),
		"conta": _line("ventura", "conta" if GameState.service_total(TIMES) == 1 else "conta_varias", "quanto", words),
		"quanto": ask,
		"escreve": _line(who, "escreve_falta" if short else "escreve", "assina", words),
		"assina": _line("ventura", "assina", "fim", words),
		"fim": _line(who, "fim", "end", words),
		"desiste": _line(who, "desiste", "end", words),
	}}, {who: n, "ventura": session.player})


func _line(who: String, key: String, next: String, words: Dictionary) -> Dictionary:
	return {"speaker": who, "text": PoliceText.line("propina/balcao/" + key, null, words), "next": next}


## Contou, no balcão ou numa conversa da história? Então a conta fecha.
func _on_talked(_id: String) -> void:
	if owed() > 0 and Util.truthy(GameState.get_flag(_data().balcao.flag)):
		_settle()


## Devolve o que recebeu. O que já gastou sai do próximo soldo, e o parceiro volta a atender.
func _settle() -> void:
	var owes := owed()
	var back := mini(GameState.money, owes)
	GameState.spend(back)
	for counter: String in [TIMES, OWED, HELD]:
		GameState.service_count(counter, -GameState.service_total(counter))
	if back < owes:
		GameState.service_count(HELD)
	GameState.flags.erase(_data().flag)
	session.police.partner.welcome_back()
	EventBus.notify("Dinheiro devolvido: %s" % Util.money(-back), "money")
	session.police.apply_outcome(RETURNED, null)
