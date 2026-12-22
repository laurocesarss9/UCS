class_name Arsenal
extends RefCounted
## Os equipamentos do jogo (data/police/equipamentos.json): fictícios, com números de jogabilidade.

const PATH := "res://data/police/equipamentos.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(PATH)
		if d is Dictionary:
			_data = d
	return _data


static func item(id: String) -> Dictionary:
	return (data().get("equipamentos", {}) as Dictionary).get(id, {})


static func has(id: String) -> bool:
	return (data().get("equipamentos", {}) as Dictionary).has(id)


static func kit() -> Dictionary:
	return data().get("kit", {"nome": "Kit", "quantidade": 0, "cura": 0, "tempo": 1.0})
