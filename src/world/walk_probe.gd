class_name WalkProbe
extends RefCounted
## Perguntas simples à física para quem se move a pé fora das rotas prontas (fuga, passagem na
## calçada, volta ao caminho): onde está o chão e se dá para ir em linha reta.

const MASK := 1 | 8 | 32            # cenário, veículos e objetos
const RADIUS := 0.28
const SLIM := 0.2                   # de quem já está encostado em alguma coisa: passa rente a ela
const LOW := 0.46                   # obstáculos mais baixos que isso são degrau, não parede
const HIGH := 1.68

static var _shapes: Dictionary = {}


static func shape(radius: float = RADIUS) -> CapsuleShape3D:
	if not _shapes.has(radius):
		var c := CapsuleShape3D.new()
		c.radius = radius
		c.height = HIGH - LOW
		_shapes[radius] = c
	return _shapes[radius]


## Altura do chão físico debaixo de um ponto (null sem chão por perto).
static func ground_y(space: PhysicsDirectSpaceState3D, p: Vector3) -> Variant:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.9, 0), p + Vector3(0, -1.6, 0), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else null


## Dá para ir andando em linha reta de `a` a `b`? Nada no caminho e chão contínuo, sem degrau alto.
## Quem começa encostado numa parede ou num banco passa rente; quem está dentro de alguma coisa pode sair dali: o
## corpo físico em que está não conta (e ele pode ser a quadra inteira, por isso só em último caso). Os corpos de `but`
## também não contam.
static func clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, but: Array[RID] = []) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.transform = Transform3D(Basis.IDENTITY, a + Vector3(0, (LOW + HIGH) * 0.5, 0))
	q.collision_mask = MASK
	q.exclude = but
	var touching: Array[RID] = []
	for radius: float in [RADIUS, SLIM]:
		q.shape = shape(radius)
		touching.clear()
		for hit: Dictionary in space.intersect_shape(q, 4):
			touching.append(hit["rid"])
		if touching.is_empty():
			break
	q.exclude = touching + but
	q.motion = b - a
	var r := space.cast_motion(q)
	if r.is_empty() or r[0] < 1.0:
		return false
	var n := maxi(1, int(Vector2(b.x - a.x, b.z - a.z).length() / 1.5))
	var last := a.y
	for k in range(1, n + 1):
		var p := a.lerp(b, float(k) / n)
		var y: Variant = ground_y(space, p)
		if y == null or absf(float(y) - p.y) > 0.45 or absf(float(y) - last) > 1.2:
			return false
		last = float(y)
	return true


## Como ir a pé de `a` a `b`, aqui perto: reto ou com um desvio só, contornando o que estiver no meio (um carro parado, uma
## árvore, a quina de um muro). Vazio se nem assim dá: aí o caminho é o das calçadas (PedGraph).
static func way(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> PackedVector3Array:
	if clear(space, a, b):
		return PackedVector3Array([b])
	var along := b - a
	var side := Vector3(-along.z, 0.0, along.x).normalized()
	var best := PackedVector3Array()
	var least := INF
	for t: float in [0.5, 0.25, 0.75]:
		for off: float in [1.4, -1.4, 2.8, -2.8, 5.0, -5.0, 8.0, -8.0]:
			var mid := a + along * t + side * off
			var length := a.distance_to(mid) + mid.distance_to(b)
			if length >= least or length > a.distance_to(b) * 1.6 + 2.0:
				continue
			var y: Variant = ground_y(space, mid)
			if y == null:
				continue
			mid.y = float(y)
			if clear(space, a, mid) and clear(space, mid, b):
				least = length
				best = PackedVector3Array([mid, b])
	return best
