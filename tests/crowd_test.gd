extends Node
## Teste da multidão com nível de detalhe (Crowd, FarCrowd, FarFigure):
##   1. figurante: malha leve, códigos de região e de membro válidos, altura do corpo e do
##      guarda-chuva; a paleta segue a roupa (short mostra a perna, manga comprida cobre o braço,
##      careca não tem cabelo);
##   2. orla às 10h no perfil "alto": a figuração enche logo e se mantém; todos na calçada (perto
##      da rota, nenhum dentro de prédio), nenhum perto demais (lá só NPC completo) nem além do
##      alcance; NPC de passagem não fica longe (vira figurante);
##   3. troca: chegar perto de um figurante faz dele um NPC com a mesma aparência e rota, andando
##      no mesmo passo; o NPC que se afasta vira figurante com a mesma aparência, rota e passo;
##   4. operação policial na praia: a figuração de lá some e volta quando a operação termina;
##   5. madrugada: lotação menor; chuva: guarda-chuvas abertos, e fechados quando para;
##   6. perfis: "baixo" encolhe a figuração e o alcance e tira a sombra; sem figuração (npc_far 0)
##      não sobra ninguém e os NPCs completos voltam ao raio antigo.
##
## Uso: godot --headless --path . res://tests/crowd_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

var failures: PackedStringArray = []
var checks := 0
var world: World
var crowd: Crowd
var fake: Node3D


func _ready() -> void:
	_test_figure()
	Settings.profile = QualityProfiles.profile("alto").duplicate()
	world = World.new()
	add_child(world)
	if not await world.build_async():
		_fail("o mundo não montou")
		_finish()
		return
	world.time_of_day.paused = true
	world.time_of_day.set_hour(10.0)
	world.weather.set_weather("limpo", 0.0)
	fake = Node3D.new()
	add_child(fake)
	fake.global_position = Vector3(-60.0, world.layout.sidewalk_h, 225.0)   # no calçadão
	WorldRegistry.player = fake
	crowd = Crowd.new()
	world.add_child(crowd)
	crowd.setup(world.layout, world.time_of_day, world.weather)
	_check(crowd.appearance_rows() == Crowd.GROUPS.size() * Crowd.APPEARANCES_PER_GROUP,
		"linhas de aparência: %d" % crowd.appearance_rows())
	await _test_fill()
	await _test_promote()
	await _test_demote()
	await _test_alert()
	await _test_night_and_rain()
	await _test_profiles()
	_finish()


# 1. figurante: malha e paleta
func _test_figure() -> void:
	var m := FarFigure.mesh()
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tris := idx.size() / 3
	_check(tris >= 150 and tris <= 900, "figurante com %d triângulos" % tris)
	_check(cols.size() == verts.size(), "malha do figurante sem cor por vértice")
	var limbs := {}
	var bad := 0
	var body_top := 0.0
	var umb_top := 0.0
	for i in mini(verts.size(), cols.size()):
		var region := roundi(cols[i].r * 15.0)
		var limb := roundi(cols[i].g * 15.0)
		if region < 0 or region > FarFigure.R_METAL or limb < 0 or limb > FarFigure.UMBRELLA:
			bad += 1
			continue
		limbs[limb] = true
		if limb == FarFigure.UMBRELLA:
			umb_top = maxf(umb_top, verts[i].y)
		else:
			body_top = maxf(body_top, verts[i].y)
	_check(bad == 0, "%d vértices do figurante com código inválido" % bad)
	_check(limbs.size() == FarFigure.UMBRELLA + 1, "membros na malha do figurante: %s" % [limbs.keys()])
	_check(body_top > 1.75 and body_top < 1.9, "altura do figurante %.2f m" % body_top)
	_check(umb_top > 2.0 and umb_top < 2.2, "altura do guarda-chuva do figurante %.2f m" % umb_top)
	_check(m.custom_aabb.end.y >= umb_top, "caixa da malha não cobre o guarda-chuva")
	print("[multidao] figurante: %d triângulos, corpo até %.2f m, guarda-chuva até %.2f m" % [tris, body_top, umb_top])

	var beach := FarFigure.palette_row(Appearance.from_dict({"outfit": "beach", "skin": "#8D5A3B"}))
	_check(_same(beach[FarFigure.R_SHIN], beach[FarFigure.R_SKIN]) and _same(beach[FarFigure.R_THIGH], beach[FarFigure.R_SKIN]),
		"de short, a perna do figurante não é pele")
	_check(_same(beach[FarFigure.R_FOREARM], beach[FarFigure.R_SKIN]), "de regata, o antebraço do figurante não é pele")
	var social := FarFigure.palette_row(Appearance.from_dict({"outfit": "social", "top": "#2B2F36"}))
	_check(_same(social[FarFigure.R_FOREARM], social[FarFigure.R_TOP]), "de manga comprida, o antebraço do figurante aparece")
	var casual := FarFigure.palette_row(Appearance.from_dict({"outfit": "casual"}))
	_check(_same(casual[FarFigure.R_FOREARM], casual[FarFigure.R_SKIN]) and not _same(casual[FarFigure.R_SHIN], casual[FarFigure.R_SKIN]),
		"de camiseta e calça, braço/perna do figurante com a cor errada")
	var dress := FarFigure.palette_row(Appearance.from_dict({"outfit": "dress"}))
	_check(_same(dress[FarFigure.R_SHIN], dress[FarFigure.R_SKIN]), "de vestido, a canela do figurante não é pele")
	var bald := FarFigure.palette_row(Appearance.from_dict({"hair": "bald"}))
	_check(_same(bald[FarFigure.R_HAIR], bald[FarFigure.R_SKIN]), "figurante careca com cabelo")
	var cap := FarFigure.palette_row(Appearance.from_dict({"extras": ["cap"], "top": "#B3261E"}))
	_check(cap[FarFigure.R_HAIR].r > cap[FarFigure.R_HAIR].g * 2.0, "boné do figurante sem a cor da roupa")


# 2. orla às 10h, perfil alto
func _test_fill() -> void:
	var far := crowd.far
	await _wait(1.2)
	var target := far.target_count()
	_check(target == int(QualityProfiles.profile("alto").npc_far), "lotação de figurantes às 10h no perfil alto: %d" % target)
	_check(far.count >= int(target * 0.8), "a figuração não encheu (%d de %d)" % [far.count, target])
	_check(crowd.active.size() + crowd.routine_count() >= crowd.target_population() - 2,
		"NPCs completos não encheram (%d + %d de %d)" % [crowd.active.size(), crowd.routine_count(), crowd.target_population()])
	await _wait(6.0)
	_check(far.count >= int(target * 0.8), "a figuração não se manteve (%d de %d)" % [far.count, target])
	var lines := 0
	var districts := {}
	for w: Dictionary in far.walkers():
		if not bool(world.layout.walk_loops[int(w.loop)].get("closed", false)):
			lines += 1
		districts[w.district] = int(districts.get(w.district, 0)) + 1
	_check(lines * 2 >= far.count, "pouca gente no calçadão e na avenida (%d de %d)" % [lines, far.count])
	print("[multidao] orla 10h: %d NPCs de passagem, %d com agenda, %d figurantes de %d (%d na orla/avenida) %s · %s" % [
		crowd.active.size(), crowd.routine_count(), far.count, target, lines, districts, far.stats])
	_check_walkers("10h")


# 3. troca figurante → NPC (chegando perto) e NPC → figurante (afastando)
func _test_promote() -> void:
	var far := crowd.far
	var center := fake.global_position
	var pick: Dictionary = {}
	for w: Dictionary in far.walkers():
		var d := (w.pos as Vector3).distance_to(center)
		if d > 50.0 and d < 100.0 and float(w.walk) > 0.95 \
				and not bool(world.layout.walk_loops[int(w.loop)].get("closed", false)):
			pick = w
			break
	_check(not pick.is_empty(), "nenhum figurante andando na orla para o teste de troca")
	if pick.is_empty():
		return
	var promoted := int(far.stats.viraram_npc)
	var p: Vector3 = pick.pos
	fake.global_position = Vector3(p.x, p.y, p.z + 10.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(int(far.stats.viraram_npc) > promoted, "figurante a 10 m não virou NPC")
	var found: NPC = null
	# (não havia NPC completo por ali: o figurante estava a mais de 50 m. O corpo pode ser reaproveitado
	# de alguém que acabou de sair de cena, então não vale conferir se ele é "novo")
	for n in crowd.active:
		if n.appearance_row == int(pick.row) and n.route_loop == int(pick.loop) and n.global_position.distance_to(p) < 3.0:
			found = n
			break
	_check(found != null, "o NPC que veio da figuração não tem a aparência/rota do figurante")
	if found != null:
		_check(found.route_state().size() > 0 and found.is_walking(), "o NPC que veio da figuração não está andando")
		found.set_current_speed(1.3)
		found.sync_walk(0.37)
		_check(_phase_diff(found.walk_phase(), 0.37) < 0.03, "o passo do NPC não entra na fase pedida (%.2f)" % found.walk_phase())
	await _wait(1.2)   # um tique das duas multidões no lugar novo
	_check_walkers("perto")


func _test_demote() -> void:
	var far := crowd.far
	var walker: NPC = null
	for n in crowd.active:
		if n.spot_index < 0 and n.route_state().size() > 0 and not n.is_in_dialogue() and n.appearance_row >= 0:
			walker = n
			break
	_check(walker != null, "nenhum NPC de passagem andando para o teste de troca")
	if walker == null:
		return
	# entrega direta: o figurante sai com a mesma aparência, rota, destino e passo
	far.clear()
	var ok := far.adopt(walker)
	_check(ok, "a figuração recusou um NPC com a multidão vazia")
	if ok:
		var w: Dictionary = far.walkers()[far.count - 1]
		var st := walker.route_state()
		_check(int(w.row) == walker.appearance_row and int(w.loop) == walker.route_loop, "figurante com outra aparência ou rota")
		_check((w.pos as Vector3).distance_to(walker.global_position) < 0.05, "figurante em outro lugar")
		_check(int(w.target) == int(st[0]) and int(w.dir) == int(st[1]), "figurante com outro destino na rota")
		_check(_phase_diff(float(w.phase), walker.walk_phase()) < 0.02, "figurante com outro passo")
	far.clear()
	# pelo caminho normal: o jogador se afasta 60 m ao longo da orla
	var came := int(far.stats.vieram_da_multidao)
	var marks: Array = []
	for n in crowd.active:
		if n.spot_index < 0 and n.route_state().size() > 0 and n.appearance_row >= 0:
			marks.append([n.appearance_row, n.route_loop, n.global_position])
	var center := fake.global_position
	var side := 1.0 if walker.global_position.x < center.x else -1.0
	fake.global_position = center + Vector3(60.0 * side, 0.0, 0.0)
	await _wait(1.2)
	var adopted := int(far.stats.vieram_da_multidao) - came
	_check(adopted >= 1, "nenhum NPC de passagem virou figurante ao se afastar")
	var matched := 0
	for w: Dictionary in far.walkers():
		for m: Array in marks:
			if int(w.row) == int(m[0]) and int(w.loop) == int(m[1]) and (w.pos as Vector3).distance_to(m[2]) < 4.0:
				matched += 1
				break
	_check(matched >= mini(adopted, 1), "o figurante que veio de um NPC não tem a aparência/rota dele")
	print("[multidao] troca: %d NPCs viraram figurantes (%d conferidos); %s" % [adopted, matched, far.stats])
	_check_walkers("longe")


# 4. operação policial na praia
func _test_alert() -> void:
	var far := crowd.far
	EventBus.district_alert.emit("praia", true)
	await _wait(1.2)
	var left := _count_district("praia")
	_check(left == 0, "operação na praia: %d figurantes ainda lá" % left)
	EventBus.district_alert.emit("praia", false)
	# voltam aos poucos, nas vagas de quem vai saindo (as outras ruas ocuparam a lotação)
	await _wait(6.0)
	var back := _count_district("praia")
	_check(back >= 5, "a praia não voltou a ter figurantes depois da operação (%d)" % back)
	print("[multidao] operação na praia: %d → %d figurantes (de %d)" % [left, back, far.count])


# 5. madrugada e chuva
func _test_night_and_rain() -> void:
	var far := crowd.far
	world.time_of_day.set_hour(3.0)
	await _wait(1.2)
	var t3 := far.target_count()
	_check(t3 < int(QualityProfiles.profile("alto").npc_far) / 2, "lotação de madrugada alta: %d" % t3)
	_check(far.count <= t3 + 4, "madrugada: %d figurantes para lotação %d" % [far.count, t3])
	world.time_of_day.set_hour(16.5)
	world.weather.set_weather("chuva", 0.0)
	await _wait(2.0)
	var ws := far.walkers()
	var umb := 0
	for w: Dictionary in ws:
		if bool(w.umbrella):
			umb += 1
	var frac := float(umb) / maxf(1.0, float(ws.size()))
	_check(ws.size() >= 20, "chuva: figuração quase vazia (%d)" % ws.size())
	_check(frac >= 0.45 and frac <= 0.95, "chuva: %.0f%% dos figurantes com guarda-chuva" % (frac * 100.0))
	var npc_umb := 0
	var npc_walk := 0
	for n in crowd.active:
		if n.route_state().size() > 0:
			npc_walk += 1
			if n.has_umbrella():
				npc_umb += 1
	_check(npc_walk == 0 or npc_umb > 0, "chuva: nenhum NPC andando de guarda-chuva (%d andando)" % npc_walk)
	print("[multidao] 3h: lotação %d; chuva: %d figurantes, %d com guarda-chuva; NPCs: %d de %d andando" % [
		t3, ws.size(), umb, npc_umb, npc_walk])
	world.weather.set_weather("limpo", 0.0)
	await _wait(0.6)
	umb = 0
	for w: Dictionary in far.walkers():
		if bool(w.umbrella):
			umb += 1
	_check(umb == 0, "parou de chover e %d figurantes seguem de guarda-chuva" % umb)


# 6. perfis de qualidade
func _test_profiles() -> void:
	var far := crowd.far
	world.time_of_day.set_hour(10.0)
	Settings.profile = QualityProfiles.profile("baixo").duplicate()
	EventBus.settings_changed.emit()
	await _wait(1.2)
	var tb := far.target_count()
	_check(tb == int(QualityProfiles.profile("baixo").npc_far), "lotação do perfil baixo: %d" % tb)
	_check(far.count <= tb + 4, "perfil baixo: %d figurantes para lotação %d" % [far.count, tb])
	_check(far._mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "perfil baixo: figurantes com sombra")
	var center := fake.global_position
	var worst := 0.0
	for w: Dictionary in far.walkers():
		worst = maxf(worst, (w.pos as Vector3).distance_to(center))
	_check(worst <= far.far_range() + 10.0, "perfil baixo: figurante a %.0f m (alcance %.0f)" % [worst, far.far_range()])
	Settings.profile["npc_far"] = 0
	EventBus.settings_changed.emit()
	await get_tree().process_frame
	_check(far.count == 0, "sem figuração no perfil e %d figurantes na rua" % far.count)
	_check(not crowd.far_enabled() and is_equal_approx(crowd.near_radius(), Crowd.SPAWN_MAX),
		"sem figuração, os NPCs completos não voltaram ao raio antigo")
	await _wait(1.2)
	_check(far.count == 0, "sem figuração no perfil, figurantes voltaram (%d)" % far.count)
	var stray := 0
	for n in crowd.active:
		if n.global_position.distance_to(center) > Crowd.DESPAWN + 5.0:
			stray += 1
	_check(stray == 0, "sem figuração: %d NPCs além do raio" % stray)
	print("[multidao] perfis: baixo %d figurantes (alcance %.0f m, mais longe %.0f m); sem figuração: %d NPCs completos" % [
		tb, QualityProfiles.profile("baixo").far_range, worst, crowd.active.size()])


# ------------------------------------------------------------------ verificações comuns

## Todos os figurantes na calçada, nem perto nem longe demais; nenhum NPC de passagem esquecido longe.
func _check_walkers(tag: String) -> void:
	var layout := world.layout
	var far := crowd.far
	var center := fake.global_position
	var off_route := 0
	var inside := 0
	var too_near := 0
	var too_far := 0
	var worst := 0.0
	for w: Dictionary in far.walkers():
		var p: Vector3 = w.pos
		var loop: Dictionary = layout.walk_loops[int(w.loop)]
		var tol := float(loop.get("width", 1.0)) * 0.5 + 0.6
		var off := _dist_to_loop(p, loop) - tol
		if off > 0.0:
			off_route += 1
			worst = maxf(worst, off)
		if layout.is_inside_building(p.x, p.z, 0.2):
			inside += 1
		var d := Vector2(p.x - center.x, p.z - center.z).length()
		if d < FarCrowd.FORCE_NEAR - 0.5:
			too_near += 1
		if d > far.far_range() + 10.0:
			too_far += 1
	_check(off_route == 0, "%s: %d figurantes fora da calçada (até %.1f m além)" % [tag, off_route, worst])
	_check(inside == 0, "%s: %d figurantes dentro de prédio" % [tag, inside])
	_check(too_near == 0, "%s: %d figurantes perto demais (deviam ser NPCs)" % [tag, too_near])
	_check(too_far == 0, "%s: %d figurantes além do alcance" % [tag, too_far])
	var stray := 0
	for n in crowd.active:
		if n.spot_index < 0 and n.route_state().size() > 0 and n.global_position.distance_to(center) > Crowd.DEMOTE + 12.0:
			stray += 1
	_check(stray == 0, "%s: %d NPCs de passagem longe (deviam ter virado figurantes)" % [tag, stray])


func _dist_to_loop(p: Vector3, loop: Dictionary) -> float:
	var pts: PackedVector3Array = loop["points"]
	var closed := bool(loop.get("closed", false))
	var segs := pts.size() if closed else pts.size() - 1
	var q := Vector2(p.x, p.z)
	var best := INF
	for i in segs:
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var c := Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), Vector2(b.x, b.z))
		best = minf(best, q.distance_to(c))
	return best


func _count_district(district: String) -> int:
	var n := 0
	for w: Dictionary in crowd.far.walkers():
		if str(w.district) == district:
			n += 1
	return n


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.004 and absf(a.g - b.g) < 0.004 and absf(a.b - b.b) < 0.004


func _phase_diff(a: float, b: float) -> float:
	var d := fposmod(a - b, 1.0)
	return minf(d, 1.0 - d)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("[multidao] FALHA: " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("[multidao] OK: %d verificações" % checks)
		get_tree().quit(0)
	else:
		print("[multidao] FALHOU: %d de %d verificações" % [failures.size(), checks])
		get_tree().quit(1)
