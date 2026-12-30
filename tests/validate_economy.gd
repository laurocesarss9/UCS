extends RefCounted
## A parte da economia no teste dos dados (validate_data.gd, que conta as verificações e guarda os erros).

const MIN_STEP := 1.05       # cada patente recebe pelo menos isto vezes o soldo da anterior
const MAX_TOP := 2.5         # e a última, no máximo isto vezes o da primeira: promoção não vira outra economia

var v: Node                  # o validador: _expect(certo, mensagem) e _check_lines(falas, onde)


func _init(validator: Node) -> void:
	v = validator


func check() -> void:
	_check_pay()


func _check_pay() -> void:
	var ranks := GameState.RANKS
	for i in range(1, ranks.size()):
		v._expect(ranks[i].pay >= ranks[i - 1].pay * MIN_STEP, "soldo de %s (%d) não passa do de %s (%d)" % [
			ranks[i].name, ranks[i].pay, ranks[i - 1].name, ranks[i - 1].pay])
	v._expect(ranks.back().pay <= ranks[0].pay * MAX_TOP, "soldo de %s é alto demais perto do de %s" % [ranks.back().name, ranks[0].name])
	for part: String in ["central", "central_varios", "ventura"]:
		v._check_lines(PoliceText.node("soldo/" + part), "soldo.json: '%s'" % part, 120)
