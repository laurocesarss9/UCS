class_name Pinch
extends RefCounted
## Dois dedos na tela: quanto aproximar, e em volta de que ponto (exame das provas e mapa).

var _at := {}        # índice do dedo → onde ele está


func fingers() -> int:
	return _at.size()


func clear() -> void:
	_at.clear()


## Acompanha os dedos. Quando um dos dois se mexe, devolve {"factor", "center"}; senão, {}.
func feed(event: InputEvent) -> Dictionary:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_at[t.index] = t.position
		else:
			_at.erase(t.index)
		return {}
	var d := event as InputEventScreenDrag
	if d == null or not _at.has(d.index):
		return {}
	var before: Vector2 = _at[d.index]
	_at[d.index] = d.position
	if _at.size() != 2:
		return {}
	var other: Vector2 = _at.values()[0] if _at.keys()[0] != d.index else _at.values()[1]
	var gap := before.distance_to(other)
	return {"factor": d.position.distance_to(other) / gap, "center": (d.position + other) * 0.5} if gap > 8.0 else {}
