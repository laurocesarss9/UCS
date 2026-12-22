extends Node
## Salvamento em JSON (user://saves). Os dados vêm de "provedores" registrados
## pelos sistemas (jogador, mundo), mantendo o SaveSystem desacoplado da cena.

const SAVE_VERSION := 1
const DIR := "user://saves"

const CAMPAIGN := 0
const SHIFT := 1                  # plantão livre: carreira separada da campanha

var save_dir := DIR               # pasta dos arquivos (o bot de testes usa outra)
var current_slot := CAMPAIGN      # onde a partida em andamento salva
var _providers: Dictionary = {}   # chave -> {"get": Callable, "set": Callable}
var pending_load: Dictionary = {} # dados carregados aguardando o mundo ficar pronto


func register_provider(key: String, getter: Callable, setter: Callable) -> void:
	_providers[key] = {"get": getter, "set": setter}


func unregister_all() -> void:
	_providers.clear()


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [save_dir, slot]


func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(slot_path(slot))


## Salva a partida em andamento (no espaço dela, se nenhum for indicado).
func save_game(slot: int = -1) -> bool:
	if slot < 0:
		slot = current_slot
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"game_state": GameState.to_dict(),
		"mission": MissionManager.to_dict(),
	}
	for key: String in _providers.keys():
		var getter: Callable = _providers[key]["get"]
		if getter.is_valid():
			data[key] = getter.call()
	DirAccess.make_dir_recursive_absolute(save_dir)
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		push_error("[SaveSystem] Não foi possível salvar: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


func read_save(slot: int = 0) -> Dictionary:
	if not has_save(slot):
		return {}
	var data: Variant = Util.load_json(slot_path(slot))
	if data is Dictionary and int(data.get("version", 0)) <= SAVE_VERSION:
		return data
	return {}


func save_summary(slot: int = 0) -> String:
	var d := read_save(slot)
	if d.is_empty():
		return ""
	var mission: Dictionary = d.get("mission", {})
	var title := str(mission.get("title", "Exploração livre"))
	var t := Util.format_duration(float(d.get("game_state", {}).get("play_time", 0.0)))
	return "%s · %s jogados · %s" % [title, t, str(d.get("saved_at", "")).replace("T", " ")]


## Aplica estado global e repassa o restante aos provedores (chamado quando o mundo está pronto).
func apply_loaded(data: Dictionary) -> void:
	GameState.from_dict(data.get("game_state", {}))
	for key: String in _providers.keys():
		if data.has(key):
			var setter: Callable = _providers[key]["set"]
			if setter.is_valid():
				setter.call(data[key])
	MissionManager.from_dict(data.get("mission", {}))


func delete_save(slot: int = 0) -> void:
	if has_save(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(slot)))
