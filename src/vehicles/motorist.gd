class_name Motorist
extends RefCounted
## Quem está ao volante de cada carro da rua. Sai tudo do próprio carro (modelo, cor e placa): o mesmo carro tem sempre
## a mesma pessoa, com os mesmos costumes.
##
## A aparência depende só da placa e vai também para uma textura (people), com que o sombreador veste o boneco da
## malha (seat_person, em shaders/vehicle.gdshaderinc). Quando um personagem de verdade toma o lugar dele, é a mesma
## pessoa. Nas viaturas e ambulâncias, quem dirige está de farda.
##
## Os costumes fora da regra são sorteados pela identidade do carro; aparência e bairro não entram na conta
## (tests/stop_test confere).

enum Habit {
	NONE,
	NO_LIGHTS,                          # esquece o farol à noite
	DEAD_LAMP,                          # anda com a lanterna esquerda queimada
	SPEEDING,                           # corre acima do limite
	RED_LIGHT,                          # avança o sinal quando não vem ninguém
	PHONE,                              # dirige com o celular na mão: a faixa fica estreita para ele
}

## De cada mil carros, quantos têm cada costume.
const PER_THOUSAND := {Habit.NO_LIGHTS: 30, Habit.DEAD_LAMP: 35, Habit.SPEEDING: 40, Habit.RED_LIGHT: 30, Habit.PHONE: 30}

## Quem trabalha em cada carro de serviço (gênero), na ordem das listas "apoio/..." de data/police/abordagem.json.
const CREWS := {"viatura": ["f", "m", "f", "m"], "ambulancia": ["f", "m"]}

static var _looks: Array[Dictionary] = []
static var _people: ImageTexture


static func identity(kind: String, paint: int, plate: int) -> int:
	return hash([kind, paint, plate])


static func habit_of(kind: String, paint: int, plate: int) -> Habit:
	var x := absi(hash([identity(kind, paint, plate), "costume"])) % 1000
	for h: int in PER_THOUSAND:
		x -= int(PER_THOUSAND[h])
		if x < 0:                       # de moto, as duas mãos estão no guidão
			return h as Habit if h != Habit.PHONE or not VehicleCatalog.is_moto(kind) else Habit.NONE
	return Habit.NONE


## Aparência (Appearance) de quem dirige um carro particular com a placa `plate`.
static func look(plate: int) -> Dictionary:
	if _looks.is_empty():
		for i in VehicleCatalog.PLATES:
			_looks.append(_dress(i))
	return _looks[plate % _looks.size()].duplicate(true)


## Vestido para dirigir: nada na cabeça, e roupa que o boneco da malha também sabe mostrar.
static func _dress(plate: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["motorista", plate])
	var a := Appearance.random(rng)
	a.outfit = "social" if rng.randf() < 0.25 else "casual"
	a.extras = (a.extras as Array).filter(func(e: String) -> bool: return e in ["glasses", "shirt_print"])
	if a.hair == "wrap":
		a.hair = "bun"
	return a


# ------------------------------------------------------------------ serviço

## A farda e o rosto de quem trabalha no carro. `index`: lugar na lista de CREWS (a placa, em módulo, diz quem dirige).
static func crew_look(kind: String, index: int) -> Dictionary:
	var gender := String(CREWS[kind][index])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kind, index])
	var a := {
		"skin": Appearance.SKIN_TONES[rng.randi() % Appearance.SKIN_TONES.size()], "hair": "bun" if gender == "f" else "buzz",
		"hair_color": Appearance.HAIR_COLORS[rng.randi() % 4], "outfit": "tactical", "top": "#4B525B", "bottom": "#454B53",
		"shoes": "#141414", "height": 0.96 if gender == "f" else 1.0, "extras": ["vest", "belt", "radio", "cap"],
	}
	if kind == "ambulancia":
		a.merge({"outfit": "hoodie", "top": "#C8401E", "bottom": "#23395B", "extras": ["belt", "radio"]}, true)
	return a


# ------------------------------------------------------------------ o boneco da malha

## Capacetes da rua, dos mais comuns aos mais raros (de cada dez, quantos).
const HELMETS := [["#17181A", 4], ["#E9E9E6", 2], ["#8C1F1E", 1], ["#22407A", 1], ["#70747A", 1], ["#C9A227", 1]]


## Cor do capacete de quem anda de moto com a placa `plate`.
static func helmet(plate: int) -> String:
	var x := absi(hash(["capacete", plate])) % 10
	for h: Array in HELMETS:
		x -= int(h[1])
		if x < 0:
			return h[0]
	return HELMETS[0][0]


## Monta em segundo plano as malhas de quem pilota a moto de placa `plate`, com e sem capacete. Quando o boneco dela virar
## uma pessoa, o quadro não trava.
static func warm(plate: int) -> void:
	var a := look(plate)
	HumanoidMesh.request(a)
	HumanoidMesh.request(Appearance.helmeted(a, helmet(plate)))


## Uma coluna por placa e, depois delas, uma por pessoa de farda; de cima para baixo, pele, cabelo, camisa, calça,
## capacete e viseira (CarPeople.Piece).
static func people() -> ImageTexture:
	if _people != null:
		return _people
	var list: Array[Dictionary] = []
	for i in VehicleCatalog.PLATES:
		list.append(look(i))
	for kind: String in CREWS:
		for i in (CREWS[kind] as Array).size():
			list.append(crew_look(kind, i))
	var img := Image.create_empty(list.size(), 6, false, Image.FORMAT_RGB8)
	for i in list.size():
		var a := list[i]
		var rows := [a.skin, a.skin if a.hair == "bald" else a.hair_color, a.top, a.bottom, helmet(i) if i < VehicleCatalog.PLATES else "#F2F2F0", "#0B0C0E"]
		for k in rows.size():
			img.set_pixel(i, k, Color(String(rows[k])))
	_people = ImageTexture.create_from_image(img)
	return _people


## Colunas de quem trabalha no modelo `kind`: (primeira, quantas). Carro particular: (-1, 1).
static func crew_columns(kind: String) -> Vector2i:
	var first := VehicleCatalog.PLATES
	for k: String in CREWS:
		var n := (CREWS[k] as Array).size()
		if k == kind:
			return Vector2i(first, n)
		first += n
	return Vector2i(-1, 1)


static func clear_cache() -> void:
	_people = null
