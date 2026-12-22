class_name ErrorCounter
extends Logger
## Guarda os erros e avisos de script e da engine enquanto estiver ligado (OS.add_logger): nos testes,
## qualquer um deles reprova.

var errors: Array[String] = []
var warnings: Array[String] = []
var _mutex := Mutex.new()


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	var text := "%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function]
	_mutex.lock()
	if error_type == Logger.ERROR_TYPE_WARNING:
		warnings.append(text)
	else:
		errors.append(text)
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass
