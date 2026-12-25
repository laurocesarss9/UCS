class_name MotoBays
extends RefCounted
## Motos estacionadas na frente do comércio, em grupos: a roda de trás no meio-fio, viradas em ângulo para a rua, nas
## vagas que os carros deixaram. Quem entrega e quem parou para comer. O sorteio é à parte: não muda o resto da cidade.

const SLANT := 0.9                       # quanto viram para a rua (rad; 0: ao longo do meio-fio)
const OFF := 1.1                         # do meio-fio ao meio da moto (m)
const STEP := 1.12                       # de uma à outra (m)
const ENDS := 1.15                       # do meio da última ao que vem depois dela, no mínimo
const REACH := 9.0                       # procuram vaga a até tantos metros da porta
const APART := 24.0                      # de um grupo ao outro
const CORNER := 9.0                      # longe da esquina, como os carros
const MOST := 5
## Onde sempre há moto na porta: comida, remédio e conserto. Nas outras lojas, de vez em quando.
const BUSY := ["PADARIA", "CAFÉ", "PIZZARIA", "BOTEQUIM", "BAR ", "SUCOS", "AÇAÍ", "RESTAURANTE", "CHOPERIA", "CONFEITARIA",
	"FARMÁCIA", "MERCAD", "HORTIFRUTI", "LANCHE", "LOTÉRICA", "BORRACHARIA", "DEPÓSITO"]
const CHANCE := Vector2(0.06, 0.38)      # de uma loja qualquer e de uma dessas
## Índices em VehicleCatalog.PAINTS, repetidos conforme a frequência: preta, vinho, branca, prata, azul…
const PAINTS := [3, 3, 3, 3, 4, 4, 0, 0, 1, 2, 5, 15, 15, 8]


## Os grupos de um lado da quadra `blk`. `sd` e `rd`: o lado e a rua (StreetFurniture); `cars`: índice, em layout.cars,
## do primeiro carro estacionado deste lado.
static func fill(layout: CityLayout, blk: Dictionary, s: int, sd: Dictionary, rd: Dictionary, cars: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("motos:%d:%d" % [int(blk.index), s])
	var a: Vector2 = sd.a
	var dir: Vector2 = sd.dir
	var out: Vector2 = sd.out
	var ahead := RoadNetwork.parking_dir(rd, Vector3(out.x, 0, out.y))
	var facing := ahead * cos(SLANT) + Vector3(out.x, 0, out.y) * sin(SLANT)
	var taken: Array[Vector2] = []                     # [de, até] ao longo do lado
	for i in range(cars, layout.cars.size()):
		var car := layout.cars[i]
		var t := (Vector2(car.pos.x, car.pos.z) - a).dot(dir)
		var long := VehicleCatalog.half_size(String(car.kind)).z
		taken.append(Vector2(t - long, t + long))
	for door: Vector2 in _doors(layout, blk, s, a, dir):
		var n := rng.randi_range(2, MOST)              # sorteia sempre os mesmos números, haja vaga ou não
		var shift := rng.randf_range(-3.0, 3.0)
		var luck := rng.randf()
		var tones := range(MOST).map(func(_i: int) -> Vector3: return Vector3(rng.randf(), rng.randf_range(-0.06, 0.06), rng.randf_range(-0.05, 0.05)))
		if luck > (CHANCE.y if door.y > 0.0 else CHANCE.x):
			continue
		var at := NAN
		while n >= 2 and is_nan(at):
			at = _gap(taken, door.x + shift, (n - 1) * STEP * 0.5 + ENDS, float(sd.len))
			n -= int(is_nan(at))
		if is_nan(at):
			continue
		for i in n:
			var tone: Vector3 = tones[i]
			var t := at + (i - (n - 1) * 0.5) * STEP + tone.z
			var p := a + dir * t + out * OFF
			if layout.streets.junctions.any(func(j: RoadNetwork.Junction) -> bool: return j.rect.grow(6.0).has_point(p)):
				continue
			layout.cars.append({"pos": Vector3(p.x, 0.0, p.y), "yaw": CityLayout.yaw_from_dir(facing) + tone.y, "kind": "moto",
				"color": Color(VehicleCatalog.PAINTS[PAINTS[int(tone.x * PAINTS.size())]]), "seed": tone.x})
		# o próximo grupo, só bem adiante
		taken.append(Vector2(at - APART, at + APART))


## As portas de loja deste lado: [metros desde o começo dele, 1 se junta moto na porta].
static func _doors(layout: CityLayout, blk: Dictionary, s: int, a: Vector2, dir: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var bit: int = [4, 2, 1, 8][s]
	for li: int in layout.block_lots.get(int(blk.index), []):
		var lot := layout.lots[li]
		var shop := String(lot.get("shop", ""))
		if int(lot.front) & bit and shop != "":
			out.append(Vector2(((lot.rect as Rect2).get_center() - a).dot(dir), float(BUSY.any(func(w: String) -> bool: return shop.contains(w)))))
	return out


## O meio de uma vaga de `half` metros para cada lado, o mais perto possível de `want`; NAN se não há.
static func _gap(taken: Array[Vector2], want: float, half: float, length: float) -> float:
	for k in ceili(REACH / 0.5) * 2 + 1:
		@warning_ignore("integer_division")
		var t := want + float((k + 1) / 2) * 0.5 * (1.0 if k % 2 == 1 else -1.0)
		if t - half < CORNER or t + half > length - CORNER:
			continue
		if not taken.any(func(e: Vector2) -> bool: return t + half > e.x and t - half < e.y):
			return t
	return NAN
