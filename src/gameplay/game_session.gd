class_name GameSession
extends Node
## Uma partida no mundo carregado: cria o jogador, a câmera, as entidades da história, a
## multidão e os diretores (missão, cinemática, diálogo, polícia); liga HUD, salvamento, morte/renascimento
## e o rastreio de bairros. O Main controla os estados (menu, jogo, pausa) por cima disto.

const MAIN_MISSION := "m00_primeiro_plantao"
## Planos do fundo do menu principal: [de, até, olhar, olhar_até, duração].
const MENU_SHOTS := [
	[Vector3(-140, 72, 480), Vector3(-90, 60, 430), Vector3(-70, 8, 150), Vector3(-40, 6, 110), 26.0],
	[Vector3(28, 30, 34), Vector3(58, 40, 8), Vector3(148, 30, -150), Vector3(160, 34, -162), 24.0],
	[Vector3(-215, 22, -335), Vector3(-160, 20, -345), Vector3(-160, 11, -400), Vector3(-100, 11, -400), 24.0],
	[Vector3(-20, 9, 262), Vector3(60, 11, 250), Vector3(40, 3, 215), Vector3(120, 4, 210), 24.0],
]

const SHIFT_START := Vector3(-178.0, 0.0, 20.2)      # plantão livre: calçada da Rua da Conecta Cell
const SHIFT_HOUR := 9.0
const SHIFT_CAR := "viatura_plantao"                  # a de quem não escolheu outra no quadro de chaves (Garage)
const DARK := 0.5                                     # quando o tempo passa num corte, a tela leva isto para escurecer...
const REST := 0.9                                     # ... e fica isto no escuro (s)

signal mission_summary(summary: Dictionary)

var world: World
var ui: UIRoot
var player: Player
var camera_rig: CameraRig
var entities: WorldEntities
var crowd: Crowd
var traffic: Traffic
var cinematics: CinematicPlayer
var mission_director: MissionDirector
var dialogue_director: DialogueDirector
var police: PoliceDirector
var driving: Driving
var ambience: Ambience
var spots: SpotSounds                  # sons que vêm de um lugar: gaivota, apito de navio
var next_chapter: StoryOffer
var guide: RouteGuide
var water: WaterRescue
var care: HealthCare
var garage: Garage
var payroll: Payroll
var shopping: Shopping
var affairs: InternalAffairs
var wardrobe: Wardrobe
var own_car: OwnCar
var partner_id := "npc_pacheco"       # com quem Ventura patrulha no plantão livre ("" = sozinho)
var playing := false

var _district := ""
var _district_accum := 0.0
var _menu_shot := -1
var _menu_t := 0.0
var _menu_prefetched := false
var _respawning := false


func setup(w: World, u: UIRoot) -> void:
	name = "Sessao"
	world = w
	ui = u
	player = Player.new()
	player.name = "Ventura"
	world.entities_root.add_child(player)
	camera_rig = CameraRig.new()
	camera_rig.name = "Camera"
	world.add_child(camera_rig)
	player.set_camera_rig(camera_rig)
	camera_rig.attach(player)
	camera_rig.camera.make_current()
	camera_rig.face_light.time_of_day = world.time_of_day
	WorldRegistry.player = player
	WorldRegistry.camera = camera_rig.camera

	entities = WorldEntities.new()
	entities.name = "Historia"
	world.entities_root.add_child(entities)
	entities.spawn(world.layout)

	crowd = Crowd.new()
	crowd.name = "Multidao"
	world.entities_root.add_child(crowd)
	crowd.setup(world.layout, world.time_of_day, world.weather)
	traffic = Traffic.new()
	world.entities_root.add_child(traffic)
	traffic.setup(world.layout, world.fleet, crowd, world.time_of_day)
	traffic.struck.connect(func(c: TrafficCar, by: Vehicle, strength: float) -> void: police.road.on_car_struck(c, by, strength))
	traffic.toppled.connect(func(c: TrafficCar, by: Vehicle) -> void: police.road.on_bike_down(c, by))

	cinematics = CinematicPlayer.new()
	cinematics.name = "Cinematicas"
	cinematics.camera_rig = camera_rig
	add_child(cinematics)
	mission_director = MissionDirector.new()
	add_child(mission_director)
	mission_director.setup(world, player, camera_rig, entities, crowd, cinematics)
	dialogue_director = DialogueDirector.new()
	add_child(dialogue_director)
	dialogue_director.setup(player, camera_rig, cinematics, crowd)
	police = PoliceDirector.new()
	add_child(police)
	police.setup(world, player, camera_rig, crowd)
	mission_director.police = police
	driving = Driving.new()
	add_child(driving)
	driving.setup(player, camera_rig, police)
	mission_director.driving = driving
	for id: String in entities.vehicles:
		var v: Vehicle = entities.vehicles[id]
		if v.drivable:
			v.add_handles(driving.can_enter, driving.enter)
			v.add_rear_handles(police.rear_door_text, police.use_rear_door)
	guide = RouteGuide.new()
	add_child(guide)
	guide.setup(world.layout, driving)
	water = WaterRescue.new()
	add_child(water)
	water.setup(self)
	care = HealthCare.new()
	add_child(care)
	care.setup(self)
	garage = Garage.new()
	add_child(garage)
	garage.setup(self)
	payroll = Payroll.new()
	add_child(payroll)
	payroll.setup(self)
	own_car = OwnCar.new()
	add_child(own_car)
	own_car.setup(self)
	wardrobe = Wardrobe.new()
	add_child(wardrobe)
	wardrobe.setup(self)
	shopping = Shopping.new()
	add_child(shopping)
	shopping.setup(self)
	affairs = InternalAffairs.new()
	add_child(affairs)
	affairs.setup(self)
	ambience = Ambience.new()
	add_child(ambience)
	ambience.setup(world)
	ambience.crowd = crowd
	spots = SpotSounds.new()
	add_child(spots)
	spots.setup(world, crowd, player)
	next_chapter = StoryOffer.new()
	add_child(next_chapter)
	next_chapter.setup(self)

	ui.hud.setup(world, player)
	ui.hud.police.setup(police)
	ui.hud.police.touch = ui.touch
	ui.hud.combat.setup(police)
	ui.hud.combat.touch = ui.touch
	ui.hud.struggle.setup(police)
	ui.hud.watch.setup(mission_director)
	ui.hud.road.setup(police)
	ui.hud.road.touch = ui.touch
	ui.hud.drive.setup(driving)
	ui.hud.drive.touch = ui.touch
	ui.hud.drive.guide = guide
	ui.hud.minimap.guide = guide
	ui.hud.minimap.driving = driving
	ui.map_screen.setup(world)
	ui.map_screen.guide = guide
	ui.perf.crowd = crowd
	ui.perf.streamer = world.streamer
	ui.perf.fleet = world.fleet
	ui.perf.traffic = traffic
	ui.touch.camera_rig = camera_rig
	ui.touch.interactor = player.interactor

	SaveSystem.register_provider("player", player.to_dict, player.from_dict)
	SaveSystem.register_provider("world", world.to_dict, world.from_dict)
	SaveSystem.register_provider("entities", entities.to_dict, _load_entities)

	EventBus.cinematic_started.connect(_on_cinematic_started)
	EventBus.cinematic_finished.connect(_on_cinematic_finished)
	player.died.connect(_on_player_died)
	MissionManager.mission_completed.connect(_on_mission_completed)
	_teleport_to_spawn()
	player.set_control(false)


# ------------------------------------------------------------------ início de partida
## Campanha do começo, sem nada do que foi jogado antes.
func new_game() -> void:
	_play(MAIN_MISSION, {})


## Joga, ou rejoga, um capítulo a partir de como a campanha estava antes dele.
func play_chapter(mission_id: String) -> void:
	_play(mission_id, Campaign.before(mission_id))


func _play(mission_id: String, from: Dictionary) -> void:
	prepare()
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	GameState.from_dict(from.get("state", {}))
	GameState.milestones = (from.get("milestones", {}) as Dictionary).duplicate(true)
	MissionManager.reset()
	MissionManager.load_completed(from)
	entities.reset_to_layout(world.layout)
	_assume(mission_id)
	var start: Dictionary = MissionManager.missions.get(mission_id, {}).get("start", {})
	world.time_of_day.set_hour(float(start.get("hour", 7.0)))
	world.time_of_day.paused = false
	world.weather.set_weather(str(start.get("weather", "limpo")), 0.0)
	_teleport_to_spawn()
	_begin()
	MissionManager.start_mission(mission_id)
	EventBus.player_spawned.emit()


## Escolhas de quem não jogou o capítulo anterior (ou jogou numa versão antiga).
func _assume(mission_id: String) -> void:
	var known: Dictionary = MissionManager.missions.get(mission_id, {}).get("assume", {})
	for k: String in known:
		if not GameState.flags.has(k):
			GameState.set_flag(k, known[k])


## Começa, com a partida em andamento, o capítulo que esperava por Ventura (StoryOffer). A missão abre com
## uma cinemática, que acerta hora, clima e lugar; aqui só se cobre o corte.
func take_offer(mission_id: String) -> void:
	player.set_control(false)
	police.reset()
	EventBus.fade_requested.emit(true, 0.5)
	await get_tree().create_timer(0.6, false).timeout
	if not playing or MissionManager.is_active():
		return
	_assume(mission_id)
	police.partner.leave()
	police.begin_duty()
	MissionManager.start_mission(mission_id)


## Plantão livre: patrulha sem missão, a pé ou de viatura. A carreira (patente, reputação e folha de serviço)
## continua de um plantão para o outro, separada da campanha.
func new_shift() -> void:
	prepare()
	SaveSystem.current_slot = SaveSystem.SHIFT
	GameState.reset()
	var career := SaveSystem.read_save(SaveSystem.SHIFT)
	if not career.is_empty():
		GameState.from_dict(career.get("game_state", {}))
	GameState.off_duty = false               # o plantão começa de farda
	MissionManager.reset()
	entities.reset_to_layout(world.layout)
	var ride := garage.start_shift()
	world.time_of_day.set_hour(SHIFT_HOUR)
	world.time_of_day.paused = false
	world.weather.set_weather("limpo", 0.0)
	var start := SHIFT_START
	if world.layout.ped != null:
		start = world.layout.ped.position(world.layout.ped.nearest(SHIFT_START, 60.0))
	start.y = world.layout.surface_height(start.x, start.z)
	player.teleport(start, PI)
	_begin()
	police.calls.begin_shift()
	if partner_id != "":
		police.partner.join(entities.npc(partner_id))
	EventBus.player_spawned.emit()
	EventBus.notify("Plantão livre: %s. %s está no meio-fio, à sua frente." % [GameState.rank_name(), Garage.subject(ride)], "objective")


func continue_game() -> bool:
	var data := SaveSystem.read_save()
	if data.is_empty():
		return false
	prepare()
	SaveSystem.current_slot = SaveSystem.CAMPAIGN
	MissionManager.reset()
	entities.reset_to_layout(world.layout)
	SaveSystem.apply_loaded(data)
	entities.sync_collected()
	_begin()
	EventBus.player_spawned.emit()
	EventBus.notify("Jogo carregado.", "info")
	return true


## Deixa a cidade como no começo de uma partida, sem nenhuma em andamento (também antes do teste de desempenho).
func prepare() -> void:
	DialogueManager.stop()
	if cinematics.is_playing():
		cinematics.skip()
	_menu_shot = -1
	camera_rig.release_shot()
	EventBus.letterbox_requested.emit(false)
	driving.abandon()
	mission_director.reset()
	police.reset()
	police.partner.leave()
	traffic.restart()
	world.fleet.reset()
	crowd.clear()
	crowd.enabled = true


## A tela escurece, o relógio anda `hours` e Ventura volta onde estava: um atendimento, uma refeição. `meanwhile` é o que
## acontece no escuro.
func pass_time(hours: float, meanwhile: Callable = Callable()) -> void:
	EventBus.fade_requested.emit(true, DARK)
	await get_tree().process_frame
	await get_tree().process_frame         # o fim da conversa devolve o controle: só depois ele fica parado
	player.set_control(false)
	await get_tree().create_timer(DARK + REST).timeout
	if playing and player.health > 0.0:
		world.time_of_day.set_hour(fposmod(world.time_of_day.hour + hours, 24.0))
		if meanwhile.is_valid():
			meanwhile.call()
		player.set_control(not DialogueManager.is_active() and not cinematics.is_playing())
	EventBus.fade_requested.emit(false, DARK * 1.6)


func _begin() -> void:
	playing = true
	police.active = true
	police.begin_duty()
	_district = ""
	_respawning = false
	player.revive()
	wardrobe.dress()
	own_car.restore()
	player.set_control(true)
	camera_rig.snap_behind(player.rotation.y)
	GameState.counting_time = true
	ambience.listener = player
	ui.show_hud(true)


func _teleport_to_spawn() -> void:
	player.teleport(world.layout.player_spawn, world.layout.player_spawn_yaw)


func _load_entities(d: Variant) -> void:
	if d is Dictionary:
		entities.from_dict(d)


## Volta ao estado de "menu": para a missão em andamento e a contagem de tempo.
func end_session() -> void:
	playing = false
	driving.abandon()
	mission_director.reset()
	police.reset()
	police.partner.leave()
	police.active = false
	ambience.listener = null
	GameState.counting_time = false
	DialogueManager.stop()
	if cinematics.is_playing():
		cinematics.skip()
	MissionManager.reset()
	player.set_control(false)
	ui.show_hud(false)
	EventBus.letterbox_requested.emit(false)


# ------------------------------------------------------------------ fundo do menu principal
func start_menu_camera() -> void:
	_menu_shot = 0
	_menu_t = 0.0
	_menu_prefetched = false
	# a tela ainda está preta: monta já o detalhe em volta do primeiro plano
	world.streamer.ensure_loaded(MENU_SHOTS[0][2])
	_apply_menu_shot(true)


func _apply_menu_shot(cut: bool) -> void:
	var s: Array = MENU_SHOTS[_menu_shot]
	var k := clampf(_menu_t / float(s[4]), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var from: Vector3 = (s[0] as Vector3).lerp(s[1], k)
	var look: Vector3 = (s[2] as Vector3).lerp(s[3], k)
	camera_rig.set_shot(from, look, 0.0, cut, 62.0)


func _process(delta: float) -> void:
	if _menu_shot >= 0:
		_menu_t += delta
		var dur: float = MENU_SHOTS[_menu_shot][4]
		if not _menu_prefetched and _menu_t >= dur - 5.0:
			# carrega em segundo plano o entorno do próximo plano antes do corte
			var nxt: Array = MENU_SHOTS[(_menu_shot + 1) % MENU_SHOTS.size()]
			world.streamer.prefetch(nxt[0], 8.0)
			world.streamer.prefetch(nxt[2], 8.0)
			_menu_prefetched = true
		if _menu_t >= dur:
			_menu_shot = (_menu_shot + 1) % MENU_SHOTS.size()
			_menu_t = 0.0
			_menu_prefetched = false
			ui.overlay.set_black(true)
			ui.overlay.fade(false, 1.2)
			_apply_menu_shot(true)
		else:
			_apply_menu_shot(false)
		return
	if not playing:
		return
	_district_accum += delta
	if _district_accum >= 0.5:
		_district_accum = 0.0
		_update_district()


func _update_district() -> void:
	var id := world.district_at(player.global_position)
	if id == _district or id == "":
		return
	_district = id
	player.district_id = id
	var info := world.district_info(id)
	EventBus.district_entered.emit(id, str(info.get("name", id)), str(info.get("subtitle", "")))


# ------------------------------------------------------------------ cinemáticas
func _on_cinematic_started(_id: String) -> void:
	player.set_control(false)


func _on_cinematic_finished(_id: String) -> void:
	if not playing:
		return
	await get_tree().process_frame
	if cinematics.is_playing():
		return
	if not DialogueManager.is_active():
		player.set_control(true)


# ------------------------------------------------------------------ morte e renascimento
func _on_player_died() -> void:
	if _respawning:
		return
	_respawning = true
	var again := MissionManager.can_regroup()
	var place := care.nearest(player.global_position)
	EventBus.notify("Ventura caiu. Pacheco conseguiu tirar você de lá." if again else "Ventura foi socorrido e levado %s." % place.to, "negative")
	EventBus.fade_requested.emit(true, 1.2)
	await get_tree().create_timer(1.6).timeout
	if again and MissionManager.can_regroup():
		police.apply_outcome("confronto/derrota", null)
		MissionManager.regroup(true)
	else:
		player.teleport(place.at + Vector3(0, 0.1, 0), place.yaw)
	player.revive()
	EventBus.fade_requested.emit(false, 1.2)
	_respawning = false


# ------------------------------------------------------------------ fim de missão
func _on_mission_completed(_id: String, summary: Dictionary) -> void:
	await get_tree().create_timer(1.2).timeout
	mission_summary.emit(summary)
