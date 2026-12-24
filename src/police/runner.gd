class_name Runner
extends RefCounted
## Quem foge a pé. Escolhe caminhos da rede de pedestres que o afastem de quem vem atrás, corta
## esquinas quando dá para passar, dá um arranque quando quase é alcançado, cansa e tropeça no meio
## do povo. Só move a pessoa: quem decide quando acaba é a perseguição (Pursuit).
##
## O caminho é avaliado pelo tempo: um trecho em que o perseguidor (ou quem vem cortar o caminho, se estiver à vista)
## chegaria antes conta como perigo; esquinas contam a favor, porque tiram da vista. Bairro nenhum pesa na escolha.

const FAST := 6.2                        # m/s com fôlego
const SLOW := 4.1                        # m/s sem fôlego
const WORN := 2.8                        # m/s de quem insiste muito tempo sem fôlego
const WEAR_TIME := 24.0                  # segundos sem fôlego até chegar a isso
const STROLL := 1.35                     # andando no meio dos outros, depois de despistar
const BREATH_TIME := [16.0, 29.0]        # segundos correndo até esgotar (varia com idade e pessoa)
const RECOVER_TIME := 26.0               # andando, para recuperar tudo
const CUT_AHEAD := 12.0                  # até onde corta caminho em linha reta
const CUT_HILL := 4.5                    # nos becos do morro
const SIDESTEP := 2.4                    # desvia de uma árvore ou de um abrigo de ponto a esta distância (m)
const CANDIDATES := 15                   # destinos comparados em cada decisão...
const PER_TICK := 3                      # ...alguns por tique, para não pesar num quadro só
const SECOND_LOOK := 1.2                 # antes de se dar por encurralado, compara outros só para o lado contrário (rad)
const BURSTS := 2
const HELPER_SEEN := 26.0                # repara em quem corta o caminho até esta distância (m), se der para ver
const HELPER_LOOK := 0.25                # olha em volta a cada tanto (s)

var npc: NPC
var layout: CityLayout
var breath := 1.0                        # 1 inteiro, 0 esgotado
var cornered := false                    # todo caminho passa por quem persegue
var strolling := false                   # despistou: anda como quem não quer nada
var direction := Vector3.ZERO            # para onde vai agora

var _graph: PedGraph
var _rng := RandomNumberGenerator.new()
var _breath_time := 22.0
var _path := PackedVector3Array()
var _i := 0
var _hill := false
var _aim := Vector3.ZERO
var _aim_t := 0.0
var _todo := 0
var _again := false                      # está nessa segunda olhada
var _from := -1
var _best := PackedVector3Array()
var _best_score := -INF
var _best_danger := 0.0
var _check_t := 0.0
var _climb := 0.0
var _worn := 0.0                         # segundos correndo já sem fôlego
var _burst := 1.0                        # sai em disparada
var _bursts := 0
var _stumble := 0.0
var _jog := 0.0                          # segundos de trote antes de passar a andar
var _helper := Vector3.INF               # o segundo policial, enquanto o vê
var _look_t := 0.0


func _init(p_npc: NPC, p_layout: CityLayout, person: PersonFile) -> void:
	npc = p_npc
	layout = p_layout
	_graph = layout.ped
	_rng.seed = hash([person.seed, "corrida"])
	var fit := clampf(1.0 - (person.age - 20) / 45.0, 0.0, 1.0) * 0.7 + PersonFile.roll(person.seed, "folego") * 0.3
	_breath_time = lerpf(BREATH_TIME[0], BREATH_TIME[1], fit)
	_aim = npc.global_position


## Está correndo sem fôlego?
func is_spent() -> bool:
	return breath <= 0.02


## Trombou em alguém ou em alguma coisa.
func stumble(seconds: float = 0.55) -> void:
	_stumble = maxf(_stumble, seconds)


## Despistou: diminui o passo e se mistura.
func stroll() -> void:
	strolling = true
	_jog = 3.0
	_path = PackedVector3Array()


## Foi visto de novo.
func run_again() -> void:
	strolling = false
	breath = maxf(breath, 0.45)
	_bursts = maxi(_bursts - 1, 0)
	_path = PackedVector3Array()


## `helper`: onde está quem vem cortar o caminho (INF: ninguém).
func tick(delta: float, chaser: Vector3, helper: Vector3 = Vector3.INF) -> void:
	_look_out(delta, helper)
	if direction == Vector3.ZERO:
		direction = _away(chaser)        # o primeiro caminho já começa para o lado contrário
	_think(delta, chaser)
	_aim_t -= delta
	if _aim_t <= 0.0 or _flat(npc.global_position, _aim) < 0.5:
		_aim_t = 0.12
		_aim = _next_aim(chaser)
	var gap := npc.global_position.distance_to(chaser)
	var before := npc.global_position
	npc.drive(_aim, _pace(delta, gap), delta)
	_to_ground(delta)
	var moved := npc.global_position - before
	var flat := Vector2(moved.x, moved.z).length()
	if flat > 0.001:
		direction = Vector3(moved.x, 0.0, moved.z).normalized()
		_climb = lerpf(_climb, clampf(moved.y / flat, -0.8, 0.8), 1.0 - exp(-4.0 * delta))


## Quem vem cortar o caminho só conta quando aparece: na esquina, é surpresa.
func _look_out(delta: float, helper: Vector3) -> void:
	_look_t -= delta
	if _look_t > 0.0:
		return
	_look_t = HELPER_LOOK
	_helper = Vector3.INF
	if npc.global_position.distance_to(helper) < HELPER_SEEN:
		var q := PhysicsRayQueryParameters3D.create(npc.global_position + Vector3(0, 1.6, 0), helper + Vector3(0, 1.5, 0), 1)
		if npc.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_helper = helper


# ------------------------------------------------------------------ passo e fôlego

func _pace(delta: float, gap: float) -> float:
	_stumble = maxf(0.0, _stumble - delta)
	_burst = maxf(0.0, _burst - delta)
	if strolling:
		_jog = maxf(0.0, _jog - delta)
		breath = minf(1.0, breath + delta / RECOVER_TIME)
		_worn = maxf(0.0, _worn - delta)
		return 3.0 if _jog > 0.0 else STROLL
	breath = maxf(0.0, breath - delta / _breath_time * (1.2 if _climb > 0.15 else 1.0))
	if gap < 3.2 and _burst <= 0.0 and _bursts < BURSTS and breath > 0.15:
		_burst = 1.3
		_bursts += 1
		breath -= 0.1
	if breath <= 0.0:
		_worn = minf(WEAR_TIME, _worn + delta)
	var s := lerpf(lerpf(SLOW, FAST, smoothstep(0.0, 0.55, breath)), WORN, _worn / WEAR_TIME)
	if _burst > 0.0:
		s += 1.2
	s *= clampf(1.0 - _climb * 0.45, 0.82, 1.05)
	return s * 0.35 if _stumble > 0.0 else s


# ------------------------------------------------------------------ para onde correr

func _think(delta: float, chaser: Vector3) -> void:
	if _todo > 0:
		for k in PER_TICK:
			_try_one(chaser)
		_todo -= PER_TICK
		if _todo <= 0:
			_commit(chaser)
		return
	_check_t -= delta
	if _left() < 24.0:
		_plan()
	elif _check_t <= 0.0:
		_check_t = 0.4
		if _danger(_path.slice(_i), chaser) > 14.0:
			_plan()


func _plan() -> void:
	_todo = CANDIDATES
	_again = false
	_best = PackedVector3Array()
	_best_score = -INF
	_best_danger = 0.0
	_from = _graph.nearest(npc.global_position + direction * 2.5, 30.0)


func _try_one(chaser: Vector3) -> void:
	if _from < 0:
		return
	var ang := _rng.randf() * TAU
	if _again:
		var away := _away(chaser)
		ang = atan2(away.z, away.x) + _rng.randf_range(-SECOND_LOOK, SECOND_LOOK)
	var q := npc.global_position + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(50.0, 150.0)
	q.y = layout.surface_height(q.x, q.z)
	var to := _graph.nearest(q, 40.0)
	if to < 0 or to == _from or _graph.kinds[to] == PedGraph.Kind.CROSS:
		return
	var path := _graph.find_path(_from, to)
	if path.size() < 3:
		return
	var danger := _danger(path, chaser)
	var score := -danger + minf(_corners(path), 5.0) * 2.0 + path[path.size() - 1].distance_to(chaser) * 0.05
	if score > _best_score:
		_best_score = score
		_best_danger = danger
		_best = path


func _commit(chaser: Vector3) -> void:
	var trapped := _best_danger > 45.0 and minf(npc.global_position.distance_to(chaser), npc.global_position.distance_to(_helper)) < 9.0
	if (trapped or _best.is_empty()) and not _again:
		_again = true
		_todo = CANDIDATES
		return
	if _best.is_empty():
		# sem destino bom por aqui: pelo menos volta para a calçada mais próxima
		if _from >= 0 and _path.is_empty():
			_path = PackedVector3Array([_graph.position(_from)])
			_i = 0
		return
	cornered = trapped
	_hill = _graph.kinds[_from] == PedGraph.Kind.HILL
	_path = _best if _hill else PedGraph.offset_path(_best, _rng.randf_range(-0.7, 0.7))
	_i = 0
	_aim_t = 0.0


## Quanto quem persegue corta este caminho: soma, por ponto, o quanto ele chegaria antes.
func _danger(path: PackedVector3Array, chaser: Vector3) -> float:
	var out := 0.0
	var walked := 0.0
	var prev := npc.global_position
	for p in path:
		walked += prev.distance_to(p)
		prev = p
		if walked > 70.0:
			break
		var margin := minf(chaser.distance_to(p), _helper.distance_to(p)) - walked * 0.85
		if margin < 2.0:
			out += (2.0 - margin) * (2.5 if walked < 25.0 else 1.0)
	return out


## Esquinas nos primeiros metros (tiram da vista de quem vem atrás).
func _corners(path: PackedVector3Array) -> float:
	var n := 0.0
	var walked := 0.0
	var last := Vector2.ZERO
	for i in range(1, path.size()):
		var seg := Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z)
		walked += seg.length()
		if walked > 90.0:
			break
		if seg.length() < 0.5:
			continue
		if last != Vector2.ZERO and absf(last.angle_to(seg)) > 0.6:
			n += 1.0
		last = seg
	return n


## Onde vai estar depois de correr mais `metres`, pelo caminho que escolheu.
func ahead(metres: float) -> Vector3:
	var at := npc.global_position
	for k in range(_i, _path.size()):
		var d := at.distance_to(_path[k])
		if d >= metres:
			return at.lerp(_path[k], metres / d)
		metres -= d
		at = _path[k]
	return at


## Metros de caminho pela frente.
func _left() -> float:
	if _path.is_empty():
		return 0.0
	var s := npc.global_position.distance_to(_path[_i])
	for k in range(_i + 1, _path.size()):
		s += _path[k - 1].distance_to(_path[k])
	return s


# ------------------------------------------------------------------ seguindo o caminho

## Próximo ponto: o mais adiante a que dá para ir em linha reta.
func _next_aim(chaser: Vector3) -> Vector3:
	var pos := npc.global_position
	if _path.is_empty():
		# ainda decidindo: sai na direção contrária
		var away := _away(chaser)
		for deg: float in [0.0, 35.0, -35.0, 70.0, -70.0]:
			var p := pos + away.rotated(Vector3.UP, deg_to_rad(deg)) * 2.5
			if _clear(pos, p):
				return p
		return pos
	while _i < _path.size() - 1 and _flat(pos, _path[_i]) < 1.0:
		_i += 1
	var reach := CUT_HILL if _hill else CUT_AHEAD
	for j in range(mini(_i + 5, _path.size() - 1), _i, -1):
		if _flat(pos, _path[j]) <= reach and _clear(pos, _path[j]):
			_i = j
			break
	return _way_round(pos, _path[_i])


## Alguma coisa no caminho (árvore, banco, abrigo de ponto): o menor desvio que passa ao lado dela.
func _way_round(pos: Vector3, to: Vector3) -> Vector3:
	var way := to - pos
	var reach := minf(way.length(), SIDESTEP)
	if reach < 0.3 or _clear(pos, pos + way.limit_length(reach)):
		return to
	for deg: float in [20.0, -20.0, 40.0, -40.0, 60.0, -60.0, 80.0, -80.0]:
		var p := pos + way.limit_length(reach).rotated(Vector3.UP, deg_to_rad(deg))
		if _clear(pos, p):
			return p
	return to


func _away(chaser: Vector3) -> Vector3:
	var d := (npc.global_position - chaser) * Vector3(1, 0, 1)
	if d.length() > 0.1:
		return d.normalized()
	return direction if direction != Vector3.ZERO else Vector3.FORWARD


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


func _clear(a: Vector3, b: Vector3) -> bool:
	return WalkProbe.clear(npc.get_world_3d().direct_space_state, a, b)


func _to_ground(delta: float) -> void:
	var y: Variant = WalkProbe.ground_y(npc.get_world_3d().direct_space_state, npc.global_position)
	if y != null:
		npc.global_position.y = move_toward(npc.global_position.y, float(y), delta * 6.0)
