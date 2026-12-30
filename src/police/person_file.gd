class_name PersonFile
extends RefCounted
## Quem é a pessoa: nome, idade, ocupação, de onde vem e para onde vai, o que leva no bolso, o
## temperamento e, raramente, uma pendência com a Justiça (data/police/pessoas.json). Para o
## morador com agenda (Citizens), as respostas saem da agenda dele de verdade; para quem está só de
## passagem, da semente do NPC.
##
## Regra do projeto: temperamento e pendência saem SÓ da semente. Bairro, roupa e cor da pele não
## entram na conta (tests/police_test confere trocando a aparência e o bairro da mesma semente).

const DATA_PATH := "res://data/police/pessoas.json"
## "no Largo", "nos Armazéns"; o que não está aqui é "na" (Rua, Avenida, Praça).
const ARTICLES := {"Beco": "o", "Largo": "o", "Morro": "o", "Túnel": "o", "Elevado": "o", "Terminal": "o", "Barracão": "o",
	"Pátio": "o", "Hospital": "o", "Ferro-velho": "o", "Armazéns": "os"}

static var _data: Dictionary = {}

var seed := 0
var cid := -1                      # morador da agenda (Citizens), ou −1 para quem está de passagem
var gender := "m"                  # f | m (concordância das falas)
var age := 30
var first_name := ""
var last_name := ""
var job := ""
var home := ""                     # "na Rua das Amendoeiras", "no Morro do Sabiá"
var coming: Dictionary = {}        # {de, para, em}
var going: Dictionary = {}
var standing := ""                 # o que faz parado aqui ("" = está de passagem)
var belongings: Array[String] = []
var issue: Dictionary = {}         # pendência (vazio para quase todo mundo)
var calm := 0.5
var fear := 0.3
var pride := 0.3
var appearance: Dictionary = {}
var behind_counter := false        # trabalhando atrás de um balcão: dá para conversar, não revistar

## Motivo para abordar: {kind: chamado|flagrante|atitude|fuga, text}. Vazio = sem motivo.
var reason: Dictionary = {}
var name_known := false            # já mostrou o documento ou se apresentou
var stops := 0                     # vezes em que já foi parada por Ventura
var last_polite := true
var fled := false                  # correu antes desta conversa
var broke_free := false            # já se soltou uma vez na hora da algema


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA_PATH)
		if d is Dictionary:
			_data = d
	return _data


## Número de 0 a 1 que só depende da semente e do assunto.
static func roll(p_seed: int, topic: String) -> float:
	return float(hash([p_seed, topic]) % 1000003) / 1000003.0


static func pick(list: Array, p_seed: int, topic: String) -> Variant:
	return list[mini(int(roll(p_seed, topic) * list.size()), list.size() - 1)]


# ------------------------------------------------------------------ criação

## Ficha de quem não tem agenda. `district` só escolhe as palavras (de onde vem, onde mora).
static func passerby(p_seed: int, a: Dictionary, district: String, layout: CityLayout = null) -> PersonFile:
	var f := PersonFile.new()
	f._identity(p_seed, a)
	var d := data()
	var trips: Array = d.passagens
	var i := mini(int(roll(p_seed, "de") * trips.size()), trips.size() - 1)
	var j := (i + 1 + int(roll(p_seed, "para") * (trips.size() - 1))) % trips.size()
	f.coming = trips[i]
	f.going = trips[j]
	var o: Dictionary = pick(d.ocupacoes, p_seed, "ocupacao")
	f.job = String(o[f.gender])
	if a.has("trade"):                        # está com a roupa do serviço: indo ou voltando
		f.job = Trades.title(String(a.trade), f.gender)
		var on_the_way := roll(p_seed, "turno") < 0.5
		f.coming = d.lugares.casa if on_the_way else d.lugares.trabalho
		f.going = d.lugares.trabalho if on_the_way else d.lugares.casa
	if district == "sabia" and roll(p_seed, "casa") < 0.8:
		f.home = "aqui no Morro do Sabiá"
	else:
		f.home = "na %s" % f._some_street(layout)
	return f


## Ficha de um morador da agenda, na hora `h`.
static func resident(cit: Citizens, id: int, a: Dictionary, h: float) -> PersonFile:
	var p: Dictionary = cit.people[id]
	var f := PersonFile.new()
	f.cid = id
	f._identity(int(p.seed), a)
	var d := data()
	var profile := String(p.profile)
	if profile == "estudante" and f.age > 45:
		f.age = 45 + f.age % 5
	elif profile == "aposentado" and f.age < 60:
		f.age = 60 + int(roll(f.seed, "idade2") * 18.0)
		f._name()
	var jobs: Dictionary = d.ocupacoes_perfil
	if profile == "comerciario" and int(p.job) >= 0 and int(cit.places[int(p.job)].shop) >= 0:
		var shop: Dictionary = cit.layout.shops[int(cit.places[int(p.job)].shop)]
		var title := ShopLayout.title_case(String(shop.name))            # "na Padaria…", "no Salão…"
		f.job = String(jobs.comerciario[f.gender]).format({"loja": ("na " if title.get_slice(" ", 0).ends_with("a") else "no ") + title})
	elif p.has("trade"):
		f.job = Trades.title(String(p.trade), f.gender)
	elif jobs.has(profile) and profile != "comerciario":
		f.job = String(jobs[profile][f.gender])
	else:
		f.job = String((pick(d.ocupacoes, f.seed, "ocupacao") as Dictionary)[f.gender])
	var home_place: Dictionary = cit.places[int(p.home)]
	f.home = "aqui no Morro do Sabiá" if String(home_place.district) == "sabia" \
		else in_street(street_near(cit.layout, home_place.pos))
	# de onde vem e para onde vai: o trecho da agenda em vigor (e o próximo, para quem está parado)
	var seg := cit.segment_at(p, h)
	if not seg.is_empty():
		var here := place_words(cit, int(seg[3]))
		if int(seg[2]) == Citizens.INDO:
			f.coming = place_words(cit, int(seg[4]))
			f.going = here
		else:
			f.coming = f._neighbour_words(cit, p, seg, -1)
			f.going = f._neighbour_words(cit, p, seg, 1)
			f.standing = f._standing_text(cit.places[int(seg[3])], String(p.get("trade", "")))
			f.behind_counter = String(cit.places[int(seg[3])].kind) == "balcao"
	if f.coming.is_empty():
		f.coming = d.lugares.casa
	if f.going.is_empty():
		f.going = d.lugares.casa
	return f


func _identity(p_seed: int, a: Dictionary) -> void:
	seed = p_seed
	appearance = a
	gender = Appearance.gender_of(a, p_seed)
	var grey := String(a.get("hair_color", "")) in ["#BEB8B0", "#9C978F"] and String(a.get("hair", "")) != "wrap"
	var r := roll(seed, "idade")
	if grey:
		age = 57 + int(r * 22.0)
	elif r < 0.45:
		age = 19 + int(r / 0.45 * 11.0)
	else:
		age = 30 + int((r - 0.45) / 0.55 * 26.0)
	_name()
	calm = roll(seed, "calma")
	fear = roll(seed, "medo")
	pride = roll(seed, "orgulho")
	var d := data()
	var pool: Array = (d.pertences as Array).duplicate()
	var n := 1 + int(roll(seed, "quantos") * 3.0)
	for k in n:
		var i := mini(int(roll(seed, "bolso%d" % k) * pool.size()), pool.size() - 1)
		belongings.append(String(pool[i]))
		pool.remove_at(i)
	if roll(seed, "pendencia") < float(d.chance_pendencia):
		var total := 0.0
		for q: Dictionary in d.pendencias:
			total += float(q.peso)
		var x := roll(seed, "qual") * total
		for q: Dictionary in d.pendencias:
			x -= float(q.peso)
			if x <= 0.0:
				issue = q
				break


func _name() -> void:
	var names: Dictionary = data().nomes[gender]
	var g := "jovem" if age < 30 else (("adulta" if gender == "f" else "adulto") if age < 57 else ("idosa" if gender == "f" else "idoso"))
	first_name = String(pick(names[g], seed, "nome"))
	last_name = String(pick(data().sobrenomes, seed, "sobrenome"))


func _some_street(layout: CityLayout) -> String:
	if layout == null:
		return "Rua das Amendoeiras"
	var names: Array[String] = []
	for rd: Dictionary in layout.roads:
		if rd.kind == "segment" and String(rd.name) != "" and not names.has(String(rd.name)):
			names.append(String(rd.name))
	return String(pick(names, seed, "rua")) if not names.is_empty() else "Rua das Amendoeiras"


## "na Rua do Café", "no Elevado Mestre Quirino". `prep`: "n" (em) ou "d" (de).
static func in_street(street: String, prep: String = "n") -> String:
	return prep + String(ARTICLES.get(street.get_slice(" ", 0), "a")) + " " + street


## Nome da rua mais próxima de um ponto, da via por trajeto em que ele está ou da quadra com planta própria (a feira, o cais).
static func street_near(layout: CityLayout, p: Vector3) -> String:
	var way := layout.way_at(p)
	if way != null:
		return way.name_at(way.locate(p.x, p.z).x)
	var yard := layout.yard_at(p)
	if yard != null and yard.name != "":
		return yard.name
	var best := "Rua das Amendoeiras"
	var best_d := INF
	var q := Vector2(p.x, p.z)
	for rd: Dictionary in layout.roads:
		if rd.kind != "segment" or String(rd.name) == "":
			continue
		var r: Rect2 = rd.rect
		var d := q.distance_squared_to(q.clamp(r.position, r.end))
		if d < best_d:
			best_d = d
			best = String(rd.name)
	return best


## Como a pessoa fala de um lugar da agenda: {de, para, em}.
static func place_words(cit: Citizens, id: int) -> Dictionary:
	if id < 0:
		return {}
	var words: Dictionary = data().lugares
	var place: Dictionary = cit.places[id]
	match String(place.kind):
		"casa":
			return words.casa
		"porta":
			# a porta "fora" fica presa a um ponto de ônibus (embarcou); as outras são trabalho
			return words.trabalho if place.work else words.fora
		"balcao", "posto":
			return words.trabalho
		"cliente":
			return words[String(cit.layout.shops[int(place.shop)].kind)]
		"ponto":
			return words.ponto
	match String(place.district):
		"praia":
			return words.praia
		"sabia":
			return words.morro
		"arcos":
			return words.arcos
	return words.praca


func _neighbour_words(cit: Citizens, p: Dictionary, seg: Array, step: int) -> Dictionary:
	var plan: Array = p.plan
	var i := plan.find(seg)
	for k in range(1, plan.size()):
		var s: Array = plan[posmod(i + step * k, plan.size())]
		if int(s[2]) == Citizens.EM and int(s[3]) != int(seg[3]):
			return place_words(cit, int(s[3]))
	return {}


func _standing_text(place: Dictionary, trade: String = "") -> String:
	if trade != "" and String(place.kind) == "posto":
		return format(String(pick(Trades.of(trade).parado, seed, "parado")))
	var by: Dictionary = data().parados
	var key := String(place.kind)
	if not by.has(key):
		key = "sit" if String(place.pose).begins_with("sit") else ("phone" if String(place.pose) == "phone" else "geral")
	return format(String(pick(by[key], seed, "parado")))


# ------------------------------------------------------------------ texto

func full_name() -> String:
	return "%s %s" % [first_name, last_name]


## Como a HUD chama a pessoa: pelo nome depois do documento; antes, "mulher", "rapaz"...
func label() -> String:
	if name_known:
		return first_name
	if gender == "f":
		return "Moça" if age < 35 else ("Mulher" if age < 58 else "Senhora")
	return "Rapaz" if age < 35 else ("Homem" if age < 58 else "Senhor")


## Troca os marcadores das falas ({o}, {senhor}, {nome}, {vindo}...) pelos dados da pessoa.
func format(text: String, extra: Dictionary = {}) -> String:
	if not text.contains("{"):
		return text
	var things := join_list(belongings)
	var m := words()
	m.merge({
		"vindo": String(coming.get("de", "de casa")), "indo": String(going.get("para", "pra casa")),
		"vindo_onde": String(coming.get("em", "em casa")),
		"Vindo_frase": "Vim %s." % String(coming.get("de", "de casa")),
		"parado": standing if standing != "" else "tomando um ar",
		"pertences": things, "Pertences": things.left(1).to_upper() + things.substr(1),
		"pendencia": String(issue.get("texto", "")),
	})
	m.merge(extra, true)
	return text.format(m, "{_}")


## Palavras que mudam com a pessoa. Com `prefix` ("vitima."), servem a cenas com várias pessoas:
## {vitima.nome}, {vitima.ele}...
func words(prefix: String = "") -> Dictionary:
	var who := label().to_lower()
	var m := gender_words(gender)
	m.merge({"pessoa": who, "nome_curto": ("a " if gender == "f" else "o ") + who, "nome": first_name, "sobrenome": last_name,
		"nome_completo": full_name(), "idade": str(age), "ocupacao": job, "casa": home})
	if prefix == "":
		return m
	var out := {}
	for k: String in m:
		out[prefix + k] = m[k]
	return out


## Os marcadores que só dependem de ser homem ou mulher.
static func gender_words(who: String) -> Dictionary:
	var f := who == "f"
	return {
		"o": "a" if f else "o", "O": "A" if f else "O", "do": "da" if f else "do", "ao": "a" if f else "ão", "um": "uma" if f else "um",
		"ele": "ela" if f else "ele", "Ele": "Ela" if f else "Ele", "dele": "dela" if f else "dele",
		"senhor": "senhora" if f else "senhor", "Senhor": "Senhora" if f else "Senhor",
		"os": "a senhora" if f else "o senhor", "Os": "A senhora" if f else "O senhor",
		"aos": "à senhora" if f else "ao senhor", "dos": "da senhora" if f else "do senhor",
	}


static func join_list(items: Array) -> String:
	if items.is_empty():
		return "nada"
	if items.size() == 1:
		return String(items[0])
	var head: Array = items.slice(0, items.size() - 1)
	return "%s e %s" % [", ".join(PackedStringArray(head)), String(items[items.size() - 1])]


static func greeting(h: float) -> String:
	return "Bom dia" if h >= 5.0 and h < 12.0 else ("Boa tarde" if h >= 12.0 and h < 18.5 else "Boa noite")
