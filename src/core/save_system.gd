extends Node
## Salvamento em JSON (user://saves). Os dados vêm de "provedores" registrados
## pelos sistemas (jogador, mundo), mantendo o SaveSystem desacoplado da cena.
##
## Grava num arquivo temporário e só então troca: se o jogo for encerrado no meio (o celular faz isso),
## o salvamento anterior continua inteiro. O penúltimo fica de cópia de segurança e abre sozinho se o
## último não puder ser lido; um arquivo ilegível, ou de uma versão mais nova, é guardado à parte.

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


func backup_path(slot: int) -> String:
	return "%s/slot_%d.bak.json" % [save_dir, slot]


## O que não deu para ler, à espera de quem saiba (nada aqui dentro o apaga).
func aside_path(slot: int) -> String:
	return "%s/slot_%d.ilegivel.json" % [save_dir, slot]


## Existe um salvamento que dá para abrir?
func has_save(slot: int = 0) -> bool:
	return not read_save(slot).is_empty()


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
	var temp := slot_path(slot) + ".tmp"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		push_error("[SaveSystem] Não foi possível salvar: %s" % error_string(FileAccess.get_open_error()))
		return false
	var written := f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if not written:
		push_error("[SaveSystem] Não foi possível salvar: sem espaço?")
		return false
	if FileAccess.file_exists(slot_path(slot)):
		_move(slot_path(slot), aside_path(slot) if _read(slot_path(slot)).is_empty() else backup_path(slot))
	return _move(temp, slot_path(slot))


func _move(from: String, to: String) -> bool:
	var err := DirAccess.rename_absolute(from, to)
	if err != OK:
		push_error("[SaveSystem] %s → %s: %s" % [from, to, error_string(err)])
	return err == OK


func read_save(slot: int = 0) -> Dictionary:
	var data := _read(slot_path(slot))
	return data if not data.is_empty() else _read(backup_path(slot))


## Vazio se não existir, não der para ler ou vier de uma versão mais nova.
func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	return data if int(data.get("version", 0)) <= SAVE_VERSION else {}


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
	for path: String in [slot_path(slot), backup_path(slot), aside_path(slot), slot_path(slot) + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
