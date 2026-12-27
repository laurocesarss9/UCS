extends "res://lab.gd"
## FMOD GDExtension: abre bancos feitos no FMOD Studio (os do exemplo do plugin) e toca um motor cujo giro muda ao vivo.

const BANKS := ["Master.strings", "Master", "SFX", "Vehicles"]
const ENGINE := "event:/Vehicles/Car Engine"


func _run() -> void:
	var open: Array = []                # soltar a referência fecha o banco
	for bank: String in BANKS:
		open.append(FmodServer.load_bank("res://assets/Banks/%s.bank" % bank, FmodServer.FMOD_STUDIO_LOAD_BANK_NORMAL))
	FmodServer.wait_for_all_loads()
	var events: Array = FmodServer.get_all_event_descriptions()
	_check(FmodServer.get_all_banks().size() == BANKS.size() and events.size() > 0, "%d bancos abertos, com %d eventos" % [FmodServer.get_all_banks().size(), events.size()])
	var motor: Object = FmodServer.create_event_instance(ENGINE)
	motor.start()
	var heard := true
	for rpm: float in [900.0, 3200.0, 5400.0]:
		motor.set_parameter_by_name("RPM", rpm)
		for i in 12:
			FmodServer.update()
			await get_tree().process_frame
		heard = heard and motor.get_playback_state() == 0 and is_equal_approx(motor.get_parameter_by_name("RPM"), rpm)
	_check(heard, "%s toca enquanto o giro vai de 900 a 5400" % ENGINE)
	motor.stop(FmodServer.FMOD_STUDIO_STOP_IMMEDIATE)
	motor.release()
	_note("sem placa de som aqui, a mistura foi feita e ninguém ouviu")
