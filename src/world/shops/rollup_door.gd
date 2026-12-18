class_name RollupDoor
extends Node3D
## Porta de aço de enrolar de uma loja (ShopLayout). Fechada, bloqueia o vão; abrindo, a folha
## sobe para a caixa do rolo (escala vertical a partir do topo). A colisão sai quando a folha
## passa da altura de uma pessoa. Enquanto fechada, mostra o horário a quem chegar perto.

const SPEED := 0.35        # fração da altura por segundo (abre ou fecha em ~3 s)
const SLAT := 0.105

var shop: Dictionary
var is_open := false
var amount := 0.0          # 0 = fechada, 1 = aberta

var _panel: MeshInstance3D
var _shape: CollisionShape3D
var _target := 0.0
var interactable: Interactable


func setup(p_shop: Dictionary) -> void:
	shop = p_shop
	name = String(shop.id)
	var out: Vector2 = shop.out
	var dc: Vector2 = shop.door_c
	var x_axis := Vector3(out.y, 0, -out.x)  # x × y = z (saída): base sem espelhamento
	transform = Transform3D(Basis(x_axis, Vector3.UP, Vector3(out.x, 0, out.y)), Vector3(dc.x, float(shop.floor_y), dc.y))
	var w := float(shop.door_w)
	var h := float(shop.door_h)
	# Folha (lâminas) com o topo na origem do nó do painel
	var mb := MeshBuilder.new()
	var n := ceili(h / SLAT)
	var x0 := -w * 0.5 - 0.04
	var x1 := w * 0.5 + 0.04
	for i in n:
		# lâmina: face externa com vinco escuro embaixo
		var y1 := -float(i) * SLAT
		var y0 := maxf(y1 - SLAT, -h)
		var z := -0.03
		mb.add_quad(Vector3(x0, y0 + 0.012, z), Vector3(x1, y0 + 0.012, z), Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3.BACK,
			Color(0.56, 0.57, 0.58, Materials.K_METAL), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		mb.add_quad(Vector3(x0, y0, z - 0.008), Vector3(x1, y0, z - 0.008), Vector3(x1, y0 + 0.012, z), Vector3(x0, y0 + 0.012, z),
			Vector3(0, -0.6, 0.8).normalized(), Color(0.3, 0.31, 0.32, Materials.K_METAL), Vector2.ZERO, Vector2.ZERO,
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	# fundo escuro atrás das lâminas (tapa as frestas dos vincos: o interior aceso não vaza) e
	# face interna inteira (vista de dentro da loja)
	mb.add_quad(Vector3(x0, -h, -0.045), Vector3(x1, -h, -0.045), Vector3(x1, 0, -0.045), Vector3(x0, 0, -0.045), Vector3.BACK,
		Color(0.12, 0.12, 0.13, Materials.K_MATTE), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	mb.add_quad(Vector3(x0, -h, -0.05), Vector3(x1, -h, -0.05), Vector3(x1, 0, -0.05), Vector3(x0, 0, -0.05), Vector3.FORWARD,
		Color(0.45, 0.46, 0.47, Materials.K_METAL), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	mb.add_box(Vector3(x0, -h, -0.07), Vector3(x1, -h + 0.08, 0.0), Color(0.25, 0.26, 0.27, Materials.K_METAL))
	mb.add_box(Vector3(-0.08, -h + 0.08, -0.01), Vector3(0.08, -h + 0.14, 0.02), Color(0.15, 0.15, 0.15, Materials.K_METAL))
	_panel = mb.to_instance(Materials.get_material("prop"), "Folha")
	_panel.position = Vector3(0, h, 0)
	_panel.visibility_range_end = 300.0
	add_child(_panel)
	# Caixa do rolo e trilhos laterais
	var fx := MeshBuilder.new()
	var steel := Color(0.48, 0.49, 0.5, Materials.K_METAL)
	fx.add_box(Vector3(-w * 0.5 - 0.15, h, -0.02), Vector3(w * 0.5 + 0.15, h + 0.36, 0.3), steel)
	fx.add_box(Vector3(-w * 0.5 - 0.08, 0.0, -0.06), Vector3(-w * 0.5 + 0.02, h, 0.03), steel)
	fx.add_box(Vector3(w * 0.5 - 0.02, 0.0, -0.06), Vector3(w * 0.5 + 0.08, h, 0.03), steel)
	var frame_mi := fx.to_instance(Materials.get_material("prop"), "Caixa")
	frame_mi.visibility_range_end = 300.0
	add_child(frame_mi)
	# Colisão da folha (só fechada)
	var body := StaticBody3D.new()
	body.name = "Colisao"
	body.collision_layer = StaticColliders.LAYER_WORLD
	body.collision_mask = 0
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, h, 0.2)
	_shape.shape = box
	_shape.position = Vector3(0, h * 0.5, -0.1)
	body.add_child(_shape)
	add_child(body)
	# Aviso de horário quando fechada
	interactable = Interactable.create("loja:" + String(shop.id), "", 1.2)
	interactable.broadcast = false
	interactable.position = Vector3(0, 1.0, 0.7)
	interactable.max_angle_deg = 100.0
	interactable.prompt_provider = func() -> String:
		return "%s · fechada (abre às %s)" % [String(shop.title), ShopLayout.hour_text(float(shop.open_h))]
	interactable.available_provider = func() -> bool: return amount < 0.05
	interactable.interacted.connect(func(_by: Node) -> void:
		EventBus.notification_requested.emit("%s abre às %s." % [String(shop.title),
			ShopLayout.hour_text(float(shop.open_h))], "info"))
	add_child(interactable)
	set_process(false)


## Abre ou fecha (instantâneo com snap).
func set_open(open: bool, snap: bool = false) -> void:
	is_open = open
	_target = 1.0 if open else 0.0
	if snap:
		amount = _target
		_apply()
		set_process(false)
	else:
		set_process(not is_equal_approx(amount, _target))


func _process(delta: float) -> void:
	amount = move_toward(amount, _target, SPEED * delta)
	_apply()
	if is_equal_approx(amount, _target):
		set_process(false)


func _apply() -> void:
	var s := 1.0 - amount
	_panel.visible = s > 0.02
	_panel.scale = Vector3(1, maxf(s, 0.02), 1)
	# só libera a passagem quando a folha está acima de ~2 m
	_shape.set_deferred("disabled", amount > 0.68)
