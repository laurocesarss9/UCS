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
var plate := ""                        # o que está escrito nela
var driver: PersonFile
var look: Dictionary = {}              # aparência de quem dirige
var late := false                      # licenciamento atrasado
var licence := "em_dia"                # habilitação: em_dia | vencida | esquecida
var owner := "proprio"                 # de quem é o carro: proprio | familia | patrao
var complaint := ""                    # queixa de furto em aberto, e o que há por trás: engano | comprou | furto
var offers := false                    # tenta resolver a multa "de outro jeito"
var slow := false                      # demora a encostar

var _words: Dictionary = {}


static func of(c: TrafficCar, district: String, layout: CityLayout) -> CarFile:
	return make(c.kind, c.body.paint, c.body.plate, district, layout)


## `district` só escolhe as palavras de quem dirige (de onde vem, onde mora).
static func make(p_kind: String, paint: int, p_plate: int, district: String, layout: CityLayout) -> CarFile:
	var f := CarFile.new()
	f.kind = p_kind
	f.seed = Motorist.identity(p_kind, paint, p_plate)
	f.plate = VehicleCatalog.plate_text(p_plate)
	f.look = Motorist.look(p_plate)
	f.driver = PersonFile.passerby(f.seed, f.look, district, layout)
	f.late = f._chance("licenciamento")
	f.licence = "vencida" if f._chance("vencida") else ("esquecida" if f._chance("esquecida") else "em_dia")
	f.offers = f._chance("suborno")
	f.slow = f._chance("demora")
	if f._chance("queixa"):
		f.complaint = PersonFile.pick(["engano", "comprou", "furto"], f.seed, "por_tras")
	if f.complaint == "":
		if p_kind in WORK and PersonFile.roll(f.seed, "firma") < 0.6:
			f.owner = "patrao"
		elif f._chance("familia"):
			f.owner = "familia"
	var name := VehicleCatalog.describe(p_kind, paint)
	var o := String(VehicleCatalog.model(p_kind).ending)
	f._words = {"carro": name, "Carro": name.left(1).to_upper() + name.substr(1), "o_carro": "%s %s" % [o, name],
		"um_carro": "%s %s" % ["uma" if o == "a" else "um", name], "do_carro": "d%s %s" % [o, name], "placa": f.plate}
	var call: String = PersonFile.pick(["policial", "seu guarda", "policial"], f.seed, "chama")
	f._words.merge({"policial": call, "policial_c": call.left(1).to_upper() + call.substr(1)})
	return f


func _chance(topic: String) -> bool:
	return PersonFile.roll(seed, topic) < float(PoliceText.node("transito/chances/" + topic))


func label() -> String:
	return String(_words.Carro)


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


static func habit_text(h: Motorist.Habit, what: String) -> String:
	return String(PoliceText.node("transito/costumes/%s/%s" % [HABITS[h], what])) if HABITS.has(h) else ""
