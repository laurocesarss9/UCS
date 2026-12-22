class_name FaceLight
extends OmniLight3D
## Luz suave de rosto nos planos de conversa e nos closes das cinemáticas. Só ilumina personagens
## (camada visual própria) e só completa o que falta: com o sol batendo no rosto, quase nada; na
## sombra, contra a luz ou à noite, o bastante para ler a expressão. Pele escura devolve menos luz e
## ganha mais: a expressão se lê igual em todo mundo.

const LAYER := 2                         # camada visual dos personagens, além da 1
const SHADE := 1.15
const NIGHT := 0.4
const SUNLIT := 0.1
const MID_SKIN := Color(0.62, 0.42, 0.29)      # pele que recebe a luz sem correção

var time_of_day: TimeOfDay


func _init() -> void:
	name = "LuzDeRosto"
	light_cull_mask = LAYER
	light_color = Color(1.0, 0.94, 0.86)
	light_specular = 0.2
	omni_range = 3.6
	omni_attenuation = 0.7
	shadow_enabled = false
	visible = false


## Ilumina um rosto visto de `camera`: de lado e um pouco acima da câmera, perto da pessoa.
func on_face(head: Vector3, camera: Vector3, skin: Color = MID_SKIN) -> void:
	var dir := camera - head
	dir.y = 0.0
	var far := dir.length()
	if far < 0.1:
		visible = false
		return
	dir /= far
	global_position = head + dir * minf(1.4, far) + dir.cross(Vector3.UP) * 0.8 + Vector3(0, 0.45, 0)
	light_energy = _need(head, dir) * for_skin(skin)
	visible = true


## Quanto a luz muda conforme a pele.
static func for_skin(skin: Color) -> float:
	var ratio := MID_SKIN.srgb_to_linear().get_luminance() / maxf(skin.srgb_to_linear().get_luminance(), 0.005)
	return clampf(sqrt(ratio), 0.85, 1.9)


func _need(head: Vector3, dir: Vector3) -> float:
	if time_of_day == null:
		return SHADE
	var sun := 0.0
	var s := time_of_day.sun_direction
	if s.y > 0.0:
		var q := PhysicsRayQueryParameters3D.create(head + dir * 0.3, head + dir * 0.3 + s * 90.0, 1 | 32)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			sun = clampf(dir.dot(s) * 1.6 + 0.25, 0.0, 1.0)
			if time_of_day.weather != null:
				sun *= time_of_day.weather.sun_factor
	return lerpf(lerpf(SHADE, NIGHT, time_of_day.night_factor), SUNLIT, sun)
