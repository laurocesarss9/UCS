class_name PoliceText
extends RefCounted
## Falas do trabalho policial: sorteia uma linha de uma lista, sem repetir a última, e troca os
## marcadores pelos dados da pessoa. Caminhos em abordagem.json; os que começam por uma das chaves de PARTS
## ficam nos arquivos com esses nomes.

const DATA_PATH := "res://data/police/abordagem.json"
const PARTS := {"confronto": "res://data/police/confronto.json", "direcao": "res://data/police/direcao.json",
	"transito": "res://data/police/transito.json", "parceiro": "res://data/police/parceiro.json",
	"distrital": "res://data/police/distrital.json", "postos": "res://data/police/postos.json", "fugas": "res://data/police/fugas.json"}

static var _data: Dictionary = {}
static var _last: Dictionary = {}      # caminho → última linha usada


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA_PATH)
		if d is Dictionary:
			_data = d
		for part: String in PARTS:
			var c: Variant = Util.load_json(PARTS[part])
			if c is Dictionary:
				_data[part] = c
	return _data


static func node(path: String) -> Variant:
	var n: Variant = data()
	for k in path.split("/"):
		if not (n is Dictionary) or not (n as Dictionary).has(k):
			return null
		n = n[k]
	return n


## Uma linha do caminho dado ("reacao/coopera"), com os marcadores da pessoa e os extras.
static func line(path: String, person: PersonFile = null, extra: Dictionary = {}) -> String:
	var list: Variant = node(path)
	if not (list is Array) or (list as Array).is_empty():
		push_warning("[PoliceText] sem falas em '%s'" % path)
		return ""
	var options: Array = (list as Array).duplicate()
	if options.size() > 1:
		options.erase(_last.get(path, ""))
	var pick: String = options[randi() % options.size()]
	_last[path] = pick
	var m := clock_words()
	m.merge(extra, true)
	return person.format(pick, m) if person != null else pick.format(m, "{_}")


static func clock_words() -> Dictionary:
	var h := 12.0
	if WorldRegistry.world_clock.is_valid():
		h = float(WorldRegistry.world_clock.call())
	var g := PersonFile.greeting(h)
	return {"periodo": g, "periodo_min": g.to_lower()}
