class_name RoadMover
extends RefCounted
## Um veículo visto de fora: onde está, para onde vai e quanto ocupa. Os dirigíveis (Vehicle) e os do trânsito
## (TrafficCar) se anunciam em `all`; pedestres e motoristas olham essa lista para desviar, esperar ou parar.

const BODY := 0.36                      # folga de uma pessoa ao passar rente à lataria (m)
const STILL := 0.8                      # mais devagar que isso, dá para contornar a pé (m/s)
const STOREY := 3.0                     # desnível a partir do qual já é outro andar: embaixo do elevado, dentro do túnel (m)

static var all: Array[RoadMover] = []

var owner: Object
var pos := Vector3.ZERO
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var half := Vector2(0.9, 2.2)           # meia largura e meio comprimento
var speed := 0.0                        # m/s para a frente (negativo: de ré)
var curve := 0.0                        # curvatura do caminho, 1/m (positiva: para a direita)
var loud := false                       # buzina ou sirene: percebido de mais longe


func _init(p_owner: Object, size: Vector2) -> void:
	owner = p_owner
	half = size


func show() -> void:
	if not all.has(self):
		all.append(self)


func hide() -> void:
	all.erase(self)


func put(xf: Transform3D, p_speed: float, p_curve: float = 0.0) -> void:
	pos = xf.origin
	fwd = Vector3(-xf.basis.z.x, 0.0, -xf.basis.z.z).normalized()
	right = Vector3(-fwd.z, 0.0, fwd.x)
	speed = p_speed
	curve = p_curve


func velocity() -> Vector3:
	return fwd * speed


## O ponto está no mesmo andar que este carro?
func on_level(p: Vector3) -> bool:
	return absf(p.y - pos.y) < STOREY


## Um ponto visto do carro: x = metros à direita, y = metros à frente do centro.
func local(p: Vector3) -> Vector2:
	var d := p - pos
	return Vector2(d.dot(right), d.dot(fwd))


func to_world(at: Vector2, y: float) -> Vector3:
	var p := pos + right * at.x + fwd * at.y
	return Vector3(p.x, y, p.z)


## Quanto o caminho do carro já se desviou para o lado a `ahead` metros daqui.
func bend(ahead: float) -> float:
	return clampf(curve * ahead * ahead * 0.5, -absf(ahead), absf(ahead))


## Distância de um ponto até a lataria, visto de cima (0 = encostado).
func gap(p: Vector3) -> float:
	var l := local(p).abs() - half
	return Vector2(maxf(l.x, 0.0), maxf(l.y, 0.0)).length()


## O ponto está debaixo ou colado neste carro?
func covers(p: Vector3, margin: float = BODY) -> bool:
	var l := local(p).abs()
	return l.x < half.x + margin and l.y < half.y + margin and absf(p.y - pos.y) < 2.2


static func near(p: Vector3, r: float) -> Array[RoadMover]:
	var out: Array[RoadMover] = []
	for m in all:
		var reach := r + m.half.y
		if m.pos.distance_squared_to(p) < reach * reach:
			out.append(m)
	return out


## Para onde andar em vez de `to` quando um destes carros, parado, fecha o caminho nos próximos `look` metros:
## a quina que dá a volta mais curta. Sem nada na frente, devolve o próprio `to`. Quem vai para junto de um deles (a porta,
## o lado de uma moto) chega tão perto quanto o lugar pede.
static func way_round(cars: Array[RoadMover], from: Vector3, to: Vector3, look: float = 2.6) -> Vector3:
	for m in cars:
		if absf(m.speed) > STILL or absf(m.pos.y - from.y) > 2.2:
			continue
		var a := m.local(from)
		var goal := m.local(to)
		var b := a + (goal - a).limit_length(look)
		var h := m.half + Vector2(BODY, BODY)
		var out := goal.abs() - m.half
		if out.x > 0.0 and out.x < BODY and absf(goal.y) < h.y:
			h.x = absf(goal.x) - 0.02
		elif out.y > 0.0 and out.y < BODY and absf(goal.x) < h.x:
			h.y = absf(goal.y) - 0.02
		if absf(a.x) < h.x and absf(a.y) < h.y:
			# espremido contra o carro: sai pela face mais próxima
			if h.x - absf(a.x) < h.y - absf(a.y):
				return m.to_world(Vector2(signf(a.x) * (h.x + 0.1), a.y), from.y)
			return m.to_world(Vector2(a.x, signf(a.y) * (h.y + 0.1)), from.y)
		if not _crosses(a, b, h):
			continue
		var best := Vector2.INF
		var cost := INF
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var c := Vector2(sx, sy) * (h + Vector2(0.08, 0.08))
				if a.distance_to(c) < 0.05 or _crosses(a, c, h):
					continue
				var rest := c.distance_to(goal) + (h.x + h.y if _crosses(c, goal, h) else 0.0)
				if a.distance_to(c) + rest < cost:
					cost = a.distance_to(c) + rest
					best = c
		if best != Vector2.INF:
			return m.to_world(best, from.y)
	return to


## O segmento a-b passa por dentro do retângulo de meias medidas `h`, centrado na origem?
static func _crosses(a: Vector2, b: Vector2, h: Vector2) -> bool:
	var d := b - a
	var lo := 0.0
	var hi := 1.0
	for i in 2:
		if absf(d[i]) < 0.0001:
			if absf(a[i]) >= h[i]:
				return false
			continue
		var t0 := (-h[i] - a[i]) / d[i]
		var t1 := (h[i] - a[i]) / d[i]
		lo = maxf(lo, minf(t0, t1))
		hi = minf(hi, maxf(t0, t1))
	return lo < hi - 0.0001
