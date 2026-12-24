class_name CallBook
extends RefCounted
## Textos e regras dos chamados da Central (data/police/chamados.json): sorteio sem repetir o
## anterior e troca dos marcadores ({vitima.nome}, {na_rua}...). As cenas ficam em CallScene.

const DATA_PATH := "res://data/police/chamados.json"

static var _data: Dictionary = {}
static var _last: Dictionary = {}      # assunto → último item sorteado
## Testes e capturas: assunto → item (texto ou id) que deve sair no sorteio ("variantes": "leite").
static var forced: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA_PATH)
		if d is Dictionary:
			_data = d
	return _data


static func types() -> Dictionary:
	return data().get("tipos", {})


static func type(kind: String) -> Dictionary:
	return types().get(kind, {})


static func title(kind: String) -> String:
	return String(type(kind).get("titulo", kind))


## O tipo faz sentido nesta hora? (som alto não é chamado de manhã cedo)
static func open_at(kind: String, h: float) -> bool:
	return _within(type(kind), h)


## "horas": [das, até] do tipo ou da variante; sem isso, a qualquer hora.
static func _within(d: Dictionary, h: float) -> bool:
	var r: Array = d.get("horas", [0.0, 24.0])
	var a := float(r[0])
	var b := float(r[1])
	return (h >= a and h < b) if a < b else (h >= a or h < b)


## Sorteia um item da lista, sem repetir o último do mesmo assunto.
static func pick(list: Array, topic: String) -> Variant:
	if list.is_empty():
		return null
	if forced.has(topic):
		for it: Variant in list:
			if it is Dictionary and it.get("id") == forced[topic] or it is String and it == forced[topic]:
				return it
	var i := randi() % list.size()
	if list.size() > 1 and i == int(_last.get(topic, -1)):
		i = (i + 1 + randi() % (list.size() - 1)) % list.size()
	_last[topic] = i
	return list[i]


## As variantes de uma cena que cabem na hora `h`, a sorteada na frente: quem escolhe o lugar tenta uma de cada vez.
static func deal(list: Array, topic: String, h: float) -> Array:
	var open := list.filter(func(v: Dictionary) -> bool: return _within(v, h))
	var first: Variant = pick(open, topic)
	open.erase(first)
	open.shuffle()
	return [first] + open if first != null else []


## As falas `key` do tipo: as do bairro, se ele tiver as dele ("no_bairro"), ou as de todo lugar.
static func lines(d: Dictionary, key: String, district: String) -> Array:
	return ((d.get("no_bairro", {}) as Dictionary).get(district, {}) as Dictionary).get(key, d[key])


## Troca os marcadores; um valor pode conter outros marcadores (o relato da vítima, por exemplo).
static func fill(text: String, words: Dictionary) -> String:
	for i in 3:
		if not text.contains("{"):
			break
		text = text.format(words, "{_}")
	return text


## Uma fala do rádio ("aceite", "encerrado"...).
static func radio(key: String, words: Dictionary = {}) -> String:
	return fill(String(pick(data().radio[key], "radio/" + key)), words)
