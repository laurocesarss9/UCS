class_name Quarrel
extends RefCounted
## Bate-boca entre "a" e "b", duas pessoas de um chamado (CallDispute, CallCrash): gritam um de cada vez e a tensão sobe
## enquanto ninguém media. Vira empurrão; no terceiro, cada um vai embora por conta própria (`broke`).

signal broke

const HEAT := 55.0                    # segundos para a tensão encher
const COOLED := 0.45                  # e onde ela fica depois de um empurrão
const SHOVES := 3
const RANGE := 32.0                   # os gritos aparecem na legenda até esta distância (m)...
const NEAR := 45.0                    # ... e só esquenta com Ventura por perto
const GAP := 0.62                     # do meio até cada um (m)

var tension := 0.15
var shoves := 0
var shoving := 0.0                    # segundos que faltam do empurrão em andamento
var settled := false                  # acabou a briga: há coisa mais séria, ou só sobrou um

var _scene: CallScene
var _at := Vector3.ZERO               # entre os dois
var _axis := Vector3.RIGHT            # de "a" para "b"
var _shouts: Dictionary
var _blows: Array
var _shout_t := 0.6
var _turn := 0


## `shouts`: o que cada um grita, {"a": [...], "b": [...]}; `blows`: o que diz quem leva o empurrão.
func _init(scene: CallScene, at: Vector3, axis: Vector3, shouts: Dictionary, blows: Array) -> void:
	_scene = scene
	_at = at
	_axis = axis
	_shouts = shouts
	_blows = blows


## Onde fica cada um.
func spot(key: String) -> Vector3:
	return _at + _axis * (GAP if key == "b" else -GAP)


func tick(delta: float) -> void:
	if shoving > 0.0:
		_step_shove(delta)
	if DialogueManager.is_active() or _scene.over or settled:
		return
	var d := _scene.player.global_position.distance_to(_at)
	_shout_t -= delta
	if _shout_t <= 0.0 and shoving <= 0.0:
		_shout_t = _scene.rng.randf_range(2.8, 4.4)
		_turn = 1 - _turn
		var k := _whose(_turn)
		pose(k, ["point", "palms", "talk"][_scene.rng.randi() % 3])
		_mood(k, "raiva")
		pose(other(k), "arms_crossed" if _scene.rng.randf() < 0.6 else "idle")
		if d < RANGE and not _scene.police.radio_net.is_busy():
			_scene.say(k, String(CallBook.pick(_shouts[k], "gritos_" + k)))
	if d < NEAR:
		tension += delta / HEAT
	if tension >= 1.0 and shoving <= 0.0:
		_shove()


## Alguém está ouvindo: baixa um pouco.
func cool() -> void:
	tension = maxf(0.0, tension - 0.4)


## Ninguém grita por tanto tempo: há alguém falando mais baixo.
func quiet(seconds: float) -> void:
	_shout_t = maxf(_shout_t, seconds)


## Param de gesticular.
func hush() -> void:
	pose("a", "idle")
	pose("b", "idle")


func pose(key: String, what: String) -> void:
	if _scene.has(key) and not (_scene.people[key] as NPC).is_seated():
		(_scene.people[key] as NPC).rig.pose = what


func _mood(key: String, what: String) -> void:
	if _scene.has(key):
		(_scene.people[key] as NPC).rig.mood = what


## Olham um para o outro; só dão atenção a Ventura quando ele encosta.
func look_around() -> void:
	if DialogueManager.is_active() or not _scene.has("a") or not _scene.has("b"):
		return
	for k: String in ["a", "b"]:
		var n: NPC = _scene.people[k]
		if n.busy_by != _scene:
			continue
		var them: NPC = _scene.people[other(k)]
		n.rig.look_target = _scene.player.head_position() if _scene.dist_to(k) < 2.0 else them.head_position()
		if shoving <= 0.0 and not n.is_seated():
			n.face_point(them.global_position)


static func _whose(turn: int) -> String:
	return "a" if turn == 0 else "b"


static func other(key: String) -> String:
	return "b" if key == "a" else "a"


func _shove() -> void:
	shoves += 1
	tension = COOLED
	if shoves >= SHOVES:
		broke.emit()
		return
	shoving = 1.6
	var k := _whose(_turn)
	pose(k, "halt")
	AudioManager.play_sfx_3d("roupa", _at, 0.0, 0.8)
	if _scene.player.global_position.distance_to(_at) < RANGE:
		_scene.say(other(k), String(CallBook.pick(_blows, "empurrao")))


## Quem levou o empurrão dá um passo para trás e volta.
func _step_shove(delta: float) -> void:
	shoving -= delta
	var k := other(_whose(_turn))
	if not _scene.has(k):
		return
	var back := shoving > 0.9
	(_scene.people[k] as NPC).drive(spot(k) + _axis * (0.85 if back else 0.0) * (1.0 if k == "b" else -1.0), 2.6 if back else 0.9, delta, false)
	if not back:
		pose(other(k), "palms")
