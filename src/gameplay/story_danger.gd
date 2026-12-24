class_name StoryDanger
extends Node
## O que corre por fora de uma operação (operacoes.json, "perigo"): a prensa ligada, com alguém preso no último carro da
## fila. Enquanto trabalha, cobre o barulho dos passos; parada, todo mundo nota o silêncio. Quem está no comando a desliga se
## Ventura contar o que há no carro; senão, é chegar ao botão. Conta na HUD quantos carros faltam e diz à história como
## acabou: a flag "salvo" ou "ferido" (nunca pior que isso) e, para um jogo continuado, quantos carros entraram.

const ENTERED := "_entraram"         # flag "<máquina>_entraram"
const SILENCE := 1.8                 # quanto tempo levam para estranhar a máquina parada (s)

var op: StoryFight
var def: Dictionary = {}
var line: PressLine

var _told := {}                      # avisos já dados


static func start(p_op: StoryFight) -> StoryDanger:
	var d := StoryDanger.new()
	d.name = "Perigo"
	d.op = p_op
	d.def = p_op.def.perigo
	d.line = p_op.director.entities.machine(String(d.def.maquina))
	p_op.add_child(d)
	d._begin()
	return d


func _begin() -> void:
	line.run(float(op.plan.get("primeiro", def.primeiro)), float(def.intervalo))
	line.sealed = true
	line.advanced.connect(_on_advanced)
	line.stopped.connect(_on_stopped)
	op.fight.din = 1.0
	op.fight.phase_changed.connect(_on_phase)
	op.fight.argued.connect(_on_argued)


func is_running() -> bool:
	return line.is_running()


func _physics_process(_delta: float) -> void:
	if is_instance_valid(op.fight):
		op.fight.alert = _count() if is_running() else ""


func _count() -> String:
	var n := line.left()
	if n == 0:
		return String(def.avisos.vez)
	return String(def.avisos.falta).replace("{n}", "1 carro" if n == 1 else "%d carros" % n)


## O que a HUD pede quando ninguém mais ameaça e a máquina ainda trabalha.
func hint() -> String:
	return String(def.avisos.desligue)


## E durante o impasse: o que falta dizer.
func plea() -> String:
	return String(def.avisos.conte)


func target() -> String:
	return line.line_id


# ------------------------------------------------------------------ o que acontece

func _on_phase(p: Confrontation.Phase) -> void:
	if p == Confrontation.Phase.AFTERMATH and is_running():
		_say("rendidos")


## Contou o que há no carro azul: quem opera a máquina a desliga na hora.
func _on_argued(way: String) -> void:
	if way == String(def.jeito) and is_running():
		line.stop("conversa")


func _on_advanced(left: int) -> void:
	_say("faltam_%d" % left)


func _on_stopped(by: String) -> void:
	GameState.set_flag(String(def.flag), "ferido" if by == "susto" else "salvo")
	GameState.set_flag(String(def.flag) + "_quem", by)
	GameState.set_flag(line.line_id + ENTERED, line.entered())
	_say(by)
	if not is_instance_valid(op.fight):
		return
	op.fight.din = 0.0
	op.fight.alert = ""
	# o que era segredo já se sabe: muda o que Ventura tem a dizer
	op.fight.set_way(String(def.jeito), {})
	for way: String in def.get("jeitos_depois", {}):
		op.fight.set_way(way, def.jeitos_depois[way])
	if op.fight.phase == Confrontation.Phase.SNEAK:
		get_tree().create_timer(SILENCE, false).timeout.connect(_on_silence)


## A máquina parou sozinha: quem ainda não tinha visto a polícia vai ver.
func _on_silence() -> void:
	if not is_instance_valid(op) or not is_instance_valid(op.fight) or op.fight.phase != Confrontation.Phase.SNEAK:
		return
	var who := op.fight.leader()
	if who != null:
		op.fight.alarm(who)


## Uma fala combinada para este momento, uma vez: [quem, texto], do primeiro da lista que puder falar. No susto, até quem
## já se rendeu grita.
func _say(moment: String) -> void:
	if _told.has(moment):
		return
	_told[moment] = true
	for l: Array in def.get("falas", {}).get(moment, []):
		if op.speak(String(l[0]), String(l[1]), moment != "susto"):
			return


## A operação acabou de vez: o porta-malas pode ser aberto.
func finish() -> void:
	line.sealed = false


func cancel() -> void:
	line.reset()


func _exit_tree() -> void:
	line.advanced.disconnect(_on_advanced)
	line.stopped.disconnect(_on_stopped)
