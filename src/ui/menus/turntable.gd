class_name Turntable
extends Control
## O prato das telas de escolher (ShowroomMenu): um veículo ou Ventura parado em cima dele, girando devagar. Arrastar
## (mouse ou dedo) ou o analógico direito vira para onde se quiser; largado, volta a girar sozinho.

const FOV := 26.0                        # graus, na vertical
const SPIN := 12.0                       # sozinho (graus/s)
const PATIENCE := 2.5                    # depois de virado à mão, o que espera para voltar a girar (s)
const STICK := 130.0                     # com o analógico no batente (graus/s)
const DRAG := 0.35                       # arrastando (graus por unidade da interface)
const VIEW := Vector2(-148.0, 11.0)      # como cada um aparece: três quartos de frente, visto um pouco de cima (graus)
const PITCH := Vector2(3.0, 40.0)        # do quanto ao quanto se olha de cima (graus)
const DISC := 0.6                        # raio do prato, em comprimentos do veículo
const RIM := 0.05                        # a borda amarela em volta dele (m)
const THICK := 0.1                       # a espessura do prato e a da borda (m)
const LIP := 0.03                        # a borda fica um degrau abaixo dele (m)
const MARGIN := 1.05                     # folga em volta do prato, dentro da imagem
const NEAREST := 5.2                     # a câmera não chega mais perto: a moto parece menor que um carro (m)
const SHADOW := 14.0                     # sombra do prato inteiro, da câmera até o fundo dele (m)
const PERSON := Vector3(0.7, 1.9, 1.0)   # alguém de pé: largura, altura até um pouco acima do cabelo e fundo (m)
const FRONT := -162.0                    # ele aparece quase de frente (graus)
const FACE := Vector2(1.6, 0.31)         # de perto: a altura do meio do rosto e quanto se vê para cima e para baixo dele (m)
const LEVEL := 4.0                       # de perto, a câmera quase não olha de cima (graus)

var yaw := VIEW.x
var pitch := VIEW.y

var _studio := ModelStudio.new(SHADOW)
var _model: Node3D
var _discs: Array[CylinderMesh] = []     # o prato e a borda dele
var _dims := Vector3(2, 1.6, 4.6)
var _person: HumanoidRig                 # quem está no prato, se é gente
var _next: Dictionary = {}               # a aparência que ele vai tomar quando a malha ficar pronta...
var _close := false                      # ... e se é para ver só a cabeça
var _hands_off := 0.0                    # há quanto tempo ninguém o vira (s)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_hands_off = PATIENCE


func _ready() -> void:
	add_child(_studio)
	_studio.image_in(self)
	_studio.camera.fov = FOV
	_studio.camera.near = 0.5
	_disc(0.0, Color(0.16, 0.175, 0.2))
	_disc(-LIP, UITheme.ACCENT)
	resized.connect(_fit)
	_fit()


## Uma rodela com a face de cima na altura `top`.
func _disc(top: float, col: Color) -> void:
	var mesh := CylinderMesh.new()
	_discs.append(mesh)
	mesh.height = THICK
	mesh.radial_segments = 96
	mesh.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.8
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = top - THICK * 0.5
	_studio.add_child(mi)


## Põe um veículo no prato, no lugar do que estava.
func show_model(kind: String, color: Color, plate: int) -> void:
	_put(VehicleCatalog.display(kind, color, plate), VehicleCatalog.dims(kind))


## Põe alguém com esta aparência no prato, inteiro ou só a cabeça, de perto (`close`). A malha é montada em segundo plano:
## até ela ficar pronta, continua quem estava, virado como estava.
func show_person(look: Dictionary, close: bool) -> void:
	_next = look
	_close = close
	HumanoidMesh.request(look)


func _change_person() -> void:
	if _person == null:
		_person = HumanoidRig.new()
		_person.setup(_next)
		_put(_person, PERSON)
		yaw = FRONT
		pitch = LEVEL if _close else pitch
	else:
		_person.set_appearance(_next)
	_next = {}


func _put(what: Node3D, dims: Vector3) -> void:
	if _model != null:
		_model.queue_free()
	_model = Node3D.new()
	_model.add_child(what)
	_studio.add_child(_model)
	_dims = dims
	for i in _discs.size():
		_discs[i].top_radius = _dims.z * DISC + RIM * i
		_discs[i].bottom_radius = _discs[i].top_radius
	yaw = VIEW.x
	pitch = VIEW.y
	_hands_off = PATIENCE


## Vira à mão (graus).
func turn_by(d: Vector2) -> void:
	yaw = wrapf(yaw + d.x, -180.0, 180.0)
	pitch = clampf(pitch + d.y, PITCH.x, PITCH.y)
	_hands_off = 0.0


func _fit() -> void:
	if size.x >= 8.0 and size.y >= 8.0:
		_studio.fit(self)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn_by((event as InputEventMouseMotion).relative * DRAG)
		accept_event()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_studio.rest()
		if _person != null:                  # ninguém fica respirando atrás de uma tela fechada
			_model.queue_free()
			_model = null
			_person = null
		return
	if not _next.is_empty() and HumanoidMesh.is_ready(_next):
		_change_person()
	if _model == null:
		return
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick.length() > 0.05:
		turn_by(stick * delta * STICK)
	_hands_off += delta
	if _hands_off >= PATIENCE:
		yaw = wrapf(yaw + SPIN * delta, -180.0, 180.0)
	_model.rotation.y = deg_to_rad(yaw)
	_look()
	_studio.shoot()


## A câmera fica à distância em que o prato e o teto do veículo cabem inteiros na imagem, com o conjunto no meio dela. De
## perto, na altura do rosto.
func _look() -> void:
	var tilt := deg_to_rad(pitch)
	var up := Vector3(0, cos(tilt), -sin(tilt))
	var back := Vector3(0, sin(tilt), cos(tilt))
	var half := Vector2(tan(deg_to_rad(FOV) * 0.5) * size.x / maxf(size.y, 1.0), tan(deg_to_rad(FOV) * 0.5))
	if _person != null and _close:
		var face := Vector3(0, FACE.x * _person.scale.y, 0)
		_studio.camera.look_at_from_position(face + back * FACE.y / half.y, face)
		return
	var disc := _dims.z * DISC + RIM
	var near := Vector3(0, -LIP - THICK, disc)                     # a beira de cá do prato, a de lá e o teto
	var far := Vector3(0, 0, -disc)
	var roof := Vector3(0, _dims.y, 0)
	var middle := up * (near.dot(up) + maxf(far.dot(up), roof.dot(up))) * 0.5
	var away := maxf(disc / half.x * MARGIN, NEAREST if _person == null else 0.0)
	for p: Vector3 in [near, far, roof]:
		away = maxf(away, absf((p - middle).dot(up)) / half.y * MARGIN + (p - middle).dot(back))
	_studio.camera.look_at_from_position(middle + back * away, middle)
