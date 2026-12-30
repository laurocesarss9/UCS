extends RefCounted
## A parte da economia no teste dos dados (validate_data.gd, que conta as verificações e guarda os erros).

const MIN_STEP := 1.05       # cada patente recebe pelo menos isto vezes o soldo da anterior
const MAX_TOP := 2.5         # e a última, no máximo isto vezes o da primeira: promoção não vira outra economia
const DEAREST := 0.25        # nada no balcão custa mais que isto do soldo de quem está começando
const MAX_NAME := 24         # letras do nome de uma mercadoria: com preço e efeito, ela cabe numa linha da conversa
const MAX_ASK := 28          # letras do convite, no botão
const MAX_CARD := 130        # letras do texto de uma ficha
const DEAREST_LOOK := 1.2    # nem a roupa mais cara passa disto do soldo de quem está começando
const OUTFITS := ["casual", "hoodie", "beach", "social"]                      # roupas à paisana que Ventura pode vestir
const CUTS := ["short", "buzz", "bald", "curly"]
const BEARDS := ["", "mustache", "beard"]
const EXTRAS := ["cap", "cap_flat", "glasses"]

var v: Node                  # o validador: _expect(certo, mensagem) e _check_lines(falas, onde)


func _init(validator: Node) -> void:
	v = validator


func check(layout: CityLayout) -> void:
	_check_pay()
	_check_bribe()
	_check_goods()
	_check_stalls(layout)
	_check_looks(layout)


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
		v._expect(int(item.has("folego")) + int(item.has("kit")) + int(item.has("le")) + int(item.has("servico")) == 1, "%s: tem de fazer uma coisa só (fôlego, curativo, manchete ou serviço)" % where)
		v._expect(not item.has("folego") or float(item.folego) > 0.0 and float(item.folego) * 60.0 <= Shopping.FED_MAX, "%s: fôlego fora do possível" % where)
		v._expect(not item.has("folego") or item.has("mao") != item.has("pausa"), "%s: come-se de pé ('mao') ou à mesa ('pausa')" % where)
		v._expect(not item.has("mao") or HandProp.FOOD.has(String(item.mao)), "%s: '%s' não é coisa de comer" % [where, item.get("mao", "")])
		v._expect(not (item.has("mao") or item.has("le")) or float(item.get("segundos", 0)) >= 3.0, "%s: some da mão na hora ('segundos')" % where)
		var pause: Array = item.pausa if item.get("pausa") is Array else [item.get("pausa", 1.0)]
		v._expect(pause[0] > 0.0 and pause[0] <= pause.back() and pause.back() <= (3.0 if item.has("servico") else 2.0), "%s: leva %s h" % [where, item.get("pausa")])
		v._expect(not item.has("servico") or item.has("pausa"), "%s: serviço que não toma tempo" % where)
		v._expect(PoliceText.node("comercio/balcoes").values().any(func(s: Dictionary) -> bool:
			return s.get("itens", []).any(func(o: Dictionary) -> bool: return o.item == id)), "%s: ninguém vende" % where)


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
		var goods_here: Array = s.get("itens", [])
		var on_show: Array = s.get(Shopping.SHOW, [])
		v._expect(goods_here.is_empty() != on_show.is_empty(), "%s: ou vende da lista ('itens'), ou se escolhe vendo ('%s')" % [where, Shopping.SHOW])
		v._expect(goods_here.size() + on_show.size() < DialogueBox.MAX_CHOICES, "%s: as escolhas não cabem na conversa" % where)
		for o: Dictionary in on_show:
			v._expect(o.o_que in [Wardrobe.CLOTHES, Wardrobe.HAIR, Wardrobe.BEARD] and str(o.texto) != "", "%s: '%s' não é coisa que se mostre" % [where, o.o_que])
			v._expect(o.o_que != Wardrobe.CLOTHES or (Wardrobe.data()[Wardrobe.CLOTHES] as Array).any(func(it: Dictionary) -> bool: return it.loja == key), "%s: não tem roupa nenhuma (roupa.json)" % where)
		var seen: Array[String] = []
		for o: Dictionary in goods_here:
			v._expect(goods.has(o.item) and not seen.has(String(o.item)), "%s: '%s' não existe no catálogo ou está repetido" % [where, o.item])
			seen.append(String(o.item))
			v._expect(float(o.preco) == floorf(o.preco) and o.preco >= 1 and o.preco <= GameState.RANKS[0].pay * DEAREST, "%s: '%s' custa %s" % [where, o.item, o.preco])
			v._expect((100.0 - OwnCar.LIMP) * float(o.get("por_ponto", 0)) <= GameState.RANKS[0].pay * DEAREST_LOOK, "%s: consertar o pior carro sai caro demais" % where)
		var workshop := goods_here.any(func(o: Dictionary) -> bool: return goods[o.item].has("servico"))
		v._expect(not workshop or s.has("npc"), "%s: quem mexe no carro é gente da história" % where)
		for part: String in ["chega_farda", "chega_sem", "chega_novo", "pronto"]:
			v._expect(s.has(part) == workshop, "%s: '%s' é só da oficina, e ela tem de ter" % [where, part])
			if workshop:
				_check_talk("%s: %s" % [where, part], s.get(part))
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


## Roupas, cortes e barbas: cada um existe em Ventura, tem nome, texto e preço, e nenhum se repete. O primeiro de cada lista
## é ele como sempre foi, e as duas bases têm vestiário.
func _check_looks(layout: CityLayout) -> void:
	var d := Wardrobe.data()
	var plain := Appearance.for_character(Wardrobe.WHO)
	var seen := {}
	for kind: String in [Wardrobe.CLOTHES, Wardrobe.HAIR, Wardrobe.BEARD]:
		var ids: Array = (d[kind] as Array).map(func(it: Dictionary) -> String: return it.id)
		for it: Dictionary in d[kind]:
			var where := "roupa.json: %s '%s'" % [kind, it.id]
			v._expect(ids.count(it.id) == 1 and str(it.id) != Wardrobe.UNIFORM, "%s: repetido ou com o id da farda" % where)
			v._expect(str(it.nome) != "" and str(it.nome).length() <= MAX_NAME and str(it.texto) != "" and str(it.texto).length() <= MAX_CARD, "%s: nome ou texto" % where)
			v._expect(int(it.preco) == it.preco and int(it.preco) % 5 == 0 and int(it.preco) <= int(GameState.RANKS[0].pay) * DEAREST_LOOK, "%s: preço %s" % [where, it.preco])
			v._expect((int(it.preco) == 0) == (kind == Wardrobe.CLOTHES and it.loja == ""), "%s: só o que já é dele não tem preço" % where)
			var stall: Dictionary = PoliceText.node("comercio/balcoes").get(it.get("loja", "barbearia"), {})
			v._expect(int(it.preco) == 0 or (stall.get(Shopping.SHOW, []) as Array).any(func(o: Dictionary) -> bool: return o.o_que == kind), "%s: ninguém vende" % where)
			if kind != Wardrobe.CLOTHES:
				v._check_lines(PoliceText.node("parceiro/visual").get(it.id), "parceiro.json: visual/%s" % it.id, 120)
			var worn := Wardrobe.look({kind: it.id})
			v._expect(worn.hair in CUTS and worn.facial_hair in BEARDS, "%s: cabelo ou barba que Ventura não tem" % where)
			if kind == Wardrobe.CLOTHES:
				v._expect(worn.outfit in OUTFITS and (worn.extras as Array).all(func(x: String) -> bool: return x in EXTRAS), "%s: roupa que não é à paisana" % where)
				for part: String in ["top", "bottom", "shoes"]:
					v._expect(it.veste.has(part) and Color.html_is_valid(str(it.veste[part])), "%s: falta a cor de '%s'" % [where, part])
			var key := kind + Appearance.key(worn)
			v._expect(not seen.has(key), "%s: igual a %s" % [where, seen.get(key)])
			seen[key] = where
	v._expect(Wardrobe.owns(d[Wardrobe.CLOTHES][0]), "roupa.json: a primeira roupa tem de ser dele")
	for kind: String in [Wardrobe.HAIR, Wardrobe.BEARD]:
		v._expect(Appearance.key(Wardrobe.look({kind: d[kind][0].id, Wardrobe.CLOTHES: Wardrobe.UNIFORM})) == Appearance.key(plain), "roupa.json: %s não começa como Ventura é" % kind)
	for part: String in ["folga", "farda"]:
		for who: String in ["ventura", "central"]:
			v._check_lines(d[part][who], "roupa.json: %s/%s" % [part, who], 120)
	for base: Dictionary in Garage.bases():
		v._expect(layout.anchors.has(base.vestiario), "garagem.json: base '%s' sem vestiário no mapa" % base.id)


## Falas do tamanho certo e sem palavra por preencher.
func _check_talk(where: String, list: Variant) -> void:
	v._check_lines(list, where, 120)
	for text: String in list:
		var rest := text
		for word: String in ["{periodo}", "{o}"]:
			rest = rest.replace(word, "")
		v._expect(not rest.contains("{"), "%s: palavra que ninguém preenche em '%s'" % [where, text])
