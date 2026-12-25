class_name World
extends Node3D
## Mundo jogável. Monta o mapa a partir do JSON em etapas (emitindo progresso para a tela de
## carregamento). A camada base (relevo, cidade, comunidade, orla, marcos e toda a colisão fixa)
## é montada uma vez; a camada de detalhe (postes, árvores, objetos, detalhes das
## casas, fios e letreiros) é dividida por célula (DetailIndex) e carregada em volta do jogador e
## da câmera pelo CellStreamer. Os carros parados e os do trânsito são da Fleet. Depois vêm o céu, o sol,
## o mar, o ciclo dia/noite, o clima e a iluminação pública. Registra POIs no WorldRegistry.

signal progress(fraction: float, label: String)
signal world_ready()

const MAP_PATH := "res://data/world/rio_fase1.json"

var layout: CityLayout
var colliders: StaticColliders
var ocean: Ocean
var time_of_day: TimeOfDay
var weather: Weather
var street_lights: StreetLights
var environment: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var static_root: Node3D
var detail_root: Node3D
var entities_root: Node3D
var detail_index: DetailIndex
var streamer: CellStreamer
var shops: ShopDirector
var fleet: Fleet
var map_image: Image
var stats: Dictionary = {}
var built := false
var build_ms := 0


func build_async(map_path: String = MAP_PATH) -> bool:
	var t0 := Time.get_ticks_msec()
	var q: Dictionary = Settings.profile
	static_root = Node3D.new()
	static_root.name = "Estatico"
	static_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(static_root)
	detail_root = Node3D.new()
	detail_root.name = "Detalhe"
	detail_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(detail_root)
	colliders = StaticColliders.new()
	colliders.name = "Colisao"
	add_child(colliders)
	entities_root = Node3D.new()
	entities_root.name = "Entidades"
	add_child(entities_root)

	await _step(0.03, "Lendo o mapa")
	layout = CityLayout.load_from_file(map_path)
	if layout == null:
		return false
	WorldRegistry.layout = layout
	Fleet.warm_up(VehicleCatalog.models().keys())

	await _step(0.14, "Modelando morros e praias")
	var detail := float(Settings.profile.get("body_detail", 1.0))
	stats.terreno = TerrainBuilder.build(layout, static_root, colliders, detail)

	await _step(0.34, "Erguendo a cidade")
	var batcher := CellBatcher.new()
	stats.cidade = CityBuilder.build(layout, batcher)
	stats.vias = WayBuilder.build(layout, batcher)

	await _step(0.5, "Subindo o morro")
	stats.comunidade = FavelaBuilder.build(layout, batcher)

	await _step(0.62, "Orla, avenida e marcos")
	CoastBuilder.build(layout, batcher)
	stats.marcos = LandmarkBuilder.build(layout, batcher, static_root)
	stats.patios = YardBuilder.build(layout, batcher)
	stats.planos = PlanBuilder.build(layout, batcher)

	await _step(0.72, "Otimizando a geometria")
	var range_scale := clampf(float(q.get("detail_distance", 200.0)) / 200.0, 0.3, 1.5)
	layout.signs.append_array(batcher.signs)
	batcher.signs.clear()
	stats.malhas = batcher.commit(static_root, colliders, range_scale)
	stats.corpos = colliders.body_count()
	stats.formas = colliders.shape_count()

	await _step(0.8, "Postes, árvores e quiosques")
	var t_detail := Time.get_ticks_msec()
	detail_index = DetailIndex.build(layout)
	streamer = CellStreamer.new()
	streamer.name = "Streaming"
	add_child(streamer)
	streamer.setup(layout, detail_index, detail_root, colliders, range_scale)
	stats.celulas = detail_index.cell_count()
	stats.celulas_iniciais = streamer.ensure_loaded(layout.player_spawn, streamer.radius)
	stats.detalhe_ms = Time.get_ticks_msec() - t_detail

	await _step(0.86, "Estacionando os carros")
	fleet = Fleet.new()
	add_child(fleet)
	fleet.setup(layout)
	stats.carros = fleet.parked.size()

	await _step(0.9, "Céu, mar e clima")
	_setup_environment(q)
	ocean = Ocean.new()
	ocean.name = "Oceano"
	ocean.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ocean)
	ocean.setup(layout, q)
	street_lights = StreetLights.new()
	street_lights.name = "IluminacaoPublica"
	street_lights.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(street_lights)
	street_lights.setup(layout, int(q.get("light_pool", 6)), time_of_day)
	shops = ShopDirector.new()
	shops.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(shops)
	shops.setup(layout, time_of_day, clampi(int(q.get("light_pool", 6)) / 3, 1, 3))
	stats.lojas = layout.shops.size()
	_register_pois()

	await _step(0.93, "Vestindo os personagens")
	# personagens da história (rosto e roupa detalhados): montados aqui para não travar o jogo
	# na hora em que entram em cena
	var t_chars := Time.get_ticks_msec()
	var cast: Array[Dictionary] = []
	for id in Appearance.story_characters():
		cast.append(Appearance.for_character(id))
	cast.append(Appearance.helmeted(Appearance.for_character("ventura")))
	await HumanoidMesh.prebuild(cast, get_tree())
	stats.personagens_ms = Time.get_ticks_msec() - t_chars

	await _step(0.96, "Desenhando o mapa")
	map_image = MapRenderer.render(layout, 1.0, false)

	build_ms = Time.get_ticks_msec() - t0
	built = true
	EventBus.settings_changed.connect(apply_quality)
	print("[World] mundo montado em %d ms: %s" % [build_ms, JSON.stringify(stats)])
	progress.emit(1.0, "Pronto")
	world_ready.emit()
	return true


func _step(fraction: float, label: String) -> void:
	progress.emit(fraction, label)
	await get_tree().process_frame
	await get_tree().process_frame


func _setup_environment(q: Dictionary) -> void:
	var compat := QualityProfiles.is_compatibility_renderer()
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	match int(q.get("sky_radiance", 128)):
		64:
			sky.radiance_size = Sky.RADIANCE_SIZE_64
		256:
			sky.radiance_size = Sky.RADIANCE_SIZE_256
		_:
			sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_white = 6.0
	environment.glow_enabled = bool(q.get("glow", true))
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.ssao_enabled = bool(q.get("ssao", false)) and not compat
	environment.ssao_radius = 1.2
	environment.ssao_intensity = 1.6
	environment.ssr_enabled = bool(q.get("ssr", false)) and not compat
	environment.ssr_max_steps = 48
	environment.ssr_fade_in = 0.2
	environment.ssr_fade_out = 2.0
	environment.fog_enabled = true
	environment.fog_aerial_perspective = 0.55
	environment.fog_height = 4.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.08
	world_env = WorldEnvironment.new()
	world_env.name = "Ambiente"
	world_env.environment = environment
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sol"
	sun.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sun.shadow_enabled = bool(q.get("shadows", true))
	match int(q.get("shadow_splits", 2)):
		1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		2:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = float(q.get("shadow_distance", 80.0))
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	# o de compatibilidade não soma o raio do borrão à folga: com a mesma, o terreno faz listras de sombra em si mesmo
	sun.shadow_normal_bias = 2.4 if compat else 1.2
	sun.light_angular_distance = 0.6
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.light_cull_mask &= ~CellBatcher.TUNNEL_LAYER
	_set_shade_reach()
	add_child(sun)

	time_of_day = TimeOfDay.new()
	time_of_day.name = "CicloDiaNoite"
	time_of_day.game_minutes_per_second = 24.0 / maxf(1.0, float(Settings.get_value("game/day_length_min")))
	add_child(time_of_day)
	weather = Weather.new()
	weather.name = "Clima"
	weather.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(weather)
	weather.setup(int(q.get("rain_particles", 1500)))
	weather.set_roofs(WayLayout.roofs(layout))
	time_of_day.weather = weather
	time_of_day.setup(sun, environment, sky_mat)


func _register_pois() -> void:
	for p: Dictionary in layout.pois:
		var pos: Vector3 = p.position
		WorldRegistry.register_poi(p.id, pos, p.get("name", ""), p.get("icon", ""), p.get("map", true),
			String(layout.district_at(pos.x, pos.z).get("id", "")))


## Reaplica o perfil de qualidade sem reconstruir o mundo (sombras, SSAO, SSR, brilho,
## duração do dia). Distância de detalhe e malhas exigem recarregar o mundo.
func apply_quality() -> void:
	var q: Dictionary = Settings.profile
	var compat := QualityProfiles.is_compatibility_renderer()
	if environment != null:
		environment.glow_enabled = bool(q.get("glow", true))
		environment.ssao_enabled = bool(q.get("ssao", false)) and not compat
		environment.ssr_enabled = bool(q.get("ssr", false)) and not compat
	if sun != null:
		sun.shadow_enabled = bool(q.get("shadows", true))
		sun.directional_shadow_max_distance = float(q.get("shadow_distance", 80.0))
		match int(q.get("shadow_splits", 2)):
			1:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			2:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_set_shade_reach()
	if time_of_day != null:
		time_of_day.game_minutes_per_second = 24.0 / maxf(1.0, float(Settings.get_value("game/day_length_min")))


## Diz aos sombreadores até onde a sombra do sol vai: dentro do túnel, dali em diante quem se move fica no escuro sozinho.
func _set_shade_reach() -> void:
	RenderingServer.global_shader_parameter_set("shade_reach", sun.directional_shadow_max_distance if sun.shadow_enabled else 0.1)


## Distrito (id) numa posição do mundo.
func district_at(pos: Vector3) -> String:
	return String(layout.district_at(pos.x, pos.z).get("id", "")) if layout != null else ""


func district_info(id: String) -> Dictionary:
	if layout == null:
		return {}
	for d in layout.districts:
		if d.get("id", "") == id:
			return d
	return {}


func to_dict() -> Dictionary:
	return {"time": time_of_day.to_dict() if time_of_day else {}, "weather": weather.to_dict() if weather else {}}


func from_dict(d: Dictionary) -> void:
	if time_of_day and d.has("time"):
		time_of_day.from_dict(d.time)
	if weather and d.has("weather"):
		weather.from_dict(d.weather)
