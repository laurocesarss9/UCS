extends "res://tests/road_test.gd"
## Teste dos caminhos de pedestre: por onde a cidade anda há chão na altura certa e nada no meio.
##   _chao        nas escadarias e becos do morro a terra não cobre os degraus nem falta chão
##   _livre       nenhum trecho da rede de pedestres atravessa banca, quiosque, pilar, poste, muro ou casa
##   _calcadas    as linhas por onde a multidão anda também dão a volta no que é grande, sem sair da calçada
##   _escadarias  Ventura sobe e desce cada escadaria principal de ponta a ponta, só andando em frente
##   _chegadas    e vai da calçada aos primeiros degraus de cada subida, e volta
##
## Uso: godot --headless --fixed-fps 60 --path . res://tests/paths_test.tscn -- [casos] [detalhes]

const CASES := ["_chao", "_livre", "_calcadas", "_escadarias", "_chegadas"]
const PATCH := 100.0             # carrega o mapa por quadrados deste tamanho (m)
const STEP_UP := 0.45            # desnível entre a linha e o chão que uma pessoa vence sem tropeçar
const BLOCKED := 1.0             # trecho dentro de alguma coisa que já não é "passar rente a um poste" (m)

var _space: PhysicsDirectSpaceState3D


func _ready() -> void:
	tag = "caminhos"
	await _run_cases(CASES)


## Vai carregando o mapa em volta de cada nó da rede, sem voltar ao mesmo lugar, e chama `visit(nó)` em cada um.
func _walk_map(kinds: Array, visit: Callable) -> void:
	_space = world.get_world_3d().direct_space_state
	var g := world.layout.ped
	var patches := {}
	for id in g.node_count():
		if kinds.is_empty() or g.kinds[id] in kinds:
			var p := g.position(id)
			var key := Vector2i(floori(p.x / PATCH), floori(p.z / PATCH))
			patches.get_or_add(key, []).append(id)
	player.set_physics_process(false)
	for key: Vector2i in patches:
		var at := Vector3((key.x + 0.5) * PATCH, 0.0, (key.y + 0.5) * PATCH)
		player.global_position = at + Vector3(0, 160.0, 0)
		world.streamer.ensure_loaded(at)
		await get_tree().physics_frame
		await get_tree().physics_frame
		for id: int in patches[key]:
			visit.call(id)
	player.set_physics_process(true)


## Os trechos que saem de um nó, cada um uma vez só.
func _edges(id: int) -> Array:
	return Array(world.layout.ped.astar.get_point_connections(id)).filter(func(o: int) -> bool: return o > id)


func _spot(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]


func _chao() -> void:
	var g := world.layout.ped
	var bad := []
	var seen := [0]
	await _walk_map([PedGraph.Kind.HILL], func(id: int) -> void:
		var a := g.position(id)
		for other: int in _edges(id):
			if g.kinds[other] != PedGraph.Kind.HILL:
				continue
			var b := g.position(other)
			for k in 4:
				var p := a.lerp(b, k / 4.0)
				var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.2, 0), p - Vector3(0, 3.0, 0), 1))
				seen[0] += 1
				var gap := float(hit.position.y) - p.y if not hit.is_empty() else -9.0
				if absf(gap) > STEP_UP:
					bad.append([absf(gap), "%+.2f m em %s, trecho %d-%d" % [gap, _spot(p), id, other]]))
	bad.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	_check(int(seen[0]) > 1500, "só %d pontos do morro foram medidos" % seen[0])
	_check(bad.is_empty(), "chão fora do lugar em %d de %d pontos do morro: %s" % [bad.size(), seen[0],
		"; ".join(bad.slice(0, 200 if verbose else 5).map(func(e: Array) -> String: return e[1]))])


func _livre() -> void:
	var g := world.layout.ped
	var body := CapsuleShape3D.new()
	body.radius = 0.2
	body.height = 1.1
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1 | 32
	var bad := []
	var seen := [0]
	var bounds := world.layout.bounds.grow(-4.0)
	var barriers: Array[Rect2] = []                      # muro ou cerca é fina: de um lado ao outro não chega a 1 m dentro dela
	for y in world.layout.yards:
		for b in y.barriers:
			barriers.append(b.grow(-0.08))
	for w: Dictionary in world.layout.walls:             # e o muro do lado da quadra em que não passa rua
		barriers.append(Rect2(w.a, Vector2.ZERO).expand(w.b).grow(0.03))
	var walls := []
	await _walk_map([], func(id: int) -> void:
		var a := g.position(id)
		for other: int in _edges(id):
			var b := g.position(other)
			if not bounds.has_point(Vector2(a.x, a.z)) or not bounds.has_point(Vector2(b.x, b.z)):
				continue                                 # na borda do mapa há uma parede que não se vê
			seen[0] += 1
			for wall in barriers:
				var cut := WalkLines._clip(Vector2(a.x, a.z), Vector2(b.x, b.z), wall)
				if cut.x < cut.y:
					walls.append("de %s a %s" % [_spot(a), _spot(b)])
			var steps := maxi(1, ceili(a.distance_to(b) / 0.5))
			var run := 0
			var most := 0
			var at := a
			for k in steps + 1:
				var p := a.lerp(b, float(k) / steps)
				var y: Variant = WalkProbe.ground_y(_space, p)
				q.transform.origin = Vector3(p.x, (float(y) if y != null else p.y) + 1.1, p.z)
				run = run + 1 if not _space.intersect_shape(q, 1).is_empty() else 0
				if run > most:
					most = run
					at = p
			if most * 0.5 >= (0.5 if verbose else BLOCKED):
				bad.append([most * 0.5, "%.1f m em %s, trecho %d-%d de %s a %s" % [most * 0.5, _spot(at), id, other, _spot(a), _spot(b)]]))
	bad.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	_check(int(seen[0]) > 5000, "só %d trechos da rede foram percorridos" % seen[0])
	_check(barriers.size() > 30, "só %d muros e cercas de quadra no mapa" % barriers.size())
	_check(walls.is_empty(), "%d trechos atravessam um muro ou uma cerca: %s" % [walls.size(), "; ".join(walls.slice(0, 12))])
	_check(bad.is_empty(), "%d de %d trechos atravessam alguma coisa: %s" % [bad.size(), seen[0],
		"; ".join(bad.slice(0, 300 if verbose else 6).map(func(e: Array) -> String: return e[1]))])


func _calcadas() -> void:
	var turned := 0
	for loop in world.layout.walk_loops:
		var pts: PackedVector3Array = loop.points
		var n := pts.size()
		_check((loop.room as PackedFloat32Array).size() == n and (loop.sides as PackedVector3Array).size() == n,
			"a linha da quadra em %s tem %d pontos e as larguras não batem" % [_spot(pts[0]), n])
		turned += 1 if n > 4 else 0
		for i in (n if loop.closed else n - 1):
			var a := pts[i]
			var b := pts[(i + 1) % n]
			for solid in world.layout.solids:
				_check(not WalkLines._crosses(Vector2(a.x, a.z), Vector2(b.x, b.z), solid),
					"a linha da calçada entre %s e %s passa por dentro de algo em %s" % [_spot(a), _spot(b), solid])
			if loop.has("block"):
				var block: Rect2 = world.layout.blocks[int(loop.block)].rect
				_check(block.has_point(Vector2(b.x, b.z)) and world.layout.lot_at(b.x, b.z).is_empty(),
					"a linha da calçada sai da calçada em %s" % _spot(b))
	_check(turned > 0, "nenhuma calçada dá a volta em nada, nem na banca do Nonato")


func _escadarias() -> void:
	traffic.enabled = false
	session.crowd.enabled = false
	var stick := BotStick.new(player)
	for path: Dictionary in world.layout.favela.paths:
		if path.branch:
			continue
		var pts: PackedVector3Array = path.points
		for up: bool in [true, false]:
			var line := pts.duplicate()
			if not up:
				line.reverse()
			await _follow(stick, line.slice(1), "%s, %s" % [path.name, "subindo" if up else "descendo"])
	stick.drop()
	session.crowd.enabled = true


## Da calçada aos primeiros degraus de cada subida, e de volta à calçada: a rede liga as duas coisas, e quem mora ali passa.
func _chegadas() -> void:
	traffic.enabled = false
	session.crowd.enabled = false
	var g := world.layout.ped
	var stick := BotStick.new(player)
	var seen := 0
	for foot in g.node_count():
		if g.kinds[foot] != PedGraph.Kind.HILL:
			continue
		var links := Array(g.astar.get_point_connections(foot))
		var steps: Array = links.filter(func(o: int) -> bool: return g.kinds[o] == PedGraph.Kind.HILL and g.groups[o] == g.groups[foot])
		for walk: int in links.filter(func(o: int) -> bool: return g.kinds[o] == PedGraph.Kind.WALK):
			var line := PackedVector3Array([g.position(walk), g.position(foot)])
			if not steps.is_empty():
				line.append(g.position(steps[0]))
			seen += 1
			for car in world.fleet.parked_near(line[0].lerp(line[1], 0.5), line[0].distance_to(line[1]) * 0.5 + 3.0):
				world.fleet.remove(car)                      # quem joga contorna um carro parado; o robô não sabe
			var place := "a subida que sai em %s" % _spot(g.position(foot))
			await _follow(stick, line, place)
			line.reverse()
			await _follow(stick, line, place + ", de volta")
	_check(seen >= 3, "só %d subidas chegam a uma calçada" % seen)
	stick.drop()
	session.crowd.enabled = true


## Põe Ventura no começo da linha e o faz andar por ela até o fim, só para a frente.
func _follow(stick: BotStick, line: PackedVector3Array, what: String) -> void:
	player.teleport(line[0] + Vector3(0, 0.3, 0), 0.0)
	world.streamer.ensure_loaded(line[0])
	await _seconds(0.4)
	var i := 1
	var stuck := 0.0
	var time := 0.0
	while i < line.size() and stuck < 4.0:
		var here := player.global_position
		if Vector2(line[i].x - here.x, line[i].z - here.z).length() < 0.9:
			i += 1
			stuck = 0.0
			continue
		stick.push(line[i] - here, STEP)
		stuck += STEP
		time += STEP
		await get_tree().physics_frame
		if verbose and int(stuck * 60.0) == 120:
			print("    parado em %s, indo para %s: %s" % [_spot(here), _spot(line[i]), " | ".join(range(player.get_slide_collision_count()).map(
				func(k: int) -> String: return "bate em %s, normal %s" % [_spot(player.get_slide_collision(k).get_position()), _spot(player.get_slide_collision(k).get_normal())]))])
	_check(i >= line.size(), "%s: Ventura parou em %s (ponto %d de %d, linha em %s)" % [what, _spot(player.global_position), i, line.size(),
		_spot(line[mini(i, line.size() - 1)])])
	if verbose:
		print("  %s: %d pontos em %.0f s" % [what, line.size(), time])
