extends Node
## Teste da rotina da cidade (PedGraph, Citizens, CityRoutine, Crowd):
##   1. rede de pedestres: tudo num pedaço só; todo lugar da agenda tem caminho; os caminhos não
##      dão voltas absurdas;
##   2. moradores: a mesma semente gera as mesmas pessoas; toda agenda cobre as 24 h sem buracos;
##      nenhum banco, mesa ou balcão com mais gente do que cabe; o número de cada um não muda;
##   3. comércio: toda loja tem atendente em todo o horário em que está aberta, e a barbearia e as
##      lojas de roupa têm freguesia sem ninguém no lugar de quem chega para ser atendido;
##   4. o dia da cidade: de madrugada quase todos em casa; de manhã gente na padaria e na rua;
##      à noite gente no botequim;
##   5. na rua: perto de uma padaria às 7h30 o atendente aparece atrás do balcão e há moradores
##      andando pela calçada; às 3h ninguém atende a padaria fechada;
##   6. chuva: ninguém fica na praça nem na areia; operação policial num bairro: os moradores de
##      lá saem da rua e o comércio de lá baixa as portas;
##   7. NPC de ambiente anda até o fim do caminho e para (não fica rodando em círculo);
##   8. sombra do sol: o dia todo ela alcança o prédio que a faz, e a de um poste não se perde.
##
## Uso: godot --headless --path . res://tests/routine_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

## Moradores de antes da barbearia e das lojas de roupa. A partida salva guarda o número de cada um.
const KNOWN := 1493

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	var world := World.new()
	add_child(world)
	if not await world.build_async():
		_fail("o mundo não montou")
		_finish()
		return
	var layout := world.layout
	var cit := layout.citizens
	var ped := layout.ped
	world.time_of_day.paused = true
	_check(cit != null and cit.people.size() > 500, "poucos moradores")
	print("[rotina] %d moradores, %d lugares, grafo com %d nós; %s" % [cit.people.size(), cit.places.size(),
		ped.node_count(), cit.stats.perfis])

	_test_graph(cit, ped)
	_test_people(cit)
	_test_shops(layout, cit)
	_test_newcomers(layout, cit)
	_test_day(cit)
	_test_sun_shade(world)
	await _test_street(world, cit)
	_test_npc_arrives()
	await get_tree().physics_frame
	_finish()


# 1. rede de pedestres
func _test_graph(cit: Citizens, ped: PedGraph) -> void:
	var comps := ped.components()
	var main: PackedInt32Array = comps[0]
	var in_main := {}
	for id in main:
		in_main[id] = true
	var walk_total := 0
	var walk_main := 0
	for id in ped.node_count():
		if ped.kinds[id] != PedGraph.Kind.ENTRANCE:
			walk_total += 1
			if in_main.has(id):
				walk_main += 1
	_check(walk_main >= walk_total * 0.98, "rede de calçadas partida: %d de %d nós no pedaço principal" % [walk_main, walk_total])
	var lost := 0
	for pl: Dictionary in cit.places:
		if not in_main.has(int(pl.node)):
			lost += 1
	_check(lost == 0, "%d lugares da agenda sem caminho até o resto da cidade" % lost)
	# caminhos: amostra de pares casa → destino real das agendas
	# trajetos de verdade das agendas (uma amostra): existem, não dão voltas absurdas (salvo raras
	# exceções do relevo: o morro no meio) e a estimativa de tempo das agendas acompanha a rede
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ratios: Array[float] = []
	var detours := 0
	var tested := 0
	for k in 400:
		var p: Dictionary = cit.people[rng.randi() % cit.people.size()]
		var plan: Array = p.plan
		var seg: Array = plan[rng.randi() % plan.size()]
		if int(seg[2]) != Citizens.INDO:
			continue
		var a: Dictionary = cit.places[int(seg[4])]
		var b: Dictionary = cit.places[int(seg[3])]
		if int(a.node) == int(b.node):
			continue
		var path := ped.find_path(int(a.node), int(b.node))
		tested += 1
		_check(not path.is_empty(), "sem caminho de %s para %s" % [a.kind, b.kind])
		var len := PedGraph.length_of(path)
		var straight := (a.pos as Vector3).distance_to(b.pos)
		if len > straight * 3.0 + 100.0:
			detours += 1
		ratios.append(len / maxf(cit.walk_len(a, b), 1.0))
	ratios.sort()
	var med := ratios[ratios.size() / 2]
	var p95 := ratios[ratios.size() * 95 / 100]
	_check(detours <= maxi(2, tested / 50), "%d de %d trajetos com voltas enormes" % [detours, tested])
	_check(med > 0.8 and med < 1.25 and p95 < 2.0, "estimativa de distância das agendas ruim (mediana %.2f, p95 %.2f)" % [med, p95])
	print("[rotina] rede: %d componentes; %d trajetos: %d com voltas grandes, real/estimado mediana %.2f, p95 %.2f" % [
		comps.size(), tested, detours, med, p95])


# 2. moradores: determinismo, agendas completas, lotação
func _test_people(cit: Citizens) -> void:
	var other := CityLayout.load_from_file(World.MAP_PATH)
	_check(_digest(cit) == _digest(other.citizens), "a mesma semente gerou moradores diferentes")
	var bad := 0
	for p: Dictionary in cit.people:
		var plan: Array = p.plan
		var ok := not plan.is_empty() and absf(float(plan[0][0]) - Citizens.DAY0) < 0.0001 \
			and absf(float(plan[plan.size() - 1][1]) - Citizens.DAY0 - 24.0) < 0.0001
		for i in plan.size():
			var seg: Array = plan[i]
			if float(seg[1]) <= float(seg[0]):
				ok = false
			if i > 0 and absf(float(seg[0]) - float(plan[i - 1][1])) > 0.0001:
				ok = false
			if int(seg[2]) == Citizens.INDO and int(seg[4]) < 0:
				ok = false
		if not ok:
			bad += 1
			if bad <= 3:
				print("[rotina] agenda quebrada: ", p.profile, " ", plan)
	_check(bad == 0, "%d agendas com buraco ou sobreposição" % bad)
	# lotação: pedaços parados em cada lugar visível de uma pessoa só (balcão, mesa, banco)
	var by_place := {}
	for p: Dictionary in cit.people:
		for seg: Array in p.plan:
			if int(seg[2]) != Citizens.EM:
				continue
			var pl: Dictionary = cit.places[int(seg[3])]
			if pl.hidden or int(pl.cap) != 1:
				continue
			var arr: Array = by_place.get(int(seg[3]), [])
			arr.append(Vector2(float(seg[0]), float(seg[1])))
			by_place[int(seg[3])] = arr
	var crowded := 0
	for id: int in by_place:
		var arr: Array = by_place[id]
		arr.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
		for i in range(1, arr.size()):
			if (arr[i] as Vector2).x < (arr[i - 1] as Vector2).y - 0.001:
				crowded += 1
				if crowded <= 3:
					print("[rotina] lugar %d (%s) com duas pessoas: %s e %s" % [id, cit.places[id].kind, arr[i - 1], arr[i]])
	_check(crowded == 0, "%d lugares de uma pessoa com duas ao mesmo tempo" % crowded)


func _digest(c: Citizens) -> int:
	var parts: PackedStringArray = []
	for p: Dictionary in c.people:
		var home: Vector3 = c.places[int(p.home)].pos
		parts.append("%s|%.2f,%.2f|%d" % [p.profile, home.x, home.z, (p.plan as Array).size()])
		for seg: Array in p.plan:
			parts.append("%.3f" % float(seg[0]))
	return hash("\n".join(parts))


# 3. toda loja aberta tem atendente
func _test_shops(layout: CityLayout, cit: Citizens) -> void:
	var counters := {}
	for id in cit.places.size():
		var pl: Dictionary = cit.places[id]
		if pl.kind == "balcao":
			counters[int(pl.shop)] = id
	_check(counters.size() == layout.shops.size(), "%d de %d lojas sem lugar de atendente" % [
		layout.shops.size() - counters.size(), layout.shops.size()])
	var gaps := 0
	for i in layout.shops.size():
		var shop: Dictionary = layout.shops[i]
		var counter: int = counters.get(i, -1)
		for k in 48:
			var h := k * 0.5 + 0.25
			# só a hora "cheia" de loja aberta (o atendente chega logo depois de abrir)
			if not (ShopLayout.is_open(shop, h) and ShopLayout.is_open(shop, fposmod(h - 0.3, 24.0))
					and ShopLayout.is_open(shop, fposmod(h + 0.3, 24.0))):
				continue
			var staffed := false
			for p: Dictionary in cit.people:
				if int(p.job) != counter:
					continue
				var st := cit.state_at(p, h)
				if not st.is_empty() and int(st.kind) == Citizens.EM and int(st.place) == counter:
					staffed = true
					break
			if not staffed:
				gaps += 1
				if gaps <= 3:
					print("[rotina] %s (%s) sem atendente às %s" % [shop.id, ShopLayout.hours_text(shop), ShopLayout.hour_text(h)])
	_check(gaps == 0, "%d meias-horas de loja aberta sem atendente" % gaps)


# 2 e 3. quem veio com a barbearia e as lojas de roupa: no fim da lista, comprando ali, com o lugar da frente livre
func _test_newcomers(layout: CityLayout, cit: Citizens) -> void:
	var wrong := 0
	var odd := 0
	var chair := {}                                # loja → horas de cadeira ocupada
	for i in cit.people.size():
		var p: Dictionary = cit.people[i]
		wrong += int(int(p.id) != i)
		var here := -1
		for seg: Array in p.plan:
			var pl: Dictionary = cit.places[int(seg[3])]
			if int(seg[2]) != Citizens.EM or int(pl.shop) < 0 or not layout.shops[int(pl.shop)].kind in ShopLayout.STYLE:
				continue
			here = int(pl.shop)
			var shop: Dictionary = layout.shops[here]
			_check((pl.pos as Vector3).distance_to(shop.spots[0][0]) > 0.4, "%s: alguém ocupa o lugar de quem chega ao balcão" % shop.id)
			if shop.kind == "barbearia" and (pl.pos as Vector3).distance_to(shop.spots[1][0]) < 0.1:
				chair[here] = float(chair.get(here, 0.0)) + float(seg[1]) - float(seg[0])
		odd += int((here >= 0) != (i >= KNOWN))
	_check(wrong == 0, "%d moradores com número diferente do lugar deles na lista" % wrong)
	_check(odd == 0, "%d moradores fora de ordem: a partida salva guarda o número de cada um, e o de quem já existia não pode mudar" % odd)
	var shops := layout.shops.filter(func(s: Dictionary) -> bool: return s.kind == "barbearia")
	_check(chair.size() == shops.size() and chair.values().all(func(h: float) -> bool: return h > 1.0), "%d de %d barbearias com freguês na cadeira: %s" % [
		chair.size(), shops.size(), chair.values()])


# 4. o dia da cidade
func _test_day(cit: Citizens) -> void:
	var n := float(cit.people.size())
	var night := _count(cit, 3.0)
	var morning := _count(cit, 7.25)
	var noon := _count(cit, 12.0)
	var evening := _count(cit, 21.0)
	print("[rotina] na rua: 3h %s · 7h15 %s · 12h %s · 21h %s" % [night, morning, noon, evening])
	_check(float(night.visiveis) < n * 0.08, "gente demais na rua às 3h (%d)" % night.visiveis)
	_check(float(morning.visiveis) > n * 0.15, "pouca gente na rua às 7h15 (%d)" % morning.visiveis)
	_check(int(morning.get("padaria", 0)) >= 15, "pouca gente na padaria às 7h15 (%d)" % morning.get("padaria", 0))
	_check(int(evening.get("botequim", 0)) >= 15, "pouca gente no botequim às 21h (%d)" % evening.get("botequim", 0))
	_check(int(noon.andando) > 20, "ninguém andando ao meio-dia")
	# chuva: ninguém na praça, na areia nem na escadaria
	var outdoor := 0
	for h in [10.0, 16.0]:
		for p: Dictionary in cit.people:
			var st := cit.state_at(p, h, true)
			if not st.is_empty() and cit.places[int(st.place)].outdoor:
				outdoor += 1
	_check(outdoor == 0, "%d pessoas ao ar livre debaixo de chuva" % outdoor)
	# operação policial: nada visível no bairro
	var seen := 0
	for p: Dictionary in cit.people:
		var st := cit.state_at(p, 12.0, false, {"princesa": true})
		if st.is_empty():
			continue
		if cit.places[int(st.place)].district == "princesa":
			seen += 1
		elif int(st.kind) == Citizens.INDO and cit.places[int(st.from)].district == "princesa":
			seen += 1
	_check(seen == 0, "%d pessoas na rua num bairro em operação policial" % seen)


func _count(cit: Citizens, h: float) -> Dictionary:
	var out := {"visiveis": 0, "andando": 0}
	for p: Dictionary in cit.people:
		var st := cit.state_at(p, h)
		if st.is_empty():
			continue
		out.visiveis += 1
		if int(st.kind) == Citizens.INDO:
			out.andando += 1
			continue
		var pl: Dictionary = cit.places[int(st.place)]
		if int(pl.shop) >= 0 and pl.kind == "cliente":
			var kind: String = cit.layout.shops[int(pl.shop)].kind
			out[kind] = int(out.get(kind, 0)) + 1
	return out


# 5 e 6. na rua, com a multidão de verdade
func _test_street(world: World, cit: Citizens) -> void:
	var layout := world.layout
	Settings.profile["npc_density"] = 1.0   # lotação do perfil "alto", qualquer que seja a máquina
	var crowd := Crowd.new()
	world.add_child(crowd)
	crowd.setup(layout, world.time_of_day, world.weather)
	_check(crowd.routine != null, "a multidão não criou a rotina")
	if crowd.routine == null:
		return
	# padaria diurna (não 24 h) com atendente às 7h30
	var shop_i := -1
	var counter := -1
	for id in cit.places.size():
		var pl: Dictionary = cit.places[id]
		if pl.kind != "balcao":
			continue
		var shop: Dictionary = layout.shops[int(pl.shop)]
		if shop.kind == "padaria" and not shop.get("always", false) and ShopLayout.is_open(shop, 7.5) \
				and not ShopLayout.is_open(shop, 3.0):
			shop_i = int(pl.shop)
			counter = id
			break
	_check(shop_i >= 0, "nenhuma padaria para o teste de rua")
	if shop_i < 0:
		return
	var shop: Dictionary = layout.shops[shop_i]
	var out: Vector2 = shop.out
	var dc: Vector2 = shop.door_c
	var fake := Node3D.new()
	add_child(fake)
	# na calçada, 30 m ao lado da porta (sem câmera, "fora da visão" vale para tudo)
	var along := Vector2(out.y, -out.x)
	var spot := dc + out * 2.0 + along * 30.0
	fake.global_position = Vector3(spot.x, layout.sidewalk_h, spot.y)
	var prev_player := WorldRegistry.player
	WorldRegistry.player = fake
	world.time_of_day.set_hour(7.5)
	await _wait(5.0)
	var routine := crowd.routine
	var staff_npc: NPC = null
	var walkers := 0
	var inside_wall := 0
	for cid: int in routine.agents:
		var a: Dictionary = routine.agents[cid]
		var npc: NPC = a.npc
		if int(a.goal) == counter:
			staff_npc = npc
		if npc.is_walking():
			walkers += 1
			var q := npc.global_position
			if layout.is_inside_building(q.x, q.z, 0.3):
				inside_wall += 1
	print("[rotina] 7h30 perto da %s: lotação %d; %d moradores na rua (%d andando), %d de passagem; %d caminhos calculados" % [
		shop.id, crowd.target_population(), routine.agents.size(), walkers, crowd.active.size(), int(routine.stats.caminhos)])
	_check(routine.agents.size() + crowd.active.size() >= crowd.target_population() - 2,
		"lotação não preenchida (%d + %d de %d)" % [routine.agents.size(), crowd.active.size(), crowd.target_population()])
	_check(routine.agents.size() >= 6, "poucos moradores perto da padaria às 7h30 (%d)" % routine.agents.size())
	_check(walkers >= 2, "ninguém andando com destino perto da padaria às 7h30")
	_check(inside_wall == 0, "%d moradores andando por dentro de prédios" % inside_wall)
	_check(staff_npc != null, "atendente da padaria não apareceu às 7h30")
	if staff_npc != null:
		await _wait(2.0)
		var work: Vector3 = cit.places[counter].pos
		var dist := staff_npc.global_position.distance_to(work)
		_check(dist < 1.2 or staff_npc.is_walking(), "atendente longe do balcão (%.1f m) e parado" % dist)
	# chuva: ninguém parado ao ar livre; quem estava vai embora
	world.weather.set_weather("chuva", 0.0)
	await _wait(3.0)
	var wet := 0
	for cid: int in routine.agents:
		var a: Dictionary = routine.agents[cid]
		if cit.places[int(a.goal)].outdoor and bool(a.arrived):
			wet += 1
	_check(wet == 0, "%d moradores parados ao ar livre na chuva" % wet)
	world.weather.set_weather("limpo", 0.0)
	# operação policial no bairro da padaria
	var district := String(shop.district)
	EventBus.district_alert.emit(district, true)
	await _wait(2.5)
	var stay := 0
	for cid: int in routine.agents:
		var a: Dictionary = routine.agents[cid]
		var g: Dictionary = cit.places[int(a.goal)]
		if not g.hidden and g.district == district:
			stay += 1
	_check(stay == 0, "%d moradores continuam na rua durante a operação em %s" % [stay, district])
	var open_doors := 0
	for d: RollupDoor in world.shops.doors:
		if String(d.shop.district) == district and d.is_open:
			open_doors += 1
	_check(open_doors == 0, "%d lojas de %s abertas durante a operação" % [open_doors, district])
	EventBus.district_alert.emit(district, false)
	await _wait(1.0)
	_check(world.shops.doors[shop_i].is_open, "%s não reabriu depois da operação" % shop.id)
	# madrugada: padaria fechada, sem atendente
	crowd.clear()
	world.time_of_day.set_hour(3.0)
	await _wait(3.0)
	var at_counter := 0
	for cid: int in routine.agents:
		if int(routine.agents[cid].goal) == counter:
			at_counter += 1
	_check(at_counter == 0, "atendente na padaria fechada às 3h")
	print("[rotina] 3h: %d moradores na rua, %d de passagem" % [routine.agents.size(), crowd.active.size()])
	WorldRegistry.player = prev_player
	crowd.clear()
	fake.queue_free()


# 8. A sombra macia mede a distância de quem a faz até onde o alcance dela começa: prédio além do alcance dava conta
# errada, e a sombra dele clareava em volta da câmera. Ela também procura quem a faz num raio que cresce com o alcance.
func _test_sun_shade(world: World) -> void:
	var tallest := 0.0
	for lot: Dictionary in world.layout.lots:
		tallest = maxf(tallest, float(lot.get("height", 0.0)))
	_check(tallest > 60.0 and TimeOfDay.SHADE_HEIGHT >= tallest,
		"há prédio de %.1f m, e a sombra conta com até %.1f m" % [tallest, TimeOfDay.SHADE_HEIGHT])
	var hour := world.time_of_day.hour
	for step in 96:
		var at := step * 0.25
		world.time_of_day.set_hour(at)
		var reach := world.sun.directional_shadow_pancake_size
		var up := world.sun.basis.z.y     # a luz aponta para -Z: isto é a altura de quem ilumina (sol ou lua)
		_check(reach >= minf(tallest / maxf(up, 0.01), 290.0), "às %.2f h a sombra alcança %.0f m, e o prédio está a %.0f m" % [
			at, reach, tallest / maxf(up, 0.01)])
		var search := tan(deg_to_rad(world.sun.light_angular_distance)) * (reach + 16.0)
		_check(search > 0.2 and search < 0.55, "às %.2f h a sombra procura quem a faz em %.2f m" % [at, search])
		var gap := world.sun.shadow_bias * 0.01 * (reach + 16.0)
		_check(gap > 0.012 and gap < 0.04, "às %.2f h a sombra começa a %.1f cm de quem a faz" % [at, gap * 100.0])
	world.time_of_day.set_hour(hour)


# 7. NPC de ambiente chega ao fim do caminho
func _test_npc_arrives() -> void:
	var npc := NPC.new()
	add_child(npc)
	npc.setup_ambient(Appearance.random(RandomNumberGenerator.new(), "princesa"), [] as Array[String], "princesa")
	npc.place(Vector3(0, 0.16, 0), 0.0, false)
	var got := [false]
	npc.arrived.connect(func() -> void: got[0] = true)
	npc.walk_path(PackedVector3Array([Vector3(0, 0.16, 0), Vector3(1.2, 0.16, 0)]), false, 2.0, "sit", 0.0)
	for i in 120:
		npc._physics_process(1.0 / 30.0)
	_check(bool(got[0]) and not npc.is_walking(), "NPC de ambiente não chegou ao fim do caminho")
	_check(npc.global_position.distance_to(Vector3(1.2, 0.16, 0)) < 0.3, "NPC parou longe do destino")
	_check(npc.home_pose == "sit", "NPC não adotou a pose de chegada")
	npc.queue_free()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("[rotina] FALHA: " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("[rotina] OK: %d verificações" % checks)
		get_tree().quit(0)
	else:
		print("[rotina] FALHOU: %d de %d verificações" % [failures.size(), checks])
		get_tree().quit(1)
