extends Node3D
## Base dos testes do laboratório: conta as verificações, diz que nomes o plugin traz e fecha. Cada teste.gd estende este.
## Quem monta o projeto e lê o resultado é `ucs laboratorio` (tools/studio/laboratorio.py).

var _checks := 0
var _fails := 0


func _ready() -> void:
	print("[nomes] ", " ".join(_names()))
	await _run()
	print("[laboratorio] %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 or _checks == 0 else 0)


## O teste de cada plugin.
func _run() -> void:
	pass


func _check(ok: bool, what: String) -> void:
	_checks += 1
	_fails += int(not ok)
	print("  certo: " if ok else "  FALHOU: ", what)


## Um número que vale a pena guardar, mas não aprova nem reprova.
func _note(what: String) -> void:
	print("  medida: ", what)


## Toda classe que não é da engine: se uma tiver o nome de uma classe do jogo, o plugin não entra nele.
func _names() -> PackedStringArray:
	var out: PackedStringArray = []
	for c in ClassDB.get_class_list():
		if ClassDB.class_get_api_type(c) in [ClassDB.API_EXTENSION, ClassDB.API_EDITOR_EXTENSION]:
			out.append(c)
	for c in ProjectSettings.get_global_class_list():
		out.append(c["class"])
	return out


## Com desenho (`--foto`), grava o que está na tela; sem desenho, não há o que gravar.
func _photo(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://fotos/%s.png" % file)
