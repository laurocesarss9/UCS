class_name FaceRig
extends RefCounted
## Rosto vivo: anima os ossos do rosto por cima da animação do corpo.
##   * boca acompanhando a fala (LipSync), com aceno de cabeça nas sílabas fortes;
##   * piscar em ritmo irregular, piscada dupla, piscar quando o olhar salta;
##   * olhos que procuram o alvo antes da cabeça, com pequenos saltos e desvios de olhar;
##   * expressão (data/narrative/expressoes.json) e a expressão da pose quando ninguém pede outra.
## Só se mexe em quem está perto da câmera (HumanoidRig decide). De longe, `skip` deixa o rosto em
## repouso, e a fala segue contando o tempo dela.

const DATA := "res://data/narrative/expressoes.json"
const CONTROLS := ["sobrancelha", "testa", "olhos", "palpebra", "canto", "largura", "dentes", "aberta", "aperta", "assimetria"]
const JAW_MAX := 0.165                # radianos com a boca toda aberta
const LID_CLOSE := 0.76               # radianos da pálpebra aberta até a de baixo
const TALK_OPEN := 0.80               # quanto as formas da fala usam da boca inteira
const TALK_WIDE := 0.85
const EYE_YAW := 0.55
const EYE_UP := 0.32
const EYE_DOWN := 0.42

static var _data: Dictionary = {}

var skeleton: Skeleton3D
## Expressão pedida ("" = a que a pose sugere). Ver expressoes.json.
var mood := ""
var pose_mood := ""
var listening := false                # ouvindo alguém: acena de vez em quando
var calm := false                     # sem piscar nem desviar o olhar (fotos e testes)
var head_sway := Vector3.ZERO         # o que a fala acrescenta à cabeça (radianos: x, y, z)

var _speech: LipSync
var _speech_t := 0.0
var _face := {}                       # controles suavizados
var _open := 0.0
var _wide := 0.0
var _press := 0.0
var _bite := 0.0
var _eye := Vector2.ZERO              # x = para a esquerda (+), y = para cima (+)
var _drift := Vector2.ZERO
var _drift_timer := 0.0
var _blink := -1.0                    # segundos desde o começo da piscada (−1 = não está piscando)
var _blink_timer := 1.0
var _nod := 0.0
var _nod_timer := 2.0
var _time := 0.0
var _side := 1.0                      # lado mais forte nas expressões tortas
var _rng := RandomNumberGenerator.new()
var _settled := false


func _init(sk: Skeleton3D, person_seed: int) -> void:
	skeleton = sk
	_rng.seed = person_seed
	_side = 1.0 if _rng.randf() < 0.5 else -1.0
	_blink_timer = _rng.randf_range(0.4, 4.0)
	_time = _rng.randf() * 20.0
	for k: String in CONTROLS:
		_face[k] = 0.0


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = Util.load_json(DATA)
		_data = d if d is Dictionary else {"humores": {}, "poses": {}}
	return _data


static func has_mood(id: String) -> bool:
	return (data().humores as Dictionary).has(id)


static func mood_of_pose(pose: String) -> String:
	return String((data().poses as Dictionary).get(pose, "neutro"))


# ------------------------------------------------------------------ fala

## Começa a dizer uma fala, no ritmo natural dela; `seconds` > 0 é o tempo que há, e com `exact` a
## fala ocupa esse tempo todo.
func say(text: String, seconds: float = 0.0, exact: bool = false) -> void:
	_speech = LipSync.from_text(text)
	if seconds > 0.0 and (exact or _speech.length > seconds):
		_speech.fit(seconds)
	_speech_t = 0.0


## Conversa sem texto conhecido.
func babble(seconds: float) -> void:
	_speech = LipSync.babble(seconds, _rng.randi())
	_speech_t = 0.0


func hush() -> void:
	_speech = null


func is_speaking() -> bool:
	return _speech != null and _speech_t < _speech.length


## Duração da fala em andamento, em segundos.
func speech_length() -> float:
	return _speech.length if _speech != null else 0.0


# ------------------------------------------------------------------ quadro

## `aim`: ponto que a pessoa olha, no espaço da cabeça (null = olhar solto).
func update(dt: float, aim: Variant) -> void:
	_settled = false
	_time += dt
	var want := _expression()
	var k := 1.0 - exp(-7.0 * dt)
	for c: String in CONTROLS:
		_face[c] = lerpf(float(_face[c]), float(want.get(c, 0.0)), k)
	var restless := float(want.get("inquieto", 1.0))
	var ask := 0.0
	var beat := 0.0
	var energy := 1.0
	var shape := Vector4.ZERO
	var speaking := false
	if _speech != null:
		_speech_t += dt
		speaking = _speech_t < _speech.length
		if speaking:
			# a boca se prepara um pouco antes do som
			shape = _speech.at(_speech_t + 0.03)
			beat = _speech.beat(_speech_t)
			ask = _speech.ask(_speech_t)
			energy = _speech.energy
		else:
			_speech = null
	_gaze(dt, aim, restless, speaking)
	_step_blink(dt, float(want.get("pisca", 1.0)))
	_mouth(dt, shape, speaking, energy)
	_brows(ask, beat * energy)
	close_eyes(blink_amount())
	_head(dt, beat * energy, speaking)


## Um passo de tempo longe da câmera: olhos abertos, boca fechada, sem mexer em osso nenhum.
func skip(dt: float) -> void:
	if _speech != null:
		_speech_t += dt
		if _speech_t >= _speech.length:
			_speech = null
	if _settled:
		return
	_settled = true
	for b in range(HumanoidMesh.BODY_BONES, HumanoidMesh.BONES.size()):
		skeleton.reset_bone_pose(b)
	_open = 0.0
	_wide = 0.0
	_press = 0.0
	_bite = 0.0
	_blink = -1.0
	head_sway = Vector3.ZERO


func _expression() -> Dictionary:
	var id := mood if mood != "" else pose_mood
	return (data().humores as Dictionary).get(id, {})


# ------------------------------------------------------------------ olhar e piscada

func _gaze(dt: float, aim: Variant, restless: float, speaking: bool) -> void:
	_drift_timer -= dt
	if calm:
		_drift = Vector2.ZERO
	elif _drift_timer <= 0.0:
		# salto pequeno, sem sair do alvo; quem fala desvia o olhar de vez em quando para pensar
		var away := _rng.randf() < (0.20 if speaking else 0.07) * restless
		_drift_timer = _rng.randf_range(0.5, 1.1) if away else _rng.randf_range(0.5, 2.4) / maxf(restless, 0.3)
		var reach := 0.24 if away else (0.022 if aim != null else 0.11) * maxf(restless, 0.4)
		_drift = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.55, 0.4)) * reach
	var target := _drift
	if aim != null:
		var p: Vector3 = aim
		target += Vector2(atan2(-p.x, -p.z), atan2(p.y, Vector2(p.x, p.z).length()))
	target = Vector2(clampf(target.x, -EYE_YAW, EYE_YAW), clampf(target.y, -EYE_DOWN, EYE_UP))
	if _eye.distance_to(target) > 0.34 and _blink < 0.0 and _rng.randf() < 0.5:
		_blink = 0.0              # o olho pisca no meio de um salto grande
	_eye = _eye.lerp(target, 1.0 - exp(-26.0 * dt))
	var turn := Quaternion(Vector3.UP, _eye.x) * Quaternion(Vector3.RIGHT, _eye.y)
	# perto do alvo os olhos convergem de leve
	var cross := 0.0
	if aim != null:
		cross = clampf(FaceSculpt.EYE.x / maxf((aim as Vector3).length(), 0.35), 0.0, 0.08)
	skeleton.set_bone_pose_rotation(HumanoidMesh.EYE_L, Quaternion(Vector3.UP, -cross) * turn)
	skeleton.set_bone_pose_rotation(HumanoidMesh.EYE_R, Quaternion(Vector3.UP, cross) * turn)


func _step_blink(dt: float, rate: float) -> void:
	if _blink >= 0.0:
		_blink += dt
		if _blink > 0.24:
			_blink = -1.0
		return
	_blink_timer -= dt * rate
	if _blink_timer <= 0.0 and not calm:
		_blink = 0.0
		_blink_timer = 0.32 if _rng.randf() < 0.14 else _rng.randf_range(2.0, 6.0)


## Quanto a pálpebra está fechada pela piscada: fecha rápido, abre mais devagar.
func blink_amount() -> float:
	if _blink < 0.0:
		return 0.0
	return smoothstep(0.0, 0.075, _blink) * (1.0 - smoothstep(0.10, 0.24, _blink))


## Pálpebras na posição dada pela expressão e pelo olhar, fechadas por `shut` (0..1).
func close_eyes(shut: float) -> void:
	var wide := float(_face.olhos)
	var low := float(_face.palpebra)
	var skew := float(_face.assimetria) * _side * 0.35
	# a pálpebra acompanha o olho para baixo e para cima
	var follow := _eye.y * (0.85 if _eye.y < 0.0 else 0.65)
	for i in 2:
		var w := wide - skew * (1.0 if i == 0 else -1.0)
		var open := (0.17 * w if w > 0.0 else 0.50 * w) + follow
		var up := lerpf(maxf(open, -LID_CLOSE), -LID_CLOSE, shut)
		var down := 0.17 * maxf(low, 0.0) + 0.05 * shut + minf(_eye.y, 0.0) * 0.45
		skeleton.set_bone_pose_rotation(HumanoidMesh.LID_L + i, Quaternion(Vector3.RIGHT, up))
		skeleton.set_bone_pose_rotation(HumanoidMesh.LOWLID_L + i, Quaternion(Vector3.RIGHT, minf(down, up + LID_CLOSE + 0.05)))


func _brows(ask: float, beat: float) -> void:
	var lift := float(_face.sobrancelha) + 0.42 * ask + 0.14 * beat
	var knit := float(_face.testa)
	var skew := float(_face.assimetria) * _side
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var l := lift + 0.45 * skew * s
		var rest := HumanoidMesh.BONES[HumanoidMesh.BROW_L + i][2] as Vector3
		var up := l * (0.0062 if l > 0.0 else 0.0054)
		# franzir junta as duas pontas de dentro; aflição ergue essas pontas
		var squeeze := 0.0030 * maxf(-knit, 0.0) + 0.0010 * maxf(knit, 0.0)
		skeleton.set_bone_pose_position(HumanoidMesh.BROW_L + i, rest + Vector3(-s * squeeze, up, -0.0004 * absf(l) - 0.0018 * maxf(-knit, 0.0)))
		skeleton.set_bone_pose_rotation(HumanoidMesh.BROW_L + i, Quaternion(Vector3.BACK, -0.36 * knit * s))


# ------------------------------------------------------------------ boca

func _mouth(dt: float, shape: Vector4, speaking: bool, energy: float) -> void:
	var talk := 1.0 if speaking else 0.0
	var k := 1.0 - exp(-(24.0 if speaking else 10.0) * dt)
	_open = lerpf(_open, maxf(shape.x * TALK_OPEN * energy, float(_face.aberta) * (1.0 - 0.6 * talk)), k)
	_wide = lerpf(_wide, clampf(shape.y * TALK_WIDE + float(_face.largura) * (1.0 - 0.45 * talk), -1.0, 1.0), k)
	_press = lerpf(_press, maxf(shape.z, float(_face.aperta) * (1.0 - talk)), k)
	_bite = lerpf(_bite, shape.w, k)
	pose_mouth(_open, _wide, _press, _bite)


## Põe a boca numa forma: abre (0..1), estica (+) ou arredonda (−), lábios apertados, lábio nos dentes.
func pose_mouth(open: float, wide: float, press: float, bite: float) -> void:
	var smile := float(_face.canto)
	var teeth := float(_face.dentes)
	var skew := float(_face.assimetria) * _side
	var sk := skeleton
	open = maxf(open - 0.10 * press, 0.0)
	var jaw := JAW_MAX * open
	sk.set_bone_pose_rotation(HumanoidMesh.JAW, Quaternion(Vector3.RIGHT, -jaw))
	sk.set_bone_pose_position(HumanoidMesh.JAW, _rest(HumanoidMesh.JAW) + Vector3(0.0, 0.0, -0.045 * jaw))
	var drop := 0.106 * sin(jaw)              # quanto a mandíbula desceu na altura dos lábios
	var pull := maxf(wide, 0.0)
	var purse := maxf(-wide, 0.0)
	var up := Vector3(0.0, 0.0030 * teeth + 0.0016 * open + 0.0008 * pull - 0.0008 * press + 0.0010 * bite, -0.0040 * purse + 0.0012 * press)
	sk.set_bone_pose_position(HumanoidMesh.LIP_UP, _rest(HumanoidMesh.LIP_UP) + up)
	var low := Vector3(0.0, -0.0016 * teeth - 0.0012 * open + 0.0010 * press + 0.0034 * bite, -0.0036 * purse + 0.0012 * press + 0.0026 * bite)
	sk.set_bone_pose_position(HumanoidMesh.LIP_LOW, _rest(HumanoidMesh.LIP_LOW) + low)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var tilt := smile * (1.0 + 0.9 * skew * s) if smile > 0.0 else smile * (1.0 + 0.4 * skew * s)
		var side := 0.0040 * pull - 0.0068 * purse + 0.0034 * maxf(tilt, 0.0) - 0.0010 * press
		sk.set_bone_pose_position(HumanoidMesh.MOUTH_L + i, _rest(HumanoidMesh.MOUTH_L + i)
			+ Vector3(s * side, 0.0080 * tilt - 0.44 * drop, 0.0024 * pull - 0.0030 * purse + 0.0016 * maxf(tilt, 0.0)))


static func _rest(bone: int) -> Vector3:
	return HumanoidMesh.BONES[bone][2]


# ------------------------------------------------------------------ cabeça

## Falando, a cabeça marca as sílabas fortes e balança de leve; ouvindo, concorda de vez em quando.
func _head(dt: float, beat: float, speaking: bool) -> void:
	var sway := Vector3.ZERO
	if speaking:
		sway = Vector3(-0.045 * beat + 0.018 * sin(_time * 1.9), 0.040 * sin(_time * 0.83 + 1.0), 0.028 * sin(_time * 1.13))
	elif listening:
		_nod_timer -= dt
		if _nod_timer <= 0.0:
			_nod_timer = _rng.randf_range(2.4, 6.5)
			_nod = 0.0
		_nod += dt
		if _nod < 0.75:
			sway.x = -0.055 * sin(_nod / 0.75 * PI) * (1.0 if fmod(_nod, 0.75) < 0.75 else 0.0)
	head_sway = head_sway.lerp(sway, 1.0 - exp(-14.0 * dt))
