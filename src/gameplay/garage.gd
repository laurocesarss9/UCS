class_name Garage
extends Node
## Garagem das bases: os veículos do quadro de chaves (data/vehicles/garagem.json), qual foi escolhido e o que cada patente
## libera. A escolha mora em GameState.garagem, com a carreira, e é uma só para as duas bases.

const PATH := "res://data/vehicles/garagem.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = Util.load_json(PATH)
	return _data


## Os veículos do quadro, na ordem em que aparecem nele: {id, veiculo, nome, artigo, patente, texto}.
static func fleet() -> Array:
	return data().frota


static func item(id: String) -> Dictionary:
	for it: Dictionary in fleet():
		if it.id == id:
			return it
	return {}


## O último escolhido. Quem nunca escolheu, ou guardou uma escolha que já não existe, sai com a viatura.
static func chosen() -> Dictionary:
	var it := item(GameState.garagem)
	return it if not it.is_empty() and is_open(it) else item(data().padrao)


## A patente de Ventura já libera este veículo?
static func is_open(it: Dictionary) -> bool:
	return GameState.has_rank(it.patente)
