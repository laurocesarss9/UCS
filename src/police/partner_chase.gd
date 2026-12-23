class_name PartnerChase
extends RefCounted
## O parceiro numa perseguição a pé: corta caminho para aparecer na frente de quem foge, avisa o que só ele vê, procura
## e reconhece quem sumiu. Um veterano: não corre mais que Ventura, e o fôlego acaba.

const SPRINT := Vector2(5.7, 4.0)      # com fôlego e sem (m/s)
const BREATH := 24.0                   # segundos correndo até perdê-lo
const CUTS_OFF := 2.3                  # barra quem foge a esta distância
const EYES := 45.0                     # enxerga quem foge até esta
const SPOTS := 11.0                    # e, na busca, reconhece a esta
const TELL := 1.2                      # só ele vê quem foge, há tanto tempo (s): avisa por onde foi
const REPLAN := 0.8
const AHEAD: Array[float] = [14.0, 24.0, 36.0, 50.0, 70.0]      # pontos do caminho de quem foge em que tenta chegar antes (m)

var partner: Partner
var breath := 1.0

var _running := true                   # quem foge está à vista...
var _tells := 0.0                      # ... mas há tantos segundos só ele vê
var _plan_t := 0.0
var _t := 0.0


func _init(p: Partner) -> void:
	partner = p


func begin() -> void:
	_running = true
	_tells = 0.0
	_plan_t = 0.0
	_t = 0.0
	partner.talk.say("perseguicao/a_pe", 20.0, true)


## Fora da corrida, recupera o fôlego.
func rest(delta: float) -> void:
	breath = minf(1.0, breath + delta / (BREATH * 1.6))


func tick(delta: float, p: Pursuit) -> void:
	var prey := p.npc.global_position
	_t += delta
	if p.phase == Pursuit.Phase.CATCH:
		partner.npc.face_point(prey)
		return
	var running := p.phase == Pursuit.Phase.RUN
	if running != _running:
		_running = running
		_plan_t = 0.0
		if not running:
			partner.talk.later("perseguicao/perdeu", 2.0, 6.0)
	breath = clampf(breath + (-delta if running else delta) / BREATH, 0.0, 1.0)
	_plan_t -= delta
	if _plan_t <= 0.0 or not partner.has_way():
		_plan_t = REPLAN
		if running:
			_head_off(p)
		else:
			partner.find_way(p.search_point())
	partner.follow_way(delta, lerpf(SPRINT.y, SPRINT.x, breath) if running else 2.6)
	var gap := partner.npc.global_position.distance_to(prey)
	if running:
		_tells = _tells + delta if p.is_his_to_tell() else 0.0
		if gap < CUTS_OFF and p.cut_off():
			partner.talk.say("perseguicao/cercou", 10.0, true)
		elif _tells > TELL:
			partner.talk.tell("perseguicao/dobrou", 9.0, {"na_rua": partner.director.where(prey)})
	elif gap < SPOTS and _t > 6.0 and sees(p.npc) and partner.talk.tell("perseguicao/achou", 20.0):
		partner.npc.face_point(prey)
		p.point_out()


func sees(n: NPC) -> bool:
	var from := partner.npc.global_position
	if from.distance_to(n.global_position) > EYES:
		return false
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.6, 0), n.global_position + Vector3(0, 1.4, 0), 1)
	return partner.npc.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Traça o caminho até um ponto por onde quem foge vai passar e em que ele chega antes, pela rua que for; se não há
## nenhum, vai atrás.
func _head_off(p: Pursuit) -> void:
	var at := partner.npc.global_position
	var pace := lerpf(SPRINT.y, SPRINT.x, breath)
	var theirs := maxf(3.0, p.npc.current_speed())
	for metres in AHEAD:
		var there := p.runner.ahead(metres)
		if at.distance_to(there) / pace < metres / theirs and partner.find_way(there) / pace < metres / theirs:
			return
	partner.find_way(p.npc.global_position)
