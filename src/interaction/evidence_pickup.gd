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
			return mb.to_instance(Materials.get_material("prop"), "Caixa")
		"notebook":
			_notebook(mb)
			return mb.to_instance(Materials.get_material("prop"), "Caderno")
		"desk_radio":
			_desk_radio(mb)
			return mb.to_instance(Materials.get_material("prop"), "Radio")
		"receipt":
			_receipt(mb)
			return mb.to_instance(Materials.get_material("prop"), "Recibo")
		"phone_tray":
			_phone_tray(mb)
			return mb.to_instance(Materials.get_material("prop"), "Bandeja")
	return null


## Caderno de capa dura aberto, com linhas escritas e duas riscadas de vermelho.
func _notebook(mb: MeshBuilder) -> void:
	var paper := Color(0.93, 0.91, 0.84, Materials.K_MATTE)
	var ink := Color(0.16, 0.2, 0.42, Materials.K_MATTE)
	mb.add_box(Vector3(-0.225, 0.0, -0.155), Vector3(0.225, 0.008, 0.155), Color(0.36, 0.09, 0.1, Materials.K_PLASTIC))
	for s: float in [-1.0, 1.0]:
		var x0 := minf(s * 0.004, s * 0.212)
		mb.add_box(Vector3(x0, 0.008, -0.145), Vector3(x0 + 0.208, 0.02, 0.145), paper)
		for k in 9:
			var z := -0.118 + k * 0.028
			var crossed := s < 0.0 and k in [3, 6]
			mb.add_box(Vector3(x0 + 0.018, 0.02, z), Vector3(x0 + 0.018 + (0.17 if crossed else 0.09 + 0.02 * (k * 7 % 4)), 0.0206, z + 0.006),
				Color(0.75, 0.1, 0.1, Materials.K_MATTE) if crossed else ink)
	mb.add_tube(Vector3(0.06, 0.027, 0.02), Vector3(0.17, 0.027, 0.1), 0.005, 0.004, 6, Color(0.08, 0.16, 0.5, Materials.K_PLASTIC))


## Rádio de mesa ligado: visor aceso, botão com fita adesiva marcando a posição e microfone no gancho.
func _desk_radio(mb: MeshBuilder) -> void:
	var body := Color(0.13, 0.14, 0.15, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.17, 0.0, -0.11), Vector3(0.17, 0.12, 0.11), body)
	mb.add_box(Vector3(-0.15, 0.055, -0.114), Vector3(0.0, 0.1, -0.11), Color(1.0, 0.62, 0.18, Materials.K_EMISSIVE), Vector2(2.6, 2.2), true)
	mb.add_box(Vector3(-0.15, 0.02, -0.114), Vector3(0.0, 0.042, -0.11), Color(0.3, 0.31, 0.33, Materials.K_METAL))
	mb.add_cylinder(Vector3(0.09, 0.066, -0.13), 0.028, 0.028, 0.028, 12, Color(0.55, 0.56, 0.58, Materials.K_METAL))
	mb.add_box(Vector3(0.055, 0.098, -0.1155), Vector3(0.125, 0.112, -0.11), Color(0.93, 0.92, 0.86, Materials.K_MATTE))
	mb.add_box(Vector3(0.185, 0.0, -0.06), Vector3(0.235, 0.085, 0.0), body.lightened(0.08))
	mb.add_tube(Vector3(0.2, 0.01, 0.0), Vector3(0.15, 0.04, 0.06), 0.006, 0.006, 5, body)
	mb.add_tube(Vector3(-0.15, 0.12, 0.08), Vector3(-0.19, 0.62, 0.1), 0.006, 0.003, 5, Color(0.6, 0.61, 0.63, Materials.K_METAL))


## Recibo preso por um alfinete, com um carimbo redondo.
func _receipt(mb: MeshBuilder) -> void:
	var ink := Color(0.2, 0.22, 0.26, Materials.K_MATTE)
	var stamp := Color(0.12, 0.2, 0.62, Materials.K_MATTE)
	mb.add_box(Vector3(-0.13, -0.19, -0.006), Vector3(0.13, 0.17, -0.002), Color(0.97, 0.96, 0.9, Materials.K_MATTE))
	mb.add_box(Vector3(-0.1, 0.115, -0.0072), Vector3(0.05, 0.138, -0.006), ink)
	for k in 5:
		mb.add_box(Vector3(-0.1, 0.075 - k * 0.032, -0.0072), Vector3(0.1 - 0.035 * float(k % 3), 0.083 - k * 0.032, -0.006), ink)
	for k in 18:
		var a := TAU * k / 18.0
		var b := TAU * (k + 1) / 18.0
		for r: float in [0.052, 0.036]:
			mb.add_tube(Vector3(0.05 + cos(a) * r, -0.12 + sin(a) * r, -0.0075), Vector3(0.05 + cos(b) * r, -0.12 + sin(b) * r, -0.0075), 0.0028, 0.0028, 4, stamp)
	mb.add_box(Vector3(0.022, -0.128, -0.0078), Vector3(0.078, -0.112, -0.006), stamp)
	mb.add_cylinder(Vector3(0.0, 0.142, -0.012), 0.009, 0.009, 0.018, 8, Color(0.85, 0.12, 0.1, Materials.K_PLASTIC))


## Bandeja de aparelhos separados para desmontar, vários com um resto de etiqueta branca.
func _phone_tray(mb: MeshBuilder) -> void:
	var tray := Color(0.62, 0.16, 0.14, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.27, 0.0, -0.18), Vector3(0.27, 0.012, 0.18), tray)
	for s: float in [-1.0, 1.0]:
		mb.add_box(Vector3(minf(s * 0.27, s * 0.255), 0.0, -0.18), Vector3(maxf(s * 0.27, s * 0.255), 0.05, 0.18), tray)
		mb.add_box(Vector3(-0.27, 0.0, minf(s * 0.18, s * 0.165)), Vector3(0.27, 0.05, maxf(s * 0.18, s * 0.165)), tray)
	for k in 10:
		var x := -0.215 + (k % 5) * 0.1
		var z := -0.15 + (k / 5) * 0.16
		var c := Color.from_hsv(float(k * 37 % 100) / 100.0, 0.25, 0.14 + 0.07 * (k % 4), Materials.K_PLASTIC)
		mb.add_box(Vector3(x, 0.012, z), Vector3(x + 0.072, 0.024, z + 0.14), c)
		if k % 3 != 1:
			mb.add_box(Vector3(x + 0.008, 0.024, z + 0.05), Vector3(x + 0.046, 0.0252, z + 0.085), Color(0.95, 0.95, 0.93, Materials.K_MATTE))
