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
var lights := 0                         # Vehicle.Light e FleetCar.DRIVER
var moving := false                     # do trânsito (redesenhado a cada quadro)
var solid := false                      # do trânsito, parado há um tempo (ver Fleet.set_solid)
var body := RID()
var row := PackedFloat32Array()         # linha pronta da MultiMesh (estacionado)
var cell := Vector2i.ZERO
var awake: Vehicle = null
var owner: Object = null                # quem o leva (TrafficCar): a frota não o guarda sem avisar

const DRIVER := 128                     # há alguém ao volante (figura dentro da malha)


## Os 16 números de uma instância (ver vehicle_fleet.gdshader).
func write(to: PackedFloat32Array, xf: Transform3D) -> void:
	var b := xf.basis
	var o := xf.origin
	to.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, paint + 64.0 * plate, spin, steer, lights])


func velocity(delta: float) -> Vector3:
	return (at.origin - before.origin) / maxf(delta, 0.0001) if moving else Vector3.ZERO


func color() -> Color:
	return Color(VehicleCatalog.PAINTS[paint])
