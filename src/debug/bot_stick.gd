class_name BotStick
extends RefCounted
## O analógico de um robô: empurra Ventura numa direção pelo mesmo comando de um jogador e, quando ele
## encosta em alguém ou em alguma coisa, desvia um instante para um lado, alternando. Usado pelos
## robôs dos testes e das fotos.
##
## Encostou é não sair do lugar. A velocidade do corpo não serve de medida: entre duas pessoas ele treme, e ela diz que
## anda.

const PATIENCE := 0.3             # de quanto em quanto tempo olha se saiu do lugar (s)...
const SLOW := 0.6                 # ... e a menos que isto, em média, encostou em algo (m/s)
const DODGE := 0.7                # quanto dura o desvio (s)

var player: Player

var _from := Vector3.INF          # onde estava da última vez que olhou
var _watch := 0.0                 # há quanto tempo
var _dodge := 0.0
var _side := 1.0
var _swerved := false


func _init(p: Player) -> void:
	player = p
	player.use_input_override = true


## Anda nesta direção do mundo (a câmera pode estar virada para qualquer lado).
func push(dir: Vector3, delta: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	_watch += delta
	_dodge -= delta
	if _watch > PATIENCE:
		if player.global_position.distance_to(_from) < SLOW * _watch and _dodge <= 0.0:
			_dodge = DODGE
			_side = -_side
			_swerved = true
		_from = player.global_position
		_watch = 0.0
	if _dodge > 0.0:
		d = (d * 0.32 + Vector3(-d.z, 0.0, d.x) * _side).normalized()
	var local := Basis(Vector3.UP, -player.camera_rig.yaw) * d
	player.input_override = Vector2(local.x, local.z)


## Acabou de fazer um desvio? (avisa uma vez só: quem segue um caminho pode querer refazê-lo)
func swerved() -> bool:
	if not _swerved or _dodge > 0.0:
		return false
	_swerved = false
	return true


## Para onde está, sem largar o comando.
func rest() -> void:
	player.input_override = Vector2.ZERO
	_from = Vector3.INF
	_watch = 0.0


## Devolve o comando ao jogador.
func drop() -> void:
	player.input_override = Vector2.ZERO
	player.use_input_override = false
