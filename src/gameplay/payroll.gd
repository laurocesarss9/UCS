class_name Payroll
extends Node
## Soldo: o tempo de serviço conta com missão ou sem ela, menos o de folga, e cada turno fechado paga o que vale a patente
## de Ventura (GameState.RANKS). Só o tempo e a patente entram na conta: prisão, multa, disparo ou chamado nunca mudam o
## que se recebe.
##
## O pagamento espera Ventura estar livre, para o rádio não falar por cima de ninguém. Os turnos fechados no meio de uma
## missão se somam e entram juntos, no fim dela. O que a Corregedoria mandou segurar (InternalAffairs) não entra.

const SHIFT := 720.0               # um turno de serviço (s): 12 horas do relógio da cidade, com o dia no tamanho padrão
const TICK := 0.5
const TALK := "soldo"              # a conversa dele no rádio

var session: GameSession

var _accum := 0.0


func setup(s: GameSession) -> void:
	name = "Soldo"
	session = s


func _process(delta: float) -> void:
	if not session.playing or not session.police.on_duty():
		return
	GameState.duty_time += delta
	_accum += delta
	if _accum < TICK:
		return
	_accum = 0.0
	if GameState.duty_time >= SHIFT and is_free():
		pay()


## Fecha os turnos completos e paga por eles. O que passou do último já conta para o seguinte.
func pay() -> void:
	var shifts := int(GameState.duty_time / SHIFT)
	if shifts < 1:
		return
	GameState.duty_time -= shifts * SHIFT
	GameState.service_count("turnos", shifts)
	var held := mini(shifts, GameState.service_total(InternalAffairs.HELD))
	GameState.service_count(InternalAffairs.HELD, -held)
	var amount := GameState.rank_pay() * (shifts - held)
	GameState.earn(amount)
	var said := "_varios" if shifts > 1 else ""
	session.police.radio(TALK, [["central", PoliceText.line("soldo/central" + ("_retido" if held > 0 else said))],
		["ventura", PoliceText.line("soldo/ventura" + ("_retido" if held > 0 else ""))]])
	if held > 0:
		EventBus.notify("Soldo retido pela Corregedoria: %s" % Util.money(GameState.rank_pay() * held), "negative")
	if amount > 0:
		EventBus.notify("Soldo de %s: %s" % [GameState.rank_name(), Util.money(amount)], "money")
	SaveSystem.save_game.call_deferred()


## Quanto falta para o próximo soldo (s). Zero: já é devido, e entra assim que Ventura estiver livre.
static func time_left() -> float:
	return maxf(0.0, SHIFT - GameState.duty_time)


## Sem missão, conversa, ocorrência, chamado nem outra fala no rádio.
func is_free() -> bool:
	var p := session.police
	return not MissionManager.is_active() and p.can_talk() and p.is_idle() and p.calls.state == CallDirector.State.QUIET \
		and not p.radio_net.is_busy() and not session.cinematics.is_playing()
