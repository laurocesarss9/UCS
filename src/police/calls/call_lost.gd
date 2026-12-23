class_name CallLost
extends CallScene
## Pessoa idosa que se perdeu. Um papel no bolso diz onde é o lugar dela; o caminho é devagar, com
## histórias da rua de antigamente. Se Ventura dispara na frente, ela para e chama; se some de
## vista, ela fica sozinha.

const PACE := 1.55
const WAIT := 11.0
const LEFT_ALONE := 46.0
const WALK := Vector2(45.0, 120.0)     # a que distância fica o lugar dela (de, até: m)
const FAMILY := {"filha": ["minha filha", "Mãe", "Pai"], "neta": ["minha neta", "Vó", "Vô"], "sobrinha": ["minha sobrinha", "Tia", "Tio"],
	"filho": ["meu filho", "Mãe", "Pai"], "neto": ["meu neto", "Vó", "Vô"], "sobrinho": ["meu sobrinho", "Tia", "Tio"]}

var _shop: Dictionary = {}
var _follow: TrailFollower
var _talk_t := 9.0
var _waiting := false


func choose_place(center: Vector3) -> bool:
	for i in 6:
		place = find_spot(center)
		if not place.is_finite():
			return false
		_shop = find_shop(place, ["padaria", "botequim", "farmacia"], WALK)
		if not _shop.is_empty():
			return true
	return false


func compose() -> void:
	var elder := person("idoso", {"min_age": 64})
	person("parente", {"min_age": 22, "max_age": 54})
	person("companhia", {"max_age": 55})
	var fam: String = CallBook.pick(def.parentescos[(files.parente as PersonFile).gender], "parentesco")
	words.merge({
		"parentesco": fam, "meu_parente": FAMILY[fam][0], "tratamento": FAMILY[fam][1 if elder.gender == "f" else 2],
		"loja_no": at_shop(_shop), "conjuge": "Meu marido" if elder.gender == "f" else "Minha mulher",
	}, true)


func door() -> Vector3:
	return shop_front(_shop, 1.7, 1.8)


func enter() -> void:
	var c := free_near(place)
	place = c
	spawn("idoso", c, c + curb, "idle").rig.mood = "preocupado"
	spawn("companhia", free_near(c + along * 1.1), c, "talk")


func tick(delta: float) -> void:
	if has("companhia") and dist_to("companhia") < 7.0 and not DialogueManager.is_active() and not marks.has("tchau"):
		marks["tchau"] = true
		say("companhia", String(CallBook.pick(def.companhia, "companhia")))
		release("companhia")
	if _follow == null:
		return
	var elder: NPC = people.idoso
	var d := dist_to("idoso")
	if d > LEFT_ALONE:
		finish("sozinha")
		return
	var stop := d > WAIT or DialogueManager.is_active()
	_follow.stopped = stop
	_follow.tick(delta)
	if stop and not _waiting and not DialogueManager.is_active():
		say("idoso", String(CallBook.pick(def.espera, "espera")))
	_waiting = stop
	if not has("parente") and player.global_position.distance_to(door()) < 62.0:
		spawn("parente", free_near(door(), 1.6), door() + Vector3(_shop.out.x, 0, _shop.out.y), "arms_crossed")
	_talk_t -= delta
	if _talk_t <= 0.0 and d < 7.0 and not DialogueManager.is_active() and not police.radio_net.is_busy():
		_talk_t = rng.randf_range(12.0, 19.0)
		say("idoso", String(CallBook.pick(def.caminho, "caminho")))
	if has("parente") and elder.global_position.distance_to((people.parente as NPC).global_position) < 5.0 \
			and d < 8.0 and not DialogueManager.is_active() and player.control_enabled:
		_follow.stopped = true
		talk("chegada", "parente")


func status_text() -> String:
	if _follow == null:
		return String(def.objetivo)
	return "Acompanhe %s até %s, devagar" % [(files.idoso as PersonFile).first_name, String(_shop.title)]


func prompt_for(key: String) -> String:
	return "Falar com %s" % words["idoso.nome_curto"] if key == "idoso" and _follow == null else ""


func interact(_key: String) -> void:
	talk("encontro", "idoso")


func on_act(act: String) -> void:
	if act == "escolta":
		marks["escolta"] = true
		(files.idoso as PersonFile).name_known = true


func on_talk_end(id: String) -> void:
	if id != "encontro" or not marks.has("escolta"):
		return
	refresh_words("idoso")
	var elder: NPC = people.idoso
	elder.held = false
	_follow = TrailFollower.new(elder, player)
	_follow.max_speed = PACE
	_follow.gap = 1.5
	_follow.side = -0.75
	mark(door(), {"label": String(_shop.title)})


func on_over(outcome: String) -> void:
	if outcome == "entregue":
		# ficam os dois conversando na porta
		(people.idoso as NPC).face_point((people.parente as NPC).global_position)
		(people.parente as NPC).face_point((people.idoso as NPC).global_position)
		(people.parente as NPC).rig.pose = "talk"
		stay("idoso")
		stay("parente")
