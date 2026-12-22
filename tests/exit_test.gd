extends Node
## Teste da saída: fechar o jogo com trabalho ainda na fila de segundo plano (shaders, pedaços do mapa) encerra o
## programa. Sem a espera de Settings._exit_tree(), a engine fica presa para sempre em alguns casos.
## Quem reprova é o limite de tempo da bateria.
##
## Uso: godot --headless --path . res://tests/exit_test.tscn

const TASKS := 24


func _ready() -> void:
	for i in TASKS:
		WorkerThreadPool.add_task(func() -> void: OS.delay_msec(60), false, "teste da saída")
	print("[saida] %d tarefas na fila; saindo" % TASKS)
	get_tree().quit(0)
