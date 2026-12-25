class_name CarPeople
extends RefCounted
## Gente dentro da malha do veículo: quem dirige e os passageiros do ônibus. Cada pessoa tem um lugar (UV.x; 0 = quem
## dirige) e cada pedaço, o que é (UV.y: Piece). O sombreador decide quem está lá e de que cor é cada um, pela placa
## (seat_person, em shaders/vehicle.gdshaderinc): a mesma malha serve para todos os carros, vazios ou não.
##
## `hip` = ponto do quadril, no espaço do carro (−Z para a frente).

enum Piece { SKIN, HAIR, SHIRT, PANTS, HELMET, VISOR }

const LEAN := 0.2                      # encosto (rad)
const HEAD := Vector3(0.074, 0.115, 0.092)
const LEG := Vector2(0.44, 0.42)       # coxa e canela
const BONE := 0.1                      # UV.x da perna que vai ao chão: lugar + isto × (1 coxa, 2 canela, 3 bota)
const HEEL := 0.1                      # do chão ao tornozelo, com a moto parada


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


## Quem vai na moto, de capacete: as mãos nos punhos `grip` e os pés nas pedaleiras `peg` (os do lado direito). Não há
## lataria em volta: `fine` arredonda juntas e membros.
static func rider(mb: MeshBuilder, hip: Vector3, grip: Vector3, peg: Vector3, lean: float, fine: bool) -> void:
	var p := Figure.new(0, fine, CarShell.Lamp.NONE)
	p.ride(hip, peg, lean, fine)
	for side: float in [-1.0, 1.0]:
		p.arm(side, Vector3(grip.x * side, grip.y, grip.z), 0.07, fine)
	mb.append_builder(p.mb)


## As juntas da perna de quem vai na moto, com o pé na pedaleira `peg`: quadril, joelho e tornozelo.
static func riding_leg(hip: Vector3, peg: Vector3, side: float) -> PackedVector3Array:
	var from := hip + Vector3(side * 0.09, -0.01, -0.03)
	var ankle := Vector3(peg.x * side, peg.y + 0.09, peg.z + 0.03)
	return PackedVector3Array([from, bend(from, ankle, LEG.x, LEG.y, Vector3(side * 0.35, 0.25, -1.0)), ankle])


## Parada, a perna esquerda desce ao chão: o movimento da coxa, da canela e da bota, desde a pedaleira (o sombreador o
## faz aos poucos, conforme a moto para).
static func foot_down(hip: Vector3, peg: Vector3) -> Array[Transform3D]:
	var up := riding_leg(hip, peg, -1.0)
	var from := up[0] + Vector3(-0.02, -0.04, 0.0)
	var fall := from.y - HEEL
	var reach := (LEG.x + LEG.y - 0.005) ** 2 - fall * fall - 0.07 * 0.07
	var ankle := Vector3(from.x - minf(sqrt(maxf(reach, 0.0)), 0.25), HEEL, from.z - 0.07)
	var knee := bend(from, ankle, LEG.x, LEG.y, Vector3(-0.35, 0.25, -1.0))
	var out: Array[Transform3D] = []
	for part: Array in [[up[0], up[1], from, knee], [up[1], up[2], knee, ankle]]:
		var turn := Basis(Quaternion(((part[1] as Vector3) - part[0]).normalized(), ((part[3] as Vector3) - part[2]).normalized()))
		out.append(Transform3D(turn, (part[2] as Vector3) - turn * (part[0] as Vector3)))
	out.append(Transform3D(Basis.IDENTITY, ankle - up[2]))
	return out


## A junta entre `a` e `b` com ossos de `l1` e `l2` metros, dobrada para o lado de `way`.
static func bend(a: Vector3, b: Vector3, l1: float, l2: float, way: Vector3) -> Vector3:
	var d := b - a
	var len := clampf(d.length(), 0.05, l1 + l2 - 0.005)
	var along := d.normalized()
	var x := (l1 * l1 - l2 * l2 + len * len) / (2.0 * len)
	var out := (way - along * way.dot(along)).normalized()
	return a + along * x + out * sqrt(maxf(l1 * l1 - x * x, 0.0))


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

	func ride(hip: Vector3, peg: Vector3, lean: float, joints: bool) -> void:
		_up = Vector3(0, cos(lean), -sin(lean))
		_torso(hip, true)
		for side: float in [-1.0, 1.0]:
			var leg := CarPeople.riding_leg(hip, peg, side)
			var start := mb.verts.size()
			_limb(leg[0], leg[1], 0.088, 0.062, Piece.PANTS)
			var shin := mb.verts.size()
			_limb(leg[1], leg[2], 0.06, 0.045, Piece.PANTS)
			if joints:
				_ball(Transform3D(Basis.IDENTITY, leg[1]), Vector3.ONE * 0.064, PI, PI, Piece.PANTS)
			var boot := mb.verts.size()
			_limb(leg[2] + Vector3(0, -0.04, 0.05), leg[2] + Vector3(0, -0.055, -0.15), 0.045, 0.04, Piece.VISOR)
			if side < 0.0:
				for i in range(start, mb.verts.size()):
					mb.uvs[i].x = _seat + BONE * (1 if i < shin else (2 if i < boot else 3))

	func stand(feet: Vector3, yaw: float) -> void:
		turn = Basis(Vector3.UP, yaw)
		_up = Vector3.UP
		var hip := feet + Vector3(0, 0.9, 0)
		_torso(hip)
		for side: float in [-1.0, 1.0]:
			_limb(hip + turn * Vector3(side * 0.09, 0.0, 0.0), feet + turn * Vector3(side * 0.11, 0.04, 0.0), 0.085, 0.05, Piece.PANTS)

	## Tronco, pescoço, cabeça e cabelo (ou capacete, com a cabeça erguida para a rua).
	func _torso(hip: Vector3, helmet: bool = false) -> void:
		var rings := [[-0.06, 0.15, 0.115], [0.06, 0.165, 0.12], [0.2, 0.152, 0.112], [0.36, 0.185, 0.122], [0.46, 0.186, 0.108], [0.525, 0.11, 0.075], [0.55, 0.05, 0.05]]
		_loft(hip, rings, Piece.SHIRT)
		_neck = hip + _up * 0.45
		_limb(hip + _up * 0.53, hip + _up * 0.64, 0.05, 0.045, Piece.SKIN)
		var head := hip + _up * 0.6 + turn * Vector3(0, 0.125, -0.03)
		if helmet:
			_ball(Transform3D(turn, head + Vector3(0, -0.012, 0.0)), Vector3(0.122, 0.148, 0.146), PI, PI, Piece.HELMET)
			_band(Transform3D(turn, head + Vector3(0, -0.012, 0.0)), Vector3(0.1245, 0.151, 0.149), Piece.VISOR)
			return
		_ball(Transform3D(turn, head), HEAD, PI, PI, Piece.SKIN)
		_ball(Transform3D(turn, head + turn * Vector3(0, 0.004, 0.006)), HEAD * 1.1, 0.85, 2.15, Piece.HAIR)

	## Braço de manga curta, do ombro até a mão em `hand`; o cotovelo cai `drop` e abre um pouco.
	func arm(side: float, hand: Vector3, drop: float, joints: bool = false) -> void:
		var shoulder := _neck + turn * Vector3(side * 0.185, 0.0, 0.0)
		var elbow := shoulder.lerp(hand, 0.5) + turn * Vector3(side * 0.06, -drop, 0.02)
		_limb(shoulder, elbow, 0.055, 0.045, Piece.SHIRT)
		_limb(elbow, hand, 0.04, 0.03, Piece.SKIN)
		if joints:
			_ball(Transform3D(turn, shoulder), Vector3.ONE * 0.058, PI, PI, Piece.SHIRT)
			_ball(Transform3D(turn, elbow), Vector3.ONE * 0.046, PI, PI, Piece.SHIRT)
		_ball(Transform3D(turn, hand), Vector3(0.036, 0.045, 0.045), PI, PI, Piece.SKIN)

	func _color(piece: int) -> Color:
		return Color(1, 1, 1, CarShell.FABRIC if piece in [Piece.HAIR, Piece.SHIRT, Piece.PANTS] else CarShell.PLASTIC)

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

	## Viseira: a faixa da frente do capacete.
	func _band(xf: Transform3D, r: Vector3, piece: int) -> void:
		var start := mb.verts.size()
		for k in 3:
			for i in 6:
				var a := lerpf(-PI * 0.87, -PI * 0.13, i / 5.0)
				var t := lerpf(1.12, 1.78, k / 2.0)
				var d := Vector3(cos(a) * sin(t), cos(t), sin(a) * sin(t))
				mb._push(xf * (d * r), (xf.basis * (d / r)).normalized(), _color(piece), Vector2(_seat, piece), _uv2)
		_stitch(start, 2, 5)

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
