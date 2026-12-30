class_name Witnesses
extends Node
## A plateia: quem está em volta de uma abordagem para, olha, comenta e, se a coisa esquenta,
## filma com o celular. A reputação do que Ventura faz depende de quem viu.
##
## Uso: watch(foco, intensidade) enquanto dura (0 conversa, 1 revista, 2 algemas, 3 perseguição ou
## confronto) e release() no fim. `count` e `filming` valem para o momento; `peak` e `filmed` para a
## ocorrência inteira.

const RADIUS := 15.0
const TICK := 0.5
const MAX_WATCHERS := 9
const AUDIENCE := 3                          # tanta gente olhando ao mesmo tempo já é plateia
const JOIN := [0.10, 0.30, 0.45, 0.5]        # chance por tique de alguém parar para olhar
const FILM := [0.0, 0.05, 0.10, 0.08]        # chance por tique de quem olha sacar o celular
const TALK_EVERY := [14.0, 7.0, 5.0, 6.0]

var crowd: Crowd
var count := 0
var filming := 0
var peak := 0
var filmed := false
var lines: Array[String] = []                # comentários próprios da cena (vazio: os de uma abordagem)
var mute := false                            # sem comentários (o diálogo em cena já ocupa a legenda)

var _watchers: Array[NPC] = []
var _focus := Vector3.ZERO
var _level := -1
var _accum := 0.0
var _talk := 6.0
var _rng := RandomNumberGenerator.new()


func setup(c: Crowd) -> void:
	name = "Plateia"
	crowd = c


func watch(focus: Vector3, level: int) -> void:
	_focus = focus
	_level = clampi(level, 0, 3)


## Nova ocorrência: zera as marcas.
func begin() -> void:
	release()
	lines.clear()
	peak = 0
	filmed = false
	_talk = 6.0


## A ocorrência chegou a ter plateia?
func had_audience() -> bool:
	return peak >= AUDIENCE


func release() -> void:
	_level = -1
	for n in _watchers:
		_let_go(n)
	_watchers.clear()
	count = 0
	filming = 0


func watchers() -> Array[NPC]:
	return _watchers


func _process(delta: float) -> void:
	if _level < 0:
		return
	_accum += delta
	if _accum < TICK:
		return
	_accum -= TICK
	_tick()


func _tick() -> void:
	for i in range(_watchers.size() - 1, -1, -1):
		var n := _watchers[i]
		if not is_instance_valid(n) or n.busy_by != self or n.global_position.distance_to(_focus) > RADIUS + 6.0:
			if is_instance_valid(n):
				_let_go(n)
			_watchers.remove_at(i)
			continue
		if not n.is_seated():
			n.face_point(_focus)
		n.rig.look_target = _focus + Vector3(0, 1.3, 0)
		if not n.rig.has_prop("celular") and _rng.randf() < float(FILM[_level]) and _can_film(n):
			n.rig.pose = "film"
			n.rig.set_prop("celular", true)
			filmed = true
	if _watchers.size() < MAX_WATCHERS:
		for n in crowd.people_near(_focus, RADIUS):
			if n.is_busy() or n.mode != NPC.Mode.AMBIENT or n.global_position.distance_to(_focus) < 2.4:
				continue
			if _rng.randf() > float(JOIN[_level]) or not _sees(n):
				continue
			if n.take_over(self):
				n.hold(_focus)
				_watchers.append(n)
				if _watchers.size() >= MAX_WATCHERS:
					break
	count = _watchers.size()
	peak = maxi(peak, count)
	filming = 0
	for n in _watchers:
		if n.rig.has_prop("celular"):
			filming += 1
	_talk -= TICK
	if _talk <= 0.0 and not _watchers.is_empty():
		_talk = float(TALK_EVERY[_level]) * _rng.randf_range(0.7, 1.4)
		if not mute and not DialogueManager.is_active():
			var n: NPC = _watchers[_rng.randi() % _watchers.size()]
			var calm := _level == 0 or _rng.randf() < 0.25 + 0.005 * float(GameState.reputation.get("comunidade", 0))
			n.comment(lines[_rng.randi() % lines.size()] if not lines.is_empty()
				else PoliceText.line("plateia/calma" if calm else "plateia/tensa"))


func _can_film(n: NPC) -> bool:
	return not n.has_umbrella() and not n.is_seated()


func _let_go(n: NPC) -> void:
	if n.busy_by != self:
		return
	n.rig.set_prop("celular", false)
	n.hand_back()


func _sees(n: NPC) -> bool:
	var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3(0, 1.55, 0), _focus + Vector3(0, 1.4, 0), 1)
	return n.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
