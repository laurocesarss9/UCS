extends "res://tools/shot_stage.gd"
## Fotos da economia (validação visual): o soldo que entra no fim do turno e a carteira no caderno.
##   xvfb-run -s "-screen 0 2400x1200x24" godot --fixed-fps 20 --path . res://tools/economy_shots.tscn -- <pasta> soldo
## HORA (variável de ambiente) muda a cena.

const CAREER_TAB := 4


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_open_dir(args)
	await _start_shift(float(OS.get_environment("HORA")) if OS.has_environment("HORA") else 10.0)
	for a in args.slice(1):
		await call("_" + a)
	get_tree().quit(0)


## O aviso e o rádio no fim do turno, e a aba da carreira em monitor, celular e 4:3.
func _soldo() -> void:
	GameState.xp = 1250
	GameState.money = 1180
	GameState.duty_time = Payroll.SHIFT
	await _until(func() -> bool: return GameState.money > 1180, 5.0)
	await _seconds(0.8)
	await _shot("soldo_turno")
	var tabs: TabContainer = ui.mission_log.find_children("*", "TabContainer", true, false)[0]
	for s: Vector2i in [Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(1200, 900)]:
		get_window().size = s
		ui.push(ui.mission_log)
		tabs.current_tab = CAREER_TAB
		await _seconds(0.4)
		await _shot("soldo_caderno_%dx%d" % [s.x, s.y])
		ui.clear_menus()
		await _seconds(0.2)
