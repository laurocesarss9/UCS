class_name HandoverPost
extends CustodyDesk
## O plantão de uma base policial: quem está de serviço ouve o relato, recebe a pessoa e a leva para dentro. Vale o mesmo que
## entregar a uma viatura de apoio, sem esperar por ela; o registro e o que vem depois dele continuam na delegacia
## (StationDesk). Os postos vêm dos pontos do mapa com "custody":
## {name, npc, front, door, stop}.

const TALK := "posto"
const RANGE := 5.0                     # a pessoa está diante de quem recebe (m)
const AWAY := 2.6                      # tempo lá dentro até voltar ao posto (s)
const FAR := 70.0                      # ninguém vendo: o que falta acaba na hora
const LOOK := 0.2

enum Step { IDLE, LEADING, INSIDE, BACK }

var step := Step.IDLE

var _npc_id := ""
var _arrival := Vector3.ZERO
var _front := Vector3.ZERO             # diante da porta...
var _door := Vector3.ZERO              # ... e no vão dela
var _home := Transform3D.IDENTITY
var _case: Custody
var _outcome := ""
var _led: Walker
var _lead: Walker
var _t := 0.0
var _look := 0.0


func setup(d: PoliceDirector, poi: Dictionary) -> void:
	director = d
	name = "Posto_" + String(poi.id)
	var post: Dictionary = poi.custody
	title = post.name
	on_radio = post.name
	stop_text = post.stop
	_npc_id = post.npc
	_arrival = poi.position
	_front = d.layout.on_ground(Util.vec2(post.front))
	_door = d.layout.on_ground(Util.vec2(post.door))
	var who := officer()
	if who != null:
		_home = who.global_transform
		counter_label = who.display_name
		counter_text = who.display_name
	DialogueManager.finished.connect(_on_talked)


func officer() -> NPC:
	return WorldRegistry.get_entity(_npc_id) as NPC


func arrival() -> Vector3:
	return _arrival


func counter() -> Vector3:
	return _home.origin


## O vão da porta por onde se entra.
func entrance() -> Vector3:
	return _door


func can_receive(c: Custody) -> bool:
	var who := officer()
	return step == Step.IDLE and who != null and who.visible and who.busy_by == null and c.ride.step == CustodyRide.Step.ON_FOOT \
		and c.npc.global_position.distance_to(who.global_position) < RANGE


# ------------------------------------------------------------------ a conversa

func npc_prompt(n: NPC) -> String:
	var c := director.custody
	if n != officer() or c == null or DialogueManager.is_active() or director.player.ride != null or not can_receive(c):
		return ""
	return "Entregar %s a %s" % [c.person.first_name, n.display_name]


func npc_interacted(n: NPC, _by: Node) -> void:
	if npc_prompt(n) != "":
		director.player.face_towards(n.global_position)
		open(director.custody)


func open(c: Custody) -> void:
	_case = c
	c.on_desk(true)
	var standing := c.standing()
	_outcome = {"justa": "conducao_justa", "fraca": "conducao_achado_fraco", "abuso": "conducao_abusiva"}[standing]
	c.npc.face_point(officer().global_position)
	var lines := {
		"a": _line("ventura", "relato_" + standing, "ferida" if c.hurt else "b"),
		"b": _line("oficial", "entrega_" + standing, "end"),
	}
	if c.hurt:
		c.note("ferida_assumiu")       # quem recebe vê o machucado e a lataria: não há o que esconder
		lines["ferida"] = _line("oficial", "ferida", "ferida_b")
		lines["ferida_b"] = _line("ventura", "ferida_ventura", "b")
	DialogueManager.start_inline(TALK, {"speakers": {"oficial": {"name": officer().display_name, "color": "#A9C49A"}}, "start": "a", "lines": lines},
		{"oficial": officer(), "ventura": director.player, "pessoa": c.npc})


func _line(who: String, key: String, next: String) -> Dictionary:
	return {"speaker": who, "text": PoliceText.line("postos/base/" + key, _case.person, {"motivo_conducao": _case.ground}), "next": next}


func _on_talked(id: String) -> void:
	if id != TALK or not is_instance_valid(_case):
		return
	var c := _case
	_case = null
	_take(c.npc)
	received.emit(_outcome)


# ------------------------------------------------------------------ para dentro

func _take(npc: NPC) -> void:
	var who := officer()
	npc.busy_by = self
	npc.held = false
	npc.rig.look_target = null
	npc.rig.pose = "cuffed"
	who.busy_by = self
	who.comment(PoliceText.line("postos/base/conduz", npc.person), who.display_name)
	_led = Walker.new(npc, PackedVector3Array([_front, _door]), 1.2)
	_lead = Walker.new(who, PackedVector3Array([_front, _door]), 1.2)
	step = Step.LEADING
	_t = 0.0


func _physics_process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		var who := officer()
		if who != null:
			who.scene = self if director.custody != null and can_receive(director.custody) else null
	if step == Step.IDLE:
		return
	_t += delta
	if director.player.global_position.distance_to(_door) > FAR:
		_settle()
		return
	match step:
		Step.LEADING:                     # a pessoa entra primeiro; quem recebe, logo atrás
			if _led != null and (_led.step(delta) or _t > 9.0):
				director.crowd.dismiss(_led.npc, true)
				_led = null
			if _led == null and _lead.step(delta) or _t > 14.0:
				_lead.npc.set_present(false)
				step = Step.INSIDE
				_t = 0.0
		Step.INSIDE:
			if _t > AWAY:
				_lead.npc.set_present(true)
				_lead = Walker.new(_lead.npc, PackedVector3Array([_front, _home.origin]), 1.3)
				step = Step.BACK
				_t = 0.0
		Step.BACK:
			if _lead.step(delta) or _t > 8.0:
				_settle()


## Acaba já: a pessoa foi levada, e quem recebe está de volta ao posto.
func _settle() -> void:
	if _led != null and is_instance_valid(_led.npc) and _led.npc.busy_by == self:
		director.crowd.dismiss(_led.npc, true)
	_led = null
	if _lead != null and is_instance_valid(_lead.npc):
		var who := _lead.npc
		who.busy_by = null
		who.set_present(true)
		if who.global_position.distance_to(_home.origin) > 0.3:
			who.place(_home.origin, _home.basis.get_euler().y)
		else:
			who.face_point(_home.origin - _home.basis.z * 3.0)
	_lead = null
	step = Step.IDLE


func reset() -> void:
	if DialogueManager.active_id == TALK:
		DialogueManager.stop()
	_case = null
	_settle()
