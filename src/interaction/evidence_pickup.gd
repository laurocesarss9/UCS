class_name EvidencePickup
extends Node3D
## Evidência ou objeto de missão no mundo (DVR, mochila, caixa de celulares, caderno, rádio, recibo).
## Só fica interativo quando a missão pede (MissionManager.is_target_active) e então
## mostra um marcador pulsante. Ao examinar, registra no caderno (GameState).

var item_id := ""
var label := ""
var kind := "evidence"     # evidence | item
var take := true           # some do mundo ao ser coletado
var collected := false
var interactable: Interactable

var _model: Node3D
var _marker: ObjectiveMarker


func setup(data: Dictionary) -> void:
	item_id = str(data.get("id", ""))
	name = item_id
	label = str(data.get("label", "Examinar"))
	kind = str(data.get("kind", "evidence"))
	var model := str(data.get("model", ""))
	take = bool(data.get("take", model != "dvr"))
	_model = EvidenceModels.build(model)
	if _model != null:
		add_child(_model)
	_marker = ObjectiveMarker.new()
	_marker.base_height = float(data.get("marker_height", 0.75))
	add_child(_marker)
	interactable = Interactable.create(item_id, label, 0.6)
	interactable.position = Vector3(0, 0.35, 0)
	interactable.max_angle_deg = 95.0
	interactable.interact_priority = 1
	interactable.available_provider = func() -> bool: return is_active()
	interactable.interacted.connect(_on_interacted)
	add_child(interactable)


func is_active() -> bool:
	return not collected and MissionManager.is_target_active(item_id)


func _process(_delta: float) -> void:
	var a := is_active()
	if a != _marker.active:
		_marker.active = a


func _on_interacted(_by: Node) -> void:
	collect()


func collect() -> void:
	if collected:
		return
	collected = true
	if kind == "item":
		GameState.add_item(item_id)
	else:
		GameState.add_evidence(item_id)
	AudioManager.play_ui("evidencia")
	if take and _model != null:
		_model.visible = false


func set_collected(v: bool) -> void:
	collected = v
	if _model != null:
		_model.visible = not (v and take)
