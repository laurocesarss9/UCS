class_name Door
extends Node3D
## Porta articulada (dobradiça vertical) instalada na abertura de um interior, ou portão de correr
## de um pátio (info.kind = "correr": a folha desliza ao longo do muro, por dentro).
## Trancada: o jogador só pode bater — o EventBus.interacted(door_id) avisa a missão.
## Destrancada: abre para dentro e fecha com animação; a folha tem colisão própria.

signal moved(open: bool)      # terminou de abrir ou de fechar

const OPEN_ANGLE := 1.72   # rad (~98°)
const SPEED := 1.8         # fração da abertura por segundo
const SLIDE_SPEED := 2.2   # m/s do portão de correr

var door_id := ""
var locked := false
var is_open := false
var label := "porta"
var sliding := false
var width := 1.0
var height := 2.1
var interactable: Interactable

var _pivot: Node3D
var _body: StaticBody3D
var _amount := 0.0
var _sign := 1.0
var _article := "a"


## info: dicionário de layout.anchors["<lote>:door_info"] (dobradiça, direção, normal externa).
func setup(info: Dictionary) -> void:
	door_id = str(info.get("id", ""))
	name = door_id if door_id != "" else "Porta"
	locked = bool(info.get("locked", false))
	label = str(info.get("label", "porta"))
	if label == "":
		label = "porta"
	_article = "o" if bool(info.get("masc", false)) else "a"
	sliding = String(info.get("kind", "")) == "correr"
	width = float(info.get("width", 1.0))
	height = float(info.get("height", 2.1))
	var along: Vector3 = (info.get("along", Vector3.RIGHT) as Vector3).normalized()
	var outn: Vector3 = (info.get("out", Vector3.BACK) as Vector3).normalized()
	var wall := float(info.get("wall", 0.2))
	var z := along.cross(Vector3.UP).normalized()
	# Abre para dentro (−outn): escolhe o sentido de giro que leva a borda livre para lá.
	_sign = -signf(z.dot(-outn))
	var hinge: Vector3 = info.get("hinge", Vector3.ZERO)
	hinge += -outn * (wall + 0.18 if sliding else wall - 0.035)
	transform = Transform3D(Basis(along, Vector3.UP, z), hinge)
	_pivot = Node3D.new()
	_pivot.name = "Dobradica"
	add_child(_pivot)
	if sliding:
		_build_gate(Util.color(info.get("color", "#6B4A2E")))
	else:
		_build_leaf(Util.color(info.get("color", "#6B4A2E")))
	interactable = Interactable.create(door_id, "", 0.75)
	interactable.position = Vector3(width * 0.5, 1.1, 0.0)
	interactable.max_angle_deg = 85.0
	interactable.prompt_provider = _prompt
	interactable.ignore_body = _body
	interactable.interacted.connect(_on_interacted)
	add_child(interactable)


func _build_leaf(col: Color) -> void:
	var mb := MeshBuilder.new()
	var c := col
	c.a = Materials.K_PAINT
	var gap := 0.012
	var t := 0.022
	mb.add_box(Vector3(gap, 0.0, -t), Vector3(width - gap, height - gap, t), c)
	# Frisos horizontais (porta de chapa pintada) dos dois lados
	var rib := c.darkened(0.12)
	for k in 5:
		var y := 0.35 + k * (height - 0.7) / 4.0
		for s: float in [-1.0, 1.0]:
			mb.add_box(Vector3(0.08, y, s * t - 0.006), Vector3(width - 0.08, y + 0.05, s * t + 0.006), rib)
	# Maçaneta e fechadura
	var metal := Color(0.7, 0.68, 0.62, Materials.K_METAL)
	for s: float in [-1.0, 1.0]:
		mb.add_box(Vector3(width - 0.16, 0.98, s * (t + 0.035) - 0.012), Vector3(width - 0.04, 1.01, s * (t + 0.035) + 0.012), metal)
		mb.add_box(Vector3(width - 0.13, 0.96, s * t - 0.02 if s < 0.0 else s * t), Vector3(width - 0.1, 1.03, s * t if s < 0.0 else s * t + 0.02), metal)
	_add_leaf(mb, 0.05)


## Folha de portão: quadro de aço, chapa ondulada e roldanas.
func _build_gate(col: Color) -> void:
	var mb := MeshBuilder.new()
	var frame := Color(col.darkened(0.3), Materials.K_PLASTIC)
	var sheet := Color(col, Materials.K_PLASTIC)
	var low := Color(col.lerp(YardProps.RUST, 0.5), Materials.K_PLASTIC)
	for s: float in [-1.0, 1.0]:
		YardProps.corrugated(mb, Transform3D.IDENTITY, Vector3(0.06, 0.12, s * 0.035), Vector3(width - 0.06, 0.12, s * 0.035), height - 0.2,
			Vector3(0, 0, s), 0.03, 0.26, sheet, low)
	for y: float in [0.05, height * 0.5, height - 0.12]:
		mb.add_box(Vector3(0.0, y, -0.05), Vector3(width, y + 0.1, 0.05), frame, Vector2.ZERO, true)
	var posts := maxi(2, roundi(width / 2.3) + 1)
	for k in posts:
		var x := lerpf(0.05, width - 0.05, float(k) / (posts - 1))
		mb.add_box(Vector3(x - 0.05, 0.05, -0.05), Vector3(x + 0.05, height, 0.05), frame)
	for x: float in [0.5, width - 0.5]:
		mb.add_box(Vector3(x - 0.09, 0.0, -0.03), Vector3(x + 0.09, 0.12, 0.03), Color(0.2, 0.2, 0.21, Materials.K_METAL))
	_add_leaf(mb, 0.1)


func _add_leaf(mb: MeshBuilder, thick: float) -> void:
	var mi := mb.to_instance(Materials.get_material("prop"), "Folha")
	_pivot.add_child(mi)
	# Estático de propósito: um corpo animado sincronizado à física não segue a dobradiça (a colisão ficaria
	# no vão, com a porta aberta) e, sem sincronizar, arrastaria quem está encostado na folha.
	_body = StaticBody3D.new()
	_body.name = "Colisao"
	_body.collision_layer = 1
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width - 0.03, height - 0.02, thick)
	cs.shape = box
	cs.position = Vector3(width * 0.5, height * 0.5, 0.0)
	_body.add_child(cs)
	_pivot.add_child(_body)


func _prompt() -> String:
	if locked:
		return "Bater n%s %s" % [_article, label]
	return ("Fechar %s %s" if is_open else "Abrir %s %s") % [_article, label]


func _on_interacted(_by: Node) -> void:
	if locked:
		AudioManager.play_sfx_3d("porta_batida", global_position + Vector3(0, 1.2, 0), 0.0)
		if not MissionManager.is_target_active(door_id):
			EventBus.subtitle_bark.emit("", "Ninguém atende. %s %s está trancad%s." % [_article.to_upper(), label, _article], 2.5)
		return
	set_open(not is_open)


func set_locked(v: bool) -> void:
	locked = v
	if v:
		set_open(false)


func set_open(v: bool, instant: bool = false) -> void:
	if v and locked:
		return
	if v != is_open:
		AudioManager.play_sfx_3d("porta_abrir" if v else "porta_fechar", global_position + Vector3(0, 1.2, 0), -3.0)
	is_open = v
	if instant:
		_amount = 1.0 if v else 0.0
		_apply()
		_settle()


func _physics_process(delta: float) -> void:
	var want := 1.0 if is_open else 0.0
	if is_equal_approx(_amount, want):
		return
	_amount = move_toward(_amount, want, (SLIDE_SPEED / width if sliding else SPEED) * delta)
	_apply()
	if is_equal_approx(_amount, want):
		_settle()
	elif not sliding:
		_body.collision_layer = 0       # girando, a folha não espreme ninguém contra a parede


func _settle() -> void:
	_body.collision_layer = 1
	moved.emit(is_open)


func _apply() -> void:
	var e := _amount * _amount * (3.0 - 2.0 * _amount)
	if sliding:
		_pivot.position.x = -width * 0.97 * e
		interactable.position.x = lerpf(width * 0.5, 0.35, e)     # aberto, puxa-se pela ponta que sobra
	else:
		_pivot.rotation = Vector3(0.0, _sign * OPEN_ANGLE * e, 0.0)


func to_dict() -> Dictionary:
	return {"locked": locked, "open": is_open}


func from_dict(d: Dictionary) -> void:
	locked = bool(d.get("locked", locked))
	set_open(bool(d.get("open", false)), true)
