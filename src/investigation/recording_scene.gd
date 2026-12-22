class_name RecordingScene
extends Node3D
## A gravação da câmera da Conecta Cell, refeita numa cena pequena: dá para parar, voltar e adiantar.
## `advance` anda com o tempo; `seek` pula para um instante. O que há para notar aparece só em certos
## trechos (WINDOWS), com os mesmos ids de data/narrative/analise.json.

const LENGTH := 14.0
const CAMERA_FROM := Vector3(2.3, 2.6, 2.25)
const CAMERA_LOOK := Vector3(-0.35, 0.82, -0.7)
const CAMERA_WIDE := 71.0             # abertura na horizontal: a loja inteira cabe em qualquer formato de tela
const WINDOWS := {"escudo": [2.4, 9.8], "seis": [8.8, 14.0], "olhar": [10.2, 11.5]}

const BOXES := 10
const TAKEN := 6
const ARRIVE := 2.2
const FIRST := 4.6
const EVERY := 0.7
const LOOKS := 10.0
const RUNS := 11.4
const DOOR := Vector3(-2.75, 0, 0.95)
const SPOT := Vector3(-0.4, 0, -0.42)
const KEEPER := Vector3(1.95, 0, -0.75)

var t := 0.0
var thief: HumanoidRig
var keeper: HumanoidRig

var _boxes: Array[Node3D] = []        # na prateleira
var _carried: Array[Node3D] = []      # nos braços


func _ready() -> void:
	_build_shop()
	thief = _person("diego")
	keeper = _person("rosa")
	keeper.position = KEEPER
	keeper.rotation.y = CityLayout.yaw_from_dir(SPOT - KEEPER)
	_add_shield()
	for k in TAKEN:
		var b := _box_node(Color(0.93, 0.94, 0.96))
		thief.add_child(b)
		b.position = Vector3(0.0, 1.115 + k * 0.056, -0.33)
		b.rotation.y = 0.12 * (k % 3) - 0.1
		_carried.append(b)
	seek(0.0)


## Anda com a gravação e devolve true enquanto não chegou ao fim.
func advance(dt: float) -> bool:
	t = minf(t + dt, LENGTH)
	_stage(dt)
	return t < LENGTH


func seek(at: float) -> void:
	var jump := absf(at - t)
	t = clampf(at, 0.0, LENGTH)
	_stage(clampf(jump, 0.02, 0.6))


## O que dá para notar agora: id → [posição, normal, centro, meio tamanho], como em EvidenceModels.
func points() -> Dictionary:
	var out := {}
	for id: String in WINDOWS:
		if t < float(WINDOWS[id][0]) or t > float(WINDOWS[id][1]):
			continue
		var toward := (CAMERA_FROM - CAMERA_LOOK).normalized()
		match id:
			"escudo":
				var back := thief.to_global(Vector3(0, 1.32, 0.16))
				out[id] = [back, toward, back, Vector2(0.17, 0.2)]
			"seis":
				var shelf := global_transform * _box_place(8).lerp(_box_place(9), 0.5)
				out[id] = [shelf, toward, shelf + Vector3(-0.36, 0, 0), Vector2(0.72, 0.24)]
			"olhar":
				out[id] = [thief.head_position(), toward, thief.head_position(), Vector2(0.2, 0.22)]
	return out


static func taken_at(at: float) -> int:
	return clampi(int(floor((at - FIRST) / EVERY)) + 1, 0, TAKEN) if at >= FIRST else 0


func _stage(dt: float) -> void:
	var pos := SPOT
	var dir := Vector3.FORWARD
	thief.speed = 0.0
	thief.pose = "idle"
	thief.look_target = null
	thief.visible = t > 0.35 and t < RUNS + 1.0
	if t < ARRIVE:
		var k := clampf((t - 0.35) / (ARRIVE - 0.35), 0.0, 1.0)
		pos = DOOR.lerp(SPOT, k)
		dir = SPOT - DOOR if k < 0.92 else Vector3.FORWARD
		thief.speed = 1.6 if k < 0.95 else 0.0
	elif t < FIRST:
		thief.look_target = global_transform * _box_place(4)
		thief.pose = "carry_reach" if t > FIRST - 0.5 else "idle"
	elif t < FIRST + EVERY * TAKEN:
		var n := taken_at(t) - 1
		pos = SPOT + Vector3(0.09 * (n - 2.5), 0, 0)
		thief.pose = "carry_reach" if fposmod(t - FIRST, EVERY) > EVERY * 0.5 and n < TAKEN - 1 else "carry"
		thief.look_target = global_transform * _box_place(n)
	elif t < LOOKS:
		thief.pose = "carry"
		thief.look_target = global_transform * _box_place(8)
	elif t < RUNS:
		thief.pose = "carry"
		dir = Vector3(0.95, 0, 0.12)
		thief.look_target = global_transform * (KEEPER + Vector3(0, 1.55, 0))
	else:
		var k := clampf(t - RUNS, 0.0, 1.0)
		pos = SPOT.lerp(DOOR, k)
		dir = DOOR - SPOT
		thief.pose = "carry"
		thief.speed = 4.4
	thief.position = pos
	thief.rotation.y = lerp_angle(thief.rotation.y, CityLayout.yaw_from_dir(dir), 1.0 - exp(-9.0 * dt))
	keeper.pose = "idle" if t < FIRST + 0.5 else ("palms" if t < RUNS else "hands_head")
	keeper.look_target = thief.global_position + Vector3(0, 1.5, 0) if thief.visible else null
	var got := taken_at(t)
	for i in BOXES:
		_boxes[i].visible = i >= got
	for i in TAKEN:
		_carried[i].visible = i < got
	thief.step(dt)
	keeper.step(dt)


func _person(key: String) -> HumanoidRig:
	var rig := HumanoidRig.new()
	add_child(rig)
	rig.setup((DialogueManager.characters.get(key, {}) as Dictionary).get("appearance", {}))
	rig.set_process(false)                # quem manda no tempo é a gravação
	return rig


## Escudo do Sabiá FC nas costas do moletom: um pássaro sobre duas cores.
func _add_shield() -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "Chest"
	thief.skeleton.add_child(att)
	var mb := MeshBuilder.new()
	var shape := [Vector2(-0.075, 0.09), Vector2(0.075, 0.09), Vector2(0.075, -0.01), Vector2(0.045, -0.065), Vector2(0, -0.1), Vector2(-0.045, -0.065), Vector2(-0.075, -0.01)]
	_shape(mb, shape, 1.14, 0.0, Color(0.95, 0.95, 0.92, Materials.K_MATTE))
	_shape(mb, shape, 1.0, 0.0015, Color(0.98, 0.72, 0.05, Materials.K_MATTE))
	_shape(mb, [Vector2(-0.075, 0.03), Vector2(0.075, 0.03), Vector2(0.075, -0.01), Vector2(-0.075, -0.01)], 1.0, 0.003, Color(0.05, 0.36, 0.24, Materials.K_MATTE))
	_shape(mb, [Vector2(-0.05, 0.062), Vector2(-0.012, 0.045), Vector2(0.0, 0.074), Vector2(0.03, 0.06), Vector2(0.055, 0.08), Vector2(0.03, 0.03), Vector2(0.0, 0.012), Vector2(-0.026, 0.032)],
		1.0, 0.0045, Color(0.08, 0.09, 0.1, Materials.K_MATTE))
	var mi := mb.to_instance(Materials.get_material("exam"), "Escudo", false)
	mi.position = Vector3(0, 0.12, 0.137)
	att.add_child(mi)


func _shape(mb: MeshBuilder, pts: Array, grow: float, z: float, col: Color) -> void:
	var c := Vector2.ZERO
	for p: Vector2 in pts:
		c += p / pts.size()
	for i in pts.size():
		var a := c + ((pts[i] as Vector2) - c) * grow
		var b := c + ((pts[(i + 1) % pts.size()] as Vector2) - c) * grow
		mb.add_tri(Vector3(c.x, c.y, z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3.BACK, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


func _box_place(i: int) -> Vector3:
	return Vector3(-1.28 + (i % 5) * 0.36, 1.045, -1.36 if i < 5 else -1.12)


func _box_node(col: Color) -> Node3D:
	var mb := MeshBuilder.new()
	mb.add_rounded_box(Transform3D.IDENTITY, Vector3(0.17, 0.052, 0.1), 0.004, Color(col.r, col.g, col.b, Materials.K_PLASTIC), 2)
	mb.add_box(Vector3(-0.055, 0.0262, -0.03), Vector3(0.055, 0.0275, 0.03), Color(0.1, 0.12, 0.16, Materials.K_PLASTIC))
	return mb.to_instance(Materials.get_material("exam"), "Aparelho")


## Lâmpadas de teto da loja; uma delas faz sombra, para as pessoas pisarem no chão.
func _light_shop() -> void:
	for l: Array in [[Vector3(-0.6, 2.75, 0.2), 0.85, true], [Vector3(1.9, 2.75, -0.4), 0.5, false], [Vector3(-2.3, 1.7, 0.95), 0.5, false]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_energy = l[1]
		o.light_color = Color(0.94, 1.0, 0.97)
		o.omni_range = 6.5
		o.shadow_enabled = l[2]
		o.shadow_bias = 0.04
		o.shadow_blur = 1.5
		add_child(o)


func _build_shop() -> void:
	_light_shop()
	var mb := MeshBuilder.new()
	var floor_a := Color(0.62, 0.63, 0.64, Materials.K_PLASTIC)
	for i in 11:
		for j in 9:
			mb.add_box(Vector3(-2.75 + i * 0.5, -0.02, -1.9 + j * 0.5), Vector3(-2.255 + i * 0.5, 0.0, -1.405 + j * 0.5), floor_a.darkened(0.12 * ((i + j) % 2)))
	var wall := Color(0.82, 0.84, 0.85, Materials.K_MATTE)
	mb.add_box(Vector3(-2.8, 0, -1.98), Vector3(2.8, 3.0, -1.9), wall)
	mb.add_box(Vector3(-2.88, 0, -1.98), Vector3(-2.8, 3.0, 0.4), wall.darkened(0.08))
	mb.add_box(Vector3(-2.88, 0, 1.5), Vector3(-2.8, 3.0, 2.6), wall.darkened(0.08))
	mb.add_box(Vector3(-2.88, 2.25, 0.4), Vector3(-2.8, 3.0, 1.5), wall.darkened(0.08))
	mb.add_box(Vector3(-2.95, 0, 0.4), Vector3(-2.92, 2.25, 1.5), Color(0.95, 0.97, 1.0, Materials.K_EMISSIVE), Vector2(1.6, 1.6))
	mb.add_box(Vector3(-2.8, 0.0, -1.9), Vector3(2.8, 0.32, -1.88), Color(0.1, 0.42, 0.62, Materials.K_PLASTIC))
	# prateleira iluminada com as caixas
	mb.add_box(Vector3(-1.55, 0, -1.55), Vector3(0.45, 0.98, -0.95), Color(0.9, 0.91, 0.92, Materials.K_PLASTIC))
	mb.add_box(Vector3(-1.57, 0.98, -1.57), Vector3(0.47, 1.015, -0.93), Color(0.12, 0.14, 0.17, Materials.K_PLASTIC))
	mb.add_box(Vector3(-1.5, 0.5, -0.952), Vector3(0.4, 0.9, -0.945), Color(0.1, 0.42, 0.62, Materials.K_PLASTIC))
	# expositor de capas na parede e balcão
	for i in 6:
		for j in 4:
			mb.add_rounded_box(Transform3D(Basis.IDENTITY, Vector3(-1.95 + i * 0.25, 1.45 + j * 0.27, -1.87)), Vector3(0.1, 0.19, 0.02), 0.008,
				Color.from_hsv(float((i * 7 + j * 5) % 12) / 12.0, 0.45, 0.65, Materials.K_PLASTIC), 2)
	mb.add_box(Vector3(1.15, 0, -1.9), Vector3(1.6, 1.0, 0.35), Color(0.75, 0.77, 0.79, Materials.K_PLASTIC))
	mb.add_box(Vector3(1.12, 1.0, -1.9), Vector3(1.63, 1.04, 0.38), Color(0.12, 0.14, 0.17, Materials.K_PLASTIC))
	mb.add_rounded_box(Transform3D(Basis(Vector3.UP, 0.35), Vector3(1.38, 1.14, -1.35)), Vector3(0.3, 0.2, 0.26), 0.02, Color(0.2, 0.22, 0.25, Materials.K_PLASTIC), 2)
	mb.add_box(Vector3(1.25, 1.24, -1.42), Vector3(1.5, 1.42, -1.4), Color(0.5, 0.75, 0.9, Materials.K_EMISSIVE), Vector2(0.7, 0.7))
	mb.add_cylinder(Vector3(1.38, 1.04, -0.35), 0.05, 0.045, 0.11, 12, Color(0.85, 0.35, 0.3, Materials.K_PLASTIC))
	add_child(mb.to_instance(Materials.get_material("exam"), "Loja"))
	var sign := Label3D.new()
	sign.text = "CONECTA CELL"
	sign.font = UITheme.title_font()
	sign.font_size = 96
	sign.pixel_size = 0.0036
	sign.outline_size = 0
	sign.modulate = Color(0.1, 0.42, 0.62)
	sign.position = Vector3(0.5, 2.15, -1.885)
	add_child(sign)
	for i in BOXES:
		var b := _box_node(Color(0.93, 0.94, 0.96))
		b.position = _box_place(i)
		add_child(b)
		_boxes.append(b)
