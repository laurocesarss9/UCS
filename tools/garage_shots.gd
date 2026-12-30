extends "res://tools/shot_stage.gd"
## Fotos da garagem (validação visual): cada veículo do quadro de chaves na rua, de dia e à noite com a sirene acesa.
##   xvfb-run godot --fixed-fps 20 --path . res://tools/garage_shots.tscn -- <pasta> frota noite
## HORA (variável de ambiente) muda a cena.

var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 10.0)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	ui.hud_hidden = true
	ui.hud.visible = false
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


## Só este da frota no meio-fio do plantão.
func _bring(it: Dictionary) -> Vehicle:
	var out: Vehicle = null
	for other: Dictionary in Garage.fleet():
		var v := session.entities.vehicle(other.veiculo)
		v.reset()
		v.set_present(other.id == it.id)
		if other.id == it.id:
			out = v
	return out


func _look(v: Vehicle, from: Vector3) -> void:
	cam.global_position = v.global_transform * from
	cam.look_at(v.global_transform * Vector3(0, 0.7, 0))
	cam.make_current()


func _frota() -> void:
	player.teleport(GameSession.SHIFT_START + Vector3(-14, 0, 0), PI)
	for it: Dictionary in Garage.fleet():
		var v := _bring(it)
		_look(v, Vector3(-3.4, 1.6, -5.0))         # do lado da rua: na calçada há árvore e gente
		await _seconds(0.6)
		await _shot("frota_%s" % it.id)


func _noite() -> void:
	player.teleport(GameSession.SHIFT_START + Vector3(-14, 0, 0), PI)
	world.time_of_day.set_hour(21.0)
	for it: Dictionary in Garage.fleet():
		var v := _bring(it)
		v.set_engine(true)
		v.headlights = true
		v.set_siren_mode(Vehicle.Siren.LIGHTS)
		for pair: Array in [["frente", Vector3(-3.4, 1.6, -6.0)], ["tras", Vector3(-2.6, 2.2, 7.0)]]:
			_look(v, pair[1])
			await _seconds(0.5)
			# espera um dos lados acender
			await _until(func() -> bool: return VehicleVisual._siren_flash(v.visual._clock, 0) > 0.5, 2.0)
			await _shot("noite_%s_%s" % [it.id, pair[0]])
