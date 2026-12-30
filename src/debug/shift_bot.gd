class_name ShiftBot
extends RefCounted
## Joga um pedaço do plantão livre com os comandos do jogador: vai até a viatura, assume o volante, atravessa o trânsito
## de sirene ligada até o Centro Velho, desce, volta para o carro e atende uma ocorrência inteira (DutyBot). Depois, pega
## as chaves da moto no quadro da base e vai com ela até a orla. Serve ao robô que confere o jogo exportado.

signal moment(id: String)        # hora boa para uma foto

const GOAL := Vector3(-400, 0, -404)
const LIMIT := 150.0
const BIKE := "moto"
const GATE: Array[Vector3] = [Vector3(-236, 0, -190), Vector3(-244, 0, -176), Vector3(-245, 0, -164), Vector3(-243, 0, -152)]
const SEASIDE := Vector3(-60, 0, 26)
const UNHURRIED := 240.0                # sem sirene, ela espera nos sinais (s)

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
	await _ride()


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


## De moto: põe o capacete no pátio, sai pelo portão, vai no meio do trânsito e desce, com ela de pé no descanso.
func _ride() -> void:
	var bike := await _take_keys(BIKE) as Motorcycle
	if bike == null or not await hands.take_wheel(bike):
		return
	if not session.player.rig.has_helmet():
		hands.fail("Ventura saiu de moto sem capacete")
	var lean := [0.0]
	var watch := func() -> void: lean[0] = maxf(lean[0], absf(bike.bank))
	session.get_tree().physics_frame.connect(watch)
	await hands.drive_along(PackedVector3Array(GATE), 40.0)
	moment.emit("plantao_moto")
	var trip := await hands.drive_to(SEASIDE, UNHURRIED, 40.0)
	session.get_tree().physics_frame.disconnect(watch)
	notes.append("de moto: %.0f m em %.0f s, até %.0f km/h, deitando até %.0f°" % [trip.m, trip.s, trip.top * 3.6, rad_to_deg(lean[0])])
	if bike.fallen or not await hands.step_out():
		hands.fail("a moto caiu no caminho, em %s" % bike.global_position if bike.fallen else "Ventura não desceu da moto")
		return
	if session.player.rig.has_helmet() or not await hands.until(func() -> bool: return bike.stand > 0.9, 3.0):
		hands.fail("a moto não ficou no descanso, ou Ventura não tirou o capacete")
	moment.emit("plantao_moto_parada")


## No quadro de chaves da base, com os botões do menu: desce até a linha do veículo, confirma, e confirma de novo no botão
## das chaves. Devolve o veículo, já na vaga de saída.
func _take_keys(id: String) -> Vehicle:
	var base: Dictionary = Garage.bases()[0]
	var board: Transform3D = session.world.layout.anchors[base.quadro]
	await hands.stand(board * Vector3(0, 0, -1.2), board.origin)
	if not await hands.use("Abrir"):
		return null
	var screen := session.ui.garage
	if not await hands.until(screen.is_visible_in_tree, 2.0):
		hands.fail("o quadro de chaves não abriu a tela")
		return null
	moment.emit("plantao_chaves")
	for i in Garage.fleet().size():
		if screen.shown != id:
			await hands.press("ui_down")
	await hands.press("ui_accept")
	await hands.press("ui_accept")
	var car := session.garage.vehicle(Garage.item(id))
	if not await hands.until(func() -> bool: return car.visible and not session.ui.has_menu(), 2.0):
		hands.fail("as chaves de '%s' não saíram do quadro (na tela, '%s': %s)" % [id, screen.shown, session.garage.why_not(Garage.item(id), base)])
		return null
	return car
