class_name HumanoidRig
extends Node3D
## Personagem visual: esqueleto + malha compartilhada + animação procedural.
## Locomoção (andar, correr, disparar, agachar, pular) é calculada a partir da velocidade;
## poses (parado, braços cruzados, sentado, ao celular, mãos para cima, algemado, conversando)
## são misturadas por cima; armado, uma camada a mais cuida só dos braços (`arms`), e o passo pode
## ir para o lado ou para trás sem virar o corpo (`strafe`). A cabeça pode olhar para um alvo.
## O rosto (piscar, olhar, boca, expressão) é do FaceRig, e só se mexe em quem está perto da câmera:
## `say` faz a pessoa dizer uma fala e `mood` muda a expressão.

signal footstep(left: bool)

const BLEND_RATE := 9.0
const UPPER_POSES := ["arms_crossed", "phone", "hands_up", "cuffed", "resist", "talk", "point", "radio", "umbrella",
	"halt", "hands_head", "palms", "film", "search", "cuffing", "peek", "grab", "bandage", "carry", "carry_reach", "window", "work", "wristwatch", "hug",
	"snack", "read", "call"]
const FULL_POSES := ["sit", "sit_floor", "kneel", "tend", "dance", "tired", "cower", "wounded", "sit_cuffed", "stunned",
	"drive", "ride", "ride_cuffed", "pilot", "heave", "tumble"]
const ARM_LAYERS := ["armed", "aim", "aim_one", "ready_high", "reload"]
const DANCE_TEMPO := 2.1          # batidas por segundo (126 bpm, o tempo da música das festas)
const SEATED_DROP := 0.99         # quanto o alto da cabeça baixa de pé para sentado, contado do quadril (m)
const EYES_ONLY := Vector2(0.13, 0.07)   # desvio (lado, altura) que os olhos resolvem sem a cabeça
const HIP := 0.98                 # altura do quadril de quem está de pé

var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D
var appearance: Dictionary = {}
var face: FaceRig

## Entradas da animação (definidas pelo controlador do personagem)
var speed := 0.0
var crouch := 0.0
var airborne := false
var pose := "idle"
var look_target: Variant = null   # Vector3 global ou null
## Falando agora? (a boca, a cabeça e as mãos acompanham; ver `say`)
var talking: bool:
	get:
		return face != null and face.is_speaking()
## Ouvindo alguém: concorda com a cabeça de vez em quando.
var listening: bool:
	get:
		return face.listening
	set(v):
		face.listening = v
## Expressão do rosto (data/narrative/expressoes.json); "" = a que a pose sugere.
var mood: String:
	get:
		return face.mood
	set(v):
		face.mood = v
var update_interval := 1          # 1 = todo quadro; N = a cada N quadros (NPCs distantes)
var arms := ""                    # braços de quem está armado (ARM_LAYERS), por cima da pose
var aim_pitch := 0.0              # inclinação da mira em radianos (+ para cima)
var reload_t := 0.0               # andamento da recarga, 0..1
var strafe := Vector2(0, 1)       # direção do passo em relação ao corpo: x direita, y frente
var lean := 0.0                   # tronco inclinado para o lado (espiar por uma quina): − esquerda
var bow := 0.4                    # pose "window": quanto se curva para falar pela janela de um carro (rad)
var reach: Dictionary = {}        # membro (LimbReach.LIMBS) → ponto que ele alcança, no espaço do boneco
var bends: Dictionary = {}        # membro → para onde o joelho ou o cotovelo aponta (vazio: o costume)
var perch := HIP                  # pose "pilot": altura do quadril, montado numa moto (Saddle)
var tuck := 0.0                   # ... quanto se inclina sobre o tanque (rad)
var roll := 0.0                   # ... e quanto a moto está deitada (rad): a cabeça segue o horizonte e a curva
var effort := 0.0                 # pose "heave": 0 agachado, pegando o peso; 1 com ele erguido
var slouch := 0.0                 # sentado num carro baixo para o seu tamanho: 1 = escorregado no banco (ver Seating)

var _phase := 0.0
var _time := 0.0
var _crouch_blend := 0.0
var _air_blend := 0.0
var _pose_blend: Dictionary = {}          # pose → peso (0..1), só das que estão agindo
var _current: Array[Quaternion] = []
var _hips_pos := Vector3(0, 0.98, 0)
var _look_yaw := 0.0
var _look_pitch := 0.0
var _frame := 0
var _accum := 0.0
var _gesture := Vector3.ZERO
var _gesture_timer := 0.0
var _props: Dictionary = {}       # objeto na mão → HandProp
var _arm_blend: Dictionary = {}
var _strafe := Vector2(0, 1)
var _lean := 0.0
var _flinch := Vector2.ZERO       # tranco no tronco (levou um tiro, um esbarrão): x lado, y frente
var _back_text: Label3D
var _chat_timer := 1.0            # pose "talk": conversa de fundo, sem texto
var _limbs := LimbReach.new()
var _helmeted := false
var _spare: Node3D                # o capacete fora da cabeça, nas mãos


func setup(a: Dictionary) -> void:
	appearance = a
	skeleton = HumanoidMesh.create_skeleton()
	skeleton.name = "Esqueleto"
	add_child(skeleton)
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Corpo"
	mesh_instance.mesh = HumanoidMesh.get_mesh(a)
	mesh_instance.layers = 1 | FaceLight.LAYER
	skeleton.add_child(mesh_instance)
	mesh_instance.skeleton = NodePath("..")
	scale = Vector3.ONE * float(a.get("height", 1.0))
	_current.resize(HumanoidMesh.BODY_BONES)
	for i in _current.size():
		_current[i] = Quaternion.IDENTITY
	_time = randf() * 10.0
	face = FaceRig.new(skeleton, randi())
	_mark_vest()


## Põe ou tira o capacete de moto. `appearance` continua a de sempre.
func wear_helmet(on: bool, col: String = MotoHelmet.POLICE) -> void:
	if on == _helmeted:
		return
	_helmeted = on
	mesh_instance.mesh = HumanoidMesh.get_mesh(Appearance.helmeted(appearance, col) if on else appearance)


func has_helmet() -> bool:
	return _helmeted


## O capacete nas mãos, em `at` (espaço do boneco; Transform3D). Sem `at`, some.
func hold_helmet(at: Variant = null, col: String = MotoHelmet.POLICE) -> void:
	if _spare != null:
		_spare.visible = at != null
	elif at != null:
		_spare = MotoHelmet.prop(MotoHelmet.colors(Appearance.helmeted(appearance, col)))
		add_child(_spare)
	if at != null:
		_spare.transform = at


func is_holding_helmet() -> bool:
	return _spare != null and _spare.visible


## Onde o capacete fica quando está na cabeça (espaço do boneco).
func helmet_place() -> Transform3D:
	var head := skeleton.get_bone_global_pose(HumanoidMesh.HEAD) * skeleton.get_bone_global_rest(HumanoidMesh.HEAD).affine_inverse()
	return skeleton.transform * head.orthonormalized() * Transform3D(Basis.IDENTITY, FaceSculpt.C + Vector3(0.0, MotoHelmet.MID, 0.0))


## Troca a aparência mantendo o esqueleto (reuso de pedestres no pool da multidão).
func set_appearance(a: Dictionary) -> void:
	_helmeted = false
	if _spare != null:
		_spare.queue_free()
		_spare = null
	appearance = a
	mesh_instance.mesh = HumanoidMesh.get_mesh(a)
	scale = Vector3.ONE * float(a.get("height", 1.0))
	pose = "idle"
	look_target = null
	face.skip(0.0)
	face = FaceRig.new(skeleton, randi())
	disarm()
	clear_props()
	_mark_vest()


## Diz uma fala. `seconds` limita a duração (tempo na tela); com `exact`, a boca ocupa o tempo todo
## (dublagem).
func say(text: String, seconds: float = 0.0, exact: bool = false) -> void:
	face.say(text, seconds, exact)


func hush() -> void:
	face.hush()


## Tira os braços da posição de quem está armado.
func disarm() -> void:
	arms = ""
	aim_pitch = 0.0
	reload_t = 0.0
	strafe = Vector2(0, 1)
	lean = 0.0


## Tranco rápido no tronco, na direção dada (mundo), que some sozinho.
func flinch(world_dir: Vector3, strength: float = 1.0) -> void:
	var local := global_transform.basis.inverse() * world_dir
	var flat := Vector2(local.x, -local.z)
	if flat.length() > 0.01:
		_flinch = flat.normalized() * strength


## O nome da corporação nas costas do colete: só a farda tem.
func _mark_vest() -> void:
	var marked: bool = appearance.get("outfit", "") == "tactical" and "vest" in appearance.get("extras", [])
	if marked == (_back_text != null):
		return
	if marked:
		_add_back_text("POLÍCIA")
	else:
		_back_text.get_parent().queue_free()
		_back_text = null


func _add_back_text(text: String) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "Chest"
	skeleton.add_child(att)
	var l := Label3D.new()
	_back_text = l
	l.text = text
	var f := SignBuilder.font()
	if f != null:
		l.font = f
	l.font_size = 48
	l.pixel_size = 0.0016
	l.modulate = Color(0.92, 0.92, 0.88)
	l.outline_size = 0
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.position = Vector3(0, 0.1, 0.14 * float(appearance.get("build", 1.0)))
	l.visibility_range_end = 30.0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.visible = mesh_instance.visible
	att.add_child(l)


## Encolhe a cabeça até sumir (câmera nos olhos de quem dirige).
func set_head_hidden(on: bool) -> void:
	skeleton.set_bone_pose_scale(HumanoidMesh.HEAD, Vector3.ONE * (0.001 if on else 1.0))


func set_visible_mesh(v: bool) -> void:
	mesh_instance.visible = v
	if _back_text != null:
		_back_text.visible = v
	for k: String in _props:
		(_props[k] as Node3D).visible = v and bool(_props[k].get_meta("on", true))


## Objeto na mão (celular, rádio, prancheta...): ver HandProp.
func set_prop(kind: String, on: bool, left: bool = false) -> void:
	if not on and not _props.has(kind):
		return
	if not _props.has(kind):
		_props[kind] = HandProp.attach(skeleton, kind, left)
	_props[kind].set_meta("on", on)
	_props[kind].visible = on


func prop(kind: String) -> HandProp:
	return _props.get(kind)


func has_prop(kind: String) -> bool:
	return _props.has(kind) and bool(_props[kind].get_meta("on", false))


func clear_props() -> void:
	for k: String in _props:
		set_prop(k, false)


## Fase do ciclo de passo (0..1): o figurante de fundo (FarFigure) usa as mesmas fórmulas.
func walk_phase() -> float:
	return _phase


## Assenta a pose de caminhada na fase dada, já misturada (troca figurante → NPC sem emenda).
func snap_walk(phase: float) -> void:
	var stride := 1.35   # andando: a passada só cresce correndo (ver _base_pose)
	_phase = fposmod(phase - speed / stride, 1.0)   # _animate(1.0) avança um segundo
	_animate(1.0)
	_accum = 0.0


## Anima um passo de tempo por fora do ciclo normal (cena que controla o próprio relógio, com
## set_process(false)).
func step(dt: float) -> void:
	_animate(dt)


func _process(delta: float) -> void:
	_frame += 1
	_accum += delta
	if update_interval > 1 and (_frame % update_interval) != 0:
		return
	var dt := _accum
	_accum = 0.0
	_animate(dt)


func _animate(dt: float) -> void:
	_time += dt
	var target := _base_pose(dt)
	_apply_pose_layers(target, dt)
	_apply_arms(target, dt)
	_apply_look(target, dt)
	var k := 1.0 - exp(-BLEND_RATE * dt)
	for i in target.size():
		_current[i] = _current[i].slerp(target[i], k)
		skeleton.set_bone_pose_rotation(i, _current[i])
	skeleton.set_bone_pose_position(HumanoidMesh.HIPS, _hips_pos)
	if not reach.is_empty() or not _limbs.is_idle():
		_limbs.apply(skeleton, reach, dt, bends)
	if update_interval == 1 and mesh_instance.visible:
		_animate_face(dt)
	else:
		face.skip(dt)


func _animate_face(dt: float) -> void:
	if pose == "talk" and not talking:
		_chat_timer -= dt
		if _chat_timer <= 0.0:
			_chat_timer = randf_range(1.6, 5.0)
			face.babble(randf_range(1.0, 3.4))
	face.pose_mood = FaceRig.mood_of_pose("armado" if arms != "" and pose == "idle" else pose)
	var aim: Variant = null
	if look_target != null and is_inside_tree():
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(HumanoidMesh.HEAD)
		var from := head * Vector3(0.0, 0.092, -0.064)
		var local := head.basis.inverse() * ((look_target as Vector3) - from)
		if local.z < -0.05:
			aim = local
	face.update(dt, aim)


func _q(x: float, y: float = 0.0, z: float = 0.0) -> Quaternion:
	return Quaternion.from_euler(Vector3(x, y, z))


## Locomoção (pernas, quadril, braços balançando, tronco inclinado).
func _base_pose(dt: float) -> Array[Quaternion]:
	var t: Array[Quaternion] = []
	t.resize(HumanoidMesh.BODY_BONES)
	for i in t.size():
		t[i] = Quaternion.IDENTITY
	_crouch_blend = move_toward(_crouch_blend, crouch, dt * 4.0)
	_air_blend = move_toward(_air_blend, 1.0 if airborne else 0.0, dt * 6.0)
	var g := clampf(speed / 1.2, 0.0, 1.0)
	var r := clampf((speed - 2.4) / 2.6, 0.0, 1.0)
	var sp := clampf((speed - 5.2) / 1.7, 0.0, 1.0)
	var stride := lerpf(1.35, 2.5, r) + sp * 0.7
	var prev := _phase
	_strafe = _strafe.lerp(strafe, 1.0 - exp(-8.0 * dt))
	var back := _strafe.y < -0.25         # andando para trás, o ciclo do passo roda ao contrário
	if speed > 0.05:
		_phase = fposmod(_phase + dt * speed / stride * (-1.0 if back else 1.0), 1.0)
	else:
		_phase = move_toward(_phase, roundf(_phase * 2.0) * 0.5, dt * 0.8)
	if speed > 0.4 and not airborne:
		if (prev < 0.5) != (_phase < 0.5):
			footstep.emit((prev < 0.5) == back)
	var ph := _phase * TAU
	var c := _crouch_blend
	var amp_hip := lerpf(0.42, 0.72, r) * g * (1.0 - c * 0.45)
	var amp_side := amp_hip * 0.62 * _strafe.x
	amp_hip *= clampf(absf(_strafe.y), 0.18, 1.0)
	var knee_amp := lerpf(0.75, 1.45, r) * g
	var arm_amp := lerpf(0.32, 0.85, r) * g * (1.0 - c * 0.5)
	var breathe := sin(_time * 1.7) * 0.02 * (1.0 - g)
	for side in 2:
		var off := 0.0 if side == 0 else PI
		var s := sin(ph + off)
		var swing := maxf(0.0, cos(ph + off + 0.35))
		var hip := amp_hip * s + c * 1.15
		var knee := -(0.08 * g + knee_amp * pow(swing, 1.4) + c * 2.0)
		var foot := -(hip + knee) * 0.55 + 0.15 * g * maxf(0.0, -s) + c * 0.55
		var ul := HumanoidMesh.ULEG_L if side == 0 else HumanoidMesh.ULEG_R
		var ll := HumanoidMesh.LLEG_L if side == 0 else HumanoidMesh.LLEG_R
		var ft := HumanoidMesh.FOOT_L if side == 0 else HumanoidMesh.FOOT_R
		var splay := 0.04 if side == 0 else -0.04
		t[ul] = _q(hip, 0.0, -splay * (1.0 + c * 2.0 + absf(_strafe.x) * g) + amp_side * s)
		t[ll] = _q(knee)
		t[ft] = _q(foot)
		var ua := HumanoidMesh.UARM_L if side == 0 else HumanoidMesh.UARM_R
		var la := HumanoidMesh.LARM_L if side == 0 else HumanoidMesh.LARM_R
		var out := -0.09 if side == 0 else 0.09
		var arm := -arm_amp * s + c * 0.35
		t[ua] = _q(arm, 0.0, out - out * 0.6 * r)
		t[la] = _q(0.12 + 0.95 * r + g * 0.15 + c * 0.5 + maxf(0.0, -arm) * 0.25)
	var bob := -0.028 * g * (1.0 + r) * (0.5 - 0.5 * cos(ph * 2.0))
	_hips_pos = Vector3(0, 0.98 + bob - c * 0.36, 0.04 * c)
	t[HumanoidMesh.HIPS] = _q(-0.04 * r, 0.09 * sin(ph) * g, 0.025 * sin(ph) * g)
	t[HumanoidMesh.SPINE] = _q(-0.04 - 0.18 * r - 0.1 * sp - c * 0.3 + breathe, -0.07 * sin(ph) * g)
	t[HumanoidMesh.CHEST] = _q(-0.02 - 0.05 * r + breathe * 0.6, -0.08 * sin(ph) * g)
	t[HumanoidMesh.NECK] = _q(0.05 * r + c * 0.15)
	t[HumanoidMesh.HEAD] = _q(0.06 * r + c * 0.12)
	if _air_blend > 0.01:
		var ab := _air_blend
		t[HumanoidMesh.ULEG_L] = t[HumanoidMesh.ULEG_L].slerp(_q(0.55, 0, 0.05), ab)
		t[HumanoidMesh.LLEG_L] = t[HumanoidMesh.LLEG_L].slerp(_q(-0.9), ab)
		t[HumanoidMesh.ULEG_R] = t[HumanoidMesh.ULEG_R].slerp(_q(0.15, 0, -0.05), ab)
		t[HumanoidMesh.LLEG_R] = t[HumanoidMesh.LLEG_R].slerp(_q(-0.5), ab)
		t[HumanoidMesh.UARM_L] = t[HumanoidMesh.UARM_L].slerp(_q(0.4, 0, -0.5), ab)
		t[HumanoidMesh.UARM_R] = t[HumanoidMesh.UARM_R].slerp(_q(0.3, 0, 0.5), ab)
	return t


## Poses de corpo inteiro e de tronco/braços misturadas sobre a locomoção.
func _apply_pose_layers(t: Array[Quaternion], dt: float) -> void:
	if talking and pose in ["idle", "talk"]:
		_gesture_timer -= dt
		if _gesture_timer <= 0.0:
			_gesture_timer = randf_range(0.6, 1.6)
			_gesture = Vector3(randf_range(0.1, 0.55), randf_range(0.3, 1.2), randf_range(-0.2, 0.2))
	else:
		_gesture = _gesture.move_toward(Vector3.ZERO, dt)
	if _gesture.length() > 0.01 and speed < 0.3:
		t[HumanoidMesh.UARM_R] = _q(_gesture.x, 0, 0.12)
		t[HumanoidMesh.LARM_R] = _q(_gesture.y, _gesture.z, 0)
	var breathe := sin(_time * 1.7) * 0.02
	if not _pose_blend.has(pose) and (pose in UPPER_POSES or pose in FULL_POSES):
		_pose_blend[pose] = 0.0
	for p: String in _pose_blend.keys():
		var wgt := move_toward(float(_pose_blend[p]), 1.0 if pose == p else 0.0, dt * 3.5)
		if wgt <= 0.001 and pose != p:
			_pose_blend.erase(p)         # terminou de sair
			continue
		_pose_blend[p] = wgt
		var target := _pose_target(p, breathe)
		for bone: int in target:
			if bone == -1:
				continue
			t[bone] = t[bone].slerp(target[bone], wgt)
		if target.has(-1):
			_hips_pos = _hips_pos.lerp(target[-1], wgt)


## Do quadril ao alto da cabeça (com cabelo e chapéu), sentado e encostado num banco de carro (m).
func sitting_height() -> float:
	return (mesh_instance.mesh.get_aabb().end.y - SEATED_DROP) * scale.y


## Quanto desta pose o corpo já tomou (0 a 1).
func pose_weight(p: String) -> float:
	return float(_pose_blend.get(p, 0.0))


func _pose_target(p: String, breathe: float) -> Dictionary:
	match p:
		"arms_crossed":
			return {
				HumanoidMesh.UARM_L: _q(0.42, 0.25, 0.28), HumanoidMesh.LARM_L: _q(1.55, 0.0, 0.95),
				HumanoidMesh.UARM_R: _q(0.38, -0.25, -0.28), HumanoidMesh.LARM_R: _q(1.5, 0.0, -0.95),
				HumanoidMesh.CHEST: _q(0.02 + breathe),
			}
		"phone":
			return {
				HumanoidMesh.UARM_R: _q(0.25, -0.25, 0.55), HumanoidMesh.LARM_R: _q(2.35, 0.0, 0.25),
				HumanoidMesh.HEAD: _q(0.08, 0.0, 0.12),
			}
		"call":
			# ao telefone: o aparelho na orelha (HandProp "telefonema"), o cotovelo à frente e a cabeça encostando nele
			return {
				HumanoidMesh.UARM_R: _q(1.49 + breathe, -0.39, -0.29), HumanoidMesh.LARM_R: _q(2.46, 0.25, -0.22), HumanoidMesh.HAND_R: _q(0.13, 0.17, 0.45),
				HumanoidMesh.HEAD: _q(0.03, 0.0, -0.09),
			}
		"wristwatch":
			# olhando as horas no pulso
			return {
				HumanoidMesh.UARM_L: _q(0.62, 0.35, 0.1), HumanoidMesh.LARM_L: _q(1.6, 0.0, 0.95),
				HumanoidMesh.NECK: _q(-0.16, 0.08), HumanoidMesh.HEAD: _q(-0.34, 0.16),
			}
		"radio":
			return {
				HumanoidMesh.UARM_L: _q(0.55, 0.0, -0.2), HumanoidMesh.LARM_L: _q(2.15, 0.0, 0.35),
				HumanoidMesh.HEAD: _q(0.12, 0.25, 0.0),
			}
		"hands_up":
			return {
				HumanoidMesh.UARM_L: _q(0.15, 0.0, -2.45), HumanoidMesh.LARM_L: _q(0.0, 0.0, -0.75),
				HumanoidMesh.UARM_R: _q(0.15, 0.0, 2.45), HumanoidMesh.LARM_R: _q(0.0, 0.0, 0.75),
				HumanoidMesh.SPINE: _q(0.04),
			}
		"cuffed":
			return {
				HumanoidMesh.UARM_L: _q(-0.42, 0.0, -0.12), HumanoidMesh.LARM_L: _q(0.55, 0.0, 1.05),
				HumanoidMesh.UARM_R: _q(-0.42, 0.0, 0.12), HumanoidMesh.LARM_R: _q(0.55, 0.0, -1.05),
				HumanoidMesh.SPINE: _q(-0.1), HumanoidMesh.HEAD: _q(0.22),
			}
		"halt":
			# ordem de parada: braço estendido, palma aberta para a frente
			return {
				HumanoidMesh.UARM_R: _q(1.38, 0.0, 0.1), HumanoidMesh.LARM_R: _q(0.18, -1.45, 0.0),
				HumanoidMesh.HAND_R: _q(0.0, 0.0, -1.3),
				HumanoidMesh.CHEST: _q(0.02 + breathe, 0.12),
			}
		"hands_head":
			return {
				HumanoidMesh.UARM_L: _q(0.12, 0.0, -2.05), HumanoidMesh.LARM_L: _q(0.0, 0.0, -2.2),
				HumanoidMesh.UARM_R: _q(0.12, 0.0, 2.05), HumanoidMesh.LARM_R: _q(0.0, 0.0, 2.2),
				HumanoidMesh.SPINE: _q(0.03), HumanoidMesh.HEAD: _q(-0.1),
			}
		"palms":
			# "calma": mãos abertas na altura do peito
			return {
				HumanoidMesh.UARM_L: _q(0.42, 0.0, -0.2), HumanoidMesh.LARM_L: _q(1.75) * _q(0.0, 1.45, 0.0),
				HumanoidMesh.HAND_L: _q(0.0, 0.0, 0.7),
				HumanoidMesh.UARM_R: _q(0.42, 0.0, 0.2), HumanoidMesh.LARM_R: _q(1.75) * _q(0.0, -1.45, 0.0),
				HumanoidMesh.HAND_R: _q(0.0, 0.0, -0.7),
				HumanoidMesh.SPINE: _q(0.05 + breathe),
			}
		"film":
			return {
				HumanoidMesh.UARM_R: _q(0.95, 0.0, -0.12), HumanoidMesh.LARM_R: _q(1.3 + breathe * 0.5, 0.0, -0.1),
				HumanoidMesh.HEAD: _q(-0.04),
			}
		"search":
			# revista encenada: as mãos descem do ombro à cintura, alternadas
			var a := sin(_time * 3.1)
			var b := sin(_time * 3.1 + 1.7)
			return {
				HumanoidMesh.UARM_L: _q(1.0 + 0.3 * a, 0.0, -0.1), HumanoidMesh.LARM_L: _q(0.5 - 0.15 * a, 0.0, 0.25),
				HumanoidMesh.UARM_R: _q(1.0 + 0.3 * b, 0.0, 0.1), HumanoidMesh.LARM_R: _q(0.5 - 0.15 * b, 0.0, -0.25),
				HumanoidMesh.SPINE: _q(-0.12), HumanoidMesh.HEAD: _q(-0.12),
			}
		"resist":
			# braços presos atrás, o tronco puxando de um lado para o outro
			var pull := sin(_time * 7.3) * 0.7 + sin(_time * 11.9) * 0.3
			return {
				HumanoidMesh.UARM_L: _q(-0.62 + 0.16 * pull, 0.0, -0.2 - 0.14 * pull), HumanoidMesh.LARM_L: _q(0.55, 0.0, 0.5),
				HumanoidMesh.UARM_R: _q(-0.62 - 0.16 * pull, 0.0, 0.2 - 0.14 * pull), HumanoidMesh.LARM_R: _q(0.55, 0.0, -0.5),
				HumanoidMesh.SPINE: _q(-0.14, 0.16 * pull, 0.06 * pull), HumanoidMesh.CHEST: _q(-0.06, 0.2 * pull, 0.07 * pull),
				HumanoidMesh.HEAD: _q(0.05, 0.28 * pull),
			}
		"carry", "carry_reach":
			# caixas empilhadas nos antebraços; em "carry_reach", a mão direita alcança a próxima
			var reach := pose == "carry_reach"
			return {
				HumanoidMesh.UARM_L: _q(0.42, 0.0, 0.05), HumanoidMesh.LARM_L: _q(1.0, 0.0, 0.5),
				HumanoidMesh.UARM_R: _q(1.0, 0.0, 0.12) if reach else _q(0.42, 0.0, -0.05),
				HumanoidMesh.LARM_R: _q(0.3) if reach else _q(1.0, 0.0, -0.5),
				HumanoidMesh.SPINE: _q(-0.1 if reach else 0.05),
			}
		"work":
			# mãos ocupadas na altura de uma bancada, olhando o que faz; de vez em quando para e ergue a cabeça
			var busy := smoothstep(-0.75, -0.35, sin(_time * 0.43))
			var a := sin(_time * 2.7) * busy
			var b := sin(_time * 2.7 + 2.1) * busy
			return {
				HumanoidMesh.UARM_L: _q(0.42 + 0.12 * a, 0.0, 0.02), HumanoidMesh.LARM_L: _q(1.02 - 0.16 * a, 0.0, 0.32),
				HumanoidMesh.UARM_R: _q(0.46 + 0.14 * b, 0.0, -0.02), HumanoidMesh.LARM_R: _q(0.98 - 0.2 * b, 0.0, -0.3 - 0.12 * b),
				HumanoidMesh.SPINE: _q(-0.07 * busy), HumanoidMesh.CHEST: _q(-0.05 * busy + breathe, 0.07 * sin(_time * 0.9) * busy),
				HumanoidMesh.HEAD: _q(-0.3 * busy, 0.1 * sin(_time * 0.7)),
			}
		"snack":
			# comendo ou bebendo: a mão espera na altura do peito, vai à boca e volta. O que ela leva tem a ponta em
			# HandProp.BITE, que chega aos lábios
			var up := smoothstep(-0.1, 0.55, sin(_time * 3.1))
			return {
				HumanoidMesh.UARM_R: _q(lerpf(-0.19, 0.77, up), lerpf(-0.39, 0.04, up), lerpf(0.16, -0.25, up)),
				HumanoidMesh.LARM_R: _q(lerpf(1.85, 2.5, up), lerpf(0.2, -0.02, up), lerpf(-0.49, -0.54, up)),
				HumanoidMesh.HAND_R: _q(lerpf(-0.1, -0.6, up)), HumanoidMesh.CHEST: _q(0.02 + breathe),
			}
		"read":
			# o jornal aberto nas duas mãos (preso ao peito, como as cargas), e a cabeça baixa sobre ele
			return {
				HumanoidMesh.UARM_R: _q(0.66, -0.68, 0.41), HumanoidMesh.LARM_R: _q(1.37, 0.83, -0.55), HumanoidMesh.HAND_R: _q(0.6),
				HumanoidMesh.UARM_L: _q(0.66, 0.68, -0.41), HumanoidMesh.LARM_L: _q(1.37, -0.83, 0.55), HumanoidMesh.HAND_L: _q(0.6),
				HumanoidMesh.NECK: _q(-0.12), HumanoidMesh.HEAD: _q(-0.24, 0.12 * sin(_time * 0.8)), HumanoidMesh.CHEST: _q(breathe),
			}
		"cuffing":
			var t := sin(_time * 5.0) * 0.05
			return {
				HumanoidMesh.UARM_L: _q(0.62 + t, 0.0, 0.16), HumanoidMesh.LARM_L: _q(0.75, 0.0, 0.3),
				HumanoidMesh.UARM_R: _q(0.62 - t, 0.0, -0.16), HumanoidMesh.LARM_R: _q(0.75, 0.0, -0.3),
				HumanoidMesh.SPINE: _q(-0.16), HumanoidMesh.HEAD: _q(-0.28),
			}
		"bandage":
			# enfaixando o próprio braço
			var turn := sin(_time * 4.2)
			return {
				HumanoidMesh.UARM_L: _q(0.55, 0.0, 0.1), HumanoidMesh.LARM_L: _q(1.25, 0.0, 0.5),
				HumanoidMesh.UARM_R: _q(0.75 + 0.1 * turn, 0.0, -0.2), HumanoidMesh.LARM_R: _q(1.45 - 0.2 * turn, 0.0, -0.6 + 0.15 * turn),
				HumanoidMesh.SPINE: _q(-0.1), HumanoidMesh.HEAD: _q(-0.35, 0.15),
			}
		"peek":
			# espiando pelo vidro de um carro: tronco para a frente, mão na testa
			return {
				HumanoidMesh.SPINE: _q(-0.42 + breathe), HumanoidMesh.CHEST: _q(-0.16), HumanoidMesh.HEAD: _q(0.2),
				HumanoidMesh.UARM_R: _q(1.75, 0.0, 0.1), HumanoidMesh.LARM_R: _q(1.95, 0.0, -0.45),
				HumanoidMesh.UARM_L: _q(0.7, 0.0, -0.1), HumanoidMesh.LARM_L: _q(0.35),
			}
		"window":
			# curvado para falar com quem está num carro: o peso num braço, apoiado no peitoril (`reach`)
			return {
				HumanoidMesh.HIPS: _q(-bow * 0.3), HumanoidMesh.SPINE: _q(-bow * 0.45 + breathe), HumanoidMesh.CHEST: _q(-bow * 0.25),
				HumanoidMesh.NECK: _q(bow * 0.4), HumanoidMesh.HEAD: _q(bow * 0.45),
				HumanoidMesh.ULEG_L: _q(bow * 0.3 + 0.1, 0.0, 0.05), HumanoidMesh.LLEG_L: _q(-0.16),
				HumanoidMesh.ULEG_R: _q(bow * 0.3 - 0.08, 0.0, -0.05), HumanoidMesh.LLEG_R: _q(-0.04),
				HumanoidMesh.UARM_L: _q(-0.32, 0.0, -0.42), HumanoidMesh.LARM_L: _q(1.25, 0.0, 0.75),
				HumanoidMesh.UARM_R: _q(0.7, 0.0, 0.1), HumanoidMesh.LARM_R: _q(0.8),
			}
		"point":
			return {HumanoidMesh.UARM_R: _q(1.45, 0.0, 0.1), HumanoidMesh.LARM_R: _q(0.1)}
		"umbrella":
			return {HumanoidMesh.UARM_R: _q(0.55, 0.0, 0.12), HumanoidMesh.LARM_R: _q(1.45)}
		"talk":
			return {HumanoidMesh.CHEST: _q(breathe)}
		"sit":
			return {
				-1: Vector3(0, 0.58, 0.1),
				HumanoidMesh.ULEG_L: _q(1.52, 0, 0.06), HumanoidMesh.LLEG_L: _q(-1.5), HumanoidMesh.FOOT_L: _q(0.0),
				HumanoidMesh.ULEG_R: _q(1.52, 0, -0.06), HumanoidMesh.LLEG_R: _q(-1.5), HumanoidMesh.FOOT_R: _q(0.0),
				HumanoidMesh.UARM_L: _q(0.35, 0.0, -0.12), HumanoidMesh.LARM_L: _q(0.75),
				HumanoidMesh.UARM_R: _q(0.35, 0.0, 0.12), HumanoidMesh.LARM_R: _q(0.75),
				HumanoidMesh.SPINE: _q(-0.05 + breathe), HumanoidMesh.HIPS: _q(0.0),
			}
		"drive", "ride", "ride_cuffed":
			# sentado num carro, encostado no banco: o ponto do banco é a origem do boneco; mãos e pés são do LimbReach
			var out := {
				-1: Vector3(0, -0.045 * slouch, 0.02 - 0.05 * slouch),
				HumanoidMesh.HIPS: _q(0.16 + 0.17 * slouch),
				HumanoidMesh.ULEG_L: _q(1.62, 0, 0.1), HumanoidMesh.LLEG_L: _q(-1.2), HumanoidMesh.FOOT_L: _q(0.1),
				HumanoidMesh.ULEG_R: _q(1.62, 0, -0.1), HumanoidMesh.LLEG_R: _q(-1.2), HumanoidMesh.FOOT_R: _q(0.1),
				HumanoidMesh.UARM_L: _q(0.55, 0.0, 0.0), HumanoidMesh.LARM_L: _q(0.95, 0.0, 0.25),
				HumanoidMesh.UARM_R: _q(0.55, 0.0, 0.0), HumanoidMesh.LARM_R: _q(0.95, 0.0, -0.25),
				HumanoidMesh.SPINE: _q(0.05 + breathe), HumanoidMesh.CHEST: _q(-0.01),
				HumanoidMesh.NECK: _q(-0.1 - 0.1 * slouch), HumanoidMesh.HEAD: _q(-0.07 - 0.07 * slouch),
			}
			if p == "ride_cuffed":
				out[HumanoidMesh.UARM_L] = _q(-0.5, 0.0, -0.1)
				out[HumanoidMesh.LARM_L] = _q(0.55, 0.0, 1.05)
				out[HumanoidMesh.UARM_R] = _q(-0.5, 0.0, 0.1)
				out[HumanoidMesh.LARM_R] = _q(0.55, 0.0, -1.05)
				out[HumanoidMesh.SPINE] = _q(-0.1 + breathe)
				out[HumanoidMesh.HEAD] = _q(-0.2)
			return out
		"pilot":
			# montado numa moto: mãos e pés são do LimbReach; o tronco se inclina sobre o tanque (`tuck`) e a cabeça fica de pé
			# quando a moto deita (`roll`), olhando para a saída da curva
			return {
				-1: Vector3(0, perch, 0),
				HumanoidMesh.HIPS: _q(-0.35 * tuck),
				HumanoidMesh.ULEG_L: _q(1.3, 0, -0.25), HumanoidMesh.LLEG_L: _q(-1.55), HumanoidMesh.FOOT_L: _q(0.25),
				HumanoidMesh.ULEG_R: _q(1.3, 0, 0.25), HumanoidMesh.LLEG_R: _q(-1.55), HumanoidMesh.FOOT_R: _q(0.25),
				HumanoidMesh.UARM_L: _q(0.85, 0.0, -0.2), HumanoidMesh.LARM_L: _q(0.45, 0.0, 0.15),
				HumanoidMesh.UARM_R: _q(0.85, 0.0, 0.2), HumanoidMesh.LARM_R: _q(0.45, 0.0, -0.15),
				HumanoidMesh.SPINE: _q(-0.4 * tuck + breathe * 0.5, roll * 0.08, -roll * 0.1), HumanoidMesh.CHEST: _q(-0.25 * tuck, roll * 0.1, -roll * 0.1),
				HumanoidMesh.NECK: _q(0.4 * tuck, roll * 0.2, -roll * 0.2), HumanoidMesh.HEAD: _q(0.45 * tuck, roll * 0.25, -roll * 0.25),
			}
		"heave":
			# erguendo um peso do chão com as pernas: agacha, pega (`reach`) e vem subindo
			var low := 1.0 - effort
			return {
				-1: Vector3(0, HIP - 0.42 * low, 0.14 * low),
				HumanoidMesh.HIPS: _q(-0.2 * low),
				HumanoidMesh.ULEG_L: _q(1.5 * low + 0.12, 0.16 * low), HumanoidMesh.LLEG_L: _q(-1.88 * low - 0.1), HumanoidMesh.FOOT_L: _q(0.56 * low),
				HumanoidMesh.ULEG_R: _q(1.31 * low - 0.1, 0.11 * low, 0.3 * low), HumanoidMesh.LLEG_R: _q(-2.1 * low - 0.05), HumanoidMesh.FOOT_R: _q(0.73 * low + 0.15, 0.13 * low),
				HumanoidMesh.SPINE: _q(-0.55 * low - 0.1), HumanoidMesh.CHEST: _q(-0.2 * low), HumanoidMesh.HEAD: _q(0.3 * low - 0.1),
				HumanoidMesh.UARM_L: _q(0.9, 0.0, -0.1), HumanoidMesh.LARM_L: _q(0.3),
				HumanoidMesh.UARM_R: _q(0.9, 0.0, 0.1), HumanoidMesh.LARM_R: _q(0.3),
			}
		"tumble":
			# no chão, de lado, encolhido, os braços na frente do rosto: quem acabou de cair e ainda escorrega
			return {
				-1: Vector3(0, 0.17, 0.0),
				HumanoidMesh.HIPS: _q(0.0, 0.0, 1.5),
				HumanoidMesh.ULEG_L: _q(0.75, 0, 0.08), HumanoidMesh.LLEG_L: _q(-1.1), HumanoidMesh.FOOT_L: _q(-0.2),
				HumanoidMesh.ULEG_R: _q(0.35, 0, 0.02), HumanoidMesh.LLEG_R: _q(-0.75), HumanoidMesh.FOOT_R: _q(-0.2),
				HumanoidMesh.SPINE: _q(-0.28, 0.0, -0.18), HumanoidMesh.CHEST: _q(-0.18, 0.0, -0.17), HumanoidMesh.HEAD: _q(-0.1, 0.0, -0.15),
				HumanoidMesh.UARM_L: _q(1.35, 0.0, 0.1), HumanoidMesh.LARM_L: _q(1.2, 0.0, 0.3),
				HumanoidMesh.UARM_R: _q(1.05, 0.0, 0.2), HumanoidMesh.LARM_R: _q(1.3, 0.0, -0.2),
			}
		"sit_floor":
			return {
				# joelhos para cima, pés no chão, os braços apoiados nos joelhos
				-1: Vector3(0, 0.16, 0.05),
				HumanoidMesh.ULEG_L: _q(2.43, 0, -0.16), HumanoidMesh.LLEG_L: _q(-1.85), HumanoidMesh.FOOT_L: _q(-0.56, 0.05, -0.15),
				HumanoidMesh.ULEG_R: _q(2.43, 0, 0.16), HumanoidMesh.LLEG_R: _q(-1.85), HumanoidMesh.FOOT_R: _q(-0.56, -0.05, 0.15),
				HumanoidMesh.UARM_L: _q(-0.23, -1.32, -1.54), HumanoidMesh.LARM_L: _q(1.25),
				HumanoidMesh.UARM_R: _q(-0.23, 1.32, 1.54), HumanoidMesh.LARM_R: _q(1.25),
				HumanoidMesh.SPINE: _q(-0.3 + breathe), HumanoidMesh.CHEST: _q(-0.1), HumanoidMesh.HEAD: _q(0.05),
			}
		"tend":
			# um joelho no chão, junto de alguém caído: uma mão no ombro, a outra segurando a mão
			return {
				-1: Vector3(0, 0.52, 0.1),
				HumanoidMesh.HIPS: _q(-0.08),
				HumanoidMesh.ULEG_L: _q(1.74, 0.2, 0), HumanoidMesh.LLEG_L: _q(-1.77), HumanoidMesh.FOOT_L: _q(0.12, 0, 0.07),
				HumanoidMesh.ULEG_R: _q(-0.03, 0, 0.07), HumanoidMesh.LLEG_R: _q(-1.59), HumanoidMesh.FOOT_R: _q(-0.95),
				HumanoidMesh.SPINE: _q(-0.24 + breathe), HumanoidMesh.CHEST: _q(-0.08), HumanoidMesh.HEAD: _q(-0.12),
				HumanoidMesh.UARM_R: _q(1.05, 0.0, 0.05), HumanoidMesh.LARM_R: _q(0.32),
				HumanoidMesh.UARM_L: _q(0.62, 0.0, 0.05), HumanoidMesh.LARM_L: _q(0.85, 0.0, 0.2),
			}
		"dance":
			return _dance()
		"tired":
			# sem fôlego: curvado, mãos nos joelhos, o tronco subindo e descendo com a respiração
			var gasp := sin(_time * 5.2) * 0.07
			return {
				-1: Vector3(0, 0.96, 0.12),
				HumanoidMesh.HIPS: _q(-0.3),
				HumanoidMesh.ULEG_L: _q(0.62, 0, -0.1), HumanoidMesh.LLEG_L: _q(-0.5), HumanoidMesh.FOOT_L: _q(0.18),
				HumanoidMesh.ULEG_R: _q(0.62, 0, 0.1), HumanoidMesh.LLEG_R: _q(-0.5), HumanoidMesh.FOOT_R: _q(0.18),
				HumanoidMesh.SPINE: _q(-0.5 + gasp), HumanoidMesh.CHEST: _q(-0.18 + gasp * 0.5),
				HumanoidMesh.NECK: _q(0.2), HumanoidMesh.HEAD: _q(0.35 - gasp),
				HumanoidMesh.UARM_L: _q(1.12 - gasp, 0.0, -0.12), HumanoidMesh.LARM_L: _q(0.12),
				HumanoidMesh.UARM_R: _q(1.12 - gasp, 0.0, 0.12), HumanoidMesh.LARM_R: _q(0.12),
			}
		"cower":
			# encolhido, protegendo a cabeça
			var shake := sin(_time * 17.0) * 0.012
			return {
				-1: Vector3(0, 0.5, 0.06),
				HumanoidMesh.HIPS: _q(-0.2),
				HumanoidMesh.ULEG_L: _q(1.66, 0.1, 0), HumanoidMesh.LLEG_L: _q(-2.18), HumanoidMesh.FOOT_L: _q(0.73),
				HumanoidMesh.ULEG_R: _q(1.15, -0.06, 0.05), HumanoidMesh.LLEG_R: _q(-2.42), HumanoidMesh.FOOT_R: _q(0.71, 0.08, 0.06),
				HumanoidMesh.SPINE: _q(-0.5 + shake), HumanoidMesh.CHEST: _q(-0.25), HumanoidMesh.HEAD: _q(-0.4),
				HumanoidMesh.UARM_L: _q(1.9, 0.0, 0.12), HumanoidMesh.LARM_L: _q(2.0, 0.0, 0.5),
				HumanoidMesh.UARM_R: _q(1.9, 0.0, -0.12), HumanoidMesh.LARM_R: _q(2.0, 0.0, -0.5),
			}
		"wounded":
			# sentado no chão, encolhido sobre um lado, uma perna esticada, a mão apertando o braço
			var ache := sin(_time * 2.6) * 0.035
			return {
				-1: Vector3(0, 0.15, 0.1),
				HumanoidMesh.HIPS: _q(0.16, 0.0, 0.07),
				HumanoidMesh.ULEG_L: _q(1.66, 0.1, 0), HumanoidMesh.LLEG_L: _q(-0.5), HumanoidMesh.FOOT_L: _q(-0.29, -0.06, -0.17),
				HumanoidMesh.ULEG_R: _q(2.32, 0.12, 0.36), HumanoidMesh.LLEG_R: _q(-1.93), HumanoidMesh.FOOT_R: _q(-0.53, -0.04, 0.22),
				HumanoidMesh.SPINE: _q(0.0 + ache, 0.0, 0.1), HumanoidMesh.CHEST: _q(-0.16 + ache), HumanoidMesh.HEAD: _q(-0.34 - ache, 0.12),
				HumanoidMesh.UARM_R: _q(0.62, 0.0, -0.42), HumanoidMesh.LARM_R: _q(1.5, 0.0, -0.75),
				HumanoidMesh.UARM_L: _q(0.12, 0.0, -0.1), HumanoidMesh.LARM_L: _q(0.42),
			}
		"sit_cuffed":
			return {
				-1: Vector3(0, 0.16, 0.05),
				HumanoidMesh.ULEG_L: _q(2.32, -0.06, -0.15), HumanoidMesh.LLEG_L: _q(-1.62), HumanoidMesh.FOOT_L: _q(-0.69, 0.09, -0.16),
				HumanoidMesh.ULEG_R: _q(2.32, 0.06, 0.15), HumanoidMesh.LLEG_R: _q(-1.62), HumanoidMesh.FOOT_R: _q(-0.69, -0.09, 0.16),
				HumanoidMesh.UARM_L: _q(-0.5, 0.0, -0.1), HumanoidMesh.LARM_L: _q(0.55, 0.0, 1.05),
				HumanoidMesh.UARM_R: _q(-0.5, 0.0, 0.1), HumanoidMesh.LARM_R: _q(0.55, 0.0, -1.05),
				HumanoidMesh.SPINE: _q(-0.2 + breathe), HumanoidMesh.CHEST: _q(-0.08), HumanoidMesh.HEAD: _q(-0.22),
			}
		"stunned":
			# joelhos no chão, o corpo travado aos trancos
			var jolt := sin(_time * 41.0) * 0.05
			return {
				-1: Vector3(0, 0.55, 0.12),
				HumanoidMesh.ULEG_L: _q(0.04, 0, 0.01), HumanoidMesh.LLEG_L: _q(-1.67), HumanoidMesh.FOOT_L: _q(-1.02),
				HumanoidMesh.ULEG_R: _q(0.04, 0, -0.01), HumanoidMesh.LLEG_R: _q(-1.67), HumanoidMesh.FOOT_R: _q(-1.02),
				HumanoidMesh.SPINE: _q(-0.32 + jolt), HumanoidMesh.CHEST: _q(-0.12, jolt), HumanoidMesh.HEAD: _q(-0.2 - jolt),
				HumanoidMesh.UARM_L: _q(0.55 + jolt, 0.0, 0.08), HumanoidMesh.LARM_L: _q(1.7, 0.0, 0.4),
				HumanoidMesh.UARM_R: _q(0.55 - jolt, 0.0, -0.08), HumanoidMesh.LARM_R: _q(1.7, 0.0, -0.4),
			}
		"hug":
			# abraçado a quem está à frente (a 0,31 m): um braço por cima do ombro, o outro nas costas; os dois se inclinam
			# para a própria esquerda, e as cabeças ficam lado a lado
			return {
				HumanoidMesh.UARM_L: _q(1.35, 0.0, -0.42), HumanoidMesh.LARM_L: _q(0.0, 0.0, 1.6),
				HumanoidMesh.UARM_R: _q(0.75, 0.0, 0.45), HumanoidMesh.LARM_R: _q(0.2, 0.0, -1.6),
				HumanoidMesh.SPINE: _q(-0.05 + breathe, 0.0, 0.09), HumanoidMesh.CHEST: _q(-0.05, 0.0, 0.1), HumanoidMesh.HEAD: _q(-0.15, -0.15, 0.1),
			}
		"grab":
			# segura pelo ombro: um braço esticado, o outro meio dobrado
			return {
				HumanoidMesh.UARM_R: _q(1.3, 0.0, 0.08), HumanoidMesh.LARM_R: _q(0.3), HumanoidMesh.HAND_R: _q(-0.35),
				HumanoidMesh.UARM_L: _q(0.85, 0.0, 0.05), HumanoidMesh.LARM_L: _q(0.8, 0.0, 0.2),
				HumanoidMesh.SPINE: _q(-0.18), HumanoidMesh.CHEST: _q(0.0, 0.22),
			}
		"kneel":
			return {
				-1: Vector3(0, 0.55, 0.15),
				HumanoidMesh.ULEG_L: _q(0.04, 0, 0.01), HumanoidMesh.LLEG_L: _q(-1.67), HumanoidMesh.FOOT_L: _q(-1.02),
				HumanoidMesh.ULEG_R: _q(0.04, 0, -0.01), HumanoidMesh.LLEG_R: _q(-1.67), HumanoidMesh.FOOT_R: _q(-1.02),
				HumanoidMesh.UARM_L: _q(0.15, 0.0, -2.45), HumanoidMesh.LARM_L: _q(0.0, 0.0, -0.75),
				HumanoidMesh.UARM_R: _q(0.15, 0.0, 2.45), HumanoidMesh.LARM_R: _q(0.0, 0.0, 0.75),
			}
	return {}


## Braços de quem está armado: por cima da pose, com a mira acompanhando a câmera ou o alvo.
func _apply_arms(t: Array[Quaternion], dt: float) -> void:
	var any := false
	for k: String in ARM_LAYERS:
		var w := move_toward(float(_arm_blend.get(k, 0.0)), 1.0 if arms == k else 0.0, dt * 6.5)
		_arm_blend[k] = w
		any = any or w > 0.001
	_lean = move_toward(_lean, lean, dt * 4.5)
	_flinch = _flinch.lerp(Vector2.ZERO, 1.0 - exp(-7.0 * dt))
	if any:
		# mistura em ordem fixa: a soma dos pesos não precisa dar 1, a camada nova sempre termina por cima
		for k: String in ARM_LAYERS:
			var w := float(_arm_blend[k])
			if w <= 0.001:
				continue
			var target := _arms_target(k)
			for bone: int in target:
				t[bone] = t[bone].slerp(target[bone], w)
		var up := aim_pitch * (float(_arm_blend.aim) + float(_arm_blend.aim_one) + 0.4 * float(_arm_blend.armed))
		t[HumanoidMesh.CHEST] = t[HumanoidMesh.CHEST] * _q(up * 0.4)
		t[HumanoidMesh.HEAD] = t[HumanoidMesh.HEAD] * _q(up * 0.35)
	if absf(_lean) > 0.001:
		t[HumanoidMesh.SPINE] = t[HumanoidMesh.SPINE] * _q(0.0, 0.0, -0.3 * _lean)
		t[HumanoidMesh.CHEST] = t[HumanoidMesh.CHEST] * _q(0.0, 0.0, -0.14 * _lean)
		t[HumanoidMesh.HEAD] = t[HumanoidMesh.HEAD] * _q(0.0, 0.0, 0.2 * _lean)
	if _flinch.length() > 0.01:
		t[HumanoidMesh.SPINE] = t[HumanoidMesh.SPINE] * _q(-0.5 * _flinch.y, 0.0, -0.4 * _flinch.x)
		t[HumanoidMesh.HEAD] = t[HumanoidMesh.HEAD] * _q(0.35 * _flinch.y, 0.0, 0.3 * _flinch.x)


func _arms_target(k: String) -> Dictionary:
	var up := aim_pitch * 0.6
	match k:
		"armed":
			# arma baixa, nas duas mãos
			return {
				HumanoidMesh.UARM_R: _q(0.5, 0.0, -0.22), HumanoidMesh.LARM_R: _q(0.5, 0.0, -0.12),
				HumanoidMesh.UARM_L: _q(0.62, 0.0, 0.3), HumanoidMesh.LARM_L: _q(0.62, 0.0, 0.34),
			}
		"aim":
			return {
				HumanoidMesh.UARM_R: _q(1.52 + up, 0.0, -0.2), HumanoidMesh.LARM_R: _q(0.2, 0.0, -0.04), HumanoidMesh.HAND_R: _q(-0.17),
				HumanoidMesh.UARM_L: _q(1.38 + up, 0.0, 0.49), HumanoidMesh.LARM_L: _q(0.34, 0.0, 0.18), HumanoidMesh.HAND_L: _q(-0.08, 0.0, 0.1),
				HumanoidMesh.SPINE: _q(-0.06), HumanoidMesh.NECK: _q(-0.04),
			}
		"aim_one":
			# um braço só, de quem nunca aprendeu
			return {
				HumanoidMesh.UARM_R: _q(1.5 + up, 0.0, -0.04), HumanoidMesh.LARM_R: _q(0.12, 0.0, 0.0),
				HumanoidMesh.UARM_L: _q(0.18, 0.0, -0.28), HumanoidMesh.LARM_L: _q(0.5),
				HumanoidMesh.CHEST: _q(0.0, 0.3),
			}
		"ready_high":
			# encostado, arma junto ao peito
			return {
				HumanoidMesh.UARM_R: _q(0.42, 0.0, 0.02), HumanoidMesh.LARM_R: _q(2.05, 0.0, -0.3),
				HumanoidMesh.UARM_L: _q(0.5, 0.0, 0.12), HumanoidMesh.LARM_L: _q(1.85, 0.0, 0.5),
			}
		"reload":
			# a mão esquerda vai ao cinto e volta; no fim, puxa o ferrolho
			var to_belt := smoothstep(0.0, 0.28, reload_t) - smoothstep(0.38, 0.62, reload_t)
			var rack := sin(clampf(inverse_lerp(0.74, 0.96, reload_t), 0.0, 1.0) * PI)
			var ul := _q(0.72, 0.0, 0.26).slerp(_q(-0.12, 0.0, -0.12), to_belt)
			var ll := _q(1.12 + 0.16 * rack, 0.0, 0.5).slerp(_q(0.7, 0.0, 0.25), to_belt)
			return {
				HumanoidMesh.UARM_R: _q(0.7 + 0.08 * rack, 0.0, -0.12), HumanoidMesh.LARM_R: _q(1.1, 0.0, -0.32),
				HumanoidMesh.HAND_R: _q(0.0, 0.0, -0.35 * (1.0 - rack)),
				HumanoidMesh.UARM_L: ul, HumanoidMesh.LARM_L: ll,
				HumanoidMesh.HEAD: _q(-0.28 * (1.0 - smoothstep(0.7, 1.0, reload_t))),
			}
	return {}


## Dança de rua, no tempo da música: o peso troca de perna, os joelhos amortecem a batida e os
## braços acompanham. `_time` faz o papel do relógio da música.
func _dance() -> Dictionary:
	var beat := _time * DANCE_TEMPO
	var sway := sin(beat * PI)                         # um lado por batida
	var dip := 0.5 - 0.5 * cos(beat * TAU)             # afunda e volta em cada batida
	var lift := maxf(0.0, sin(beat * PI * 0.5))        # de quando em quando, os braços sobem
	var kl := 0.22 + 0.24 * dip * (0.5 + 0.5 * sway)
	var kr := 0.22 + 0.24 * dip * (0.5 - 0.5 * sway)
	return {
		-1: Vector3(0.055 * sway, 0.955 - 0.045 * dip, 0.0),
		HumanoidMesh.HIPS: _q(0.0, 0.2 * sway, 0.09 * sway),
		HumanoidMesh.ULEG_L: _q(kl, 0, 0.07 - 0.05 * sway), HumanoidMesh.LLEG_L: _q(-kl * 2.0), HumanoidMesh.FOOT_L: _q(kl),
		HumanoidMesh.ULEG_R: _q(kr, 0, -0.07 - 0.05 * sway), HumanoidMesh.LLEG_R: _q(-kr * 2.0), HumanoidMesh.FOOT_R: _q(kr),
		HumanoidMesh.SPINE: _q(-0.07, -0.16 * sway, -0.07 * sway), HumanoidMesh.CHEST: _q(0.0, -0.14 * sway),
		HumanoidMesh.UARM_L: _q(0.45 + 0.35 * sway, 0.0, -0.3 - 0.5 * lift), HumanoidMesh.LARM_L: _q(1.35 + 0.3 * lift),
		HumanoidMesh.UARM_R: _q(0.45 - 0.35 * sway, 0.0, 0.3 + 0.5 * lift), HumanoidMesh.LARM_R: _q(1.35 + 0.3 * lift),
		HumanoidMesh.HEAD: _q(-0.05 * dip, 0.0, 0.06 * sway),
	}


func _apply_look(t: Array[Quaternion], dt: float) -> void:
	var want_yaw := 0.0
	var want_pitch := 0.0
	if look_target != null and is_inside_tree():
		var head_pos := global_position + Vector3(0, 1.65 * scale.y, 0)
		var to: Vector3 = (look_target as Vector3) - head_pos
		var local := global_transform.basis.inverse() * to
		if local.length() > 0.2:
			want_yaw = clampf(atan2(-local.x, -local.z), -1.15, 1.15)
			want_pitch = clampf(atan2(local.y, Vector2(local.x, local.z).length()), -0.5, 0.45)
			if absf(atan2(-local.x, -local.z)) > 1.9:
				want_yaw = 0.0
			# os olhos chegam primeiro e resolvem o que falta: a cabeça não precisa ir até o fim
			want_yaw = signf(want_yaw) * maxf(absf(want_yaw) - EYES_ONLY.x, 0.0)
			want_pitch = signf(want_pitch) * maxf(absf(want_pitch) - EYES_ONLY.y, 0.0)
	var k := 1.0 - exp(-5.0 * dt)
	_look_yaw = lerpf(_look_yaw, want_yaw, k)
	_look_pitch = lerpf(_look_pitch, want_pitch, k)
	if absf(_look_yaw) > 0.001 or absf(_look_pitch) > 0.001:
		t[HumanoidMesh.NECK] = t[HumanoidMesh.NECK] * _q(_look_pitch * 0.4, _look_yaw * 0.4)
		t[HumanoidMesh.HEAD] = t[HumanoidMesh.HEAD] * _q(_look_pitch * 0.6, _look_yaw * 0.6)
	if face.head_sway != Vector3.ZERO:
		t[HumanoidMesh.HEAD] = t[HumanoidMesh.HEAD] * Quaternion.from_euler(face.head_sway)


## O boneco de quem está em cena (NPC ou jogador); null se não tiver um.
static func of(body: Node3D) -> HumanoidRig:
	return body.get("rig") as HumanoidRig if is_instance_valid(body) else null


## Posição global aproximada da cabeça (câmeras de diálogo, balões de fala).
func head_position() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(HumanoidMesh.HEAD).origin + Vector3(0, 0.1 * scale.y, 0)
