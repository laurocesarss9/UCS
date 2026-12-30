class_name Payroll
extends Node
## Soldo: o tempo de serviço conta com missão ou sem ela, e cada turno fechado paga o que vale a patente de Ventura
## (GameState.RANKS). Só o tempo e a patente entram na conta: prisão, multa, disparo ou chamado nunca mudam o que se recebe.
##
## O pagamento espera Ventura estar livre, para o rádio não falar por cima de ninguém. Os turnos fechados no meio de uma
## missão se somam e entram juntos, no fim dela.

const SHIFT := 720.0               # um turno de serviço (s): 12 horas do relógio da cidade, com o dia no tamanho padrão
const TICK := 0.5
const TALK := "soldo"              # a conversa dele no rádio

var session: GameSession

var _accum := 0.0


func setup(s: GameSession) -> void:
	name = "Soldo"
	session = s


func _process(delta: float) -> void:
	if not session.playing:
		return
	GameState.duty_time += delta
	_accum += delta
	if _accum < TICK:
		return
	_accum = 0.0
	if GameState.duty_time >= SHIFT and _is_free():
		pay()


## Fecha os turnos completos e paga por eles. O que passou do último já conta para o seguinte.
func pay() -> void:
	var shifts := int(GameState.duty_time / SHIFT)
	if shifts < 1:
		return
	GameState.duty_time -= shifts * SHIFT
	var amount := GameState.rank_pay() * shifts
	GameState.earn(amount)
	GameState.service_count("turnos", shifts)
	var police := session.police
	police.radio(TALK, [["central", PoliceText.line("soldo/central_varios" if shifts > 1 else "soldo/central")],
		["ventura", PoliceText.line("soldo/ventura")]])
	EventBus.notify("Soldo de %s: %s" % [GameState.rank_name(), Util.money(amount)], "money")
	SaveSystem.save_game.call_deferred()


## Quanto falta para o próximo soldo (s). Zero: já é devido, e entra assim que Ventura estiver livre.
static func time_left() -> float:
	return maxf(0.0, SHIFT - GameState.duty_time)


## Sem missão, conversa, ocorrência, chamado nem outra fala no rádio.
func _is_free() -> bool:
	var p := session.police
	return not MissionManager.is_active() and p.can_talk() and p.is_idle() and p.calls.state == CallDirector.State.QUIET \
		and not p.radio_net.is_busy() and not session.cinematics.is_playing()
