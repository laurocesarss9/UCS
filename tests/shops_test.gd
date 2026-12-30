extends Node
## Teste do comércio com interior (ShopLayout, ShopBuilder, RollupDoor, ShopDirector):
##   1. o mapa tem lojas de todos os tipos; cada sala fica dentro do seu lote e conta como "rua"
##      (não é miolo de prédio) para quem anda por ela;
##   2. horários: is_open nos limites (inclusive virando a meia-noite) e o código que vai para o
##      shader da fachada (hours_seed) decodifica de volta para o mesmo horário;
##   3. porta aberta: uma pessoa cabe no vão e um raio da calçada até dentro da sala passa livre;
##   4. porta fechada: o mesmo raio para na folha de aço e o aviso de horário fica disponível;
##   5. ShopDirector: abre e fecha no horário e não fecha com o jogador lá dentro;
##   6. a mobília de cada loja vem com a célula de detalhe, numa malha própria dentro da sala;
##   7. quem atende e quem compra vai da porta ao seu lugar sem atravessar a mobília.
##
## Uso: godot --headless --path . res://tests/shops_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

## Os tipos, e quantas de cada o mapa tem de ter pelo menos.
const KINDS := {"padaria": 3, "botequim": 3, "farmacia": 3, "barbearia": 3, "surf": 3, "alfaiataria": 3, "brecho": 1}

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
	var director := world.shops
	world.time_of_day.paused = true

	# 1. lojas no mapa
	var count := {}
	for kind: String in KINDS:
		count[kind] = 0
	for i in layout.shops.size():
		var shop: Dictionary = layout.shops[i]
		count[shop.kind] = int(count.get(shop.kind, 0)) + 1
		var lot: Dictionary = layout.lots[int(shop.lot)]
		var room: Rect2 = shop.room
		_check(int(lot.get("shop_index", -1)) == i, "%s: lote não aponta para a loja" % shop.id)
		_check((lot.rect as Rect2).grow(0.01).encloses(room), "%s: sala fora do lote" % shop.id)
		var c := room.get_center()
		_check(not layout.is_inside_building(c.x, c.y), "%s: meio da sala conta como miolo de prédio" % shop.id)
		_check(float(shop.hw) * 2.0 >= float(shop.door_w) + 1.0 and float(shop.depth) >= 6.0,
			"%s: sala pequena demais (%.1f × %.1f m)" % [shop.id, float(shop.hw) * 2.0, float(shop.depth)])
	for kind: String in KINDS:
		_check(int(count[kind]) >= int(KINDS[kind]), "poucas lojas do tipo %s (%d)" % [kind, count[kind]])
	var in_door := 0
	for t: Dictionary in layout.trees:
		if not ShopLayout.doorway_at(layout, t.pos, ShopLayout.CLEAR_MARGIN.tree).is_empty():
			in_door += 1
	for pr: Dictionary in layout.props:
		var m: float = ShopLayout.CLEAR_MARGIN.get(String(pr.type), -1.0)
		if m > 0.0 and String(pr.get("id", "")) == "" and not ShopLayout.doorway_at(layout, pr.pos, m).is_empty():
			in_door += 1
	_check(in_door == 0, "%d árvores, lixeiras ou orelhões na frente de portas de loja" % in_door)
	_check(director != null and director.doors.size() == layout.shops.size(), "ShopDirector sem uma porta por loja")
	print("[lojas] %d lojas: %s" % [layout.shops.size(), count])

	# 2. horários
	var late := {"open_h": 10.5, "close_h": 1.5}
	_check(ShopLayout.is_open(late, 0.5) and not ShopLayout.is_open(late, 1.5) and not ShopLayout.is_open(late, 10.0)
		and ShopLayout.is_open(late, 10.5) and ShopLayout.is_open(late, 23.9), "is_open erra num horário que vira a meia-noite")
	var day := {"open_h": 6.0, "close_h": 20.0}
	_check(not ShopLayout.is_open(day, 5.9) and ShopLayout.is_open(day, 6.0) and ShopLayout.is_open(day, 19.9)
		and not ShopLayout.is_open(day, 20.0), "is_open erra num horário diurno")
	_check(ShopLayout.is_open({"open_h": 8.0, "close_h": 20.0, "always": true}, 3.0), "loja 24 horas fechada de madrugada")
	var bad_seed := 0
	for shop: Dictionary in layout.shops:
		var s := -ShopBuilder.hours_seed(shop) - 1.0
		var cool := floorf(s / 4096.0)
		s = fmod(s, 4096.0)
		var o := floorf(s / 64.0) * 0.5
		var cl := fmod(s, 64.0) * 0.5
		var always: bool = shop.get("always", false)
		var ok := (always and cl >= 24.0) or (not always and o == float(shop.open_h) and cl == float(shop.close_h))
		ok = ok and (cool == 1.0) == (shop.kind == "farmacia")
		if not ok:
			bad_seed += 1
	_check(bad_seed == 0, "%d lojas com horário que não volta igual do shader" % bad_seed)

	# 3 e 4. porta aberta e fechada (física)
	await _physics_frames(2)
	var space := world.get_world_3d().direct_space_state
	var blocked_open := 0
	var unblocked_closed := 0
	for d in director.doors:
		d.set_open(true, true)
	await _physics_frames(2)
	for i in director.doors.size():
		var shop: Dictionary = director.doors[i].shop
		var hit := _door_ray(space, shop)
		if not hit.is_empty() or _person_blocked(space, shop):
			blocked_open += 1
			if blocked_open <= 3:
				print("[lojas] porta aberta bloqueada: %s em %s" % [shop.id, hit.get("position", "vão da porta")])
	_check(blocked_open == 0, "%d lojas com a porta aberta e a passagem bloqueada" % blocked_open)
	for d in director.doors:
		d.set_open(false, true)
	await _physics_frames(2)
	for d in director.doors:
		var hit := _door_ray(space, d.shop)
		var col: Object = hit.get("collider")
		if col == null or not (col is Node) or (col as Node).get_parent() != d:
			unblocked_closed += 1
	_check(unblocked_closed == 0, "%d portas fechadas que não seguram a passagem" % unblocked_closed)
	var d0 := director.doors[0]
	_check(bool(d0.interactable.available_provider.call()) and String(d0.interactable.prompt_provider.call()).contains("abre às"),
		"aviso de horário indisponível com a porta fechada")

	# 5. ShopDirector no horário, sem trancar o jogador
	var idx := -1
	for i in layout.shops.size():
		if not layout.shops[i].get("always", false):
			idx = i
			break
	var shop: Dictionary = layout.shops[idx]
	var door := director.doors[idx]
	world.time_of_day.set_hour(fposmod(float(shop.open_h) + 1.0, 24.0))
	await _ticks()
	_check(door.is_open, "%s não abriu às %s" % [shop.id, ShopLayout.hour_text(float(shop.open_h) + 1.0)])
	var fake := Node3D.new()
	add_child(fake)
	fake.global_position = ShopLayout.room_aabb(shop).get_center()
	var prev_player := WorldRegistry.player
	WorldRegistry.player = fake
	world.time_of_day.set_hour(fposmod(float(shop.close_h) + 0.5, 24.0))
	await _ticks()
	_check(door.is_open, "%s fechou com o jogador lá dentro" % shop.id)
	var out: Vector2 = shop.out
	fake.global_position += Vector3(out.x, 0, out.y) * (float(shop.depth) + 6.0)
	await _ticks()
	_check(not door.is_open, "%s não fechou depois que o jogador saiu" % shop.id)
	WorldRegistry.player = prev_player
	fake.queue_free()

	# 6. mobília com a célula de detalhe
	var st := world.streamer
	st.auto = false
	st.load_all()
	var meshes := {}
	for n: Node in world.detail_root.find_children("interior*", "MeshInstance3D", true, false):
		meshes[String(n.name)] = n
	var missing := 0
	var outside := 0
	for s: Dictionary in layout.shops:
		var mi: MeshInstance3D = null
		for key: String in meshes:
			if key.ends_with(String(s.id)):
				mi = meshes[key]
				break
		if mi == null:
			missing += 1
			continue
		var box := mi.global_transform * mi.get_aabb()
		if not ShopLayout.room_aabb(s).grow(0.3).encloses(box):
			outside += 1
			if outside <= 3:
				print("[lojas] mobília fora da sala: %s %s" % [s.id, box])
	_check(missing == 0, "%d lojas sem a malha da mobília" % missing)
	_check(outside == 0, "%d lojas com mobília fora da sala" % outside)

	# 7. da porta ao lugar de cada um, com todas abertas
	director.set_process(false)
	for d in director.doors:
		d.set_open(true, true)
	await _physics_frames(2)
	for s: Dictionary in layout.shops:
		for spot: Array in [s.work] + (s.spots as Array):
			var at := _blocked_way(space, spot[3], 0.0 if spot[2] == "stand" and s.kind in ShopLayout.STYLE else 0.6)
			_check(not at.is_finite(), "%s: o caminho até %s passa por dentro de algo em %s" % [s.id, "o balcão" if spot == s.work else "a freguesia (%s)" % spot[2],
				(ShopLayout.frame(s).affine_inverse() * at).snapped(Vector3.ONE * 0.01) if at.is_finite() else at])
	_finish()


## Raio da calçada (1,6 m fora, antes dos postes da beira do meio-fio) até 1 m depois da parede
## da frente, a 1,1 m do piso.
func _door_ray(space: PhysicsDirectSpaceState3D, shop: Dictionary) -> Dictionary:
	var out: Vector2 = shop.out
	var dc: Vector2 = shop.door_c
	var y := float(shop.floor_y) + 1.1
	var a := Vector3(dc.x + out.x * 1.6, y, dc.y + out.y * 1.6)
	var b := Vector3(dc.x - out.x * (ShopLayout.T + 1.0), y, dc.y - out.y * (ShopLayout.T + 1.0))
	var q := PhysicsRayQueryParameters3D.create(a, b, StaticColliders.LAYER_WORLD)
	q.hit_back_faces = true
	return space.intersect_ray(q)


## Uma pessoa (cápsula de 0,35 m × 1,8 m) cabe no vão da porta, em pé no piso?
func _person_blocked(space: PhysicsDirectSpaceState3D, shop: Dictionary) -> bool:
	var out: Vector2 = shop.out
	var dc: Vector2 = shop.door_c - out * ShopLayout.T * 0.5
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = StaticColliders.LAYER_WORLD
	q.transform = Transform3D(Basis.IDENTITY, Vector3(dc.x, float(shop.floor_y) + 0.95, dc.y))
	return not space.intersect_shape(q, 1).is_empty()


## Onde o trajeto esbarra em alguma coisa (INF: em nada). `last`: metros finais que ficam de fora, para quem senta na
## cadeira ou encosta no banco do balcão.
func _blocked_way(space: PhysicsDirectSpaceState3D, way: PackedVector3Array, last: float) -> Vector3:
	var end := way.size() - 1
	way[end] = way[end].move_toward(way[end - 1], last)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.2
	cap.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = StaticColliders.LAYER_WORLD
	for i in range(1, end + 1):
		var steps := ceili(way[i - 1].distance_to(way[i]) / 0.25)
		for k in steps + 1:
			q.transform.origin = way[i - 1].lerp(way[i], float(k) / maxi(steps, 1)) + Vector3.UP * 0.8
			if not space.intersect_shape(q, 1).is_empty():
				return q.transform.origin - Vector3.UP * 0.8
	return Vector3.INF


func _physics_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


## Espera o ShopDirector avaliar o horário (ele roda a cada 0,25 s).
func _ticks() -> void:
	await get_tree().create_timer(ShopDirector.TICK * 2.0 + 0.1).timeout


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		_fail(msg)


func _fail(msg: String) -> void:
	failures.append(msg)
	print("[lojas] FALHA: " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("[lojas] OK: %d verificações" % checks)
		get_tree().quit(0)
	else:
		print("[lojas] FALHOU: %d de %d verificações" % [failures.size(), checks])
		get_tree().quit(1)
