class_name CallReport
extends CallScene
## Denúncia anônima vaga: alguém "em atitude suspeita" que só está vivendo a vida. Dá para observar
## de longe e avisar a Central que não é nada, ou conversar e explicar a ligação. Revistar ou
## conduzir por causa de um telefonema desses é excesso, e fica registrado.

const OBSERVE_TIME := 3.5
const OBSERVE_RANGE := 32.0

var _case: Dictionary = {}
var _watched := 0.0
var _turn := 4.0


func choose_place(center: Vector3) -> bool:
	var near_curb := func(q: Vector3) -> bool: return _near_road(q, 4.0)
	for s: Dictionary in CallBook.deal(def.situacoes, "situacoes", police.hour()):
		place = find_place(center, s, near_curb if String(s.id) == "carro" else Callable())
		if place.is_finite():
			_case = s
			return true
	return false


func compose() -> void:
	var p := person("pessoa", {"min_age": _case.get("idade", 19), "max_age": 60, "trade": _case.get("oficio", "")})
	words["descricao"] = Descriptor.radio_text(p.appearance, p.gender)


func enter() -> void:
	var c := free_near(place)
	var face := c + curb
	match String(_case.id):
		"carro":
			var to := to_road(c)
			var at := c + to + curb * 1.05
			at.y = layout.surface_height(at.x, at.z)
			park_car("hatch", at)
			c = ground(c + to - curb * 0.12)
		"descanso", "espera":
			c = free_near(c - curb * maxf(room_to(c, -curb, 3.2) - 0.55, 0.0), 1.0)
	place = c
	if _case.has("olha"):                  # um ponto da mesma quadra
		face = layout.yard(String(_case.lugar)).to_world(float(_case.olha[0]), float(_case.olha[1]))
	var n := spawn("pessoa", c, face, String(_case.pose), false)
	n.scene = self
	if String(_case.objeto) != "":
		n.rig.set_prop(String(_case.objeto), true)


func tick(delta: float) -> void:
	if not has("pessoa"):
		return
	var n: NPC = people.pessoa
	if police.aiming and police.target == n and dist_to("pessoa") < OBSERVE_RANGE and _watched < OBSERVE_TIME:
		_watched += delta
		if _watched >= OBSERVE_TIME:
			DialogueManager.bark("ventura", String(_case.visto))
	if n.busy_by == null and String(_case.id) == "fotos":
		_turn -= delta
		if _turn <= 0.0:
			_turn = rng.randf_range(4.0, 8.0)
			n.face_point(n.global_position + curb.rotated(Vector3.UP, rng.randf_range(-1.0, 1.0)))


func status_text() -> String:
	return "Você já viu o que é: avise a Central ou vá conversar" if radio_text() != "" else String(def.objetivo)


func radio_text() -> String:
	return "Avisar que não é nada" if _watched >= OBSERVE_TIME and police.is_idle() else ""


func radio_pressed() -> void:
	police.radio("denuncia", [["ventura", String(_case.central)]])
	finish("observada")


# a pessoa está livre (dá para mandar parar, observar...); isto é só o aviso de interação
func npc_prompt(_n: NPC) -> String:
	return "" if over or DialogueManager.is_active() or not police.is_idle() else "Falar com %s" % words["pessoa.nome_curto"]


func npc_interacted(n: NPC, _by: Node) -> void:
	if not over and police.is_idle():
		police.open_talk(n)


func reason_for(n: NPC, _p: PersonFile) -> Dictionary:
	if not has("pessoa") or n != people.pessoa:
		return {}
	return {"kind": "chamado", "weak": true, "text": _case.motivo, "scene": self,
		"opening": CallBook.fill(def.ventura, words), "answer": _case.explica}


func on_encounter_ended(enc: Encounter, outcome: String) -> void:
	if enc.person != files.pessoa or outcome in ["", "abandono"]:
		return
	finish("excesso" if outcome.begins_with("revista") else ("esclarecida" if enc.polite else "seca"))


func on_custody_secured(p: PersonFile) -> void:
	if p == files.pessoa:
		people.erase("pessoa")
		finish("excesso")


func on_custody_ended(p: PersonFile, outcome: String) -> void:
	if p == files.pessoa and outcome != "":
		if outcome != "soltura":
			people.erase("pessoa")
		finish("excesso")


func on_over(outcome: String) -> void:
	if not has("pessoa"):
		return
	(files.pessoa as PersonFile).reason = {}
	var n: NPC = people.pessoa
	n.scene = null
	if outcome in ["observada", "esclarecida", ""] and n.busy_by == null:
		stay("pessoa")                      # continua o que estava fazendo
	else:
		n.rig.clear_props()


func closing(_delta: float) -> bool:
	if get_child_count() == 0:
		return true
	var d := place.distance_to(player.global_position)
	return d > 95.0 or (d > 50.0 and not crowd._in_view(place))
