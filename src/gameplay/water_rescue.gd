class_name WaterRescue
extends Node
## Ventura na água funda. A pé, ele nada até a escada de marinheiro mais próxima e sobe por ela, sem fôlego; ao volante, a
## viatura volta sozinha ao último chão firme (Vehicle.sunk) e aqui só se cobre a volta. Chamado, custódia e missão seguem
## de onde estavam: ninguém recomeça por ter caído do cais.

const UNDER := 0.35                    # abaixo da linha d'água: já não é a borda (m)
const DARK := 0.4                      # a tela escurece neste tempo (s)...
const SWIM := 0.9                      # ... e é o que ele leva até a escada
const LADDER_RANGE := 400.0            # escada mais longe que isto: volta para onde pisou por último (m)

var session: GameSession
var rescues := 0                       # quantas vezes já foi (testes)

var _busy := false


func setup(s: GameSession) -> void:
	name = "Agua"
	session = s


func is_busy() -> bool:
	return _busy


func _physics_process(_delta: float) -> void:
	if _busy or not session.playing:
		return
	var player := session.player
	if player.ride != null:
		if player.ride.sunk > 0.0:
			_with_car(player.ride)
	elif not player.downed and player.health > 0.0 and session.world.layout.is_under(player.global_position, UNDER):
		_swim_out()


func _swim_out() -> void:
	_busy = true
	var player := session.player
	var layout := session.world.layout
	var at := player.global_position
	var out := layout.way_out_of_water(at, LADDER_RANGE)
	Splash.burst(session.world, Vector3(at.x, layout.water_level, at.z), 1.0)
	player.set_control(false)
	EventBus.fade_requested.emit(true, DARK)
	await get_tree().create_timer(DARK + SWIM).timeout
	if is_instance_valid(player) and session.playing:
		var spot := out.origin if out.origin.is_finite() else player.firm_spot()
		session.world.streamer.ensure_loaded(spot)
		player.put(spot, CityLayout.yaw_from_dir(-out.basis.z) if out.origin.is_finite() else player.rotation.y)
		player.stamina = 0.0
		player.stagger(2.2)
		player.set_control(not DialogueManager.is_active() and not session.cinematics.is_playing())
		EventBus.notify("Ventura nadou até a escada do cais." if out.origin.is_finite() else "Ventura saiu da água.", "info")
		_done("agua/pe")
	EventBus.fade_requested.emit(false, DARK * 1.6)
	_busy = false


func _with_car(car: Vehicle) -> void:
	_busy = true
	EventBus.fade_requested.emit(true, DARK)
	while is_instance_valid(car) and car.sunk > 0.0:
		await get_tree().physics_frame
	if is_instance_valid(car) and session.player.ride == car:
		session.world.streamer.ensure_loaded(car.global_position)
		session.camera_rig.snap_behind(car.global_transform.basis.get_euler().y)
		EventBus.notify("O carro foi içado da água.", "negative")
		_done("agua/carro")
	EventBus.fade_requested.emit(false, DARK * 1.6)
	_busy = false


func _done(comment: String) -> void:
	rescues += 1
	session.police.partner.talk.later(comment, 1.2, 14.0)
