class_name EvidencePickup
extends Node3D
## Evidência ou objeto de missão no mundo (DVR, mochila, caixa de celulares).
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
	_model = _build_model(model)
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


# ------------------------------------------------------------------ modelos
func _build_model(model: String) -> Node3D:
	var mb := MeshBuilder.new()
	match model:
		"backpack":
			var black := Color(0.07, 0.07, 0.08, Materials.K_MATTE)
			var strap := Color(0.12, 0.12, 0.13, Materials.K_MATTE)
			mb.add_box(Vector3(-0.17, 0.0, -0.1), Vector3(0.17, 0.42, 0.1), black)
			mb.add_box(Vector3(-0.14, 0.06, 0.1), Vector3(0.14, 0.26, 0.17), strap)
			mb.add_box(Vector3(-0.16, 0.42, -0.08), Vector3(0.16, 0.46, 0.08), strap)
			mb.add_box(Vector3(-0.1, 0.1, -0.13), Vector3(-0.06, 0.4, -0.1), strap)
			mb.add_box(Vector3(0.06, 0.1, -0.13), Vector3(0.1, 0.4, -0.1), strap)
			# chaveiro amarelo
			mb.add_box(Vector3(0.11, 0.28, 0.17), Vector3(0.15, 0.33, 0.19), Color(0.98, 0.78, 0.05, Materials.K_PLASTIC))
			var mi := mb.to_instance(Materials.get_material("prop"), "Mochila")
			mi.rotation = Vector3(0.0, 0.0, -1.2)
			mi.position = Vector3(0, 0.17, 0)
			var root := Node3D.new()
			root.add_child(mi)
			return root
		"phone_box":
			var card := Color(0.62, 0.47, 0.3, Materials.K_MATTE)
			mb.add_box(Vector3(-0.28, 0.0, -0.2), Vector3(0.28, 0.26, 0.2), card)
			mb.add_box(Vector3(-0.3, 0.26, -0.2), Vector3(-0.02, 0.27, 0.2), card.darkened(0.1))
			for k in 6:
				var x := -0.22 + (k % 3) * 0.15
				var z := -0.12 + (k / 3) * 0.13
				var y := 0.27 + (k % 2) * 0.004
				mb.add_box(Vector3(x, y, z), Vector3(x + 0.12, y + 0.05, z + 0.08), Color(0.92, 0.92, 0.94, Materials.K_PLASTIC))
			var mi := mb.to_instance(Materials.get_material("prop"), "Caixa")
			var root := Node3D.new()
			root.add_child(mi)
			return root
	return null
