class_name Stranded
extends RoadTrip
## Parado no meio da rua, de pisca-alerta ligado: bateu, e espera a polícia (CallCrash). Os outros dão a volta nele.
## Liberado (`go`), volta a ser um carro comum e segue viagem.

var identity := {}                     # que carro é: {kind, paint, plate}


func _init(p_identity: Dictionary) -> void:
	identity = p_identity
	real = true
	needed = true
	deaf = true
	blocks = true


func paint() -> int:
	return int(identity.get("paint", -1))


func plate() -> int:
	return int(identity.get("plate", -1))


func think() -> float:
	blinker = 2
	car.side_to = car.side
	return 0.0


func stops_here() -> bool:
	return true


func is_docked() -> bool:
	return true


func go() -> void:
	needed = false
	if car != null and car.trip == self:
		car.traffic.end_trip(car)
