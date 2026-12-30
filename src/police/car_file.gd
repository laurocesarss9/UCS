class_name CarFile
extends RefCounted
## O que há para saber de um carro da rua: como ele é, a placa, os papéis, o que o sistema da polícia diz dele e quem
## dirige. Sai tudo da identidade do carro (Motorist.identity): parar o mesmo duas vezes dá a mesma história.
##
## Regra do projeto: nada disto depende de bairro, aparência ou modelo (tests/stop_test confere).

const HABITS := {Motorist.Habit.NO_LIGHTS: "farol", Motorist.Habit.DEAD_LAMP: "lanterna", Motorist.Habit.SPEEDING: "velocidade",
	Motorist.Habit.RED_LIGHT: "sinal", Motorist.Habit.PHONE: "celular"}
const WORK := ["taxi", "van"]          # o carro costuma ser da firma

var seed := 0
var kind := ""
var bike := false                      # é uma moto: muda o que se diz dela
var plate := ""                        # o que está escrito nela
var driver: PersonFile
var look: Dictionary = {}              # aparência de quem dirige
var late := false                      # licenciamento atrasado
var licence := "em_dia"                # habilitação: em_dia | vencida | esquecida
var owner := "proprio"                 # de quem é o carro: proprio | familia | patrao
var complaint := ""                    # queixa de furto em aberto, e o que há por trás: engano | parente | comprou | furto
var offers := false                    # tenta resolver a multa "de outro jeito"...
var bribe := 0                         # ... e com quanto (R$)
var slow := false                      # demora a encostar
var flight := ""                       # por que fugiria de uma ordem de parada: furto | mandado | carteira | medo | propina
var bails := false                     # e, no fim, larga o carro e corre
var leaves := false                    # escondido, abandona o carro (só quem está com um carro furtado)

var _words: Dictionary = {}


static func of(c: TrafficCar, district: String, layout: CityLayout) -> CarFile:
	return make(c.kind, c.body.paint, c.body.plate, district, layout)


## `district` só escolhe as palavras de quem dirige (de onde vem, onde mora).
static func make(p_kind: String, paint: int, p_plate: int, district: String, layout: CityLayout) -> CarFile:
	var f := CarFile.new()
	f.kind = p_kind
	f.bike = VehicleCatalog.is_moto(p_kind)
	f.seed = Motorist.identity(p_kind, paint, p_plate)
	f.plate = VehicleCatalog.plate_text(p_plate)
	f.look = Motorist.look(p_plate)
	f.driver = PersonFile.passerby(f.seed, f.look, district, layout)
	f.late = f._chance("licenciamento")
	f.licence = "vencida" if f._chance("vencida") else ("esquecida" if f._chance("esquecida") else "em_dia")
	f.offers = f._chance("suborno")
	f.bribe = _bribe(f.seed)
	f.slow = f._chance("demora")
	if f._chance("queixa"):
		f.complaint = PersonFile.pick(["engano", "parente", "comprou", "furto"], f.seed, "por_tras")
	if f.complaint == "":
		if p_kind in WORK and PersonFile.roll(f.seed, "firma") < 0.6:
			f.owner = "patrao"
		elif f._chance("familia"):
			f.owner = "familia"
	f._plan_flight()
	var name := VehicleCatalog.describe(p_kind, paint)
	var o := String(VehicleCatalog.model(p_kind).ending)
	f._words = {"carro": name, "Carro": name.left(1).to_upper() + name.substr(1), "o_carro": "%s %s" % [o, name],
		"um_carro": "%s %s" % ["uma" if o == "a" else "um", name], "Um_carro": "%s %s" % ["Uma" if o == "a" else "Um", name], "do_carro": "d%s %s" % [o, name], "placa": f.plate,
		"veiculo": PoliceText.MOTO if f.bike else PoliceText.CAR}
	var call: String = PersonFile.pick(["policial", "seu guarda", "policial"], f.seed, "chama")
	f._words.merge({"policial": call, "policial_c": call.left(1).to_upper() + call.substr(1), "quantia": Util.money(f.bribe)})
	return f


## Um carro (modelo, cor e placa) cuja ficha satisfaz `want`, procurando a partir do `from`-ésimo. Vazio se não houver.
## `hint`: só quem passa neste sorteio (o assunto de _chance) tem a ficha montada, o que torna a busca bem mais leve.
static func find(kinds: Array, want: Callable, district: String, layout: CityLayout, from: int = 0, hint: String = "") -> Dictionary:
	var paints := VehicleCatalog.PAINTS.size()
	var total := VehicleCatalog.PLATES * paints * kinds.size()
	for i in total:
		var k := (from + i) % total
		var id := {"kind": kinds[k % kinds.size()], "paint": k / kinds.size() % paints, "plate": k / (kinds.size() * paints)}
		if hint != "" and not _drawn(Motorist.identity(id.kind, id.paint, id.plate), hint):
			continue
		if want.call(make(id.kind, id.paint, id.plate, district, layout)):
			return id
	return {}


static func _drawn(who: int, topic: String) -> bool:
	return PersonFile.roll(who, topic) < float(PoliceText.node("transito/chances/" + topic))


func _chance(topic: String) -> bool:
	return _drawn(seed, topic)


## Quanto ofereceria, em notas de dez (propina.json/valor).
static func _bribe(who: int) -> int:
	var v: Dictionary = PoliceText.node("propina/valor")
	return snappedi(roundi(lerpf(v.de, v.ate, PersonFile.roll(who, "quantia"))), int(v.passo))


## Fugiria? Quase ninguém, e nem sempre quem deve: tem quem corra só de medo.
func _plan_flight() -> void:
	var due := {"furto": complaint == "furto", "mandado": String(driver.issue.get("tipo", "")) == "mandado", "carteira": licence == "vencida",
		"medo": true, "propina": true}
	for why: String in due:
		if due[why] and PersonFile.roll(seed, "fuga_" + why) < float(PoliceText.node("transito/fuga/chances/" + why)):
			flight = why
			bails = PersonFile.roll(seed, "larga") < float(PoliceText.node("transito/fuga/a_pe/" + why))
			leaves = why == "furto" and PersonFile.roll(seed, "abandona") < 0.4
			return


func label() -> String:
	return String(_words.Carro)


## O texto que serve a este veículo.
func either(car: String, moto: String) -> String:
	return moto if bike else car


## Marcadores das falas sobre este carro. `fault`: o que há para multar.
func words(fault: String = "") -> Dictionary:
	return _words if fault == "" else _words.merged({"falta": fault})


## Resposta do sistema à consulta da placa: limpo | atrasado | queixa.
func record() -> String:
	return "queixa" if complaint != "" else ("atrasado" if late else "limpo")


## O que falta nos papéis (vazio: tudo em dia). `seen`: Ventura já os viu; sem isso, só o que o sistema conta.
func missing(seen: bool) -> Array[String]:
	var out: Array[String] = []
	if late:
		out.append("licenciamento atrasado")
	if seen and licence != "em_dia":
		out.append("habilitação vencida" if licence == "vencida" else "sem a habilitação")
	return out


## Assim ele não pode seguir rodando?
func is_unfit() -> bool:
	return late or licence == "vencida"


## `vehicle`: quem fez isso estava de carro ou de moto (PoliceText).
static func habit_text(h: Motorist.Habit, what: String, vehicle: String = PoliceText.CAR) -> String:
	return PoliceText.version(PoliceText.node("transito/costumes/%s/%s" % [HABITS[h], what]), vehicle) if HABITS.has(h) else ""
