class_name Firearm
extends RefCounted
## Estado de um equipamento na mão de alguém (jogador, parceiro ou suspeito): munição, abertura da
## mira, intervalo e recarga. Não sabe quem segura nem para onde aponta (ver Ballistics e Gunplay).

var id := ""
var def: Dictionary = {}
var loaded := 0
var reserve := 0
var bloom := 0.0              # abertura extra da mira, em graus (cresce a cada disparo)
var reload_left := 0.0

var _cool := 0.0


static func create(p_id: String) -> Firearm:
	var f := Firearm.new()
	f.id = p_id
	f.def = Arsenal.item(p_id)
	f.refill()
	return f


func refill() -> void:
	loaded = int(def.get("carregador", 0))
	reserve = int(def.get("reserva", 0))
	bloom = 0.0
	reload_left = 0.0
	_cool = 0.0


func is_stun() -> bool:
	return String(def.get("classe", "")) == "choque"


## Dispara de verdade? (a de brinquedo só assusta)
func is_real() -> bool:
	return String(def.get("classe", "")) != "brinquedo"


## Verdadeiro no tique em que a recarga termina.
func tick(delta: float) -> bool:
	_cool = maxf(0.0, _cool - delta)
	bloom = maxf(0.0, bloom - float(def.precisao.fecha) * delta * (0.35 if _cool > 0.0 else 1.0))
	if reload_left <= 0.0:
		return false
	reload_left -= delta
	if reload_left > 0.0:
		return false
	reload_left = 0.0
	var take := mini(int(def.carregador) - loaded, reserve)
	loaded += take
	reserve -= take
	return true


func is_reloading() -> bool:
	return reload_left > 0.0


## 0..1 durante a recarga (animação e HUD).
func reload_progress() -> float:
	return 1.0 - reload_left / float(def.recarga) if reload_left > 0.0 else 0.0


func can_fire() -> bool:
	return is_real() and loaded > 0 and _cool <= 0.0 and reload_left <= 0.0


func is_empty() -> bool:
	return loaded <= 0


func is_dry() -> bool:
	return loaded <= 0 and reserve <= 0


func is_full() -> bool:
	return loaded >= int(def.get("carregador", 0)) and reserve >= int(def.get("reserva", 0))


func fire() -> void:
	loaded -= 1
	_cool = float(def.intervalo)
	bloom = minf(bloom + float(def.precisao.abre), float(def.precisao.maximo))


func start_reload() -> bool:
	if reload_left > 0.0 or reserve <= 0 or loaded >= int(def.carregador):
		return false
	reload_left = float(def.recarga)
	return true


func cancel_reload() -> void:
	reload_left = 0.0


## Abertura do cone de disparo, em graus. `move`: 0 parado, 1 correndo.
func spread(move: float, crouched: bool) -> float:
	var p: Dictionary = def.precisao
	var s := lerpf(float(p.parado), float(p.andando), clampf(move, 0.0, 1.0)) + bloom
	return minf(s * (float(p.agachado) if crouched else 1.0), float(p.maximo) + float(p.andando))


func damage_at(distance: float) -> float:
	var q: Array = def.queda
	return float(def.dano) * lerpf(1.0, float(q[2]), clampf(inverse_lerp(float(q[0]), float(q[1]), distance), 0.0, 1.0))
