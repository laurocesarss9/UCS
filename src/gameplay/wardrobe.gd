class_name Wardrobe
extends Node
## Roupa, cabelo e barba de Ventura, e a folga. No vestiário das bases ele troca a farda por uma muda de roupa do armário:
## à paisana está de folga, sem chamado, abordagem, arma nem viatura, e o tempo não conta para o soldo. De farda outra vez,
## o trabalho volta. Uma missão o chama de farda, esteja como estiver.
##
## Roupa nova, corte e barba se pagam nas lojas, conversando com quem atende (Shopping), e se escolhem na mesma tela.
##
## O que existe e quanto custa está em data/economy/roupa.json; o que é dele, em GameState.look. Cabelo e barba valem
## também de farda.

signal opened(place: Dictionary)         # Ventura vai escolher, no armário ou numa loja: é hora da tela (LookMenu)
signal bought(kind: String)              # pagou por uma roupa, um corte ou a barba, e já está feito

const WHO := "ventura"
const CLOTHES := "roupas"
const HAIR := "cabelos"
const BEARD := "barbas"
const CLOSET := "armario"                # as roupas compradas, em GameState.look
const UNIFORM := ""                      # a "roupa" de quem está de serviço
const DOOR := Vector3(0.0, 1.3, -0.95)   # onde se mexe na porta do vestiário, vista da parede (m)
const REACH := 0.9                       # tamanho dessa pega (m)
const CHANGE := 0.1                      # quanto o relógio da cidade anda numa troca de roupa (h)
const CHAIR := 0.5                       # ... e na cadeira da barbearia (h)

var session: GameSession

var _busy := false
var _kept: Array[Dictionary] = []        # as aparências com malha guardada: a farda com o cabelo de agora, a pé e de capacete


func setup(s: GameSession) -> void:
	name = "Vestiario"
	session = s
	for base: Dictionary in Garage.bases():
		var it := Interactable.create("vestiario_" + String(base.id), "Trocar de roupa", REACH)
		it.position = (s.world.layout.anchors[base.vestiario] as Transform3D) * DOOR
		it.available_provider = func() -> bool: return s.police.is_idle() and not MissionManager.is_active()
		it.interacted.connect(func(_by: Node) -> void: opened.emit({"title": "Vestiário", "where": base.nome, "hint": where_to_buy()}))
		add_child(it)
	MissionManager.mission_started.connect(func(_id: String) -> void:
		if GameState.off_duty:
			GameState.off_duty = false
			session.police.change_duty()
			session.own_car.mark()
			dress())


# ------------------------------------------------------------------ o que existe e o que é dele

static func data() -> Dictionary:
	return PoliceText.node("roupa")


static func item(kind: String, id: String) -> Dictionary:
	for it: Dictionary in data()[kind]:
		if it.id == id:
			return it
	return {}


## O cabelo, a barba ou a roupa à paisana em uso. Quem nunca mudou está como começou.
static func chosen(kind: String) -> Dictionary:
	var it := item(kind, GameState.look[kind])
	return it if not it.is_empty() else data()[kind][0]


static func owns(clothes: Dictionary) -> bool:
	return clothes.loja == "" or GameState.look[CLOSET].has(clothes.id)


## O que Ventura está vestindo: a farda (UNIFORM) ou o id de uma roupa.
static func worn() -> String:
	return chosen(CLOTHES).id if GameState.off_duty else UNIFORM


## A aparência de Ventura agora ou, com `trial` ({cabelos, barbas, roupas}), a de quem prova outra coisa.
static func look(trial: Dictionary = {}) -> Dictionary:
	var a := Appearance.for_character(WHO)
	for kind: String in [HAIR, BEARD]:
		a.merge((item(kind, trial[kind]) if trial.has(kind) else chosen(kind)).veste, true)
	var clothes: String = trial.get(CLOTHES, worn())
	if clothes != UNIFORM:
		a.merge(item(CLOTHES, clothes).veste, true)
	return a


# ------------------------------------------------------------------ o que a tela mostra

## A ficha de cada linha. No armário, a farda e as mudas de roupa que são dele; numa loja (`shop`, a chave do balcão), o que
## ela vende do que ele pediu para ver (`kind`).
func sheets(place: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if place.has("shop"):
		for it: Dictionary in data()[place.kind]:
			if it.get("loja", place.shop) == place.shop:
				out.append(_offer(place.kind, it))
		return out
	out.append(_sheet(data().uniforme))
	for it: Dictionary in data()[CLOTHES]:
		if owns(it):
			out.append(_sheet(it))
	return out


## Onde ainda há o que comprar: cada tipo de loja e os bairros que têm uma. Vazio: o armário já tem tudo.
func where_to_buy() -> String:
	if data()[CLOTHES].all(owns):
		return ""
	var world := session.world
	var parts: Array[String] = []
	for kind in ShopLayout.STYLE:
		var names: Array[String] = []
		for s: Dictionary in world.layout.shops:
			var there: String = world.district_info(s.district).name
			if s.kind == kind and not names.has(there):
				names.append(there)
		parts.append("%s: %s." % [ShopLayout.KINDS[kind].label, ", ".join(names)])
	return "Roupa e corte, na rua. " + " ".join(parts)


func _sheet(it: Dictionary) -> Dictionary:
	var on: bool = it.id == worn()
	var note := ""
	if it.id == UNIFORM:
		note = "De volta ao serviço: rádio, arma e viatura."
	elif not GameState.off_duty:
		note = "De folga: sem chamado, arma nem viatura, e o tempo não conta para o soldo."
	return {"kind": CLOTHES, "id": it.id, "name": it.nome, "text": it.texto, "look": look({CLOTHES: it.id}), "close": false,
		"status": "Vestindo" if on else "", "chosen": on, "verb": "VESTIR", "why_not": why_not(it.id), "note": note}


## O que se vende: a roupa, em corpo inteiro; o corte e a barba, de perto e sem boné.
func _offer(kind: String, it: Dictionary) -> Dictionary:
	var sheet := {"kind": kind, "id": it.id, "name": it.nome, "text": it.texto, "status": Util.money(int(it.preco)), "chosen": false, "why_not": ""}
	var his: bool
	if kind == CLOTHES:
		his = owns(it)
		sheet.merge({"look": look({CLOTHES: it.id}), "close": false, "verb": "COMPRAR",
			"note": "Ventura já sai vestido com ela." if GameState.off_duty else "Vai para o armário da base, para o dia de folga."})
	else:
		his = it.id == chosen(kind).id
		sheet.merge({"look": look({kind: it.id, CLOTHES: data()[CLOTHES][0].id}), "close": true,
			"verb": "CORTAR" if kind == HAIR else "FAZER A BARBA", "note": "Leva meia hora."})
	if his and kind == CLOTHES:
		sheet.merge({"status": "É dele", "why_not": "Já está no armário de Ventura."}, true)
	elif his:
		sheet.merge({"chosen": true, "status": "Atual", "why_not": "É como ele está agora."}, true)
	elif int(it.preco) > GameState.money:
		sheet.why_not = "Faltam %s." % Util.money(int(it.preco) - GameState.money)
	return sheet


## Por que isto não dá para vestir agora. Vazio: é só vestir.
func why_not(clothes: String) -> String:
	if clothes == worn():
		return "É o que Ventura está vestindo."
	if MissionManager.is_active():
		return "Em missão, Ventura fica de farda."
	if clothes != UNIFORM and session.police.calls.state != CallDirector.State.QUIET:
		return "Há um chamado em andamento: a folga fica para depois dele."
	return ""


# ------------------------------------------------------------------ vestir

## O que a tela pediu: vestir o que é dele ou, numa loja, pagar pelo que escolheu.
func take(kind: String, id: String, place: Dictionary) -> void:
	if place.has("shop"):
		await buy(kind, id)
	else:
		await change(id)


## Paga e leva: a roupa vai para o armário da base ou, de folga, no corpo; o corte e a barba, na hora.
func buy(kind: String, id: String) -> void:
	var it := item(kind, id)
	if _busy or _offer(kind, it).why_not != "" or not GameState.spend(int(it.preco)):
		return
	_busy = true
	var news := "%s: %s" % [it.nome, Util.money(-int(it.preco))]
	if kind == CLOTHES:
		GameState.look[CLOSET].append(id)
		if GameState.off_duty:
			await session.pass_time(CHANGE, _put_on.bind(id))
		else:
			news += ", e vai para o armário da base"
			_save()
	else:
		await session.pass_time(CHAIR, func() -> void:
			GameState.look[kind] = id
			dress()
			_save())
		session.police.partner.talk.notice_look(kind, id)
	EventBus.notify(news, "money")
	_busy = false
	bought.emit(kind)


func _save() -> void:
	if not MissionManager.is_active():
		SaveSystem.save_game.call_deferred()


## Veste Ventura como ele está agora e deixa prontas, em segundo plano, a farda e a farda com capacete.
func dress() -> void:
	var a := look()
	if Appearance.key(a) != Appearance.key(session.player.rig.appearance):
		session.player.doff_helmet(true)
		session.player.rig.set_appearance(a)
	var uniform := look({CLOTHES: UNIFORM})
	var need: Array[Dictionary] = [uniform, Appearance.helmeted(uniform)]
	if need == _kept:
		return
	for old in _kept:                        # o cabelo mudou: a malha de antes não serve mais a ninguém
		HumanoidMesh.forget(old)
	_kept = need
	HumanoidMesh.prebuild(need, get_tree())


## Troca de roupa no vestiário: a farda (UNIFORM) põe Ventura de serviço, e qualquer outra coisa, de folga.
func change(clothes: String) -> void:
	if _busy or why_not(clothes) != "":
		return
	_busy = true
	var was_off := GameState.off_duty
	await session.pass_time(CHANGE, _put_on.bind(clothes))
	_busy = false
	if GameState.off_duty != was_off:
		_announce()


func _put_on(clothes: String) -> void:
	var was_off := GameState.off_duty
	GameState.off_duty = clothes != UNIFORM
	if GameState.off_duty:
		GameState.look[CLOTHES] = clothes
	dress()
	if GameState.off_duty != was_off:
		session.police.change_duty()
		if GameState.off_duty:
			session.own_car.come()
		else:
			session.own_car.mark()
	_save()


## Avisa a Central, no rádio, e quem joga, na tela.
func _announce() -> void:
	var part := "folga" if GameState.off_duty else "farda"
	session.police.radio("roupa", [[WHO, PoliceText.line("roupa/%s/ventura" % part)], ["central", PoliceText.line("roupa/%s/central" % part)]])
	if GameState.off_duty:
		EventBus.notify("De folga: a cidade continua, e o serviço espera a farda", "info")
		EventBus.notify("O carro de Ventura está na vaga do pátio", "objective")
	else:
		EventBus.notify("De serviço", "positive")
