class_name StationBuilder
extends RefCounted
## O atendimento da delegacia: balcão com guichê, fileiras de cadeiras, mesas com computador, arquivos, e a divisória
## com o corredor da custódia. A sala vem do InteriorBuilder; aqui entram a mobília e os lugares de cada um.
##
## Referencial da sala: origem no meio da porta, x para a direita de quem olha para fora, z para dentro. Os lugares
## ficam em layout.anchors, com o prefixo do lote: balcao (quem atende), atendimento (quem é atendido), inspetor, entrada
## e o caminho de quem fica sob custódia: corredor, custodia (diante da porta) e custodia_dentro (atrás dela).

const K_MATTE := Materials.K_MATTE
const K_PLASTIC := Materials.K_PLASTIC
const K_PAINT := Materials.K_PAINT
const K_METAL := Materials.K_METAL
const K_GLASS := Materials.K_GLASS
const K_EMISSIVE := Materials.K_EMISSIVE

const COUNTER := Vector2(5.55, 6.2)        # o balcão, em z
const SPLIT := 4.3                         # a divisória do corredor, em x
const LOCKUP_X := 5.95                     # o meio da porta da custódia, em x
const DADO := 1.15                         # altura da barra pintada
const LIGHT := Color(0.9, 0.96, 1.0)
const SEATS := [Vector2(1, 0), Vector2(3, 0), Vector2(0, 1), Vector2(2, 1), Vector2(4, 1)]        # cadeiras em que alguém pode estar (nº, fileira)

const BLUE := Color(0.24, 0.34, 0.46, K_PAINT)
const STEEL := Color(0.62, 0.64, 0.66, K_METAL)
const DARK := Color(0.12, 0.13, 0.15, K_PLASTIC)
const WOOD := Color(0.46, 0.34, 0.23, K_MATTE)
const PAPER := Color(0.93, 0.92, 0.87, K_MATTE)


static func furnish(layout: CityLayout, batcher: CellBatcher, lot: Dictionary, floor_y: float, room_h: float) -> void:
	var id: String = lot.special_id
	var room: Rect2 = lot.room
	var door: Dictionary = lot.door
	var at := Util.vec2(door.pos)
	var fr := Transform3D(Basis(Vector3.UP, PI), Vector3(at.x, floor_y, room.end.y))
	var r := ShopBuilder.R.new(fr, batcher.mb("interior@" + id, fr.origin), batcher)
	var hw := room.size.x * 0.5
	var d := room.size.y
	_front(r, float(door.width))
	_walls(r, hw, d, float(door.width))
	_counter(r, hw)
	_office(r, hw, d)
	_corridor(r, hw, d)
	_lockup(r, d + InteriorBuilder.T, d + InteriorBuilder.T + (lot.annex as Rect2).size.y, room_h)
	_waiting(r, hw)
	for seat: Vector2 in SEATS:                     # quem espera a vez (Crowd)
		var facing := fr.basis * Vector3.BACK
		layout.ambient_spots.append({"pos": fr * Vector3(-hw + 1.27 + seat.x * 0.54, 0.0, 1.75 + seat.y * 1.6), "yaw": CityLayout.yaw_from_dir(facing),
			"pose": "sit", "district": lot.district})
	for k in 3:
		for j in 2:
			var x := lerpf(-hw + 2.4, hw - 2.4, k * 0.5)
			var z := 2.6 + j * 4.8
			r.light(x - 0.9, z - 0.15, x + 0.9, z + 0.15, room_h, LIGHT)
	var spots := {"entrada": [Vector3(0, 0, 1.4), 1.0], "atendimento": [Vector3(0.4, 0, 4.75), 1.0], "balcao": [Vector3(0.4, 0, 6.85), -1.0],
		"inspetor": [Vector3(5.2, 0, 7.4), -1.0], "corredor": [Vector3(LOCKUP_X, 0, 5.4), 1.0], "custodia": [Vector3(LOCKUP_X, 0, d - 0.7), 1.0],
		"custodia_dentro": [Vector3(LOCKUP_X, 0, d + 2.4), 1.0]}
	for k: String in spots:
		var facing := Vector3(0, 0, spots[k][1])
		layout.anchors[id + ":" + k] = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(fr.basis * facing)), fr * (spots[k][0] as Vector3))


## A entrada: marquise, luz azul de plantão e as folhas da porta abertas para dentro.
static func _front(r: ShopBuilder.R, door_w: float) -> void:
	var out := -InteriorBuilder.T
	r.ext_box(Vector3(-2.3, 2.92, out - 1.5), Vector3(2.3, 3.06, out), Color(0.8, 0.79, 0.76, K_MATTE))
	r.ext_box(Vector3(-2.32, 2.9, out - 1.54), Vector3(2.32, 3.1, out - 1.5), Color(0.12, 0.23, 0.43, K_PAINT))
	r.ext_box(Vector3(-0.5, 2.87, out - 0.9), Vector3(0.5, 2.92, out - 0.7), Color(0.75, 0.87, 1.0, K_EMISSIVE), Vector2(2.6, 0.6))
	for s: float in [-1.0, 1.0]:
		var x := s * 1.85
		r.ext_box(Vector3(x - 0.09, 2.2, out - 0.16), Vector3(x + 0.09, 2.56, out), Color(0.2, 0.42, 1.0, K_EMISSIVE), Vector2(3.0, 1.2))
		r.ext_box(Vector3(x - 0.11, 2.56, out - 0.18), Vector3(x + 0.11, 2.6, out), DARK)
		r.ext_box(Vector3(x - 0.11, 2.16, out - 0.18), Vector3(x + 0.11, 2.2, out), DARK)
		# folha aberta para dentro, encostada ao batente
		var h := s * (door_w * 0.5 + 0.03)
		for b: Array in [[Vector3(h - 0.025, 0.04, 0.0), Vector3(h + 0.025, 2.6, 0.07)], [Vector3(h - 0.025, 0.04, 1.13), Vector3(h + 0.025, 2.6, 1.2)],
				[Vector3(h - 0.025, 0.04, 0.0), Vector3(h + 0.025, 0.22, 1.2)], [Vector3(h - 0.025, 2.5, 0.0), Vector3(h + 0.025, 2.6, 1.2)],
				[Vector3(h - 0.04, 1.0, 1.0), Vector3(h + 0.04, 1.3, 1.04)]]:
			r.box(b[0], b[1], STEEL)
		r.solid(Vector3(h - 0.03, 0, 0), Vector3(h + 0.03, 2.6, 1.2))
	r.sign("24 HORAS", Vector3(0, 2.72, out - 1.52), Vector3.FORWARD, 1.5, 0.3, Color(1, 1, 1), Color(0.12, 0.23, 0.43))
	r.sign("VAGA EXCLUSIVA · VIATURAS", Vector3(3.9, 1.9, out - 0.02), Vector3.FORWARD, 2.2, 0.42, Color(1, 1, 1), Color(0.55, 0.12, 0.1))


## Barra pintada até a cintura, com friso, como em toda repartição.
static func _walls(r: ShopBuilder.R, hw: float, d: float, door_w: float) -> void:
	var col := Color(0.55, 0.66, 0.7, K_PLASTIC)
	var trim := Color(0.3, 0.4, 0.46, K_PAINT)
	var half := door_w * 0.5
	for b: Array in [[Vector3(-hw, 0, d - 0.02), Vector3(LOCKUP_X - 0.59, DADO, d), Vector3.FORWARD], [Vector3(LOCKUP_X + 0.59, 0, d - 0.02), Vector3(hw, DADO, d), Vector3.FORWARD],
			[Vector3(-hw, 0, 0), Vector3(-hw + 0.02, DADO, d), Vector3.RIGHT], [Vector3(hw - 0.02, 0, 0), Vector3(hw, DADO, d), Vector3.LEFT],
			[Vector3(-hw, 0, 0), Vector3(-half, DADO, 0.02), Vector3.BACK], [Vector3(half, 0, 0), Vector3(hw, DADO, 0.02), Vector3.BACK]]:
		r.box(b[0], b[1], col)
		# friso e rodapé, um pouco para fora da barra
		var wall := AABB(b[0], (b[1] as Vector3) - (b[0] as Vector3))
		wall = wall.expand(wall.position + (b[2] as Vector3) * 0.03) if (b[2] as Vector3).x + (b[2] as Vector3).z < 0.0 else wall.expand(wall.end + (b[2] as Vector3) * 0.01)
		for y: Array in [[DADO, DADO + 0.05], [0.0, 0.1]]:
			r.box(Vector3(wall.position.x, y[0], wall.position.z), Vector3(wall.end.x, y[1], wall.end.z), trim)


## Balcão de atendimento, de parede a corredor, com vidro no guichê e a cancela de quem trabalha ali.
static func _counter(r: ShopBuilder.R, hw: float) -> void:
	var x0 := -hw
	var x1 := SPLIT - 1.0
	r.block(Vector3(x0, 0, COUNTER.x + 0.08), Vector3(x1, 1.02, COUNTER.y), BLUE)
	r.box(Vector3(x0, 1.02, COUNTER.x), Vector3(x1 + 0.04, 1.07, COUNTER.y + 0.04), Color(0.82, 0.82, 0.8, K_PLASTIC))
	r.box(Vector3(x0, 0, COUNTER.x + 0.06), Vector3(x1, 0.12, COUNTER.x + 0.08), DARK)
	for k in 6:                                   # frisos verticais na frente do balcão
		var x := lerpf(x0 + 0.9, x1 - 0.5, k / 5.0)
		r.box(Vector3(x, 0.12, COUNTER.x + 0.065), Vector3(x + 0.03, 1.02, COUNTER.x + 0.08), BLUE.darkened(0.3))
	# o guichê é o trecho livre entre duas divisórias baixas
	for x: float in [-0.75, 1.55]:
		r.box(Vector3(x - 0.02, 1.07, COUNTER.x + 0.1), Vector3(x + 0.02, 1.62, COUNTER.y - 0.02), Color(0.72, 0.76, 0.77, K_PAINT))
		r.box(Vector3(x - 0.03, 1.62, COUNTER.x + 0.08), Vector3(x + 0.03, 1.66, COUNTER.y), STEEL)
	# em cima dele: livro de registro, garrafa de café, porta-canetas, bandeja de papéis
	r.box(Vector3(-0.35, 1.07, COUNTER.x + 0.12), Vector3(0.1, 1.11, COUNTER.x + 0.44), Color(0.3, 0.12, 0.1, K_MATTE))
	r.box(Vector3(-0.33, 1.11, COUNTER.x + 0.14), Vector3(0.08, 1.12, COUNTER.x + 0.42), PAPER)
	r.cyl(Vector3(1.2, 1.07, COUNTER.x + 0.42), 0.06, 0.05, 0.26, 10, Color(0.62, 0.1, 0.1, K_PLASTIC))
	r.cyl(Vector3(1.2, 1.33, COUNTER.x + 0.42), 0.035, 0.035, 0.04, 8, DARK)
	for k in 3:
		r.cyl(Vector3(1.36 + k * 0.07, 1.07, COUNTER.x + 0.38), 0.025, 0.032, 0.06, 8, Color(0.95, 0.95, 0.95, K_PLASTIC))
	r.box(Vector3(2.3, 1.07, COUNTER.x + 0.38), Vector3(2.65, 1.17, COUNTER.x + 0.62), DARK)
	r.box(Vector3(2.33, 1.17, COUNTER.x + 0.4), Vector3(2.62, 1.19, COUNTER.x + 0.6), PAPER)
	# cancela baixa entre o balcão e a divisória
	r.block(Vector3(x1 + 0.06, 0.25, COUNTER.y - 0.12), Vector3(SPLIT - 0.04, 0.98, COUNTER.y - 0.06), WOOD)
	r.box(Vector3(x1 + 0.06, 0.98, COUNTER.y - 0.14), Vector3(SPLIT - 0.04, 1.01, COUNTER.y - 0.04), STEEL)
	r.sign("ATENDIMENTO · GUICHÊ 1", Vector3(0.4, 2.55, COUNTER.x + 0.28), Vector3.FORWARD, 2.6, 0.34, Color(1.0, 0.78, 0.3), Color(0.06, 0.07, 0.08))
	for x: float in [-0.7, 1.5]:
		r.box(Vector3(x - 0.01, 2.7, COUNTER.x + 0.29), Vector3(x + 0.01, 3.4, COUNTER.x + 0.31), STEEL)


## Atrás do balcão: duas mesas com computador, arquivos de aço, prateleira de pastas e mural.
static func _office(r: ShopBuilder.R, hw: float, d: float) -> void:
	for c: Vector2 in [Vector2(-4.7, 8.0), Vector2(-1.7, 8.25)]:
		r.block(Vector3(c.x - 0.75, 0.7, c.y - 0.36), Vector3(c.x + 0.75, 0.75, c.y + 0.36), WOOD.lightened(0.12))
		for s: float in [-1.0, 1.0]:
			r.box(Vector3(c.x + s * 0.7 - 0.03, 0, c.y - 0.32), Vector3(c.x + s * 0.7 + 0.03, 0.7, c.y + 0.32), Color(0.75, 0.75, 0.73, K_PAINT))
		r.box(Vector3(c.x - 0.7, 0.28, c.y - 0.3), Vector3(c.x + 0.7, 0.7, c.y - 0.27), Color(0.75, 0.75, 0.73, K_PAINT))
		# monitor de costas para o balcão, teclado e papéis
		r.box(Vector3(c.x - 0.27, 0.87, c.y - 0.2), Vector3(c.x + 0.27, 1.2, c.y - 0.17), DARK)
		r.box(Vector3(c.x - 0.25, 0.89, c.y - 0.17), Vector3(c.x + 0.25, 1.18, c.y - 0.165), Color(0.35, 0.55, 0.75, K_EMISSIVE), Vector2(0.9, 0.9))
		r.box(Vector3(c.x - 0.04, 0.75, c.y - 0.2), Vector3(c.x + 0.04, 0.88, c.y - 0.16), DARK)
		r.box(Vector3(c.x - 0.22, 0.75, c.y + 0.02), Vector3(c.x + 0.22, 0.77, c.y + 0.16), DARK)
		r.box(Vector3(c.x + 0.34, 0.75, c.y - 0.12), Vector3(c.x + 0.6, 0.81, c.y + 0.18), PAPER)
		_office_chair(r, Vector3(c.x + 0.1, 0, c.y + 0.75))
	# arquivos de aço
	for k in 5:
		var x := -hw + 0.12 + k * 0.52
		r.box(Vector3(x, 0, d - 0.62), Vector3(x + 0.48, 1.36, d - 0.04), Color(0.52, 0.56, 0.53, K_PAINT))
		for j in 4:
			r.box(Vector3(x + 0.03, 0.08 + j * 0.32, d - 0.635), Vector3(x + 0.45, 0.37 + j * 0.32, d - 0.62), Color(0.58, 0.62, 0.59, K_PAINT))
			r.box(Vector3(x + 0.18, 0.27 + j * 0.32, d - 0.65), Vector3(x + 0.3, 0.29 + j * 0.32, d - 0.635), STEEL)
	r.solid(Vector3(-hw + 0.1, 0, d - 0.64), Vector3(-hw + 2.75, 1.36, d - 0.04))
	# pastas na prateleira
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	var cols: Array[Color] = [Color(0.16, 0.26, 0.42), Color(0.5, 0.14, 0.12), Color(0.2, 0.36, 0.26), Color(0.7, 0.62, 0.42), Color(0.24, 0.24, 0.26)]
	for lv in 3:
		var y := 0.5 + lv * 0.48
		r.box(Vector3(-4.2, y - 0.03, d - 0.36), Vector3(-0.6, y, d - 0.03), STEEL.darkened(0.2))
		var x := -4.15
		while x < -0.75:
			var w := rng.randf_range(0.05, 0.09)
			var c: Color = cols[rng.randi() % cols.size()]
			if rng.randf() < 0.9:
				r.front(Vector3(x, y, d - 0.32), Vector3(x + w, y + rng.randf_range(0.29, 0.34), d - 0.05), Color(c.r, c.g, c.b, K_MATTE), Vector3.FORWARD)
			x += w + 0.006
	r.solid(Vector3(-4.2, 0, d - 0.36), Vector3(-0.6, 1.8, d - 0.03))
	# mural de cortiça com avisos
	r.box(Vector3(0.6, 1.2, d - 0.05), Vector3(3.6, 2.35, d - 0.02), Color(0.62, 0.46, 0.3, K_MATTE))
	for k in 11:
		var px := 0.75 + (k % 6) * 0.47 + rng.randf_range(-0.04, 0.04)
		var py := 1.3 + int(k / 6.0) * 0.52 + rng.randf_range(-0.03, 0.03)
		var c: Color = [PAPER, Color(0.95, 0.9, 0.6), Color(0.75, 0.86, 0.95)][rng.randi() % 3]
		r.box(Vector3(px, py, d - 0.06), Vector3(px + rng.randf_range(0.22, 0.32), py + rng.randf_range(0.3, 0.42), d - 0.05), Color(c.r, c.g, c.b, K_MATTE))
	_fan(r, Vector3(-3.2, 3.4, 7.6))


## Divisória com grade no alto, o corredor e a porta da custódia.
static func _corridor(r: ShopBuilder.R, hw: float, d: float) -> void:
	var z0 := COUNTER.y - 0.2
	r.block(Vector3(SPLIT - 0.05, 0, z0), Vector3(SPLIT + 0.05, 1.2, d), Color(0.72, 0.76, 0.77, K_PAINT))
	r.solid(Vector3(SPLIT - 0.05, 1.2, z0), Vector3(SPLIT + 0.05, 2.36, d))
	r.box(Vector3(SPLIT - 0.06, 1.2, z0), Vector3(SPLIT + 0.06, 1.25, d), STEEL)
	r.box(Vector3(SPLIT - 0.04, 2.3, z0), Vector3(SPLIT + 0.04, 2.36, d), STEEL)
	var z := z0 + 0.02
	while z < d:
		r.box(Vector3(SPLIT - 0.012, 1.25, z - 0.012), Vector3(SPLIT + 0.012, 2.3, z + 0.012), STEEL)
		z += 0.14
	r.sign("CUSTÓDIA", Vector3(LOCKUP_X, 2.48, d - 0.02), Vector3.FORWARD, 1.3, 0.28, Color(1, 1, 1), Color(0.12, 0.2, 0.32))
	for x: float in [LOCKUP_X - 0.59, LOCKUP_X + 0.53]:            # moldura de aço da porta (a folha é um Door)
		r.box(Vector3(x, 0, d - 0.05), Vector3(x + 0.06, 2.22, d), STEEL.darkened(0.25))
	r.box(Vector3(LOCKUP_X - 0.59, 2.16, d - 0.05), Vector3(LOCKUP_X + 0.59, 2.22, d), STEEL.darkened(0.25))
	# banco de alvenaria de quem espera sob custódia
	r.block(Vector3(hw - 0.5, 0, 1.3), Vector3(hw - 0.02, 0.46, 4.9), Color(0.7, 0.71, 0.69, K_MATTE))
	r.box(Vector3(hw - 0.52, 0.46, 1.28), Vector3(hw - 0.02, 0.5, 4.92), Color(0.42, 0.44, 0.46, K_PLASTIC))


## Atrás da porta: o corredor da custódia, fechado no fim por uma grade.
static func _lockup(r: ShopBuilder.R, z0: float, z1: float, room_h: float) -> void:
	var x0 := LOCKUP_X - 0.8
	var x1 := LOCKUP_X + 0.8
	for s: Array in [[x0, x0 + 0.02], [x1 - 0.02, x1]]:
		r.box(Vector3(s[0], 0, z0), Vector3(s[1], DADO, z1), Color(0.5, 0.58, 0.62, K_PLASTIC))
	var z := z1 - 0.25
	r.box(Vector3(x0, 0, z1 - 0.03), Vector3(x1, 2.5, z1), Color(0.16, 0.18, 0.2, K_MATTE))
	var x := x0 + 0.06
	while x < x1:
		r.box(Vector3(x - 0.012, 0, z - 0.012), Vector3(x + 0.012, 2.4, z + 0.012), STEEL.darkened(0.2))
		x += 0.12
	for y: float in [0.1, 1.05, 2.36]:
		r.box(Vector3(x0, y, z - 0.02), Vector3(x1, y + 0.05, z + 0.02), STEEL.darkened(0.2))
	r.solid(Vector3(x0, 0, z - 0.03), Vector3(x1, 2.5, z + 0.03))
	r.light(LOCKUP_X - 0.12, z0 + 0.7, LOCKUP_X + 0.12, z0 + 2.1, room_h, LIGHT)


## Quem veio registrar uma ocorrência espera sentado: fileiras de cadeiras, TV, bebedouro e avisos.
static func _waiting(r: ShopBuilder.R, hw: float) -> void:
	for row in 2:
		var z := 1.75 + row * 1.6
		var x0 := -hw + 1.0
		var x1 := x0 + 2.72
		r.box(Vector3(x0, 0.34, z - 0.03), Vector3(x1, 0.4, z + 0.03), STEEL.darkened(0.3))
		for s: float in [x0 + 0.3, x1 - 0.3]:
			r.box(Vector3(s - 0.03, 0, z - 0.03), Vector3(s + 0.03, 0.34, z + 0.03), STEEL.darkened(0.3))
			r.box(Vector3(s - 0.03, 0, z - 0.24), Vector3(s + 0.03, 0.04, z + 0.24), STEEL.darkened(0.3))
		for k in 5:
			var x := x0 + 0.03 + k * 0.54
			var c := Color(0.13, 0.28, 0.5, K_PLASTIC)
			r.box(Vector3(x, 0.4, z - 0.21), Vector3(x + 0.48, 0.44, z + 0.22), c)
			r.box(Vector3(x, 0.52, z - 0.27), Vector3(x + 0.48, 0.88, z - 0.23), c)
			r.box(Vector3(x + 0.2, 0.4, z - 0.25), Vector3(x + 0.28, 0.55, z - 0.21), STEEL.darkened(0.3))
		r.solid(Vector3(x0, 0, z - 0.27), Vector3(x1, 0.44, z + 0.22))
	# TV presa no alto, virada para as cadeiras
	r.box(Vector3(-hw + 0.02, 2.05, 4.0), Vector3(-hw + 0.12, 2.75, 5.2), DARK)
	r.box(Vector3(-hw + 0.12, 2.1, 4.06), Vector3(-hw + 0.13, 2.7, 5.14), Color(0.35, 0.5, 0.62, K_EMISSIVE), Vector2(1.0, 0.9))
	# bebedouro e copos
	r.block(Vector3(-hw + 0.1, 0, 0.35), Vector3(-hw + 0.45, 1.0, 0.7), Color(0.9, 0.9, 0.9, K_PLASTIC))
	r.cyl(Vector3(-hw + 0.275, 1.0, 0.525), 0.13, 0.13, 0.36, 12, Color(0.5, 0.75, 0.95, K_GLASS))
	r.cyl(Vector3(-hw + 0.62, 0, 0.5), 0.14, 0.17, 0.42, 10, DARK)
	# vaso com espada-de-são-jorge ao lado da porta
	var p := Vector3(1.75, 0, 0.42)
	r.cyl(p, 0.17, 0.22, 0.36, 10, Color(0.6, 0.3, 0.2, K_MATTE))
	r.b.cylinder_shape(r.fr * p, 0.22, 0.9)
	for k in 9:
		var a := TAU * k / 9.0
		var o := Vector3(cos(a), 0, sin(a)) * (0.05 + 0.05 * float(k % 3))
		r.m.add_tube(r.fr * (p + o + Vector3(0, 0.34, 0)), r.fr * (p + o * 2.1 + Vector3(0, 0.8 + 0.09 * float(k % 4), 0)), 0.03, 0.004, 4,
			Color(0.16, 0.36, 0.18, K_MATTE))
	# avisos na parede da frente e do lado
	r.sign("RETIRE SUA SENHA", Vector3(-hw + 1.7, 1.75, 0.02), Vector3.BACK, 1.3, 0.3, Color(1, 1, 1), Color(0.12, 0.2, 0.32))
	r.sign("TODA PESSOA PRESA TEM DIREITO A FALAR COM A FAMÍLIA", Vector3(hw - 0.02, 1.85, 3.1), Vector3.LEFT, 2.6, 0.42, Color(0.12, 0.14, 0.18), Color(0.94, 0.93, 0.88))
	r.sign("ACHADOS E PERDIDOS: SALA 2", Vector3(3.4, 1.7, 0.02), Vector3.BACK, 1.6, 0.3, Color(0.12, 0.14, 0.18), Color(0.94, 0.88, 0.6))
	_fan(r, Vector3(-2.6, 3.4, 2.9))


static func _office_chair(r: ShopBuilder.R, at: Vector3) -> void:
	r.cyl(at, 0.24, 0.05, 0.08, 5, DARK)
	r.cyl(at + Vector3(0, 0.08, 0), 0.03, 0.03, 0.36, 6, STEEL)
	r.block(at + Vector3(-0.23, 0.44, -0.22), at + Vector3(0.23, 0.51, 0.22), Color(0.2, 0.22, 0.26, K_MATTE))
	r.box(at + Vector3(-0.2, 0.62, 0.2), at + Vector3(0.2, 1.05, 0.25), Color(0.2, 0.22, 0.26, K_MATTE))
	r.box(at + Vector3(-0.03, 0.5, 0.21), at + Vector3(0.03, 0.66, 0.24), STEEL)


static func _fan(r: ShopBuilder.R, c: Vector3) -> void:
	r.box(c + Vector3(-0.03, -0.42, -0.03), c + Vector3(0.03, 0, 0.03), STEEL)
	r.box(c + Vector3(-0.75, -0.46, -0.07), c + Vector3(0.75, -0.43, 0.07), Color(0.88, 0.88, 0.85, K_PLASTIC))
	r.box(c + Vector3(-0.07, -0.46, -0.75), c + Vector3(0.07, -0.43, 0.75), Color(0.88, 0.88, 0.85, K_PLASTIC))
