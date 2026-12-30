class_name PoliceText
extends RefCounted
## Falas do trabalho policial: sorteia uma linha de uma lista, sem repetir a última, e troca os
## marcadores pelos dados da pessoa. Caminhos em abordagem.json; os que começam por uma das chaves de PARTS
## ficam nos arquivos com esses nomes.
##
## Uma linha pode ter uma versão para quem está de carro e outra para quem está de moto, ou servir só a um dos dois:
## {"carro": "...", "moto": "..."}. Vale a do marcador "veiculo" (CarFile.words); sem ele, a do carro. E uma para quando
## Ventura está de serviço e outra para a folga: {"farda": ..., "folga": ...}, cada uma um texto ou o par de cima.

const DATA_PATH := "res://data/police/abordagem.json"
const PARTS := {"confronto": "res://data/police/confronto.json", "direcao": "res://data/police/direcao.json",
	"transito": "res://data/police/transito.json", "parceiro": "res://data/police/parceiro.json",
	"distrital": "res://data/police/distrital.json", "postos": "res://data/police/postos.json", "fugas": "res://data/police/fugas.json",
	"soldo": "res://data/economy/soldo.json", "comercio": "res://data/economy/comercio.json",
	"propina": "res://data/economy/propina.json", "roupa": "res://data/economy/roupa.json"}

const CAR := "carro"
const MOTO := "moto"
const DUTY := "farda"
const LEAVE := "folga"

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
	var options := fitting(list, String(extra.get("veiculo", CAR)))
	if options.is_empty():
		push_warning("[PoliceText] sem falas para %s em '%s'" % [extra.get("veiculo", CAR), path])
		return ""
	if options.size() > 1:
		options.erase(_last.get(path, ""))
	var pick: String = options[randi() % options.size()]
	_last[path] = pick
	var m := clock_words()
	m.merge(extra, true)
	return person.format(pick, m) if person != null else pick.format(m, "{_}")


## As linhas que servem a quem está de `what` (CAR ou MOTO).
static func fitting(list: Array, what: String) -> Array[String]:
	var out: Array[String] = []
	for l: Variant in list:
		var t := version(l, what)
		if t != "":
			out.append(t)
	return out


## Um texto do arquivo, na versão de quem está de `what`, com Ventura de serviço ou de folga, como estiver ("": não tem).
static func version(text: Variant, what: String) -> String:
	if text is Dictionary and ((text as Dictionary).has(DUTY) or (text as Dictionary).has(LEAVE)):
		text = (text as Dictionary).get(LEAVE if GameState.off_duty else DUTY, "")
	return String((text as Dictionary).get(what, "")) if text is Dictionary else String(text)


static func clock_words() -> Dictionary:
	var h := 12.0
	if WorldRegistry.world_clock.is_valid():
		h = float(WorldRegistry.world_clock.call())
	var g := PersonFile.greeting(h)
	return {"periodo": g, "periodo_min": g.to_lower()}
