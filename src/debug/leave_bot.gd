class_name LeaveBot
extends RefCounted
## Joga um dia de folga com os comandos do jogador: no vestiário de uma base, troca a farda pela roupa de Ventura; sai pelo
## portão no carro dele, que já está mancando, atravessa a cidade no meio do trânsito, entra na oficina do Pilha e paga o
## conserto e a lavagem. Serve ao robô que confere o jogo exportado.

signal moment(id: String)        # hora boa para uma foto

const CLOTHES := "camiseta_jeans"
const MECHANIC := "npc_pilha"
const HARM := 45.0                      # o estrago com que o carro sai da base (de 100)
const UNHURRIED := 600.0                # sem sirene, ele espera nos sinais (s)...
const PATIENCE := SignalPlan.CYCLE * 2.0          # ... e na fila, até onde o trânsito pode fazer alguém esperar (ver traffic_test)
const HOUR := 10.0                      # sai a esta hora, com a oficina aberta
## Da vaga particular à rua, pelo portão de cada base, até pegar a mão dela.
const GATES := {
	"carcara": [Vector3(-222, 0, -188), Vector3(-236, 0, -183), Vector3(-244, 0, -175), Vector3(-245, 0, -164), Vector3(-246.5, 0, -159),
		Vector3(-251, 0, -156), Vector3(-257, 0, -155.8)],
	"porto": [Vector3(867, 0, -341), Vector3(863.5, 0, -346), Vector3(863.6, 0, -353), Vector3(865, 0, -357.5), Vector3(869, 0, -360), Vector3(876, 0, -360)],
}
const SHOP := Vector3(880.0, 0.0, -529.5)          # o pátio da oficina, entre a calçada e o vão do meio...
const STREET := Vector3(5.0, 0.0, -10.5)           # ... a rua, de mão única, logo depois da esquina da avenida, vista dele...
const WAY_IN: Array[Vector3] = [Vector3(2.8, 0, -9.8), Vector3(0.6, 0, -7.6), Vector3(-0.2, 0, -4.0), Vector3(-0.2, 0, 3.6)]    # ... e a entrada

var session: GameSession
var hands: BotHands
var notes: PackedStringArray = []


func _init(s: GameSession) -> void:
	session = s
	hands = BotHands.new(s)


## Da rua até dentro da oficina.
static func way_in() -> PackedVector3Array:
	return PackedVector3Array(WAY_IN.map(func(p: Vector3) -> Vector3: return SHOP + p))


func play(base: Dictionary) -> void:
	var car := session.own_car.car
	session.police.calls.enabled = false         # um chamado por vez já tem teste próprio
	session.world.time_of_day.set_hour(HOUR)
	hands.wheel.patience = PATIENCE
	if not await _change(base):
		return
	var served := GameState.duty_time
	car.harm(HARM)
	if not await hands.take_wheel(car):
		return
	await hands.drive_along(PackedVector3Array(GATES[base.id]), 40.0)
	moment.emit("folga_volante")
	var trip := await hands.drive_to(SHOP + STREET, UNHURRIED, 40.0)
	notes.append("de folga: %.0f m em %.0f s, até %.0f km/h, com até %d carros na rua, lataria %.0f%%, sujeira %.0f%%" % [trip.m, trip.s, trip.top * 3.6, trip.met, car.condition, GameState.own_car.dirt * 100.0])
	if hands.failures.is_empty():
		await hands.drive_along(way_in(), 40.0)
	if not hands.failures.is_empty() or not await hands.step_out():
		return
	moment.emit("folga_oficina")
	await _pay("conserto", func() -> bool: return car.condition >= 100.0)
	await _pay(OwnCar.WASH, func() -> bool: return car.dirt == 0.0)
	moment.emit("folga_pronto")
	if GameState.duty_time != served:
		hands.fail("a folga contou %.0f s para o soldo" % (GameState.duty_time - served))


## No vestiário, com os botões do menu: a roupa de Ventura no lugar da farda.
func _change(base: Dictionary) -> bool:
	var door: Transform3D = session.world.layout.anchors[base.vestiario]
	var at := door * Vector3(0, 0, -1.2)
	session.player.teleport(at, CityLayout.yaw_from_dir(door.origin - at))
	await hands.seconds(0.5)
	if not await hands.use("Trocar de roupa") or not await hands.pick(session.ui.look, "%s/%s" % [Wardrobe.CLOTHES, CLOTHES]):
		return false
	moment.emit("folga_vestiario")
	if not await hands.until(func() -> bool: return GameState.off_duty and session.player.control_enabled, 5.0):
		return hands.fail("trocou de roupa, e não está de folga")
	await hands.seconds(0.6)                     # a tela clareia
	return true


## Pede um serviço ao mecânico e espera ficar pronto: sai da carteira o que ele disse, e o relógio da cidade anda.
func _pay(act: String, done: Callable) -> void:
	var clock := session.world.time_of_day
	var money := GameState.money
	var hour := clock.hour
	await hands.walk(session.entities.npc(MECHANIC).global_position, 1.5)
	if not await hands.use("Falar com o mecânico") or not await hands.listen():
		hands.fail("o mecânico não atendeu")
		return
	var price := 0
	for c: Dictionary in DialogueManager.current_line.choices:
		if c.act == act:
			price = int(c.offer.preco)
	if not await hands.choose(act):
		return
	await hands.listen()
	if not await hands.until(func() -> bool: return done.call() and session.player.control_enabled, 8.0):
		hands.fail("pagou '%s', e o carro não ficou pronto" % act)
	if price <= 0 or GameState.money != money - price or clock.hour < hour + 0.4:
		hands.fail("'%s' por R$ %d: a carteira foi de %d a %d, e o relógio, de %.1f a %.1f h" % [act, price, money, GameState.money, hour, clock.hour])
	notes.append("%s por R$ %d, das %.1f às %.1f h" % [act, price, hour, clock.hour])
