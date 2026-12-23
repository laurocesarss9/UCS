class_name ShopDirector
extends Node3D
## O comércio com interior no dia a dia: abre e fecha as portas de enrolar no horário de cada
## loja (sem trancar ninguém lá dentro), acende a luz das lojas abertas mais próximas da câmera
## (um pequeno conjunto de luzes reaproveitadas) e avisa quando o jogador entra numa loja. A delegacia, aberta
## dia e noite, entra na mesma conta das luzes.
## Em operação policial no bairro (EventBus.district_alert), as lojas de lá baixam as portas.

const TICK := 0.25
const LIGHT_RANGE := 45.0

var layout: CityLayout
var time_of_day: TimeOfDay
var doors: Array[RollupDoor] = []
var lights: Array[OmniLight3D] = []

var _accum := 0.0
var _inside := -1
var _alerts: Dictionary = {}
var _aabbs: Array[AABB] = []
var _rooms: Array[AABB] = []           # salas públicas sem porta de enrolar


func setup(p_layout: CityLayout, p_time: TimeOfDay, light_count: int) -> void:
	layout = p_layout
	time_of_day = p_time
	name = "Comercio"
	EventBus.district_alert.connect(func(district: String, on: bool) -> void:
		if on:
			_alerts[district] = true
		else:
			_alerts.erase(district))
	var h := time_of_day.hour if time_of_day != null else 12.0
	for shop: Dictionary in layout.shops:
		var d := RollupDoor.new()
		add_child(d)
		d.setup(shop)
		d.set_open(ShopLayout.is_open(shop, h), true)
		doors.append(d)
		_aabbs.append(ShopLayout.room_aabb(shop))
	for lot: Dictionary in layout.lots:
		if String(lot.get("interior", "")) == "station":
			_rooms.append(layout.anchors[String(lot.special_id) + ":room"])
	for i in maxi(light_count, 0):
		var l := OmniLight3D.new()
		l.name = "LuzLoja%d" % i
		l.shadow_enabled = false
		l.light_specular = 0.25
		l.omni_attenuation = 1.2
		l.visible = false
		add_child(l)
		lights.append(l)


func _process(delta: float) -> void:
	_accum += delta
	if _accum < TICK or layout == null:
		return
	_accum = 0.0
	var h := time_of_day.hour if time_of_day != null else 12.0
	var player := WorldRegistry.player
	var ppos: Vector3 = player.global_position if player != null and is_instance_valid(player) else Vector3.INF
	# Portas no horário (a loja só fecha depois que o jogador sai)
	for i in doors.size():
		var d := doors[i]
		var want := ShopLayout.is_open(d.shop, h) and not _alerts.has(String(d.shop.get("district", "")))
		if want == d.is_open:
			continue
		if not want and ppos != Vector3.INF and _aabbs[i].grow(0.8).has_point(ppos):
			continue
		d.set_open(want)
	_update_inside(ppos)
	_update_lights()


## Avisa ao entrar numa loja (nome e horário).
func _update_inside(ppos: Vector3) -> void:
	var now := -1
	if ppos != Vector3.INF:
		for i in _aabbs.size():
			if _aabbs[i].has_point(ppos):
				now = i
				break
	if now != _inside and now >= 0:
		var shop: Dictionary = layout.shops[now]
		var closes := "aberta 24 horas" if shop.get("always", false) else "fecha às %s" % ShopLayout.hour_text(float(shop.close_h))
		EventBus.notification_requested.emit("%s · %s" % [String(shop.title), closes], "info")
	_inside = now


## Luz interna nas lojas abertas mais próximas da câmera.
func _update_lights() -> void:
	if lights.is_empty():
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		for l in lights:
			l.visible = false
		return
	var cp := cam.global_position
	var best: Array = []
	for i in doors.size():
		if doors[i].amount < 0.2:
			continue
		var c := _aabbs[i].get_center()
		var dist := c.distance_to(cp)
		if dist < LIGHT_RANGE:
			var room_h := float(doors[i].shop.room_h)
			best.append([dist, _aabbs[i], ShopBuilder.LIGHT.get(String(doors[i].shop.kind), Color(1, 0.95, 0.85)), room_h * 0.5 - 0.2, 0.6])
	for box in _rooms:
		if box.get_center().distance_to(cp) < LIGHT_RANGE:
			best.append([box.get_center().distance_to(cp), box, StationBuilder.LIGHT, 0.7, 1.3])        # sala grande: mais baixa e mais forte
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var night := TimeOfDay.night
	for k in lights.size():
		var l := lights[k]
		if k >= best.size():
			l.visible = false
			continue
		var box: AABB = best[k][1]
		l.visible = true
		l.global_position = box.get_center() + Vector3(0, float(best[k][3]), 0)
		l.light_color = best[k][2]
		l.light_energy = lerpf(float(best[k][4]), 1.5, night)
		l.omni_range = maxf(box.size.x, box.size.z) * 0.85 + 1.0


## Loja (índice em layout.shops) em que o ponto está, ou −1.
func shop_at(p: Vector3) -> int:
	for i in _aabbs.size():
		if _aabbs[i].has_point(p):
			return i
	return -1


func door(i: int) -> RollupDoor:
	return doors[i] if i >= 0 and i < doors.size() else null
