class_name CarPeople
extends RefCounted
## Gente dentro da malha do veículo: quem dirige e os passageiros do ônibus. Cada pessoa tem um lugar (UV.x; 0 = quem
## dirige) e cada pedaço, o que é (UV.y: Piece). O sombreador decide quem está lá e de que cor é cada um, pela placa
## (seat_person, em shaders/vehicle.gdshaderinc): a mesma malha serve para todos os carros, vazios ou não.
##
## `hip` = ponto do quadril, no espaço do carro (−Z para a frente).

enum Piece { SKIN, HAIR, SHIRT, PANTS }

const LEAN := 0.2                      # encosto (rad)
const HEAD := Vector3(0.074, 0.115, 0.092)


## Quem dirige, com as mãos no volante (`wheel`: eixo Y ao longo da coluna; `r` = raio do aro).
static func driver(mb: MeshBuilder, hip: Vector3, wheel: Transform3D, r: float, hero: bool) -> void:
	var p := Figure.new(0, hero, CarShell.Lamp.NONE)
	p.sit(hip, LEAN)
	for side: float in [-1.0, 1.0]:
		p.arm(side, wheel * Vector3(side * r * 0.98, 0.03, -0.05), 0.11)
	mb.append_builder(p.mb)


## Passageiro sentado, com as mãos no colo.
static func passenger(mb: MeshBuilder, seat: int, hip: Vector3, hero: bool) -> void:
	var p := Figure.new(seat, hero, CarShell.Lamp.INSIDE)
	p.sit(hip, LEAN * 0.6)
	for side: float in [-1.0, 1.0]:
		p.arm(side, hip + Vector3(side * 0.05, 0.13, -0.27), 0.08)
	mb.append_builder(p.mb)


## Passageiro em pé, segurando a barra em `hold`. `yaw`: para que lado está virado.
static func standing(mb: MeshBuilder, seat: int, feet: Vector3, yaw: float, hold: Vector3, hero: bool) -> void:
	var p := Figure.new(seat, hero, CarShell.Lamp.INSIDE)
	p.stand(feet, yaw)
	var side := signf((p.turn.inverse() * (hold - feet)).x + 0.001)
	p.arm(side, hold, 0.02)
	p.arm(-side, feet + p.turn * Vector3(-side * 0.24, 0.86, -0.04), 0.03)
	mb.append_builder(p.mb)


class Figure:
	var mb := MeshBuilder.new()
	var turn := Basis.IDENTITY
	var _seat := 0.0
	var _uv2 := Vector2.ZERO
	var _seg := 7
	var _neck := Vector3.ZERO
	var _up := Vector3.UP

	func _init(seat: int, hero: bool, lamp: int) -> void:
		_seat = seat
		_uv2 = Vector2(lamp, CarShell.Moves.PERSON)
		_seg = 10 if hero else 7

	func sit(hip: Vector3, lean: float) -> void:
		_up = Vector3(0, cos(lean), sin(lean))
		_torso(hip)
		for side: float in [-1.0, 1.0]:
			var knee := hip + Vector3(side * 0.11, 0.07, -0.43)
			_limb(hip + Vector3(side * 0.085, 0.0, -0.02), knee, 0.088, 0.062, Piece.PANTS)
			_limb(knee, knee + Vector3(0.0, -0.4, -0.07), 0.058, 0.045, Piece.PANTS)

	func stand(feet: Vector3, yaw: float) -> void:
		turn = Basis(Vector3.UP, yaw)
		_up = Vector3.UP
		var hip := feet + Vector3(0, 0.9, 0)
		_torso(hip)
		for side: float in [-1.0, 1.0]:
			_limb(hip + turn * Vector3(side * 0.09, 0.0, 0.0), feet + turn * Vector3(side * 0.11, 0.04, 0.0), 0.085, 0.05, Piece.PANTS)

	## Tronco, pescoço, cabeça e cabelo.
	func _torso(hip: Vector3) -> void:
		var rings := [[-0.06, 0.15, 0.115], [0.06, 0.165, 0.12], [0.2, 0.152, 0.112], [0.36, 0.185, 0.122], [0.46, 0.186, 0.108], [0.525, 0.11, 0.075], [0.55, 0.05, 0.05]]
		_loft(hip, rings, Piece.SHIRT)
		_neck = hip + _up * 0.45
		_limb(hip + _up * 0.53, hip + _up * 0.64, 0.05, 0.045, Piece.SKIN)
		var head := hip + _up * 0.6 + turn * Vector3(0, 0.125, -0.03)
		_ball(Transform3D(turn, head), HEAD, PI, PI, Piece.SKIN)
		_ball(Transform3D(turn, head + turn * Vector3(0, 0.004, 0.006)), HEAD * 1.1, 0.85, 2.15, Piece.HAIR)

	## Braço de manga curta, do ombro até a mão em `hand`; o cotovelo cai `drop` e abre um pouco.
	func arm(side: float, hand: Vector3, drop: float) -> void:
		var shoulder := _neck + turn * Vector3(side * 0.185, 0.0, 0.0)
		var elbow := shoulder.lerp(hand, 0.5) + turn * Vector3(side * 0.06, -drop, 0.02)
		_limb(shoulder, elbow, 0.055, 0.045, Piece.SHIRT)
		_limb(elbow, hand, 0.04, 0.03, Piece.SKIN)
		_ball(Transform3D(turn, hand), Vector3(0.036, 0.045, 0.045), PI, PI, Piece.SKIN)

	func _color(piece: int) -> Color:
		return Color(1, 1, 1, CarShell.FABRIC if piece != Piece.SKIN else CarShell.PLASTIC)

	func _limb(a: Vector3, b: Vector3, ra: float, rb: float, piece: int) -> void:
		var n := mb.verts.size()
		mb.add_tube(a, b, ra, rb, 5 if _seg < 10 else 8, _color(piece), _uv2)
		for i in range(n, mb.verts.size()):
			mb.uvs[i] = Vector2(_seat, piece)

	func _loft(at: Vector3, rings: Array, piece: int) -> void:
		var x := turn.x
		var z := x.cross(_up)
		var start := mb.verts.size()
		for r: Array in rings:
			for i in _seg + 1:
				var a := TAU * i / _seg
				var d := x * cos(a) * float(r[1]) + z * sin(a) * float(r[2])
				mb._push(at + _up * float(r[0]) + d, (x * cos(a) / float(r[1]) + z * sin(a) / float(r[2])).normalized(), _color(piece), Vector2(_seat, piece), _uv2)
		_stitch(start, rings.size() - 1, _seg)

	## Elipsoide do topo até o ângulo `front` na testa e `back` na nuca (PI = inteiro).
	func _ball(xf: Transform3D, r: Vector3, front: float, back: float, piece: int) -> void:
		var rings := 6 if _seg >= 10 else 4
		var start := mb.verts.size()
		for k in rings + 1:
			for i in _seg + 1:
				var a := TAU * i / _seg
				var t := lerpf(front, back, 0.5 + 0.5 * sin(a)) * k / rings
				var d := Vector3(cos(a) * sin(t), cos(t), sin(a) * sin(t))
				mb._push(xf * (d * r), (xf.basis * (d / r)).normalized(), _color(piece), Vector2(_seat, piece), _uv2)
		_stitch(start, rings, _seg)

	## Une anéis seguidos de `seg` + 1 vértices, virados para fora.
	func _stitch(start: int, rings: int, seg: int) -> void:
		for k in rings:
			for i in seg:
				var a := start + k * (seg + 1) + i
				var b := a + seg + 1
				var n := (mb.verts[a + 1] - mb.verts[a]).cross(mb.verts[b] - mb.verts[a])
				if n.length_squared() < 1e-14:
					n = (mb.verts[b + 1] - mb.verts[a]).cross(mb.verts[b] - mb.verts[a])
				if n.dot(mb.normals[a] + mb.normals[b]) > 0.0:
					mb.indices.append_array([a, b, a + 1, a + 1, b, b + 1])
				else:
					mb.indices.append_array([a, a + 1, b, a + 1, b + 1, b])
