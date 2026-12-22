class_name PlayerCover
extends RefCounted
## Cobertura do jogador. Encosta no obstáculo mais próximo: baixo (mureta, carro, caixote), fica
## agachado e levanta para mirar por cima; alto (parede, coluna, contêiner), fica de costas e sai
## pela quina mais perto para mirar. Desliza ao longo do obstáculo e se solta andando para longe.
##
## Só lê a física e devolve a velocidade desejada: quem move o corpo é o Player.

const MASK := 1 | 8 | 32
const REACH := 1.3                 # até onde o obstáculo é alcançado
const GAP := 0.44                  # do centro do corpo à parede
const LOW_Y := 0.5                 # um obstáculo tem de chegar pelo menos aqui
const HIGH_Y := 1.42               # e a partir daqui conta como parede alta
const SLIDE := 2.1                 # m/s ao longo do obstáculo
const STEP_OUT := 3.4              # m/s para sair e voltar da quina
const EDGE := 1.0                  # quina a até esta distância serve para espiar
const LEAVE_TIME := 0.2

var active := false
var high := false
var normal := Vector3.BACK         # da parede para fora
var side := 1.0                    # lado da quina por onde espia (+1 = +tangente)
var peeking := false
var angle_ok := true               # há por onde mirar daqui?

var _anchor := Vector3.ZERO        # posição encostada
var _out := Vector3.ZERO           # posição para mirar pela quina
var _leave := 0.0


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, MASK))


## Procura um obstáculo em volta, de preferência para onde o jogador olha ou anda.
## {pos, normal, high} ou vazio.
static func find(space: PhysicsDirectSpaceState3D, at: Vector3, prefer: Vector3) -> Dictionary:
	var best := {}
	var best_score := INF
	var from := at + Vector3(0, LOW_Y, 0)
	for i in 12:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		var hit := _ray(space, from, from + dir * REACH)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if absf(n.y) > 0.4:
			continue
		n = Vector3(n.x, 0.0, n.z).normalized()
		var d := from.distance_to(hit["position"])
		var score := d + (1.0 - prefer.dot(-n)) * 0.5 + (1.0 - dir.dot(-n)) * 0.6
		if score < best_score:
			best_score = score
			var p: Vector3 = hit["position"]
			best = {"pos": Vector3(p.x, at.y, p.z) + n * GAP, "normal": n}
	if best.is_empty():
		return {}
	best["high"] = _is_high(space, best.pos, best.normal)
	return best


static func _is_high(space: PhysicsDirectSpaceState3D, at: Vector3, n: Vector3) -> bool:
	var from := at + Vector3(0, HIGH_Y, 0)
	return not _ray(space, from, from - n * (GAP + 0.45)).is_empty()


func enter(found: Dictionary) -> void:
	active = true
	normal = found.normal
	high = found.high
	_anchor = found.pos
	peeking = false
	angle_ok = true
	_leave = 0.0


func leave() -> void:
	active = false
	peeking = false


func tangent() -> Vector3:
	return Vector3(-normal.z, 0.0, normal.x)


## Agachado agora? (obstáculo baixo e sem mirar)
func is_low() -> bool:
	return active and not high and not peeking


## Para onde o corpo olha encostado: baixo, para o obstáculo; alto, de costas para ele.
func facing_yaw() -> float:
	return CityLayout.yaw_from_dir(normal if high else -normal)


## Velocidade horizontal desejada. `wish` é a direção pedida (mundo), `look` a da câmera.
func velocity(space: PhysicsDirectSpaceState3D, at: Vector3, wish: Vector3, look: Vector3, aiming: bool, delta: float) -> Vector3:
	var t := tangent()
	if aiming:
		if not peeking:
			peeking = true
			_plan_peek(space, look)
		return _towards(at, _out, STEP_OUT, delta)
	if peeking:
		peeking = false
	# andar para longe solta
	if wish.dot(normal) > 0.55:
		_leave += delta
		if _leave > LEAVE_TIME:
			leave()
			return Vector3.ZERO
	else:
		_leave = 0.0
	var along := wish.dot(t)
	if absf(along) > 0.25:
		var ahead := _anchor + t * signf(along) * SLIDE * delta
		if _wall_at(space, ahead + t * signf(along) * 0.12) and not _blocked(space, ahead, t * signf(along)):
			_anchor = ahead
			high = _is_high(space, _anchor, normal)
	_anchor.y = at.y
	return _towards(at, _anchor, maxf(SLIDE * 1.3, STEP_OUT if at.distance_to(_anchor) > 0.25 else 0.0), delta)


func _towards(at: Vector3, to: Vector3, speed: float, delta: float) -> Vector3:
	var d := to - at
	d.y = 0.0
	if d.length() < 0.01:
		return Vector3.ZERO
	return d.normalized() * minf(speed, d.length() / maxf(delta, 0.001))


func _wall_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var from := p + Vector3(0, LOW_Y, 0)
	return not _ray(space, from, from - normal * (GAP + 0.3)).is_empty()


func _blocked(space: PhysicsDirectSpaceState3D, p: Vector3, dir: Vector3) -> bool:
	var from := p + Vector3(0, 0.8, 0)
	return not _ray(space, from, from + dir * 0.42).is_empty()


## De onde mirar: por cima do obstáculo baixo; pela quina mais perto do obstáculo alto.
func _plan_peek(space: PhysicsDirectSpaceState3D, look: Vector3) -> void:
	_out = _anchor
	angle_ok = true
	if not high:
		side = 1.0
		return
	var first := 1.0 if look.dot(tangent()) >= 0.0 else -1.0
	for s: float in [first, -first]:
		var off := _edge(space, s)
		if off >= 0.0:
			side = s
			_out = _anchor + tangent() * s * (off + 0.34)
			return
	angle_ok = false


## Distância até o fim da parede naquele lado (−1 se não houver quina perto ou não couber lá).
func _edge(space: PhysicsDirectSpaceState3D, s: float) -> float:
	var t := tangent() * s
	var k := 0.1
	while k <= EDGE:
		var p := _anchor + t * k
		if _blocked(space, _anchor + t * maxf(k - 0.2, 0.0), t):
			return -1.0
		if not _wall_at_height(space, p, HIGH_Y):
			return k
		k += 0.1
	return -1.0


func _wall_at_height(space: PhysicsDirectSpaceState3D, p: Vector3, y: float) -> bool:
	var from := p + Vector3(0, y, 0)
	return not _ray(space, from, from - normal * (GAP + 0.3)).is_empty()
