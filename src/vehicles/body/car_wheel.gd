class_name CarWheel
extends RefCounted
## Roda: pneu de ombros arredondados, aro, raios, cubo e disco de freio. Centrada na origem, com a face de
## fora para +X. Num MultiMesh as quatro rodas ficam dentro da malha do carro (ver CarBody.merge_wheel).

const STYLES := ["liga", "estrela", "calota", "aco", "pesado"]


## `level`: 0 = de perto, 1 = média distância, 2 = de longe.
static func build(mb: MeshBuilder, xf: Transform3D, radius: float, width: float, style: String, level: int, uv2: Vector2 = Vector2.ZERO) -> void:
	var axis := xf * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3.ZERO)      # Y do torno → +X da roda
	var h := width * 0.5
	var rim := radius * (0.66 if style != "aco" else 0.62)
	var rubber := CarShell.look(CarShell.Mat.RUBBER)
	var seg: int = [28, 14, 8][level]
	if level == 2:
		h += 0.045           # de longe não há caixa de roda: a roda salta da lateral
		mb.add_lathe(axis, [Vector2(radius, -h), Vector2(radius, h), Vector2(rim, h)], seg, rubber, uv2)
		_disc(mb, axis, rim, h, seg, Color(0.42, 0.43, 0.45, CarShell.METAL), uv2)
		return
	if level == 1:
		mb.add_lathe(axis, [Vector2(rim, -h), Vector2(radius, -h + 0.03), Vector2(radius, h - 0.03), Vector2(radius * 0.94, h), Vector2(rim, h)], seg, rubber, uv2)
		_disc(mb, axis, rim, h - 0.035, seg, CarShell.look(CarShell.Mat.DARK), uv2)
	else:
		mb.add_lathe(axis, [Vector2(rim, -h), Vector2(radius * 0.93, -h), Vector2(radius * 0.975, -h + 0.012), Vector2(radius, -h + 0.035),
			Vector2(radius, h - 0.035), Vector2(radius * 0.975, h - 0.012), Vector2(radius * 0.93, h), Vector2(rim * 1.06, h + 0.002),
			Vector2(rim, h - 0.006)], seg, rubber, uv2)
		# sulcos do piso
		for k: float in [-0.3, 0.0, 0.3]:
			mb.add_lathe(axis, [Vector2(radius + 0.0006, k * width - 0.004), Vector2(radius + 0.0006, k * width + 0.004)], seg, Color(0.02, 0.02, 0.02, CarShell.MATTE), uv2)
		# o fundo do aro e o disco de freio
		mb.add_lathe(axis, [Vector2(rim, h - 0.006), Vector2(rim * 0.95, h - 0.012), Vector2(rim * 0.9, -h * 0.2)], seg, Color(0.34, 0.35, 0.36, CarShell.METAL), uv2)
		_disc(mb, axis, rim * 0.9, -h * 0.2, seg, CarShell.look(CarShell.Mat.DARK), uv2)
		_disc(mb, axis, rim * 0.72, h * 0.05, seg, Color(0.5, 0.49, 0.47, CarShell.METAL), uv2)
	var alloy := Color(0.62, 0.63, 0.65, CarShell.METAL)
	match style:
		"liga":
			_spokes(mb, xf, 5, rim, h, 0.085, 0.05, alloy, uv2, level)
			if level == 0:
				_spokes(mb, xf, 5, rim, h - 0.006, 0.03, 0.03, Color(0.3, 0.31, 0.32, CarShell.METAL), uv2, level, 0.5)
		"estrela":
			_spokes(mb, xf, 7, rim, h, 0.055, 0.04, alloy.darkened(0.55), uv2, level)
		"calota":
			mb.add_lathe(axis, [Vector2(rim, h - 0.004), Vector2(rim * 0.86, h + 0.01), Vector2(rim * 0.3, h + 0.016), Vector2(0.0, h + 0.017)], seg,
				Color(0.55, 0.56, 0.58, CarShell.PLASTIC), uv2)
			_vents(mb, xf, 9, rim * 0.62, h + 0.0145, rim * 0.09, uv2)
		"aco":
			mb.add_lathe(axis, [Vector2(rim, h - 0.004), Vector2(rim * 0.84, h - 0.03), Vector2(rim * 0.5, h - 0.012), Vector2(rim * 0.3, h + 0.01), Vector2(0.0, h + 0.012)], seg,
				Color(0.13, 0.13, 0.14, CarShell.METAL), uv2)
			_vents(mb, xf, 8, rim * 0.7, h - 0.018, rim * 0.08, uv2)
		"pesado":         # caminhão e ônibus: disco claro e fundo, cubo saltado e dez porcas
			var steel := Color(0.56, 0.57, 0.58, CarShell.METAL)
			mb.add_lathe(axis, [Vector2(rim, h - 0.004), Vector2(rim * 0.93, h - 0.05), Vector2(rim * 0.62, h - 0.062), Vector2(rim * 0.44, h - 0.02), Vector2(rim * 0.4, h - 0.02)], seg, steel, uv2)
			mb.add_lathe(axis, [Vector2(rim * 0.4, h - 0.02), Vector2(rim * 0.36, h + 0.03), Vector2(rim * 0.24, h + 0.045), Vector2(0.0, h + 0.05)], seg,
				Color(0.2, 0.2, 0.21, CarShell.METAL), uv2)
			_vents(mb, xf, 10, rim * 0.76, h - 0.054, rim * 0.075, uv2)
			for k in 10 if level == 0 else 0:
				var r := xf * Transform3D(Basis(Vector3.RIGHT, TAU * (k + 0.5) / 10.0), Vector3.ZERO)
				mb.add_lathe(r * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(h - 0.03, rim * 0.52, 0.0)),
					[Vector2(0.018, -0.02), Vector2(0.016, 0.024), Vector2(0.0, 0.026)], 6, Color(0.36, 0.36, 0.37, CarShell.METAL), uv2)
	if level == 0 and style != "pesado":
		mb.add_lathe(axis, [Vector2(rim * 0.22, h - 0.02), Vector2(rim * 0.2, h + 0.012), Vector2(0.0, h + 0.016)], 12,
			alloy if style in ["liga", "estrela"] else Color(0.3, 0.3, 0.31, CarShell.METAL), uv2)


## Raios que vão do cubo ao aro, mais largos na ponta de fora.
static func _spokes(mb: MeshBuilder, xf: Transform3D, count: int, rim: float, face: float, wide: float, narrow: float, col: Color,
		uv2: Vector2, level: int, turn: float = 0.0) -> void:
	for k in count:
		var a := TAU * (k + turn) / count
		var r := xf * Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO)
		var r0 := rim * 0.12
		var r1 := rim * 0.97
		var f0 := face + 0.004
		var f1 := face - 0.012
		var a0 := r * Vector3(f0, r0, -narrow * 0.5)
		var a1 := r * Vector3(f0, r0, narrow * 0.5)
		var b0 := r * Vector3(f1, r1, -wide * 0.5)
		var b1 := r * Vector3(f1, r1, wide * 0.5)
		var n := (r.basis * Vector3(1.0, 0.04, 0.0)).normalized()
		mb.add_quad(a0, a1, b1, b0, n, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, uv2)
		if level > 0:
			continue
		var d := r.basis * Vector3(-0.03, 0, 0)
		var side := r.basis * Vector3(0, 0, 1)
		mb.add_quad(a1, b1, b1 + d, a1 + d, side, col.darkened(0.25), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, uv2)
		mb.add_quad(a0, b0, b0 + d, a0 + d, -side, col.darkened(0.25), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, uv2)


## Furos escuros em volta (calota e roda de aço).
static func _vents(mb: MeshBuilder, xf: Transform3D, count: int, at: float, face: float, size: float, uv2: Vector2) -> void:
	for k in count:
		var r := xf * Transform3D(Basis(Vector3.RIGHT, TAU * k / count), Vector3.ZERO)
		var n := r.basis * Vector3.RIGHT
		mb.add_quad(r * Vector3(face, at - size, -size * 0.55), r * Vector3(face, at - size, size * 0.55), r * Vector3(face, at + size, size * 0.8),
			r * Vector3(face, at + size, -size * 0.8), n, CarShell.look(CarShell.Mat.DARK), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, uv2)


static func _disc(mb: MeshBuilder, axis: Transform3D, r: float, h: float, seg: int, col: Color, uv2: Vector2) -> void:
	mb.add_lathe(axis, [Vector2(r, h), Vector2(0.0, h)], seg, col, uv2)
