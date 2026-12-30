extends RefCounted
## A parte da economia no teste dos dados (validate_data.gd, que conta as verificações e guarda os erros).

const MIN_STEP := 1.05       # cada patente recebe pelo menos isto vezes o soldo da anterior
const MAX_TOP := 2.5         # e a última, no máximo isto vezes o da primeira: promoção não vira outra economia
const DEAREST := 0.25        # nada no balcão custa mais que isto do soldo de quem está começando
const MAX_NAME := 24         # letras do nome de uma mercadoria: com preço e efeito, ela cabe numa linha da conversa
const MAX_ASK := 28          # letras do convite, no botão

var v: Node                  # o validador: _expect(certo, mensagem) e _check_lines(falas, onde)


func _init(validator: Node) -> void:
	v = validator


func check(layout: CityLayout) -> void:
	_check_pay()
	_check_bribe()
	_check_goods()
	_check_stalls(layout)


func _check_pay() -> void:
	var ranks := GameState.RANKS
	for i in range(1, ranks.size()):
		v._expect(ranks[i].pay >= ranks[i - 1].pay * MIN_STEP, "soldo de %s (%d) não passa do de %s (%d)" % [
			ranks[i].name, ranks[i].pay, ranks[i - 1].name, ranks[i - 1].pay])
	v._expect(ranks.back().pay <= ranks[0].pay * MAX_TOP, "soldo de %s é alto demais perto do de %s" % [ranks.back().name, ranks[0].name])
	for part: String in ["central", "central_varios", "central_retido", "ventura", "ventura_retido"]:
		v._check_lines(PoliceText.node("soldo/" + part), "soldo.json: '%s'" % part, 120)


## O dinheiro oferecido numa parada: nunca chega a um soldo, e por isso perde para ele quando a Corregedoria o segura.
func _check_bribe() -> void:
	var d: Dictionary = PoliceText.node("propina")
	v._expect(int(d.valor.de) > 0 and int(d.valor.de) < int(d.valor.ate) and int(d.valor.ate) < int(GameState.RANKS[0].pay),
		"propina.json: de %s a %s, e o menor soldo é %d" % [d.valor.de, d.valor.ate, GameState.RANKS[0].pay])
	v._expect(int(d.valor.de) % int(d.valor.passo) == 0 and int(d.valor.ate) % int(d.valor.passo) == 0, "propina.json: valor quebrado")
	v._check_lines([d.balcao.pedir], "propina.json: convite", MAX_ASK)
	for part: String in ["central", "ventura"]:
		v._check_lines(d.corregedoria[part], "propina.json: corregedoria/%s" % part, 120)
	for part: String in ["chega", "conta", "conta_varias", "quanto", "tudo", "falta", "nada", "escreve", "escreve_falta", "assina", "fim", "desiste"]:
		v._check_lines(d.balcao.get(part), "propina.json: balcao/%s" % part)
	for path: String in ["transito/resposta/oferta", "propina/balcao/tudo", "propina/balcao/falta"]:
		var hole := "{quantia}" if path.begins_with("transito") else "{valor}"
		v._expect((PoliceText.node(path) as Array).all(func(l: Variant) -> bool:
			return (l.values() if l is Dictionary else [l]).all(func(t: String) -> bool: return t.contains(hole))), "%s: uma fala não diz o valor" % path)
	v._check_outcome(d.consequencias.devolveu, "propina.json: devolveu")


## O catálogo do comércio: cada mercadoria serve para alguma coisa, e o que vai na mão existe.
func _check_goods() -> void:
	for id: String in PoliceText.node("comercio/itens"):
		var item: Dictionary = PoliceText.node("comercio/itens/" + id)
		var where := "comercio.json: '%s'" % id
		v._expect(String(item.nome) != "" and String(item.nome).length() <= MAX_NAME, "%s: nome vazio ou longo demais" % where)
		v._expect(int(item.has("folego")) + int(item.has("kit")) + int(item.has("le")) == 1, "%s: tem de fazer uma coisa só (fôlego, curativo ou manchete)" % where)
		v._expect(not item.has("folego") or float(item.folego) > 0.0 and float(item.folego) * 60.0 <= Shopping.FED_MAX, "%s: fôlego fora do possível" % where)
		v._expect(not item.has("folego") or item.has("mao") != item.has("pausa"), "%s: come-se de pé ('mao') ou à mesa ('pausa')" % where)
		v._expect(not item.has("mao") or HandProp.FOOD.has(String(item.mao)), "%s: '%s' não é coisa de comer" % [where, item.get("mao", "")])
		v._expect(not (item.has("mao") or item.has("le")) or float(item.get("segundos", 0)) >= 3.0, "%s: some da mão na hora ('segundos')" % where)
		v._expect(not item.has("pausa") or float(item.pausa) > 0.0 and float(item.pausa) <= 2.0, "%s: refeição de %s h" % [where, item.get("pausa")])
		v._expect(PoliceText.node("comercio/balcoes").values().any(func(s: Dictionary) -> bool:
			return s.itens.any(func(o: Dictionary) -> bool: return o.item == id)), "%s: ninguém vende" % where)


## Quem vende existe no mapa, cada loja e cada ofício de balcão vende alguma coisa, e tudo cabe na conversa.
func _check_stalls(layout: CityLayout) -> void:
	var stalls: Dictionary = PoliceText.node("comercio/balcoes")
	var goods: Dictionary = PoliceText.node("comercio/itens")
	for kind: String in ShopLayout.KINDS:
		v._expect(stalls.has(kind), "loja '%s' não vende nada (comercio.json)" % kind)
	for key: String in stalls:
		var s: Dictionary = stalls[key]
		var where := "balcão '%s'" % key
		var street := layout.work_posts.any(func(p: Dictionary) -> bool: return p.trade == key)
		var bar := key == "birosca" and layout.citizens.people.any(func(p: Dictionary) -> bool: return p.profile == "biroscas")
		v._expect(ShopLayout.KINDS.has(key) or street or bar or WorldRegistry.get_entity(String(s.get("npc", ""))) is NPC, "%s: ninguém atende no mapa" % where)
		v._expect(s.has("npc") or s.has("quem") != street, "%s: 'quem' é só de quem não tem ofício em oficios.json" % where)
		v._expect(not s.has("quem") or (s.quem.has("f") and s.quem.has("m")), "%s: 'quem' sem feminino ou masculino" % where)
		v._expect(String(s.pedir) != "" and String(s.pedir).length() <= MAX_ASK, "%s: convite vazio ou longo demais" % where)
		v._expect((s.itens as Array).size() >= 1 and (s.itens as Array).size() < DialogueBox.MAX_CHOICES, "%s: %d itens não cabem na conversa" % [where, s.itens.size()])
		var seen: Array[String] = []
		for o: Dictionary in s.itens:
			v._expect(goods.has(o.item) and not seen.has(String(o.item)), "%s: '%s' não existe no catálogo ou está repetido" % [where, o.item])
			seen.append(String(o.item))
			v._expect(float(o.preco) == floorf(o.preco) and o.preco >= 1 and o.preco <= GameState.RANKS[0].pay * DEAREST, "%s: '%s' custa %s" % [where, o.item, o.preco])
		_check_talk("%s: chega" % where, s.chega)
		_check_talk("%s: vende" % where, s.vende)
		v._expect(s.has("gratis") == s.has("chega_gratis"), "%s: de graça sem fala própria, ou a fala sem a condição" % where)
		if s.has("gratis"):
			v._check_condition_flags(s.gratis, where)
			_check_talk("%s: chega_gratis" % where, s.chega_gratis)
	for list: String in ["chega_bem", "chega_mal", "caro", "cheio", "bolso"]:
		_check_talk("comercio.json: '%s'" % list, PoliceText.node("comercio/falas/" + list))
	for list: String in ["sempre", "bem", "mal"]:
		_check_talk("comercio.json: manchete '%s'" % list, PoliceText.node("comercio/manchetes/" + list))


## Falas do tamanho certo e sem palavra por preencher.
func _check_talk(where: String, list: Variant) -> void:
	v._check_lines(list, where, 120)
	for text: String in list:
		var rest := text
		for word: String in ["{periodo}", "{o}"]:
			rest = rest.replace(word, "")
		v._expect(not rest.contains("{"), "%s: palavra que ninguém preenche em '%s'" % [where, text])
