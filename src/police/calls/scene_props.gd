class_name SceneProps
extends RefCounted
## Objetos de cena dos chamados, gerados em código: caixa de som, bicicleta de entrega e tabuleiro
## de ambulante. Cada um é um corpo na camada de objetos (32), com colisão simples.


static func speaker() -> StaticBody3D:
	var mb := MeshBuilder.new()
	var shell := Color(0.06, 0.06, 0.07, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.29, 0.07, -0.21), Vector3(0.29, 1.06, 0.21), shell)
	mb.add_box(Vector3(-0.31, 1.02, -0.05), Vector3(0.31, 1.12, 0.05), Color(0.2, 0.2, 0.22, Materials.K_METAL))
	# alto-falantes: aro aceso e cone escuro, virados para −Z
	for c: Array in [[0.36, 0.215], [0.77, 0.17]]:
		var y: float = c[0]
		var r: float = c[1]
		mb.add_tube(Vector3(0, y, -0.209), Vector3(0, y, -0.222), r, r, 20, Color(0.95, 0.35, 0.1, Materials.K_EMISSIVE), Vector2(1.4, 1.4))
		mb.add_tube(Vector3(0, y, -0.21), Vector3(0, y, -0.23), r * 0.88, r * 0.86, 20, Color(0.03, 0.03, 0.035, Materials.K_MATTE))
		mb.add_tube(Vector3(0, y, -0.225), Vector3(0, y, -0.238), r * 0.34, r * 0.24, 12, Color(0.3, 0.31, 0.33, Materials.K_METAL))
	mb.add_tube(Vector3(0, 0.96, -0.208), Vector3(0, 0.96, -0.222), 0.05, 0.05, 12, Color(0.55, 0.56, 0.58, Materials.K_METAL))
	for sx: float in [-0.2, 0.2]:
		mb.add_tube(Vector3(sx - 0.03, 0.05, 0.12), Vector3(sx + 0.03, 0.05, 0.12), 0.055, 0.055, 10, Color(0.1, 0.1, 0.1, Materials.K_PLASTIC))
	return _body(mb, "CaixaDeSom", Vector3(0.6, 1.1, 0.44), Vector3(0, 0.55, 0))


## Bicicleta de entregador, deitada de lado (caiu).
static func bicycle() -> StaticBody3D:
	var mb := MeshBuilder.new()
	var frame := Color(0.12, 0.42, 0.62, Materials.K_PAINT)
	var tire := Color(0.05, 0.05, 0.05, Materials.K_MATTE)
	var steel := Color(0.6, 0.61, 0.63, Materials.K_METAL)
	var lay := Transform3D(Basis(Vector3.FORWARD, deg_to_rad(84.0)), Vector3(0, 0.06, 0))
	var p := func(x: float, y: float, z: float) -> Vector3: return lay * Vector3(x, y, z)
	for wz: float in [-0.52, 0.52]:
		var prev: Vector3 = p.call(0.0, 0.33 + 0.33, wz)
		for k in range(1, 19):
			var a := TAU * k / 18.0
			var q: Vector3 = p.call(0.0, 0.33 + 0.33 * cos(a), wz + 0.33 * sin(a))
			mb.add_tube(prev, q, 0.018, 0.018, 5, tire)
			if k % 3 == 0:
				mb.add_tube(p.call(0.0, 0.33, wz), q, 0.004, 0.004, 3, steel)
			prev = q
	var bb: Vector3 = p.call(0.0, 0.32, 0.08)
	var seat: Vector3 = p.call(0.0, 0.82, 0.24)
	var head: Vector3 = p.call(0.0, 0.8, -0.34)
	for t: Array in [[bb, seat], [bb, head], [seat, head], [bb, p.call(0.0, 0.33, 0.52)], [seat, p.call(0.0, 0.33, 0.52)],
			[head, p.call(0.0, 0.33, -0.52)], [head, p.call(0.0, 0.98, -0.31)]]:
		mb.add_tube(t[0], t[1], 0.018, 0.018, 6, frame)
	mb.add_tube(p.call(-0.27, 0.98, -0.31), p.call(0.27, 0.98, -0.31), 0.014, 0.014, 6, steel)
	mb.add_box_xf(lay * Transform3D(Basis.IDENTITY, Vector3(0, 0.87, 0.26)), Vector3(0.14, 0.05, 0.25), Color(0.08, 0.08, 0.08, Materials.K_PLASTIC))
	# caixa térmica solta no chão
	var box := Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.35, 0.21, 0.95))
	mb.add_box_xf(box, Vector3(0.42, 0.42, 0.42), Color(0.9, 0.45, 0.08, Materials.K_PLASTIC))
	mb.add_box_xf(box * Transform3D(Basis.IDENTITY, Vector3(0, 0.215, 0)), Vector3(0.44, 0.02, 0.44), Color(0.2, 0.2, 0.22, Materials.K_PLASTIC))
	return _body(mb, "Bicicleta", Vector3(1.0, 0.4, 1.6), Vector3(0.4, 0.2, 0.0))


## Tabuleiro de ambulante: cavalete, pano e mercadoria colorida.
static func stall(rng: RandomNumberGenerator, cloth: Color) -> StaticBody3D:
	var mb := MeshBuilder.new()
	var wood := Color(0.42, 0.3, 0.2, Materials.K_MATTE)
	cloth.a = Materials.K_MATTE
	for sx: float in [-0.55, 0.55]:
		mb.add_tube(Vector3(sx, 0.0, -0.22), Vector3(sx, 0.76, 0.18), 0.02, 0.02, 5, wood)
		mb.add_tube(Vector3(sx, 0.0, 0.22), Vector3(sx, 0.76, -0.18), 0.02, 0.02, 5, wood)
	mb.add_box(Vector3(-0.68, 0.76, -0.3), Vector3(0.68, 0.79, 0.3), wood)
	mb.add_box(Vector3(-0.7, 0.785, -0.32), Vector3(0.7, 0.8, 0.32), cloth)
	mb.add_box(Vector3(-0.7, 0.55, -0.325), Vector3(0.7, 0.8, -0.315), cloth)
	for k in 14:
		var h := rng.randf_range(0.05, 0.16)
		var x := -0.6 + 0.2 * (k % 7) + rng.randf_range(-0.02, 0.02)
		var z := -0.16 if k < 7 else 0.12
		mb.add_box(Vector3(x - 0.07, 0.8, z - 0.08), Vector3(x + 0.07, 0.8 + h, z + 0.08), Color.from_hsv(rng.randf(), 0.65, 0.85, Materials.K_PLASTIC))
	return _body(mb, "Tabuleiro", Vector3(1.4, 0.9, 0.64), Vector3(0, 0.45, 0))


## Cacos de farol e de lanterna espalhados no asfalto.
static func shards(rng: RandomNumberGenerator) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var tints := [Color(0.78, 0.83, 0.86, Materials.K_GLASS), Color(0.62, 0.05, 0.04, Materials.K_PLASTIC),
		Color(0.86, 0.42, 0.08, Materials.K_PLASTIC), Color(0.07, 0.07, 0.08, Materials.K_PLASTIC)]
	for k in 34:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 1.05
		var turn := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
		mb.add_box_xf(Transform3D(turn, Vector3(cos(a) * r, 0.012, sin(a) * r * 0.8)),
			Vector3(rng.randf_range(0.02, 0.1), 0.006, rng.randf_range(0.02, 0.07)), tints[rng.randi() % tints.size()])
	return mb.to_instance(Materials.get_material("prop"), "Cacos", false)


## Celular largado num banco, com a tela acesa.
static func phone() -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var lay := Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.12), Vector3.ZERO)
	mb.add_box_xf(lay, Vector3(0.078, 0.01, 0.16), Color(0.05, 0.05, 0.06, Materials.K_PLASTIC))
	mb.add_box_xf(lay * Transform3D(Basis.IDENTITY, Vector3(0, 0.006, 0)), Vector3(0.07, 0.002, 0.148), Color(0.55, 0.78, 0.95, Materials.K_EMISSIVE), Vector2(1.6, 1.6))
	return mb.to_instance(Materials.get_material("prop"), "Celular", false)


## Sacola de compras virada, com as laranjas soltas.
static func groceries(rng: RandomNumberGenerator) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	mb.add_box_xf(Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.FORWARD, 1.2), Vector3(-0.08, 0.1, 0.02)), Vector3(0.2, 0.3, 0.16), Color(0.72, 0.6, 0.42, Materials.K_MATTE))
	var fruit := SphereMesh.new()
	fruit.radius = 0.038
	fruit.height = 0.076
	fruit.radial_segments = 10
	fruit.rings = 6
	for k in 5:
		mb.add_primitive(fruit, Transform3D(Basis.IDENTITY, Vector3(rng.randf_range(0.0, 0.2), 0.04, rng.randf_range(-0.12, 0.14))), Color(0.93, 0.5, 0.08, Materials.K_PLASTIC))
	return mb.to_instance(Materials.get_material("prop"), "Compras", false)


static func _body(mb: MeshBuilder, id: String, size: Vector3, center: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = id
	b.collision_layer = 32
	b.collision_mask = 0
	b.add_child(mb.to_instance(Materials.get_material("prop"), "Malha"))
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = center
	b.add_child(cs)
	return b
