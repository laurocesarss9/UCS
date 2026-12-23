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
## corpo físico em que está não conta (e ele pode ser a quadra inteira, por isso só em último caso).
static func clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.transform = Transform3D(Basis.IDENTITY, a + Vector3(0, (LOW + HIGH) * 0.5, 0))
	q.collision_mask = MASK
	var touching: Array[RID] = []
	for radius: float in [RADIUS, SLIM]:
		q.shape = shape(radius)
		touching.clear()
		for hit: Dictionary in space.intersect_shape(q, 4):
			touching.append(hit["rid"])
		if touching.is_empty():
			break
	q.exclude = touching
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
