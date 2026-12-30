class_name Gunplay
extends Node
## O equipamento na mão de Ventura: sacar e guardar, trocar, mirar, disparar, recarregar e usar o
## kit. Fica no PoliceDirector, que diz quando dá para sacar e quem é ameaça.
##
## Ventura não aponta para quem não ameaça ninguém: com um morador, um rendido ou um ferido na mira,
## a arma abaixa sozinha (`safe` falso). Disparar sem haver confronto é possível, assusta a rua
## inteira e tem consequência; no terceiro, a arma fica com a corporação até o fim do plantão.

signal drawn_changed(on: bool)
signal fired(hit: Dictionary)
signal reloaded()

const SLOTS: Array[String] = ["arara9", "enguia"]
const REACH := 90.0                 # até onde a mira procura
const RAISE_TIME := 0.16            # segundos até a arma chegar à posição de tiro
const HOLD_AFTER_SHOT := 0.7        # continua mirando um pouco depois de disparar sem mirar

var police: PoliceDirector
var player: Player
var camera_rig: CameraRig
var weapons: Dictionary = {}        # id → Firearm
var slot := "arara9"
var drawn := false
var locked := ""                    # motivo de não poder usar a arma ("" = pode)
var kits := 2
var healing := 0.0                  # segundos que faltam para terminar o curativo
# o que está na mira, atualizado a cada tique
var aim_point := Vector3.ZERO
var aim_node: NPC = null
var safe := true                    # dá para disparar no que está na mira
var hint := ""                      # por que não ("Rendido", "Sem ângulo"...)
# o robô dos testes comanda por aqui
var bot_aim := false
var bot_fire := false
var bot_point: Variant = null       # ponto do mundo em que o robô mira

var _fx: CombatFx
var _rng := RandomNumberGenerator.new()
var _raise := 0.0
var _hold := 0.0
var _swap := 0.0
var _hit_mark := 0.0
var _fire_was := false
var _pending := 0.0                 # disparo pedido sem mirar: sai quando a arma chega à altura


func setup(p: PoliceDirector) -> void:
	name = "Equipamento"
	police = p
	player = p.player
	camera_rig = p.camera_rig
	process_physics_priority = 1     # depois do jogador
	_rng.randomize()
	for id in SLOTS:
		weapons[id] = Firearm.create(id)
	_fx = CombatFx.of(p.world_root)
	resupply()


## Começo de plantão: equipamento completo e a arma principal no coldre.
func resupply() -> void:
	restock()
	locked = ""
	if not drawn:
		slot = SLOTS[0]


## Repõe munição e kits (na base, com a viatura de apoio). Verdadeiro se faltava alguma coisa.
func restock() -> bool:
	var missing := kits < int(Arsenal.kit().quantidade)
	kits = int(Arsenal.kit().quantidade)
	for id in SLOTS:
		var w: Firearm = weapons[id]
		if not w.is_full():
			missing = true
			w.refill()
	return missing


## Curativos à mão: os do plantão e os comprados na farmácia, que ficam no bolso e só entram quando os outros acabam.
func kit_count() -> int:
	return kits + GameState.spare_kits


func weapon() -> Firearm:
	return weapons[slot]


func hit_mark() -> float:
	return _hit_mark


## Mirando de verdade, com a arma já na altura dos olhos.
func is_ready_to_fire() -> bool:
	return drawn and _raise >= RAISE_TIME and _swap <= 0.0 and healing <= 0.0


## A câmera de mira deve ficar ligada? (quem dispara sem mirar levanta a arma sozinho)
func wants_aim() -> bool:
	return drawn and (_hold > 0.0 or bot_aim)


# ------------------------------------------------------------------ sacar e guardar

func toggle() -> void:
	if drawn:
		holster()
	else:
		draw()


func draw() -> bool:
	if drawn:
		return true
	var why := police.why_not_draw()
	if why != "":
		EventBus.notify(why, "info")
		return false
	drawn = true
	_swap = 0.25
	_show_prop()
	AudioManager.play_sfx_3d("coldre", player.global_position + Vector3(0, 1, 0), -6.0)
	drawn_changed.emit(true)
	return true


func holster(silent: bool = false) -> void:
	if not drawn:
		return
	drawn = false
	_hold = 0.0
	_raise = 0.0
	_pending = 0.0
	weapon().cancel_reload()
	player.rig.disarm()
	for id in SLOTS:
		player.rig.set_prop(String(Arsenal.item(id).modelo), false)
	if not silent:
		AudioManager.play_sfx_3d("coldre", player.global_position + Vector3(0, 1, 0), -8.0, 0.9)
	drawn_changed.emit(false)


func swap() -> void:
	if not drawn or _swap > 0.0:
		return
	weapon().cancel_reload()
	slot = SLOTS[(SLOTS.find(slot) + 1) % SLOTS.size()]
	_swap = 0.4
	_raise = 0.0
	_show_prop()
	AudioManager.play_sfx_3d("coldre", player.global_position + Vector3(0, 1, 0), -8.0, 1.1)


func _show_prop() -> void:
	for id in SLOTS:
		player.rig.set_prop(String(Arsenal.item(id).modelo), drawn and id == slot)


# ------------------------------------------------------------------ comandos

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not police.can_act() or player.downed:
		return
	if event.is_action_pressed("weapon_toggle"):
		toggle()
	elif drawn and event.is_action_pressed("weapon_swap"):
		swap()
	elif drawn and event.is_action_pressed("reload"):
		# no controle, o botão é o mesmo de interagir
		if event is InputEventJoypadButton and player.interactor.current != null:
			return
		reload()
	elif event.is_action_pressed("heal"):
		heal()
	else:
		return
	get_viewport().set_input_as_handled()


func reload() -> void:
	var w := weapon()
	if w.is_dry():
		EventBus.notify("Sem munição para %s." % w.def.nome, "negative")
	elif w.start_reload():
		AudioManager.play_sfx_3d(String(w.def.som_recarga), player.global_position + Vector3(0, 1.2, 0), -4.0)


## Curativo com o kit: demora um pouco e deixa Ventura lento.
func heal() -> bool:
	if healing > 0.0 or player.health >= Player.MAX_HEALTH - 0.5:
		return false
	if kit_count() <= 0:
		EventBus.notify("Os kits de primeiros socorros acabaram.", "negative")
		return false
	healing = float(Arsenal.kit().tempo)
	weapon().cancel_reload()
	player.slowed = true
	player.rig.arms = ""
	player.rig.pose = "bandage"
	AudioManager.play_sfx_3d("roupa", player.global_position + Vector3(0, 1.0, 0), -4.0)
	return true


func _stop_healing(done: bool) -> void:
	healing = 0.0
	player.slowed = false
	if player.rig.pose == "bandage":
		player.rig.pose = "idle"
	if done:
		if kits > 0:
			kits -= 1
		else:
			GameState.spare_kits -= 1
		player.health = minf(Player.MAX_HEALTH, player.health + float(Arsenal.kit().cura))
		player.health_changed.emit(player.health, Player.MAX_HEALTH)


# ------------------------------------------------------------------ ciclo

func _physics_process(delta: float) -> void:
	if police == null or not police.active:
		return
	_hit_mark = maxf(0.0, _hit_mark - delta * 3.0)
	_swap = maxf(0.0, _swap - delta)
	_hold = maxf(0.0, _hold - delta)
	if healing > 0.0:
		if player.downed or player.health <= 0.0:
			_stop_healing(false)
		else:
			healing -= delta
			if healing <= 0.0:
				_stop_healing(true)
	for id in SLOTS:
		if (weapons[id] as Firearm).tick(delta):
			reloaded.emit()
	if not drawn:
		return
	if police.why_not_draw() != "" or player.downed or not police.active:
		if not DialogueManager.is_active() or not police.in_confrontation():
			holster(true)
			return
	_look()
	_control(delta)
	if drawn:                # um disparo sem motivo pode ter custado a arma
		_animate(delta)


## O que está no centro da tela (ou para onde o robô mira).
func _look() -> void:
	var space := player.get_world_3d().direct_space_state
	var from := shoulder()
	var target: Dictionary
	if bot_point is Vector3:
		target = Ballistics.trace(space, from, (bot_point - from).normalized(), REACH, [player.get_rid()], _anyone)
	else:
		var ray := camera_rig.view_ray()
		var dir: Vector3 = ray[1]
		# a partir da altura do jogador, para não mirar no que está entre ele e a câmera
		var skip := maxf(0.0, (from - (ray[0] as Vector3)).dot(dir) + 0.15)
		target = Ballistics.trace(space, (ray[0] as Vector3) + dir * skip, dir, REACH, [player.get_rid()], _anyone)
	aim_point = target.pos
	aim_node = target.node as NPC
	safe = true
	hint = ""
	if aim_node != null and not police.is_threat(aim_node):
		safe = false
		hint = police.calm_reason(aim_node)
	elif player.cover.active and not player.cover.angle_ok:
		safe = false
		hint = "Sem ângulo daqui"
	else:
		var near := Ballistics.trace(space, from, (aim_point - from).normalized(), 1.2, [player.get_rid()], _anyone)
		if String(near.kind) in ["mundo", "objeto", "veiculo"] and from.distance_to(aim_point) > 1.9:
			safe = false
			hint = "Sem ângulo daqui"


func _anyone(_n: Node) -> bool:
	return true


## De onde sai o disparo (a peça na mão só dá o clarão).
func shoulder() -> Vector3:
	var basis := Basis(Vector3.UP, camera_rig.yaw)
	return player.global_position + Vector3(0, 1.0 if player.is_low() else 1.45, 0) + basis.x * (0.16 * camera_rig.shoulder_side)


func muzzle() -> Vector3:
	var kind := String(weapon().def.modelo)
	return player.rig.prop(kind).muzzle() if player.rig.has_prop(kind) else shoulder()


func _control(delta: float) -> void:
	var act := police.can_act() and not player.downed and healing <= 0.0
	var pressed := act and (bot_fire or (not player.use_input_override and Input.is_action_pressed("fire")))
	var just := pressed and not _fire_was
	_fire_was = pressed
	_pending = maxf(0.0, _pending - delta)
	if just and not player.aiming and not weapon().is_reloading():
		_hold = HOLD_AFTER_SHOT
		_pending = RAISE_TIME + 0.3
	var up := player.aiming and not weapon().is_reloading() and _swap <= 0.0 and (safe or police.in_confrontation() and aim_node == null)
	_raise = clampf(_raise + (delta if up else -delta * 2.0), 0.0, RAISE_TIME)
	if _pending > 0.0:
		if _raise >= RAISE_TIME:
			_pending = 0.0
			_try_fire()
	elif just or (pressed and bot_fire):
		_try_fire()


func _try_fire() -> void:
	var w := weapon()
	if w.is_reloading():
		return
	if w.is_empty():
		AudioManager.play_sfx_3d("clique_seco", muzzle(), -4.0)
		reload()
		return
	if not is_ready_to_fire() or not w.can_fire():
		return
	if not safe:
		return
	_hold = maxf(_hold, HOLD_AFTER_SHOT) if not Input.is_action_pressed("aim") else _hold
	shoot()


## O disparo em si.
func shoot() -> void:
	var w := weapon()
	var from := shoulder()
	var move := clampf(Vector2(player.velocity.x, player.velocity.z).length() / Player.WALK, 0.0, 1.5)
	var dir := Ballistics.scatter((aim_point - from).normalized(), w.spread(move, player.is_low()), _rng)
	w.fire()
	var hit := Ballistics.trace(player.get_world_3d().direct_space_state, from, dir, float(w.def.alcance), [player.get_rid()], police.is_threat)
	var tip := muzzle()
	if w.is_stun():
		_fx.arc(tip, hit.pos)
	else:
		_fx.shot(tip, hit)
		GameState.service_count("disparos")
	AudioManager.play_sfx_3d(String(w.def.som), tip, 2.0, _rng.randf_range(0.96, 1.05), 160.0)
	camera_rig.kick(float(w.def.coice[0]) * _rng.randf_range(0.8, 1.15), float(w.def.coice[1]) * _rng.randf_range(-1.0, 1.0))
	camera_rig.shake(0.25)
	if hit.node != null:
		_hit_mark = 1.0
	fired.emit(hit)
	police.on_shot(from, hit, w)


func _animate(delta: float) -> void:
	var rig := player.rig
	var w := weapon()
	if healing > 0.0:
		rig.arms = ""
		return
	rig.reload_t = w.reload_progress()
	if w.is_reloading():
		rig.arms = "reload"
	elif player.aiming and (safe or aim_node == null):
		rig.arms = "aim"
	elif player.cover.active and player.cover.high:
		rig.arms = "ready_high"
	else:
		rig.arms = "armed"
	var from := shoulder()
	var d := aim_point - from
	var want := atan2(d.y, Vector2(d.x, d.z).length()) if player.aiming else 0.0
	rig.aim_pitch = Util.damp(rig.aim_pitch, clampf(want, -0.9, 0.8), 16.0, delta)
	if player.aiming:
		rig.look_target = null
