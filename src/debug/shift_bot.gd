class_name ShiftBot
extends RefCounted
## Joga um pedaço do plantão livre com os comandos do jogador: vai até a viatura, assume o volante, atravessa o trânsito
## de sirene ligada até o Centro Velho, desce, volta para o carro e atende uma ocorrência inteira (DutyBot). Serve ao robô
## que confere o jogo exportado.

signal moment(id: String)        # hora boa para uma foto

const GOAL := Vector3(-400, 0, -404)
const LIMIT := 150.0

var session: GameSession
var hands: BotHands
var notes: PackedStringArray = []


func _init(s: GameSession) -> void:
	session = s
	hands = BotHands.new(s)


func play() -> void:
	var car := session.entities.vehicle(GameSession.SHIFT_CAR)
	if car == null or not car.visible:
		hands.fail("a viatura do plantão não está na rua")
		return
	session.police.calls.enabled = false         # um chamado por vez já tem teste próprio
	if not await hands.take_wheel(car):
		return
	moment.emit("plantao_volante")
	await _drive(car)
	if not await hands.step_out() or not await hands.take_wheel(car):
		return
	var duty := DutyBot.new(hands, car)
	duty.moment.connect(moment.emit)
	await duty.play()
	notes.append_array(duty.notes)


func _drive(car: Vehicle) -> void:
	await hands.press("drive_siren")
	await hands.press("drive_siren")
	if car.siren != Vehicle.Siren.SOUND:
		hands.fail("a sirene não ligou")
	var trip := await hands.drive_to(GOAL, LIMIT)
	notes.append("%.0f m em %.0f s, até %.0f km/h, com até %d carros na rua, lataria %.0f%%" % [trip.m, trip.s, trip.top * 3.6, trip.met, car.condition])
	if car.condition < 60.0:
		hands.fail("a viatura chegou destruída (%.0f%%)" % car.condition)
	if trip.met < 5:
		hands.fail("rua vazia: %d carros" % trip.met)
	await hands.press("drive_siren")
	if car.siren != Vehicle.Siren.OFF:
		hands.fail("a sirene não desligou")
	moment.emit("plantao_centro")
