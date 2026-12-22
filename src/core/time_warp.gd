class_name TimeWarp
extends RefCounted
## Câmera lenta curta nos momentos decisivos (alcançar quem foge, uma rendição). O pedido mais novo
## vale; o tempo sempre volta ao normal sozinho.

static var _serial := 0


## `seconds` em tempo real.
static func pulse(scale: float, seconds: float) -> void:
	_serial += 1
	var mine := _serial
	Engine.time_scale = scale
	await (Engine.get_main_loop() as SceneTree).create_timer(seconds, true, false, true).timeout
	if mine == _serial:
		Engine.time_scale = 1.0


static func reset() -> void:
	_serial += 1
	Engine.time_scale = 1.0
