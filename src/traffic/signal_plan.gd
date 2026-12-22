class_name SignalPlan
extends RefCounted
## De quem é a vez em cada cruzamento com sinal, em função só do tempo: quem desenha as luzes, os motoristas e
## os pedestres fazem a mesma conta, sem estado para guardar.
##
## Ciclo: verde da avenida, amarelo, todos no vermelho, verde da rua (é quando se atravessa a avenida a pé),
## amarelo, todos no vermelho. Cada cruzamento abre um pouco depois do vizinho (onda verde). De madrugada os
## sinais só piscam em amarelo e vale a preferência da avenida.

enum Aspect { RED, YELLOW, GREEN, FLASH }

const GREEN := [22.0, 15.0]             # segundos de verde de cada grupo (0 = avenida, 1 = rua)
const YELLOW := 3.0
const CLEAR := 1.6
const CYCLE := 22.0 + 15.0 + 2.0 * (YELLOW + CLEAR)
const WAVE := 12.5                      # m/s: quem anda a isto pega verde no cruzamento seguinte
const ASLEEP := Vector2(0.0, 5.0)       # horas em que só piscam

var time := 0.0
var asleep := false


func tick(delta: float, hour: float) -> void:
	time += delta
	asleep = hour >= ASLEEP.x and hour < ASLEEP.y


func aspect(j: RoadNetwork.Junction, group: int) -> int:
	if asleep:
		return Aspect.FLASH
	var t := since(j, group)
	if t < GREEN[group]:
		return Aspect.GREEN
	return Aspect.YELLOW if t < GREEN[group] + YELLOW else Aspect.RED


## Segundos desde que o verde deste grupo abriu pela última vez.
func since(j: RoadNetwork.Junction, group: int) -> float:
	var t := time - (j.center.x + j.center.z * 0.4) / WAVE
	if group == 1:
		t -= GREEN[0] + YELLOW + CLEAR
	return fposmod(t, CYCLE)


## Segundos de vermelho que ainda faltam para este grupo (0 = não está no vermelho).
func red_left(j: RoadNetwork.Junction, group: int) -> float:
	return CYCLE - since(j, group) if aspect(j, group) == Aspect.RED else 0.0
