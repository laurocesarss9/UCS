class_name RiderStop
extends RefCounted
## O que uma parada (TrafficStop) tem de diferente quando quem encostou está de moto: não há janela. Ventura chega perto
## a pé e a pessoa desce sozinha para o lado da calçada, deixa o capacete no banco e espera de pé, virada para ele. A
## conversa é cara a cara, os documentos passam de mão em mão, e no fim ela monta de novo.

const COMES := 8.5                     # Ventura a pé, a esta distância: a pessoa desce (m)
const FACE := 1.2                      # de um ao outro, conversando (m)
const GAP := 0.3                       # do meio de quem está de pé à lataria, no mínimo (m)
const SETTLE := 4.0                    # sem chegar aonde queria em tanto tempo, fica onde está (s)
const TURNED := 0.35                   # vira o corpo quando Ventura sai deste ângulo (rad)
const PAPER := Vector3(0.14, 1.17, -0.37)       # a mão que estende os documentos, no espaço de quem os dá...
const TAKES := Vector3(0.1, 1.12, -0.36)        # ... e a de Ventura, no dele
## Onde espera: a tantos metros do meio da moto, para a frente ou para trás, na calçada.
const SPOTS: Array[float] = [0.0, -0.7, 0.7, -1.4, 1.4, -2.0, 2.0]
const AWAY: Array[float] = [-2.4, 2.4, -3.2, 3.2, -1.7, 1.7]        # e quando pedem que se afaste dela

var stop: TrafficStop

var _placed := false                   # já saiu de junto da moto
var _t := 0.0                          # segundos desde que desceu


func _init(p_stop: TrafficStop) -> void:
	stop = p_stop
	# as duas malhas, com e sem capacete, ficam prontas enquanto ele procura onde parar
	HumanoidMesh.request(stop.person.appearance)
	HumanoidMesh.request(Appearance.helmeted(stop.person.appearance, Motorist.helmet(stop.other.body.plate)))


## De pé, sem capacete e no lugar: dá para conversar?
func is_ready() -> bool:
	var n := stop.npc
	return n != null and n.seating == null and _placed and not n.is_walking()


## Parado no meio-fio, enquanto Ventura não chega.
func wait(delta: float) -> void:
	var n := stop.npc
	if n.seating != null:
		if not n.seating.leaving and stop.player.ride == null and stop.player.global_position.distance_to(stop.car.global_position) < COMES:
			n.get_out(side_spot())
		return
	_t += delta
	if not _placed:
		_placed = true
		_t = 0.0
		_step_to(n, _place(SPOTS))
	elif n.is_walking():
		if _t > SETTLE:
			n.stop_walking()
	else:
		var to := stop.player.global_position - n.global_position
		if absf(angle_difference(n.rotation.y, CityLayout.yaw_from_dir(to))) > TURNED:
			n.face_point(stop.player.global_position)


## Onde põe os pés ao descer: do lado da calçada.
func side_spot() -> Vector3:
	return stop.car.exit_spot(1 if stop.curb_side() > 0.0 else 0)


## Uns passos para longe da moto, ainda na calçada.
func step_away() -> void:
	_step_to(stop.npc, _place(AWAY))


## Por onde Ventura vai até ficar de frente para a pessoa. Contorna a moto, se ela estiver no meio.
func way_to_face() -> PackedVector3Array:
	var me := stop.player.global_position
	return CarSteps.around(stop.car, me, _facing(me))


func face_to_face() -> void:
	stop.player.face_towards(stop.npc.global_position)
	stop.npc.face_point(stop.player.global_position)


## Os documentos, da mão de um para a do outro.
func hand_over(giving: bool) -> void:
	if not is_instance_valid(stop.npc):
		return
	var rig := stop.npc.rig
	rig.set_prop("documento", giving, false)
	rig.reach = {"mao_d": PAPER} if giving else {}
	stop.player.rig.reach = {"mao_d": TAKES} if giving else {}


# ------------------------------------------------------------------ lugares

func _step_to(n: NPC, to: Vector3) -> void:
	if n.global_position.distance_to(to) > 0.3:
		n.walk_path(PackedVector3Array([n.global_position, to]), false, 1.4)


## O primeiro lugar livre na calçada, a tantos metros para a frente (ou para trás) do meio da moto; sem nenhum, onde está.
func _place(along: Array[float]) -> Vector3:
	var n := stop.npc
	var ahead := -stop.car.global_transform.basis.z
	var base := stop.sidewalk()
	for k in along:
		var p := base + ahead * k
		p.y = stop.director.layout.floor_at(p)
		if not _is_over_bike(p) and n.fits_at(p) and WalkProbe.clear(_space(), n.global_position, p):
			return p
	return n.global_position


## Onde Ventura para, a um braço de distância: de preferência do lado de onde vem, na mesma altura e fora da pista.
func _facing(me: Vector3) -> Vector3:
	var at := stop.npc.global_position
	var to := (me - at) * Vector3(1, 0, 1)
	to = to.normalized() if to.length() > 0.1 else -stop.npc.global_transform.basis.z
	var layout := stop.director.layout
	var best := at + to * FACE
	var best_cost := INF
	for k: int in [0, 1, -1, 2, -2, 3, -3, 4]:
		var p := at + to.rotated(Vector3.UP, k * PI * 0.25) * FACE
		p.y = layout.floor_at(p)
		if absf(p.y - at.y) > 0.3 or _is_over_bike(p) or not stop.npc.fits_at(p) or not WalkProbe.clear(_space(), at, p):
			continue
		var cost := me.distance_to(p) + absf(p.y - at.y) * 8.0 + (2.5 if layout.is_road(p) else 0.0) + (3.0 if CarSteps.is_between(stop.car, me, p) else 0.0)
		if cost < best_cost:
			best_cost = cost
			best = p
	return best


func _is_over_bike(p: Vector3) -> bool:
	var l := stop.car.footprint().affine_inverse() * p
	var half := stop.car.footprint_half()
	return absf(l.x) < half.x + GAP and absf(l.z) < half.z + GAP


func _space() -> PhysicsDirectSpaceState3D:
	return stop.npc.get_world_3d().direct_space_state
