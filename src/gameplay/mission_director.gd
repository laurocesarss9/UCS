class_name MissionDirector
extends Node
## Executa as ações de mundo pedidas pelas missões e cinemáticas (EventBus.mission_action):
## cinemáticas, clima, hora, teletransporte, fade, portas, máquinas, NPCs, viaturas, parceiro, música e rádio; e põe em
## andamento a operação, a vigia ou a perseguição de um objetivo.
## O MissionManager resolve as ações de estado (flags, reputação, XP, itens).

var world: World
var player: Player
var camera_rig: CameraRig
var entities: WorldEntities
var crowd: Crowd
var cinematics: CinematicPlayer
var police: PoliceDirector
var driving: Driving
var operation: StoryFight = null     # operação em andamento (objetivo "confront")
var watch: StoryWatch = null         # vigia em andamento (objetivo "watch")
var chase: StoryChase = null         # perseguição em andamento (objetivo "chase")


func setup(w: World, p: Player, cam: CameraRig, ents: WorldEntities, c: Crowd, cin: CinematicPlayer) -> void:
	name = "DiretorDeMissao"
	world = w
	player = p
	camera_rig = cam
	entities = ents
	crowd = c
	cinematics = cin
	cinematics.action_runner = run_action
	EventBus.mission_action.connect(run_action)


func run_action(a: Dictionary) -> void:
	if a.has("if") and not Util.check_condition(a["if"], GameState.flags):
		return
	var kind := str(a.get("action", ""))
	match kind:
		"play_cinematic":
			cinematics.play(str(a.get("id", "")))
		"set_weather":
			if world.weather != null:
				world.weather.set_weather(str(a.get("id", "limpo")), float(a.get("transition", 20.0)))
		"set_time":
			if world.time_of_day != null:
				world.time_of_day.set_hour(float(a.get("hour", world.time_of_day.hour)))
				if a.has("paused"):
					world.time_of_day.paused = bool(a["paused"])
		"teleport_player":
			_teleport(a)
		"fade":
			EventBus.fade_requested.emit(bool(a.get("to_black", true)), float(a.get("duration", 0.6)))
		"door":
			var d := entities.door(str(a.get("id", "")))
			if d != null:
				if a.has("locked"):
					d.set_locked(bool(a["locked"]))
				if a.has("open"):
					d.set_open(bool(a["open"]), bool(a.get("instant", false)))
		"npc":
			_npc(a)
		"siren":
			var v := entities.vehicle(str(a.get("id", "")))
			if v != null:
				v.set_siren(bool(a.get("on", true)))
		"vehicle":
			_vehicle(a)
		"partner":
			# quem anda com Ventura daqui em diante; sem "id", ninguém: ele volta para o lugar dele, ou fica ali ("fica")
			var who := entities.npc(str(a.get("id", "")))
			if who == null:
				police.partner.leave(bool(a.get("fica", false)))
			elif police.partner.npc != who:
				police.partner.join(who)
		"conversa":
			# conversa escrita ("conversas" da missão) que o parceiro puxa pelo caminho; sem "id", encerra a que houver
			var key := str(a.get("id", ""))
			police.partner.talk.drop_story()
			if key != "":
				police.partner.talk.tell_story(key, MissionManager.active_mission().get("conversas", {}).get(key, []))
		"confront":
			_start_operation(str(a.get("id", "")))
		"watch":
			_start_watch(str(a.get("id", "")))
		"chase":
			_start_chase(str(a.get("id", "")))
		"prensa":
			_press(a)
		"music":
			AudioManager.play_music(str(a.get("name", "")), float(a.get("fade", 2.0)))
		"stop_music":
			AudioManager.stop_music(float(a.get("fade", 2.0)))
		"sfx":
			AudioManager.play_sfx(str(a.get("name", "")), float(a.get("volume", 0.0)))
		"crowd":
			if crowd != null:
				crowd.enabled = bool(a.get("enabled", true))
		"alerta":
			# operação policial num bairro: moradores para casa, comércio de portas baixadas
			EventBus.district_alert.emit(str(a.get("district", "")), bool(a.get("active", true)))
		"radio":
			# Chamada de rádio: diálogo sem câmera de conversa, o jogador segue no controle.
			var id := str(a.get("dialogue", ""))
			if DialogueManager.has_dialogue(id) and not DialogueManager.is_active():
				DialogueManager.start(id, {"ventura": player})
		"dialogue":
			var did := str(a.get("dialogue", ""))
			if MissionManager.is_resuming():
				return                   # num jogo continuado, a conversa espera Ventura ir até a pessoa
			var parts := {"ventura": player}
			for key: String in (a.get("participants", {}) as Dictionary).keys():
				var e := WorldRegistry.get_entity(str(a["participants"][key]))
				if e != null:
					parts[key] = e
			if DialogueManager.has_dialogue(did):
				DialogueManager.start(did, parts)
		"title_card":
			EventBus.title_card_requested.emit(str(a.get("title", "")), str(a.get("subtitle", "")), float(a.get("duration", 4.0)))
		"player_pose":
			player.rig.pose = str(a.get("pose", "idle"))
		"player_control":
			player.set_control(bool(a.get("enabled", true)))
		"save":
			SaveSystem.save_game.call_deferred()
		"":
			pass
		_:
			push_warning("[MissionDirector] Ação desconhecida: %s" % kind)


func _start_operation(id: String) -> void:
	if operation != null and is_instance_valid(operation):
		operation.cancel()
	operation = StoryFight.start(self, id)


func _start_watch(id: String) -> void:
	if watch != null and is_instance_valid(watch):
		watch.cancel()
	watch = StoryWatch.start(self, id)


func _start_chase(id: String) -> void:
	if chase != null and is_instance_valid(chase):
		chase.drop()
	chase = StoryChase.start(self, id)


## Encerra a operação, a vigia e a perseguição em andamento, sem consequências (fim da partida, novo jogo).
func reset() -> void:
	if operation != null and is_instance_valid(operation):
		operation.cancel()
	operation = null
	if watch != null and is_instance_valid(watch):
		watch.cancel()
	watch = null
	if chase != null and is_instance_valid(chase):
		chase.drop()
	chase = null
	for id: String in entities.machines:
		entities.machine(id).reset()


## {"action":"prensa","id":..., "modo": "tampa" (só ela trabalha) | "fila" (os carros entram: "primeiro", "intervalo", em
##  segundos) | "parada" (num jogo continuado, como a operação a deixou; "alguem": ainda há gente no último carro) |
##  "abrir" (o porta-malas; "quem": quem sai de lá, sentado na beira) | "nova"}
func _press(a: Dictionary) -> void:
	var m := entities.machine(str(a.get("id", "")))
	if m == null:
		push_warning("[MissionDirector] Máquina inexistente: %s" % str(a.get("id", "")))
		return
	match str(a.get("modo", "")):
		"tampa":
			m.run(float(a.get("primeiro", 1.0)), float(a.get("intervalo", 4.0)), true)
		"fila":
			m.run(float(a.get("primeiro", 30.0)), float(a.get("intervalo", 12.0)))
		"parada":
			if MissionManager.is_resuming() or m.phase != PressLine.Phase.HALT:
				m.leave_stopped(int(GameState.get_flag(m.line_id + StoryDanger.ENTERED, 0)), bool(a.get("alguem", false)))
		"abrir":
			m.open_boot()
			var who := entities.npc(str(a.get("quem", "")))
			if who != null:
				var seat := m.rider_spot()
				who.set_present(true)
				who.place(seat.origin, CityLayout.yaw_from_dir(-seat.basis.z))
				who.set_pose(str(a.get("pose", "sit")))
		_:
			m.reset()


## Um ponto do chão: [x, z], ou {"entity": id ou "player", "offset": [x, y, z] no referencial dela}, como nas cinemáticas.
func _ground(v: Variant) -> Vector3:
	var at := Vector2.ZERO
	if v is Dictionary:
		var id := str(v.get("entity", ""))
		var e: Node3D = player if id == "player" else WorldRegistry.get_entity(id)
		if e == null:
			push_warning("[MissionDirector] Lugar ao lado de quem não existe: %s" % str(v))
			return player.global_position
		var p := e.global_position + Basis(Vector3.UP, e.global_rotation.y) * Util.vec3(v.get("offset", [0, 0, 0]))
		at = Vector2(p.x, p.z)
	else:
		at = Util.vec2(v)
	return Vector3(at.x, world.layout.surface_height(at.x, at.y), at.y)


func _teleport(a: Dictionary) -> void:
	var pos: Variant = null
	if a.has("target"):
		pos = WorldRegistry.get_target_position(str(a["target"]))
	elif a.has("pos"):
		pos = _ground(a["pos"])
	if pos == null:
		push_warning("[MissionDirector] Destino de teletransporte inválido: %s" % str(a))
		return
	var p: Vector3 = pos
	if a.has("offset"):
		p += Util.vec3(a["offset"])
	var yaw := player.rotation.y
	if a.has("face"):
		yaw = CityLayout.yaw_from_dir(_ground(a["face"]) - p)
	elif a.has("yaw"):
		yaw = deg_to_rad(float(a["yaw"]))
	player.teleport(p, yaw)


## {"action":"vehicle","id":..., "visible", "place":[x,z], "yaw"/"face", "locked": motivo ("" libera), "repair"}
func _vehicle(a: Dictionary) -> void:
	var car := entities.vehicle(str(a.get("id", "")))
	if car == null:
		push_warning("[MissionDirector] Veículo inexistente: %s" % str(a.get("id", "")))
		return
	if a.has("place") and not (MissionManager.is_resuming() and car.visible and car.drivable):     # o lugar das de dirigir vem salvo
		var v := Util.vec2(a["place"])
		var yaw := deg_to_rad(float(a["yaw"])) if a.has("yaw") else car.rotation.y
		if a.has("face"):
			var f := Util.vec2(a["face"])
			yaw = CityLayout.yaw_from_dir(Vector3(f.x - v.x, 0, f.y - v.y))
		if bool(a.get("repair", false)):
			car.repair()
		car.place(Vector3(v.x, world.layout.surface_height(v.x, v.y), v.y), yaw)
		car.park()
	if a.has("locked"):
		car.locked = str(a["locked"])
	car.set_present(bool(a.get("visible", true)))


## {"action":"npc","id":..., "pose", "place": ponto (_ground) | "place_at": alvo, "yaw"/"face": ponto, "when_hidden",
##  "visible", "talk", "mood" (expressão do rosto), "leva"/"solta" (HandProp), "walk": [ponto, ...], "speed", "arrive_pose"}
func _npc(a: Dictionary) -> void:
	var n := entities.npc(str(a.get("id", "")))
	if n == null:
		push_warning("[MissionDirector] NPC inexistente: %s" % str(a.get("id", "")))
		return
	if a.has("visible"):
		n.set_present(bool(a["visible"]))
	if a.has("talk"):
		n.talk_enabled = bool(a["talk"])
	if a.has("mood"):
		n.rig.mood = str(a["mood"])
	if a.has("leva"):
		n.rig.set_prop(str(a["leva"]), true)
	if a.has("solta"):
		n.rig.set_prop(str(a["solta"]), false)
	var target: Variant = null
	if a.has("place"):
		target = _ground(a["place"])
	elif a.has("place_at"):
		target = WorldRegistry.get_target_position(str(a["place_at"]))
	if target != null:
		var p: Vector3 = target
		var yaw := n.rotation.y
		if a.has("face"):
			yaw = CityLayout.yaw_from_dir(_ground(a["face"]) - p)
		elif a.has("yaw"):
			yaw = deg_to_rad(float(a["yaw"]))
		if bool(a.get("when_hidden", false)):
			n.place_when_hidden(p, yaw, str(a.get("pose", "")))
		else:
			n.stop_walking()
			n.place(p, yaw)
	if a.has("walk"):
		var pts := PackedVector3Array()
		for q: Variant in a["walk"]:
			pts.append(_ground(q))
		n.walk_path(pts, false, float(a.get("speed", 1.4)), str(a.get("arrive_pose", "")))
	elif a.has("pose") and not bool(a.get("when_hidden", false)):
		n.set_pose(str(a["pose"]))
