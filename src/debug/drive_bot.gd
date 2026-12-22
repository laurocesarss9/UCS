class_name DriveBot
extends RefCounted
## Robô ao volante, para testes e fotos: segue a malha das ruas (RoadNetwork) até um lugar, com os mesmos
## comandos de quem joga (Driving.autopilot). Não olha sinal nem trânsito, a não ser que `wait` mande parar.

var driving: Driving
var cruise := 13.0                      # m/s
var wait: Callable                      # () -> bool: verdadeiro = pare
var path := PackedVector3Array()
var done := true
var stuck := 0.0                        # segundos tentando andar sem sair do lugar

var _i := 0


func _init(d: Driving) -> void:
	driving = d


## Traça o caminho até a rua mais perto de `to`. Falso se não houver.
func go(net: RoadNetwork, to: Vector3) -> bool:
	var car := driving.car
	var front := -car.global_transform.basis.z
	var a := net.nearest(car.global_position, front)
	var b := net.nearest(to)
	if a.is_empty() or b.is_empty():
		return false
	var legs := net.route(a.lane, b.lane)
	if legs.is_empty():
		return false
	var pts := PackedVector3Array()
	for k in legs.size():
		var l := legs[k]
		var s0: float = a.s + 6.0 if k == 0 else 0.0
		var s1: float = b.s if k == legs.size() - 1 else l.length
		# mudança de faixa: sai no meio de uma e entra adiante na outra
		if k + 1 < legs.size() and (legs[k + 1] == l.left or legs[k + 1] == l.right):
			s1 = clampf(s0 + 4.0, 0.0, l.length * 0.5)
		if k > 0 and (legs[k - 1] == l.left or legs[k - 1] == l.right):
			s0 = minf(l.length * 0.5 + 12.0, l.length)
		var s := s0
		while s < s1:
			pts.append(l.at(s))
			s += 1.5
		pts.append(l.at(maxf(s0, s1)))
	follow(pts)
	return true


func follow(points: PackedVector3Array) -> void:
	path = points
	done = path.size() < 2
	_i = 0
	stuck = 0.0


func tick(delta: float) -> void:
	var car := driving.car
	if done or car == null or not driving.is_driving():
		driving.autopilot = {"accel": 0.0, "steer": 0.0, "handbrake": true}
		return
	var p := car.global_position
	while _i < path.size() - 1 and _flat(path[_i + 1] - p) < _flat(path[_i] - p) + 0.05:
		_i += 1
	var v := car.speed
	# ponto de mira à frente, e a menor velocidade que as curvas até lá pedem
	var aim := _ahead(3.4 + maxf(v, 0.0) * 0.42)
	var limit := cruise
	var prev := (path[mini(_i + 1, path.size() - 1)] - path[_i]).normalized()
	var run := 0.0
	for k in range(_i + 1, path.size() - 1):
		var d := path[k + 1] - path[k]
		run += d.length()
		if run > 6.0 + v * v * 0.09:
			break
		var bend := absf(prev.signed_angle_to(d.normalized(), Vector3.UP)) / maxf(d.length(), 0.3)
		prev = d.normalized()
		if bend > 0.02:
			limit = minf(limit, sqrt(3.6 / bend + run * 6.0))
	var left := _flat(path[path.size() - 1] - p)
	limit = minf(limit, sqrt(maxf(left - 2.0, 0.0) * 5.0) + 0.6)
	if wait.is_valid() and wait.call():
		limit = 0.0
	if _i >= path.size() - 2 and left < 3.5:
		done = true
	var to := car.global_transform.affine_inverse() * aim
	var steer := clampf(atan2(to.x, -to.z) * 2.6, -1.0, 1.0)
	var accel := clampf((limit - v) * 0.45, -1.0, 1.0)
	if limit < 0.3 and v < 0.4:
		accel = 0.0
	stuck = stuck + delta if v < 0.5 and accel > 0.2 else 0.0
	driving.autopilot = {"accel": accel, "steer": steer, "handbrake": limit < 0.3 and v < 0.6}


func stop() -> void:
	done = true
	driving.autopilot = {}


func _ahead(dist: float) -> Vector3:
	var run := 0.0
	for k in range(_i, path.size() - 1):
		run += path[k].distance_to(path[k + 1])
		if run >= dist:
			return path[k + 1]
	return path[path.size() - 1]


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
