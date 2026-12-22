class_name StoryOffer
extends Node
## O próximo capítulo, para quem seguiu na rua depois de concluir uma missão da campanha: a missão com
## "offer" ({target, radius, label, text, if}) cuja condição já vale aparece no mapa e começa quando
## Ventura chega ao lugar, com o que ele tem e o que já fez. Enquanto isso a Central continua chamando,
## e nada disso interrompe um chamado, uma abordagem ou uma conversa.

const MARKER := "historia"
const TICK := 0.5
const QUIET := 10.0            # segundos de rua antes do aviso
const NEAR := 140.0            # na tela, o marcador só aparece a esta distância (no mapa, sempre)

var session: GameSession
var mission_id := ""           # capítulo que espera por Ventura

var _accum := 0.0
var _free := 0.0               # há quanto tempo Ventura está livre para ouvir o aviso


func setup(s: GameSession) -> void:
	name = "ProximoCapitulo"
	session = s


## Missão que pode ser oferecida agora ("" se não houver).
static func available() -> String:
	for id: String in MissionManager.missions:
		var o: Dictionary = MissionManager.missions[id].get("offer", {})
		if not o.is_empty() and Util.check_condition(o.get("if"), GameState.flags):
			return id
	return ""


func _physics_process(delta: float) -> void:
	_accum += delta
	if _accum < TICK:
		return
	var passed := _accum
	_accum = 0.0
	if not session.playing or MissionManager.is_active() or SaveSystem.current_slot != SaveSystem.CAMPAIGN:
		withdraw()
		return
	var id := available()
	if id != mission_id:
		withdraw()
		mission_id = id
	if id == "" or not _is_free():
		return
	_free += passed
	var o: Dictionary = MissionManager.missions[id].offer
	var at: Variant = WorldRegistry.get_target_position(str(o.target))
	if at == null or _free < QUIET:
		return
	if not WorldRegistry.markers.has(MARKER):
		WorldRegistry.set_marker(MARKER, at, {"label": str(o.get("label", "")), "color": UITheme.ACCENT, "near": NEAR})
		EventBus.notify(str(o.text), "objective")
	elif session.player.global_position.distance_to(at) < float(o.get("radius", 12.0)):
		withdraw()
		session.take_offer(id)


## Ventura está livre para começar: sem chamado aceito, sem ninguém abordado, sem conversa nem cinemática.
func _is_free() -> bool:
	var p := session.police
	return p.can_act() and p.is_idle() and p.calls.state != CallDirector.State.ACTIVE and not session.cinematics.is_playing()


func withdraw() -> void:
	if mission_id != "":
		WorldRegistry.clear_marker(MARKER)
	mission_id = ""
	_free = 0.0
