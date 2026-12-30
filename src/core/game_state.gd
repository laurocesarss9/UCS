extends Node
## Estado persistente da campanha: flags narrativas, reputação, inventário,
## evidências, progressão profissional, dinheiro e estatísticas.

const ITEMS_PATH := "res://data/items.json"
const FACTIONS := {
	"comunidade": "Comunidade",
	"corporacao": "Corporação",
	"imprensa": "Imprensa",
}
## A partir de quantos pontos vem cada patente, e o soldo dela por turno (R$, ver Payroll).
const RANKS := [
	{"name": "Soldado", "xp": 0, "pay": 320},
	{"name": "Cabo", "xp": 400, "pay": 360},
	{"name": "3º Sargento", "xp": 1000, "pay": 420},
	{"name": "2º Sargento", "xp": 2000, "pay": 480},
	{"name": "1º Sargento", "xp": 3500, "pay": 550},
	{"name": "Subtenente", "xp": 5500, "pay": 640},
]
const OPENING_MONEY := 320             # na carteira de quem começa, e de quem abre uma partida de antes do dinheiro (R$)
const STARTING_ITEMS: Array[String] = ["radio", "algemas", "lanterna", "caderno", "arara9", "enguia", "kit"]

var flags: Dictionary = {}
var reputation: Dictionary = {}
var inventory: Array[String] = []
var evidence: Array[String] = []
var notes: Array[String] = []          # o que foi anotado ao examinar evidências ("evidência:ponto", ver CaseFiles)
var deductions: Array[String] = []     # perguntas de caso já respondidas
var xp := 0
var chapter := 0
var play_time := 0.0
var counting_time := false
var items_db: Dictionary = {}
## Folha de serviço: contadores do trabalho policial, últimos registros e quem já foi abordado.
var service: Dictionary = {}
## Missão concluída → como tudo estava ao fim dela. Quem rejoga um capítulo parte do fim do anterior.
var milestones: Dictionary = {}
var garagem := ""                      # último veículo escolhido no quadro de chaves (Garage); vazio: a viatura
var money := 0                         # o que Ventura tem na carteira (R$); entra por earn, sai por spend
var duty_time := 0.0                   # tempo de serviço desde o último soldo (s, ver Payroll)
var fed_time := 0.0                    # por quanto tempo o que Ventura comeu ainda rende (s a pé, ver Shopping)
var spare_kits := 0                    # curativos comprados, no bolso, além dos que a base repõe (ver Gunplay)
var look: Dictionary = {}              # roupa, cabelo e barba em uso e as roupas compradas (Wardrobe)
var off_duty := false                  # de folga, à paisana (Wardrobe)
var own_car: Dictionary = {}           # o carro dele: estado (0 a 100), sujeira (0 a 1) e amassados (OwnCar)

const SERVICE_COUNTERS := {
	"abordagens": "Abordagens", "sem_motivo": "Abordagens sem motivo", "revistas": "Revistas",
	"conducoes": "Conduções", "apreensoes": "Apreensões", "chamados": "Chamados atendidos",
	"chamados_perdidos": "Chamados sem resposta", "perseguicoes": "Perseguições", "alcancados": "Pessoas alcançadas", "socorros": "Socorros prestados",
	"rendicoes": "Rendições sem disparo", "disparos": "Disparos efetuados", "atropelamentos": "Atropelamentos",
	"batidas": "Batidas com a viatura", "paradas": "Carros mandados encostar", "multas": "Multas aplicadas",
	"carros_retidos": "Veículos retidos", "turnos": "Turnos fechados",
}
const SERVICE_LOG_MAX := 40


func _ready() -> void:
	var data: Variant = Util.load_json(ITEMS_PATH)
	if data is Dictionary:
		items_db = data.get("items", {})
	reset()


func _process(delta: float) -> void:
	if counting_time:
		play_time += delta


func reset() -> void:
	flags = {}
	reputation = {}
	for f: String in FACTIONS.keys():
		reputation[f] = 0
	inventory = STARTING_ITEMS.duplicate()
	evidence = []
	notes = []
	deductions = []
	xp = 0
	chapter = 0
	play_time = 0.0
	service = {"contadores": {}, "registros": [], "pessoas": {}, "promessas": []}
	milestones = {}
	garagem = ""
	money = OPENING_MONEY
	duty_time = 0.0
	fed_time = 0.0
	spare_kits = 0
	look = {"roupas": "", "cabelos": "", "barbas": "", "armario": []}      # vazio: como Ventura começou
	off_duty = false
	own_car = {"condition": 100.0, "dirt": 0.5, "dents": []}


# --- Marcos da campanha ---
func keep_milestone(mission_id: String) -> void:
	var d := to_dict().duplicate(true)      # uma cópia: o que for decidido depois não muda o marco
	d.erase("milestones")
	milestones[mission_id] = d


# --- Folha de serviço ---
func service_count(counter: String, amount: int = 1) -> void:
	var c: Dictionary = service.contadores
	c[counter] = int(c.get(counter, 0)) + amount


func service_total(counter: String) -> int:
	return int((service.contadores as Dictionary).get(counter, 0))


## Anota um registro no caderno: {hora, lugar, texto, tom (positivo|neutro|negativo)}.
func service_note(text: String, place: String, hour: float, tone: String = "neutro") -> void:
	var log: Array = service.registros
	log.push_front({"hora": Util.format_clock(hour), "lugar": place, "texto": text, "tom": tone})
	if log.size() > SERVICE_LOG_MAX:
		log.resize(SERVICE_LOG_MAX)


## Memória de quem já foi abordado (só moradores com agenda): {vezes, gentil}.
func remember_person(cid: int, polite: bool) -> void:
	if cid < 0:
		return
	var people: Dictionary = service.pessoas
	var m: Dictionary = people.get(str(cid), {"vezes": 0})
	people[str(cid)] = {"vezes": int(m.get("vezes", 0)) + 1, "gentil": polite}


func person_memory(cid: int) -> Dictionary:
	return (service.pessoas as Dictionary).get(str(cid), {})


# --- Flags ---
func set_flag(flag_name: String, value: Variant = true) -> void:
	flags[flag_name] = value


func get_flag(flag_name: String, default: Variant = null) -> Variant:
	return flags.get(flag_name, default)


# --- Reputação ---
func add_reputation(faction: String, delta: int, silent: bool = false) -> void:
	if delta == 0:
		return
	var value: int = clampi(int(reputation.get(faction, 0)) + delta, -100, 100)
	reputation[faction] = value
	EventBus.reputation_changed.emit(faction, value, delta)
	if not silent:
		var label: String = FACTIONS.get(faction, faction.capitalize())
		EventBus.notify("Reputação · %s %s%d" % [label, "+" if delta > 0 else "", delta],
			"positive" if delta > 0 else "negative")


# --- Dinheiro ---
func earn(amount: int) -> void:
	money += maxi(0, amount)


## Paga, se o que há na carteira der. Devolve se deu: ninguém fica devendo.
func spend(amount: int) -> bool:
	if amount < 0 or amount > money:
		return false
	money -= amount
	return true


# --- Progressão ---
func rank() -> Dictionary:
	var current: Dictionary = RANKS[0]
	for r: Dictionary in RANKS:
		if xp >= int(r["xp"]):
			current = r
	return current


func rank_name() -> String:
	return rank().name


## O soldo de um turno na patente de agora (R$).
func rank_pay() -> int:
	return rank().pay


## Ventura já chegou a esta patente? Vazia: não se pede nenhuma.
func has_rank(rank: String) -> bool:
	for r: Dictionary in RANKS:
		if r["name"] == rank:
			return xp >= int(r["xp"])
	return rank == ""


func next_rank_xp() -> int:
	for r: Dictionary in RANKS:
		if int(r["xp"]) > xp:
			return int(r["xp"])
	return xp


func add_xp(amount: int) -> void:
	var before := rank_name()
	xp += amount
	EventBus.notify("+%d XP de carreira" % amount, "xp")
	var after := rank_name()
	if after != before:
		EventBus.rank_changed.emit(after)
		EventBus.notify("Promoção: você agora é %s" % after, "rank")


# --- Inventário e evidências ---
func item_info(item_id: String) -> Dictionary:
	return items_db.get(item_id, {"name": item_id, "description": "", "category": "item"})


func add_item(item_id: String, silent: bool = false) -> void:
	if inventory.has(item_id):
		return
	inventory.append(item_id)
	if not silent:
		EventBus.notify("Item obtido: %s" % item_info(item_id).get("name", item_id), "item")


func remove_item(item_id: String) -> void:
	inventory.erase(item_id)


func has_item(item_id: String) -> bool:
	return inventory.has(item_id)


func add_evidence(item_id: String) -> bool:
	if evidence.has(item_id):
		return false
	evidence.append(item_id)
	EventBus.evidence_card_requested.emit(item_id)
	EventBus.evidence_collected.emit(item_id)
	return true


func has_evidence(item_id: String) -> bool:
	return evidence.has(item_id)


# --- Persistência ---
func to_dict() -> Dictionary:
	return {
		"flags": flags.duplicate(true),
		"reputation": reputation.duplicate(true),
		"inventory": Array(inventory),
		"evidence": Array(evidence),
		"notes": Array(notes),
		"deductions": Array(deductions),
		"xp": xp,
		"chapter": chapter,
		"play_time": play_time,
		"service": service.duplicate(true),
		"milestones": milestones.duplicate(true),
		"garagem": garagem,
		"money": money,
		"duty_time": duty_time,
		"fed_time": fed_time,
		"spare_kits": spare_kits,
		"look": look.duplicate(true),
		"off_duty": off_duty,
		"own_car": own_car.duplicate(true),
	}


func from_dict(d: Dictionary) -> void:
	reset()
	flags = d.get("flags", {})
	for k: String in d.get("reputation", {}).keys():
		reputation[k] = int(d["reputation"][k])
	inventory = STARTING_ITEMS.duplicate()      # o equipamento de serviço nunca falta (salvamentos antigos)
	for i: Variant in d.get("inventory", []):
		if not inventory.has(str(i)):
			inventory.append(str(i))
	evidence.clear()
	for e: Variant in d.get("evidence", []):
		evidence.append(str(e))
	for n: Variant in d.get("notes", []):
		notes.append(str(n))
	for q: Variant in d.get("deductions", []):
		deductions.append(str(q))
	xp = int(d.get("xp", 0))
	chapter = int(d.get("chapter", 0))
	play_time = float(d.get("play_time", 0.0))
	if d.get("milestones") is Dictionary:
		milestones = (d["milestones"] as Dictionary).duplicate(true)
	garagem = str(d.get("garagem", ""))
	money = maxi(0, int(d.get("money", OPENING_MONEY)))
	duty_time = maxf(0.0, float(d.get("duty_time", 0.0)))
	fed_time = maxf(0.0, float(d.get("fed_time", 0.0)))
	spare_kits = maxi(0, int(d.get("spare_kits", 0)))
	if d.get("look") is Dictionary:
		for k: String in look:
			if typeof(d["look"].get(k)) == typeof(look[k]):
				look[k] = d["look"][k].duplicate() if look[k] is Array else d["look"][k]
	off_duty = bool(d.get("off_duty", false))
	if d.get("own_car") is Dictionary:
		own_car = {"condition": clampf(float(d.own_car.get("condition", 100.0)), 0.0, 100.0), "dirt": clampf(float(d.own_car.get("dirt", 0.5)), 0.0, 1.0),
			"dents": d.own_car.dents.duplicate(true) if d.own_car.get("dents") is Array else []}
	# salvamentos anteriores à 0.3.0 não têm folha de serviço
	var s: Variant = d.get("service", {})
	if s is Dictionary:
		for k: String in ["contadores", "registros", "pessoas", "promessas"]:
			if typeof((s as Dictionary).get(k)) == typeof(service[k]):
				service[k] = s[k]
