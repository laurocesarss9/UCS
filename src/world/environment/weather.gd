class_name Weather
extends Node3D
## Clima tropical: presets com transição suave, chuva (partículas que seguem a câmera), chão que
## molha e seca aos poucos (uniform global `wetness`), vento (`wind_strength`), neblina e relâmpagos.

const PRESETS := {
	"limpo": {"clouds": 0.18, "dark": 0.0, "fog": 0.0, "rain": 0.0, "wind": 0.25, "sun": 1.0},
	"nublado": {"clouds": 0.78, "dark": 0.28, "fog": 0.12, "rain": 0.0, "wind": 0.45, "sun": 0.5},
	"chuva_leve": {"clouds": 0.88, "dark": 0.42, "fog": 0.22, "rain": 0.35, "wind": 0.55, "sun": 0.32},
	"chuva": {"clouds": 0.96, "dark": 0.6, "fog": 0.38, "rain": 0.75, "wind": 0.75, "sun": 0.2},
	"tempestade": {"clouds": 1.0, "dark": 0.78, "fog": 0.48, "rain": 1.0, "wind": 1.0, "sun": 0.12, "lightning": true},
	"neblina": {"clouds": 0.6, "dark": 0.22, "fog": 1.0, "rain": 0.0, "wind": 0.1, "sun": 0.4},
}
const RAIN_DAY := Color(0.78, 0.83, 0.9, 0.32)
const RAIN_NIGHT := Color(0.5, 0.55, 0.66, 0.2)
const LABELS := {
	"limpo": "Céu limpo", "nublado": "Nublado", "chuva_leve": "Garoa", "chuva": "Chuva",
	"tempestade": "Tempestade", "neblina": "Neblina",
}

var current_id := "limpo"
var clouds := 0.18
var darkness := 0.0
var fog := 0.0
var rain := 0.0
var wind := 0.25
var sun_factor := 1.0
var wetness := 0.0
var flash := 0.0

## Quanto o chão da rua está molhado agora, para quem não conhece a cena. Num ponto certo, wet_at.
static var ground_wet := 0.0

var _target: Dictionary = PRESETS["limpo"]
var _rate := 0.5
var _rain_fx: GPUParticles3D
var _lightning_timer := 8.0
var _flash_seq: Array[float] = []
var _max_particles := 1800


func setup(max_particles: int) -> void:
	_max_particles = max_particles
	if max_particles > 0:
		_rain_fx = _make_rain(max_particles)
		add_child(_rain_fx)
	_push_globals()


func set_weather(id: String, transition_seconds: float = 20.0) -> void:
	if not PRESETS.has(id):
		push_warning("Clima desconhecido: %s" % id)
		return
	current_id = id
	_target = PRESETS[id]
	_rate = 1.0 / maxf(transition_seconds, 0.01)
	if transition_seconds <= 0.01:
		clouds = _target.clouds
		darkness = _target.dark
		fog = _target.fog
		rain = _target.rain
		wind = _target.wind
		sun_factor = _target.sun
		wetness = maxf(wetness, rain * 0.9)
	EventBus.weather_changed.emit(id)


## Quanto o chão está molhado em `p` (aderência e som dos pneus): dentro do túnel, a chuva não entra.
static func wet_at(p: Vector3) -> float:
	if ground_wet < 0.01 or WorldRegistry.layout == null:
		return ground_wet
	return ground_wet * (1.0 - (WorldRegistry.layout as CityLayout).cover_at(p))


## O que segura a chuva: caixas {xf, size} em que os pingos param (WayLayout.roofs).
func set_roofs(roofs: Array[Dictionary]) -> void:
	if _rain_fx == null:
		return
	for r in roofs:
		var box := GPUParticlesCollisionBox3D.new()
		box.size = r.size
		box.transform = r.xf
		add_child(box)


func label() -> String:
	return LABELS.get(current_id, current_id)


func _process(delta: float) -> void:
	var k := minf(1.0, delta * _rate * 3.0)
	clouds = lerpf(clouds, _target.clouds, k)
	darkness = lerpf(darkness, _target.dark, k)
	fog = lerpf(fog, _target.fog, k)
	rain = move_toward(rain, _target.rain, delta * _rate)
	wind = lerpf(wind, _target.wind, k)
	sun_factor = lerpf(sun_factor, _target.sun, k)
	# O chão molha rápido com chuva e seca devagar
	if rain > 0.05:
		wetness = move_toward(wetness, minf(1.0, 0.35 + rain), delta * 0.03 * (0.5 + rain))
	else:
		wetness = move_toward(wetness, 0.0, delta * 0.004 * (0.4 + sun_factor))
	_update_lightning(delta)
	_push_globals()
	_update_rain()


func _push_globals() -> void:
	ground_wet = wetness
	RenderingServer.global_shader_parameter_set("wetness", wetness)
	RenderingServer.global_shader_parameter_set("wind_strength", wind)


func _update_rain() -> void:
	if _rain_fx == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_rain_fx.global_position = cam.global_position + Vector3(0, 9.0, 0)
	var on := rain > 0.02
	if _rain_fx.emitting != on:
		_rain_fx.emitting = on
	_rain_fx.amount_ratio = clampf(rain, 0.05, 1.0)
	(_rain_fx.draw_pass_1 as QuadMesh).material.set("albedo_color", RAIN_DAY.lerp(RAIN_NIGHT, TimeOfDay.night))
	var pm := _rain_fx.process_material as ParticleProcessMaterial
	pm.direction = Vector3(wind * 0.25, -1.0, wind * 0.1).normalized()


func _update_lightning(delta: float) -> void:
	flash = 0.0
	if not _flash_seq.is_empty():
		_flash_seq[0] -= delta
		if _flash_seq[0] <= 0.0:
			_flash_seq.remove_at(0)
		if _flash_seq.size() % 2 == 1:
			flash = 1.0
	if not _target.get("lightning", false):
		return
	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_timer = randf_range(7.0, 20.0)
		_flash_seq = [0.07, 0.09, 0.05, 0.12]
		var delay := randf_range(0.8, 3.0)
		get_tree().create_timer(delay).timeout.connect(func() -> void: AudioManager.play_sfx("trovao", -4.0, randf_range(0.85, 1.05)))


func _make_rain(amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Chuva"
	p.amount = amount
	p.lifetime = 1.1
	p.preprocess = 1.0
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-24, -24, -24), Vector3(48, 34, 48))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(20, 1, 20)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 15.0
	pm.initial_velocity_max = 19.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.018, 0.62)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = RAIN_DAY
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA      # colados na câmera, os pingos somem
	mat.distance_fade_min_distance = 0.9
	mat.distance_fade_max_distance = 3.6
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func to_dict() -> Dictionary:
	return {"id": current_id, "wetness": wetness}


func from_dict(d: Dictionary) -> void:
	set_weather(String(d.get("id", "limpo")), 0.0)
	wetness = float(d.get("wetness", wetness))
