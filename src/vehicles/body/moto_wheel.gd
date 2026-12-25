class_name MotoWheel
extends RefCounted
## Roda de moto: pneu de perfil redondo, aro, cubo, disco de freio e raios de arame ("raiada") ou de liga ("liga").
## Centrada na origem, com o eixo em X; vê-se dos dois lados.

const TYRE := 0.86                      # altura do pneu, em larguras


## `level`: 0 = de perto, 1 = média distância, 2 e 3 = de longe.
static func build(mb: MeshBuilder, at: Vector3, radius: float, width: float, style: String, level: int, uv2: Vector2 = Vector2.ZERO) -> void:
	var axis := Transform3D(Basis(Vector3.BACK, -PI * 0.5), at)          # Y do torno → +X da roda
	var rim := radius - width * TYRE
	var seg: int = [32, 18, 12, 8][level]
	var steps: int = [8, 5, 3, 2][level]
	var tyre: Array = []
	for k in steps + 1:
		var a := lerpf(-1.62, 1.62, float(k) / steps)
		tyre.append(Vector2(rim + (radius - rim) * maxf(cos(a), 0.0), width * 0.5 * sin(a)))
	SoftMesh.turn(mb, axis, tyre, seg, CarShell.look(CarShell.Mat.RUBBER), uv2)
	if level == 0:
		_tread(mb, axis, radius, width, style == "raiada", uv2)
	var alloy := Color(0.6, 0.61, 0.63, CarShell.METAL)
	var dark := Color(0.09, 0.09, 0.095, CarShell.METAL)
	var hoop := alloy if style == "raiada" else dark
	var h := width * 0.36
	if level >= 3:
		mb.add_lathe(axis, [Vector2(rim * 1.02, h), Vector2(rim * 0.86, h), Vector2(rim * 0.86, -h), Vector2(rim * 1.02, -h)], seg, hoop, uv2)
		return
	mb.add_lathe(axis, [Vector2(rim * 1.02, h), Vector2(rim * 0.95, h * 1.08), Vector2(rim * 0.91, h * 0.5), Vector2(rim * 0.91, -h * 0.5),
		Vector2(rim * 0.95, -h * 1.08), Vector2(rim * 1.02, -h)], seg, hoop, uv2)
	var hub := 0.05
	mb.add_lathe(axis, [Vector2(0.0, hub), Vector2(0.03, hub), Vector2(0.034, hub * 0.5), Vector2(0.024, 0.0), Vector2(0.034, -hub * 0.5), Vector2(0.03, -hub),
		Vector2(0.0, -hub)] if level == 0 else [Vector2(0.0, hub), Vector2(0.034, hub), Vector2(0.034, -hub), Vector2(0.0, -hub)], 12 if level == 0 else 6, alloy.darkened(0.3), uv2)
	if style == "raiada":
		_wires(mb, at, rim * 0.92, hub * 0.8, [36, 16, 8][level], [0.0021, 0.003, 0.005][level], alloy, uv2)
	else:
		_arms(mb, at, rim * 0.94, 5, width * 0.2, dark, uv2, level)
	if level > 1:
		return
	# disco do freio, do lado esquerdo
	var steel := Color(0.52, 0.52, 0.51, CarShell.METAL)
	var x := -hub - 0.012
	mb.add_lathe(axis, [Vector2(0.075, x - 0.002), Vector2(0.13, x - 0.002)], seg, steel, uv2)
	mb.add_lathe(axis, [Vector2(0.13, x + 0.002), Vector2(0.075, x + 0.002)], seg, steel, uv2)


## Desenho do piso: gomos altos no pneu de trilha; no de rua, sulcos em V.
static func _tread(mb: MeshBuilder, axis: Transform3D, radius: float, width: float, knobs: bool, uv2: Vector2) -> void:
	var rim := radius - width * TYRE
	var tone := Color(0.062, 0.062, 0.064, CarShell.RUBBER) if knobs else Color(0.018, 0.018, 0.018, CarShell.MATTE)
	var count := 34 if knobs else 30
	for k in count:
		var a := TAU * k / count
		for side: float in [-1.0, 1.0]:
			var tilt := side * (0.42 if knobs else 0.5)              # por onde o gomo fica no perfil redondo
			var b := a + (PI / count if side > 0.0 and knobs else 0.0)
			var out := Vector3(cos(b), 0.0, sin(b))
			var n := (out * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
			var p := out * (rim + (radius - rim) * cos(tilt)) + Vector3.UP * width * 0.5 * sin(tilt)
			var round := Vector3.UP.cross(out)
			var across := n.cross(round).normalized()
			if knobs:
				mb.add_box_xf(axis * Transform3D(Basis(round, n, -across), p + n * 0.002), Vector3(0.03, 0.012, width * 0.3), tone, uv2)
			else:
				var way := (across + round * 0.75 * side).normalized()
				mb.add_box_xf(axis * Transform3D(Basis(way, n, way.cross(n)), p), Vector3(width * 0.34, 0.0016, 0.006), tone, uv2)


## Raios de arame, cruzados, do cubo ao aro.
static func _wires(mb: MeshBuilder, at: Vector3, r: float, hub: float, count: int, thick: float, col: Color, uv2: Vector2) -> void:
	for k in count:
		var a := TAU * k / count
		var side := 1.0 if k % 2 == 0 else -1.0
		var lean := 0.34 * (1.0 if k % 4 < 2 else -1.0)
		var from := Vector3(side * hub, 0.032 * cos(a + lean * 2.2), 0.032 * sin(a + lean * 2.2))
		mb.add_tube(at + from, at + Vector3(side * 0.006, r * cos(a), r * sin(a)), thick, thick, 3, col, uv2)


## Raios de liga: cada um se abre em dois antes de chegar ao aro.
static func _arms(mb: MeshBuilder, at: Vector3, r: float, count: int, half: float, col: Color, uv2: Vector2, level: int) -> void:
	for k in count:
		var a := TAU * k / count
		var mid := Vector3(0.0, cos(a), sin(a)) * r * 0.5
		var seg := 6 if level == 0 else 4
		if level == 2:
			mb.add_tube(at, at + mid * 2.0, half * 0.9, half * 0.7, 3, col, uv2)
			continue
		mb.add_tube(at + mid * 0.12, at + mid, half * 0.95, half * 0.8, seg, col, uv2)
		for s: float in [-1.0, 1.0]:
			var b := a + s * 0.2
			mb.add_tube(at + mid * 0.96, at + Vector3(0.0, cos(b), sin(b)) * r, half * 0.72, half * 0.62, seg, col, uv2)
