class_name CustodyDesk
extends Node
## Onde se entrega quem está sob custódia: o balcão da Delegacia Distrital (StationDesk) ou o plantão de uma base
## (HandoverPost). A Custody aponta para o mais perto, e `received` conta no que deu.

signal received(outcome: String)       # caminho para PoliceDirector.apply_outcome()

const PACE := 1.35


## Alguém indo por um caminho, no passo da cena.
class Walker:
	var npc: NPC
	var path: PackedVector3Array
	var i := 0
	var pace := PACE

	func _init(n: NPC, points: PackedVector3Array, speed: float = PACE) -> void:
		npc = n
		path = points
		pace = speed

	## Um passo. Verdadeiro quando chegou.
	func step(delta: float) -> bool:
		if i < path.size() and npc.drive(path[i], pace, delta) < 0.1:
			i += 1
		return i >= path.size()


var director: PoliceDirector
var title := ""                        # "Delegacia Distrital"
var on_radio := ""                     # como se diz no rádio: "a Distrital tá avisada"
var counter_label := ""                # o marcador de quem atende...
var stop_text := ""                    # ... e o que o HUD pede: "Pare {na porta da delegacia} e desça",
var counter_text := ""                 # "Leve Fulano até {o balcão da delegacia}"


## Onde encostar a viatura.
func arrival() -> Vector3:
	return Vector3.ZERO


## Onde a pessoa é recebida.
func counter() -> Vector3:
	return Vector3.ZERO


## Desfaz o que estiver no meio (teletransporte, cinemática, fim da partida).
func reset() -> void:
	pass
