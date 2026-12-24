class_name CallNoise
extends CallScene
## Som alto na calçada. Quem ligou espera a alguns metros; quem dá a festa está ao lado da caixa de
## som, com os convidados. Quem ouve os dois lados descobre um jeito que agrada a todos; mandar
## desligar resolve, mas acaba com a festa.

const VOLUME := 3.0

var _party: Dictionary = {}
var _guests := 0
var _speaker: StaticBody3D
var _music: AudioStreamPlayer3D
var _light: OmniLight3D
var _loud := 1.0                      # 1 alto, 0,3 baixo, 0 desligado
var _shout := 5.0
var _time := 0.0
var _thanks := ""
var _unit: SupportUnit


func choose_place(center: Vector3) -> bool:
	for p: Dictionary in CallBook.deal(def.festa, "festa", police.hour()):
		place = find_place(center, p)
		if place.is_finite():
			_party = p
			return true
	return false


func compose() -> void:
	person("vizinho", {"min_age": 38})
	person("dono", {"min_age": 24, "max_age": 56})
	_guests = rng.randi_range(3, 5)
	for i in _guests:
		person("festa%d" % i, {"max_age": 56})
	var why: Dictionary = CallBook.pick(def.queixa, "queixa")
	var h := police.hour()
	words.merge({
		"festa": _party.texto, "treme": _party.get("treme", "a vitrine do lado"), "queixa": why.texto, "queixa_curta": why.curto,
		"hora_combinada": "às dez" if h >= 12.0 and h < 21.0 else "em meia hora",
	}, true)


func enter() -> void:
	audience = 0
	var wall := room_to(place, -curb, 3.4)
	var spot := ground(place - curb * maxf(wall - 0.6, 0.0))
	_speaker = SceneProps.speaker()
	add_child(_speaker)
	_speaker.global_transform = Transform3D(Basis(Vector3.UP, CityLayout.yaw_from_dir(curb)), spot)
	_music = AudioStreamPlayer3D.new()
	_music.stream = AudioManager.get_stream("festa", true)
	_music.bus = "SFX"
	_music.unit_size = 9.0
	_music.max_distance = 85.0
	_music.volume_db = VOLUME
	_music.position = Vector3(0, 0.8, -0.3)
	_speaker.add_child(_music)
	if _music.stream != null:
		_music.play()
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.9, -0.5)
	_light.omni_range = 5.0
	_light.shadow_enabled = false
	_speaker.add_child(_light)
	var middle := spot + curb * 1.7
	for i in _guests:
		var side := (float(i) - (_guests - 1) * 0.5) * 1.25
		var p := spot + along * side + curb * (1.25 if i % 2 == 0 else 2.05)
		var n := spawn("festa%d" % i, free_near(p, 1.2), middle if absf(side) > 0.4 else spot, "dance")
		n.rig._time = rng.randf() * 0.12      # quase no mesmo passo
	spawn("dono", free_near(spot + along * (_guests * 0.62 + 0.9) + curb * 0.7, 1.2), place + curb * 2.0)
	var way := along if rng.randf() < 0.5 else -along
	spawn("vizinho", free_near(along_path(place, way, 15.0)), place, "arms_crossed")


func tick(delta: float) -> void:
	_glow(delta)
	_shout -= delta
	if _shout <= 0.0 and _loud > 0.5 and not DialogueManager.is_active() and dist_to("dono") < 24.0:
		_shout = rng.randf_range(9.0, 16.0)
		say("festa%d" % rng.randi_range(0, _guests - 1), String(CallBook.pick(_party.get("gritos", def.gritos), "gritos")))


func _glow(delta: float) -> void:
	if _light == null or not is_instance_valid(_light):
		return
	_time += delta
	var beat := _time * HumanoidRig.DANCE_TEMPO
	var pulse := pow(1.0 - fposmod(beat, 1.0), 2.0)
	_light.light_color = Color.from_hsv(fposmod(floorf(beat * 0.5) * 0.17, 1.0), 0.75, 1.0)
	_light.light_energy = _loud * (0.35 + pulse) * lerpf(0.5, 1.6, TimeOfDay.night)


func status_text() -> String:
	if marks.has("ouviu"):
		return "Explique para %s quem está sendo incomodado" % words["dono.nome_curto"]
	if entered and not marks.has("falou"):
		return "Fale com quem ligou ou vá direto à festa"
	return String(def.objetivo)


func prompt_for(key: String) -> String:
	if key == "vizinho" and not marks.has("falou"):
		return "Falar com quem ligou"
	return "Falar com %s" % words["dono.nome_curto"] if key == "dono" else ""


func interact(key: String) -> void:
	if key == "vizinho":
		marks["falou"] = true
	talk(key, key)


func on_stage(stage: String) -> void:
	match stage:
		"baixar":
			_set_loud(0.3)
			for i in _guests:
				if has("festa%d" % i):
					(people["festa%d" % i] as NPC).rig.pose = "dance" if i % 2 == 0 else "idle"
		"desligar":
			_set_loud(0.0)
			for i in _guests:
				if has("festa%d" % i):
					(people["festa%d" % i] as NPC).rig.pose = "arms_crossed" if i % 2 == 0 else "idle"


func _set_loud(v: float) -> void:
	_loud = v
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", VOLUME - (60.0 if v <= 0.0 else 17.0), 0.35 if v <= 0.0 else 0.8)
	if v <= 0.0:
		tw.tween_callback(_music.stop)


func on_over(outcome: String) -> void:
	audience = -1
	if not entered:
		return
	_thanks = String((def.depois.get(outcome, {}) as Dictionary).get("vizinho", ""))
	leave("vizinho", 16.0)
	if outcome in ["ordem", "apreensao"]:
		if outcome == "apreensao":
			stay("dono")
			_send_for_speaker()
		return
	for k: String in people:
		if k != "vizinho":
			stay(k)


func closing(delta: float) -> bool:
	_glow(delta)
	if _thanks != "" and _close_t > 2.5 and not DialogueManager.is_active() and not police.radio_net.is_busy():
		if dist_to("vizinho") < 34.0:
			say("vizinho", _thanks)
		_thanks = ""
	if _speaker == null:
		return true
	var d := _speaker.global_position.distance_to(player.global_position)
	if _unit == null and (d > 90.0 or (d > 48.0 and not crowd._in_view(_speaker.global_position))):
		_remove_speaker()
	return _speaker == null


## A caixa apreendida não vai a pé: uma viatura vem buscar.
func _send_for_speaker() -> void:
	_unit = SupportUnit.new()
	police.world_root.add_child(_unit)
	if not _unit.request(layout, crowd, place):
		_unit.queue_free()
		_unit = null
		return
	_unit.ready_to_receive.connect(func() -> void:
		DialogueManager.bark_as(_unit.officer_name, PoliceText.line("apoio/recolher"), _unit.officer)
		_remove_speaker()
		_unit.dismiss()
		_unit = null)


func _remove_speaker() -> void:
	if _speaker != null:
		_speaker.queue_free()
		_speaker = null
		_music = null
		_light = null


func on_abort() -> void:
	if _unit != null and is_instance_valid(_unit):
		_unit.remove_now()
	_unit = null
