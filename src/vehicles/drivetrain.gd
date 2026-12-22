class_name Drivetrain
extends RefCounted
## Motor e câmbio automático: do acelerador à força nas rodas, com giro, trocas de marcha e corte de giro.
## Números de jogo, não de bancada: a curva é a mesma para todos os motores, só muda o torque de pico.

const IDLE := 850.0
const SHIFT_TIME := 0.24
const EFFICIENCY := 0.86
## Torque relativo por fração do giro máximo.
const CURVE := [[0.0, 0.55], [0.15, 0.72], [0.35, 0.95], [0.55, 1.0], [0.8, 0.9], [1.0, 0.68], [1.06, 0.0]]

var torque := 200.0
var gears := PackedFloat32Array([3.7, 2.1, 1.4, 1.0, 0.8])
var reverse_ratio := 3.5
var final_ratio := 4.1
var redline := 6000.0
var wheel_r := 0.32

var gear := 1                    # −1 ré, 1 em diante para a frente
var rpm := IDLE
var shifting := 0.0              # segundos até a marcha entrar
var load := 0.0                  # quanto o motor está puxando agora (som), de 0 a 1

static var _curve: CarForm.Profile


func _init(mech: Dictionary, radius: float) -> void:
	torque = float(mech.torque)
	gears = PackedFloat32Array(mech.gears)
	reverse_ratio = float(mech.reverse)
	final_ratio = float(mech.final)
	redline = float(mech.redline)
	wheel_r = radius
	if _curve == null:
		_curve = CarForm.Profile.new(CURVE)


func ratio() -> float:
	return (reverse_ratio if gear < 0 else gears[gear - 1]) * final_ratio


## Força (N) na área de contato, no sentido do carro. `speed`: velocidade das rodas que puxam (m/s).
func step(delta: float, throttle: float, speed: float, want_reverse: bool) -> float:
	if want_reverse != (gear < 0):
		gear = -1 if want_reverse else 1
		shifting = SHIFT_TIME
	var turning := absf(speed) / wheel_r * ratio() * 60.0 / TAU
	# parado, a embreagem patina e o giro sobe com o acelerador
	var free := lerpf(IDLE, redline * 0.42, throttle)
	var want := maxf(turning, free if absf(speed) < 7.0 else IDLE)
	rpm = lerpf(rpm, minf(want, redline * 1.04), 1.0 - exp(-(9.0 if shifting <= 0.0 else 14.0) * delta))
	if shifting > 0.0:
		shifting -= delta
		load = move_toward(load, 0.0, delta * 6.0)
		return 0.0
	if gear > 0:
		_pick_gear(turning, throttle)
	load = move_toward(load, throttle, delta * 7.0)
	if throttle <= 0.0:
		# freio-motor
		return -signf(speed) * minf(absf(speed) * 60.0, torque * 0.16 * ratio() / wheel_r) if absf(speed) > 0.6 else 0.0
	var push := torque * _curve.at(turning / redline) * throttle * ratio() * EFFICIENCY / wheel_r
	return -push if gear < 0 else push


func _pick_gear(turning: float, throttle: float) -> void:
	if gear < gears.size() and turning > redline * lerpf(0.46, 0.9, throttle):
		gear += 1
		shifting = SHIFT_TIME
	elif gear > 1:
		# só reduz se a marcha de baixo não estourar o giro
		var below := turning * gears[gear - 2] / gears[gear - 1]
		if turning < redline * lerpf(0.2, 0.44, throttle) and below < redline * 0.86:
			gear -= 1
			shifting = SHIFT_TIME * 0.7


## Só o giro e a marcha que o motor teria a esta velocidade (carro levado por roteiro).
func coast(speed: float) -> void:
	var turning := absf(speed) / wheel_r * 60.0 / TAU * final_ratio
	gear = 1
	while gear < gears.size() and turning * gears[gear - 1] > redline * 0.5:
		gear += 1
	rpm = lerpf(rpm, maxf(turning * gears[gear - 1], IDLE), 0.15)
	load = 0.35 if absf(speed) > 0.5 else 0.0


func stop() -> void:
	gear = 1
	rpm = 0.0
	load = 0.0
	shifting = 0.0
