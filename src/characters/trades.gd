class_name Trades
extends RefCounted
## Ofícios de quem trabalha na rua (data/narrative/oficios.json): a roupa de serviço, o que a pessoa diz que faz e o que
## comenta. A roupa vai por cima da aparência que a pessoa já tem: corpo, rosto e cabelo continuam os dela, e nada disso
## entra no sorteio do temperamento ou de pendências (PersonFile).

const DATA_PATH := "res://data/narrative/oficios.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA_PATH)
		if d is Dictionary:
			_data = d
	return _data


static func of(id: String) -> Dictionary:
	return (data().oficios as Dictionary).get(id, {})


## A aparência `a` vestida para o ofício. O sorteio sai só da semente: a mesma pessoa vai trabalhar sempre igual. Fora do
## posto (`on_duty` falso), quase ninguém anda de capacete.
static func dress(a: Dictionary, id: String, p_seed: int, on_duty: bool = true) -> Dictionary:
	var t := of(id)
	if t.is_empty():
		return a
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([p_seed, "oficio", id])
	var out := a.duplicate(true)
	out.trade = id
	out.outfit = _any(t.traje, rng)
	out.top = _any(t.cima, rng)
	out.bottom = _any(t.baixo, rng)
	out.shoes = _any(t.calcado, rng)
	var extras: Array = (a.get("extras", []) as Array).filter(func(x: String) -> bool: return x in ["glasses", "earrings"])
	if _wears(t, "colete", rng):
		extras.append("hi_vis")
		out.vest_color = _any(t.colete.cores, rng)
	if _wears(t, "avental", rng):
		extras.append("apron")
		out.apron_color = _any(t.avental.cores, rng)
	if String(a.get("hair", "")) != "wrap":            # quem usa lenço continua de lenço
		if _wears(t, "capacete", rng) and (on_duty or rng.randf() < 0.25):
			extras.append("helmet")
			out.helmet_color = _any(t.capacete.cores, rng)
		elif _wears(t, "bone", rng):
			extras.append("cap")
	out.extras = extras
	return out


static func _wears(t: Dictionary, what: String, rng: RandomNumberGenerator) -> bool:
	return t.has(what) and rng.randf() < float(t[what].chance)


static func _any(list: Array, rng: RandomNumberGenerator) -> String:
	return String(list[rng.randi() % list.size()])


## O que a pessoa diz que faz: "estivadora", "conferente de carga".
static func title(id: String, gender: String) -> String:
	return String(of(id).titulo[gender])


## O que comenta quem está de serviço.
static func lines(id: String) -> Array[String]:
	var out: Array[String] = []
	for line: Variant in of(id).get("falas", []):
		out.append(String(line))
	return out


## Gente de serviço entre quem passa pelo bairro: {parte, horas, oficios}, ou vazio.
static func passing(district: String) -> Dictionary:
	return (data().de_passagem as Dictionary).get(district, {})


## Tem gente de serviço nas ruas do bairro a esta hora?
static func about(district: String, h: float) -> bool:
	var p := passing(district)
	return not p.is_empty() and h >= float(p.horas[0]) and h < float(p.horas[1])
