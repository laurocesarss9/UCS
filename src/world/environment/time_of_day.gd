class_name TimeOfDay
extends Node
## Ciclo de 24 horas: posição do sol e da lua, cores do céu, luz ambiente, neblina, exposição e o
## uniform global `night_factor` (acende janelas, postes e letreiros). O clima (Weather) escurece e
## enevoa por cima destes valores.

signal hour_changed(hour: float)

const DAY_SHADE := 1.7            # luz na sombra de dia: a do céu mais a que a rua ensolarada devolve
const NIGHT_SHADE := 2.2          # e à noite: o clarão da cidade no céu
const LOW_SUN_SHADE := 1.12       # quanto ela sobe com o sol baixo
const LOW_SUN_EXPOSURE := 1.16
const SHADE_HEIGHT := 80.0        # m: do chão ao topo do prédio mais alto do mapa, que é quem faz a sombra mais comprida
const SHADE_REACH := 300.0        # m: até onde se vai buscar quem faz sombra com o sol baixo
const SHADE_SEARCH := 0.4         # m: raio dessa busca; com mais, a sombra de um poste ou de uma perna se perde

## Minutos de jogo por segundo real (24 h em 48 min por padrão).
@export var game_minutes_per_second := 0.5
@export var hour := 6.67

var paused := false
## Fator de noite atual (0 dia … 1 noite) para quem não tem referência ao TimeOfDay.
static var night := 0.0
var night_factor := 0.0
var sun_elevation := 0.0
var sun_direction := Vector3.UP

var sun: DirectionalLight3D
var env: Environment
var sky_material: ShaderMaterial
var weather: Node = null

var _sky_timer := 0.0
var _last_sky_hour := -100.0
var _clock_timer := 0.0
var _cloud_offset := 0.0

# Chaves de cor por elevação solar (cores sRGB; os uniforms têm source_color)
const SKY_KEYS := [
	# elevação, zênite, horizonte do lado do sol, brilho do sol, chão, horizonte do lado oposto
	[-0.30, Color(0.012, 0.018, 0.045), Color(0.07, 0.065, 0.09), Color(0.1, 0.06, 0.04), Color(0.02, 0.02, 0.03), Color(0.07, 0.065, 0.09)],
	[-0.10, Color(0.03, 0.05, 0.13), Color(0.22, 0.14, 0.16), Color(0.5, 0.2, 0.1), Color(0.04, 0.04, 0.05), Color(0.11, 0.1, 0.17)],
	[0.00, Color(0.12, 0.17, 0.36), Color(0.92, 0.5, 0.28), Color(1.0, 0.45, 0.18), Color(0.12, 0.1, 0.1), Color(0.5, 0.42, 0.52)],
	[0.12, Color(0.2, 0.36, 0.66), Color(0.96, 0.78, 0.58), Color(1.0, 0.62, 0.32), Color(0.24, 0.24, 0.24), Color(0.68, 0.7, 0.77)],
	[0.35, Color(0.15, 0.36, 0.75), Color(0.62, 0.76, 0.9), Color(1.0, 0.8, 0.6), Color(0.3, 0.32, 0.34), Color(0.62, 0.76, 0.9)],
	[1.00, Color(0.12, 0.32, 0.72), Color(0.58, 0.74, 0.9), Color(1.0, 0.85, 0.7), Color(0.3, 0.32, 0.34), Color(0.58, 0.74, 0.9)],
]


func setup(sun_light: DirectionalLight3D, environment: Environment, sky_mat: ShaderMaterial) -> void:
	sun = sun_light
	env = environment
	sky_material = sky_mat
	_apply(true)


func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply(true)
	hour_changed.emit(hour)
	EventBus.time_changed.emit(hour)


func _process(delta: float) -> void:
	if not paused:
		hour = fposmod(hour + delta * game_minutes_per_second / 60.0, 24.0)
	_sky_timer -= delta
	var force := _sky_timer <= 0.0
	_apply(force)
	_clock_timer -= delta
	if _clock_timer <= 0.0:
		_clock_timer = 1.0
		hour_changed.emit(hour)
		EventBus.time_changed.emit(hour)


static func sun_dir_for(h: float) -> Vector3:
	var a := (h - 6.0) / 12.0 * PI
	return Vector3(cos(a), sin(a), -0.28 * sin(a)).normalized()


## Acerta a sombra macia com a altura de quem ilumina. A borda dela vem da distância entre quem faz a sombra e o começo do
## alcance: prédio além dele faz a conta dividir por quase nada, e a sombra clareia em volta da câmera (BUG-003). Por isso
## o alcance vai até o topo do prédio mais alto, e a abertura do sol e a folga encolhem na mesma medida.
func _aim_shade(light_height: float) -> void:
	var reach := clampf(SHADE_HEIGHT / maxf(light_height, 0.01), SHADE_HEIGHT, SHADE_REACH)
	sun.directional_shadow_pancake_size = reach
	sun.light_angular_distance = rad_to_deg(atan(SHADE_SEARCH / reach))
	sun.shadow_bias = 2.5 / reach     # a engine multiplica pelo alcance: uns 3 cm, perto da câmera


func _apply(update_sky: bool) -> void:
	sun_direction = sun_dir_for(hour)
	sun_elevation = sun_direction.y
	var e := sun_elevation
	night_factor = 1.0 - smoothstep(-0.10, 0.08, e)
	night = night_factor
	RenderingServer.global_shader_parameter_set("night_factor", night_factor)
	RenderingServer.global_shader_parameter_set("world_hour", hour)

	var w_dark := 0.0
	var w_clouds := 0.25
	var w_sun := 1.0
	var w_fog := 0.0
	var w_flash := 0.0
	if weather != null:
		w_dark = weather.darkness
		w_clouds = weather.clouds
		w_sun = weather.sun_factor
		w_fog = weather.fog
		w_flash = weather.flash

	if sun != null:
		var moon_dir := Vector3(-sun_direction.x, absf(sun_direction.y) * 0.9 + 0.25, 0.25).normalized()
		var day_amt := smoothstep(-0.04, 0.06, e)
		var light_dir := sun_direction if day_amt > 0.001 else moon_dir
		var up := Vector3.UP if absf(light_dir.y) < 0.98 else Vector3.FORWARD
		sun.basis = Basis.looking_at(-light_dir, up)
		_aim_shade(light_dir.y)
		var warm := 1.0 - smoothstep(0.05, 0.32, e)
		var sun_col := Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.66, 0.4), warm)
		var sun_energy := lerpf(0.0, 1.25, day_amt) * lerpf(1.0, 0.75, warm) * w_sun
		var moon_energy := 0.13 * (1.0 - day_amt) * lerpf(1.0, 0.35, w_dark)
		if day_amt > 0.001:
			sun.light_color = sun_col
			sun.light_energy = sun_energy + w_flash * 3.0
		else:
			sun.light_color = Color(0.58, 0.68, 0.95)
			sun.light_energy = moon_energy + w_flash * 3.0
		sun.shadow_enabled = sun.light_energy > 0.05 and (day_amt > 0.001 or w_dark < 0.5)

	if env != null:
		var cols := _sky_colors(e)
		var overcast := Color(0.5, 0.52, 0.55) * (1.0 - night_factor * 0.85)
		var horizon: Color = cols[1].lerp(overcast, w_dark * 0.7)
		var horizon_far: Color = cols[4].lerp(overcast, w_dark * 0.7)
		env.ambient_light_color = Color(0.52, 0.515, 0.52).lerp(Color(0.2, 0.205, 0.265), night_factor)
		env.ambient_light_sky_contribution = lerpf(0.65, 0.45, night_factor)
		# com o sol baixo, o olho se acostuma: a sombra clareia antes de a noite chegar
		var low_sun := (1.0 - smoothstep(0.12, 0.6, e)) * (1.0 - night_factor)
		env.ambient_light_energy = lerpf(DAY_SHADE, NIGHT_SHADE, night_factor) * lerpf(1.0, LOW_SUN_SHADE, low_sun) * lerpf(1.0, 0.8, w_dark) + w_flash
		env.tonemap_exposure = lerpf(1.0, 1.55, night_factor) * lerpf(1.0, LOW_SUN_EXPOSURE, low_sun) * lerpf(1.0, 1.12, w_dark)
		env.fog_light_color = horizon.lerp(horizon_far, 0.6).lerp(Color(0.62, 0.64, 0.66) * lerpf(1.0, 0.2, night_factor), w_fog * 0.6)
		env.fog_sun_scatter = 0.3 * low_sun * w_sun
		env.fog_density = 0.00016 + w_fog * 0.0045 + w_dark * 0.0006
		env.fog_sky_affect = 0.12 + w_fog * 0.8
		env.fog_height_density = w_fog * 0.08
		if update_sky and sky_material != null:
			_sky_timer = 0.6
			_cloud_offset += 0.006 * (1.0 + (weather.wind if weather != null else 0.3) * 3.0)
			sky_material.set_shader_parameter("zenith_color", (cols[0] as Color).lerp(Color(0.32, 0.34, 0.38) * (1.0 - night_factor * 0.9), w_dark * 0.8))
			sky_material.set_shader_parameter("horizon_color", horizon)
			sky_material.set_shader_parameter("horizon_far", horizon_far)
			sky_material.set_shader_parameter("sun_glow_color", cols[2])
			sky_material.set_shader_parameter("ground_color", cols[3])
			sky_material.set_shader_parameter("sun_dir", sun_direction)
			sky_material.set_shader_parameter("moon_dir", -sun_direction + Vector3(0, 0.3, 0))
			sky_material.set_shader_parameter("sun_glow", lerpf(1.2, 0.35, smoothstep(0.0, 0.4, e)) * (1.0 - w_dark * 0.8))
			sky_material.set_shader_parameter("star_intensity", smoothstep(0.55, 1.0, night_factor) * (1.0 - w_clouds))
			sky_material.set_shader_parameter("cloud_coverage", w_clouds)
			sky_material.set_shader_parameter("cloud_darkness", clampf(w_dark + night_factor * 0.55, 0.0, 1.0))
			sky_material.set_shader_parameter("cloud_light", Color(1, 1, 1).lerp(cols[2], (1.0 - smoothstep(0.0, 0.25, e)) * 0.6) * lerpf(1.0, 0.12, night_factor))
			sky_material.set_shader_parameter("time_offset", _cloud_offset)


func _sky_colors(e: float) -> Array:
	for i in range(1, SKY_KEYS.size()):
		var k1: Array = SKY_KEYS[i]
		if e <= float(k1[0]):
			var k0: Array = SKY_KEYS[i - 1]
			var t := clampf((e - float(k0[0])) / (float(k1[0]) - float(k0[0])), 0.0, 1.0)
			return [(k0[1] as Color).lerp(k1[1], t), (k0[2] as Color).lerp(k1[2], t),
				(k0[3] as Color).lerp(k1[3], t), (k0[4] as Color).lerp(k1[4], t), (k0[5] as Color).lerp(k1[5], t)]
	var last: Array = SKY_KEYS[0] if e < float(SKY_KEYS[0][0]) else SKY_KEYS[SKY_KEYS.size() - 1]
	return [last[1], last[2], last[3], last[4], last[5]]


func clock_text() -> String:
	return Util.format_clock(hour)


func to_dict() -> Dictionary:
	return {"hour": hour}


func from_dict(d: Dictionary) -> void:
	set_hour(float(d.get("hour", hour)))
