class_name FleetCar
extends RefCounted
## Um carro da frota, estacionado ou no trânsito: só os dados para desenhar e colidir (ver Fleet). Quando
## alguém bate nele, vira um Vehicle completo (`awake`) até sossegar de novo.

var kind := "sedan"
var paint := 0                          # cor em VehicleCatalog.PAINTS
var plate := 0
var at := Transform3D.IDENTITY          # lugar no passo de física atual
var before := Transform3D.IDENTITY      # e no anterior: o desenho fica entre os dois
var half := Vector3(0.9, 0.7, 2.2)
var spin := 0.0                         # giro das rodas (rad)
var steer := 0.0
var open := 0.0                         # portas do ônibus: 0 fechadas, 1 abertas (só parado)
var bank := 0.0                         # moto: quanto está deitada (rad, positivo para a esquerda); só o desenho deita
var foot := 0.0                         # e o pé esquerdo de quem a pilota: 0 na pedaleira, 1 no chão
var tread := 0.0                        # meia largura do pneu dela, em volta do qual ela rola (0: não é moto)
var bulk := 1.0                         # quanto mais longe que um carro comum ele precisa de detalhe
var lights := 0                         # Vehicle.Light e FleetCar.DRIVER
var moving := false                     # do trânsito (redesenhado a cada quadro)
var solid := false                      # do trânsito, parado há um tempo (ver Fleet.set_solid)
var body := RID()
var row := PackedFloat32Array()         # linha pronta da MultiMesh (estacionado)
var cell := Vector2i.ZERO
var awake: Vehicle = null
var pinned := false                     # em serviço: fica acordado, e não conta no limite da frota
var owner: Object = null                # quem o leva (TrafficCar): a frota não o guarda sem avisar
var parks := false                      # tem vaga no mapa...
var home := Transform3D.IDENTITY        # ... aqui, para onde volta se alguém o tirar dela

const DRIVER := 128                     # há alguém ao volante (figura dentro da malha)
const DEAD_LAMP := 256                  # a lanterna esquerda queimou
const ROW := 20                         # números por instância: transformação (12), cor (4) e dados (4)
const SMALL := 0.75                     # o `bulk` de uma moto: de longe, ocupa bem menos da tela que um carro


## Os números de uma instância (ver vehicle_fleet.gdshader). A cor vai sempre branca: sem ela, o renderizador
## de compatibilidade multiplica a cor da malha pelo que houver na memória.
func write(to: PackedFloat32Array, xf: Transform3D) -> void:
	if tread > 0.0:
		xf = xf * Motorcycle.leaned(bank, tread)
	var b := xf.basis
	var o := xf.origin
	to.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, 1.0, 1.0, 1.0, 1.0,
		paint + VehicleCatalog.PAINT_SLOTS * plate, spin + 8.0 * roundf(foot * 7.0), 10.0 + open if open > 0.0 else steer, lights])


## Medidas do modelo, para colidir e para escolher o nível de detalhe.
func measure() -> void:
	half = VehicleCatalog.half_size(kind)
	bulk = clampf(half.z / 2.4, 1.0, 1.7)
	if VehicleCatalog.is_moto(kind):
		bulk = SMALL
		tread = float(VehicleCatalog.model(kind).form.wheel[1]) * 0.5


func velocity(delta: float) -> Vector3:
	return (at.origin - before.origin) / maxf(delta, 0.0001) if moving else Vector3.ZERO


func color() -> Color:
	return Color(VehicleCatalog.PAINTS[paint])
