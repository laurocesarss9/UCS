extends "res://tools/shot_stage.gd"
## Fotos do carro de Ventura (validação visual): a vaga nas duas bases, o carro lavado, usado e coberto de poeira, e a tela ao
## volante.
##   xvfb-run -s "-screen 0 2400x1200x24" godot --fixed-fps 20 --path . res://tools/workshop_shots.tscn -- <pasta> vaga poeira volante
## HORA (variável de ambiente) muda a cena.

const SUNNY := Vector3(-30, 0, 228)            # no calçadão, ao sol

var cam: Camera3D
var car: Vehicle


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 10.0)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	ui.hud_hidden = true
	ui.hud.visible = false
	car = session.own_car.car
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


func _frame(at: Transform3D, from: Vector3, look: Vector3) -> void:
	cam.global_position = at * from
	cam.look_at(at * look)
	cam.make_current()


func _off_duty() -> void:
	GameState.off_duty = true
	GameState.look = {"roupas": "camiseta_jeans", "cabelos": "curto", "barbas": "feita", "armario": ["camiseta_jeans"]}
	session.wardrobe.dress()
	session.police.change_duty()


## O carro esperando na vaga pintada, de perto e com o pátio em volta.
func _vaga() -> void:
	_off_duty()
	for base: Dictionary in Garage.bases():
		var slot: Transform3D = world.layout.anchors[base.particular]
		player.teleport(slot * Vector3(-3.4, 0.05, 0.6), slot.basis.get_euler().y - 1.2)
		await _seconds(1.5)
		car.place(Vector3(0, 0, 500), 0.0)
		session.own_car.come()
		await _seconds(1.0)
		_frame(slot, Vector3(-5.6, 2.3, -5.2), Vector3(0.2, 0.7, 0.3))
		await _shot("vaga_%s" % base.id)
		_frame(slot, Vector3(-11.0, 6.5, -13.0), Vector3(0, 0.6, 1.0))
		await _shot("vaga_%s_patio" % base.id)


## Lavado, com a poeira de quem roda, e coberto dela; e amassado.
func _poeira() -> void:
	_off_duty()
	player.teleport(SUNNY + Vector3(6, 0.05, 0), 0.0)
	await _seconds(1.5)
	car.place(SUNNY + Vector3(0, 0.2, 0), 0.6)
	await _seconds(0.6)
	for dirt: float in [0.0, 0.35, 0.65, 1.0]:
		car.dirt = dirt
		await _seconds(0.3)
		_frame(car.global_transform, Vector3(-3.6, 1.5, -3.9), Vector3(0, 0.62, 0))
		await _shot("poeira_%d" % int(dirt * 100))


## Ao volante, com a tela do jogo: os comandos de quem dirige um carro sem sirene.
func _volante() -> void:
	_off_duty()
	player.teleport(SUNNY + Vector3(6, 0.05, 0), 0.0)
	await _seconds(1.5)
	car.dirt = 0.5
	var l: RoadNetwork.Lane = session.traffic.net.nearest(Vector3(-60, 0, 208)).lane
	car.place(l.at(12.0) + Vector3(0, 0.1, 0), CityLayout.yaw_from_dir(l.dir))
	session.driving.start_at_wheel(car, 9.0)
	ui.hud_hidden = false
	ui.hud.visible = true
	await _seconds(1.2)
	await _shot("volante")
