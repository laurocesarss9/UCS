class_name CarChase
extends Node
## Quem recebeu a ordem de encostar e acelerou, da arrancada ao desfecho (o motorista é o Getaway; a parada, TrafficStop).
##
##   FUGA  → Ventura vai atrás na viatura. Ficar perto aperta o cerco (`pressure`): a pessoa já não rende e, no fim,
##           desiste. Rua fechada, batida forte ou carro quebrado também acabam com a fuga.
##   BUSCA → sumiu de vista: entra numa rua, encosta e apaga tudo. Valem o modelo, a cor e a placa. Quem se escondeu ouve
##           a sirene chegando e foge de novo; quem chega quieto encontra o carro parado.
##
## Desligar a sirene é desistir: a placa já está anotada, e com gente na rua pode ser a decisão certa. Fugir não prova
## nada: o motivo só aparece na conversa (StopTalk).

## "parou" (e como), "desceu" (largou o carro e vai correr), "vazio" (o carro foi abandonado), "escapou" ou "desistiu".
signal ended(outcome: String, how: String)

enum Phase { RUN, SEARCH, STOPPING, OVER }

const MARKER := "fuga"
const SIGHT := 160.0                     # enxerga o carro até aqui, se nada tapar (m)
const LOOK_EVERY := 0.15
const LOSE_TIME := 6.0                   # sem ver por tanto tempo, vira busca (s)...
const LOSE_NEAR := 34.0                  # ... a não ser que esteja tão perto (m)
const LOSE_DIST := 250.0
const NEAR := 8.0                        # colado: aperta o máximo (m, de para-choque a para-choque)
const FAR := 46.0                        # daqui em diante já não aperta
const SLACK := 72.0                      # e daqui em diante a pessoa se refaz
const PRESS := 1.0 / 50.0                # por segundo, colado
const EASE := 1.0 / 60.0
const NERVE := Vector2(1.3, 0.75)        # vezes isto, da pessoa mais assustada à mais fria
const SIREN := 1.25                      # e isto com a sirene tocando
const SHOUT := 0.07                      # o que rende cada ordem pelo alto-falante
const SHOUT_EVERY := 6.0
const SHOUT_RANGE := 45.0
const HIT := 0.08                        # e cada tranco da viatura
const HIT_MORE := 0.012                  # mais isto por m/s
const HIT_EVERY := 0.8
const REEL := 3.0                        # depois dele, o carro fica sem controle por uns segundos
const BOXED := 2.2                       # parado com a viatura em cima por tanto tempo (s)
const BOXED_GAP := 7.0
const CORNERED := 24.0                   # preso no trânsito: só se entrega com a viatura tão perto (m)
const DAZED := 9.0                       # tranco que deixa a pessoa tonta (m/s)
const QUIT := 3.0                        # sirene desligada por tanto tempo: desistiu (s)
const HALT_LIMIT := 5.0
const SEARCH_TIME := 90.0
const SEARCH_RADIUS := Vector2(58.0, 38.0)      # a área antes e depois da dica da Central (m)
const TIP_AT := 13.0                     # a Central recebe uma ligação depois de tanto tempo com o carro parado (s)
const HEARS := 48.0                      # quem se escondeu ouve a sirene a esta distância...
const NOTICES := 36.0                    # ... e vê as luzes a esta
const FOUND := Vector2(17.0, 9.0)        # achou: na viatura e a pé (m)
const SAW_AGAIN := 75.0                  # ainda rodando: Ventura o viu de novo
const RADIO_EVERY := 9.0
const TALK_RANGE := 15.0                 # quem está na calçada a esta distância comenta

var stop: TrafficStop
var director: PoliceDirector
var player: Player
var patrol: Vehicle
var other: TrafficCar
var file: CarFile
var flight: Getaway
var hide: PullOver                       # onde se esconde, depois de sumir de vista
var phase := Phase.RUN
var how := ""                            # rendeu | cercado | bateu | achado
var pressure := 0.0                      # o quanto o cerco já apertou (1: desiste)
var time := 0.0
var search_time := 0.0
var unseen := 0.0
var last_seen := Vector3.ZERO
var hits := 0                            # trancos da viatura nele, e o mais forte
var worst := 0.0
var scares := 0                          # gente que teve de saltar da frente de um dos dois
var quitting := 0.0                      # segundos com a sirene desligada

var _look_t := 0.0
var _seen := true
var _spotted := 0.0
var _boxed := 0.0
var _shout_cd := 2.0
var _hit_cd := 0.0
var _hit_at := -INF
var _radio_t := RADIO_EVERY
var _street := ""
var _talk_t := 1.5
var _parked_t := 0.0
var _tipped := false
var _bolted := false                     # já fugiu de novo do esconderijo
var _empty := false                      # largou o carro escondido e foi embora
var _center := Vector3.ZERO
var _radius := 0.0
var _halt_t := 0.0
var _rng := RandomNumberGenerator.new()


func begin(p_stop: TrafficStop) -> void:
	name = "Fuga"
	stop = p_stop
	director = stop.director
	player = director.player
	patrol = player.ride
	other = stop.other
	file = stop.file
	_rng.randomize()
	last_seen = other.position()
	director.crowd.sense.scared.connect(_on_scared)
	GameState.service_count("perseguicoes")
	_take_off(0.0)
	patrol.set_siren_mode(Vehicle.Siren.SOUND)
	AudioManager.play_sfx_3d("pneu_canta", other.position(), 0.0, 1.0, 70.0)
	_street = director.where(last_seen)
	director.radio(TrafficStop.CHASE_PLATE, [["ventura", _line("radio_inicio")], ["central", _line("central_inicio")]] + stop.take_plate_talk())


## Acelera e vai embora.
func _take_off(p_pressure: float) -> void:
	phase = Phase.RUN
	pressure = p_pressure
	unseen = 0.0
	_seen = true
	_boxed = 0.0
	flight = Getaway.new(patrol, stop.person.calm)
	flight.shaken.connect(func(_strength: float) -> void: pressure = minf(pressure + HIT * 0.5, 1.0))
	Traffic.current.assign(other, flight)
	AudioManager.play_music("perseguicao", 0.8)
	director.camera_rig.chase = true


func _physics_process(delta: float) -> void:
	if phase == Phase.OVER:
		return
	time += delta
	_shout_cd = maxf(0.0, _shout_cd - delta)
	_hit_cd = maxf(0.0, _hit_cd - delta)
	_radio_t = maxf(0.0, _radio_t - delta)
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = LOOK_EVERY
		_seen = _sees()
	unseen = 0.0 if _seen else unseen + delta
	_spotted = _spotted + delta if _seen else 0.0
	if _seen:
		last_seen = other.position()
	match phase:
		Phase.RUN:
			_run(delta)
		Phase.SEARCH:
			_search(delta)
		Phase.STOPPING:
			_halt_t += delta
			if other.v < 0.3 or _halt_t > HALT_LIMIT:
				_end("desceu")


# ------------------------------------------------------------------ distância e vista

## De para-choque a para-choque; a pé, de Ventura até ele.
func gap() -> float:
	var d := player.global_position.distance_to(other.position()) - other.half.y
	return maxf(d - (player.ride.dims.z * 0.5 if player.ride != null else 0.0), 0.0)


## Ventura enxerga o carro? Perto, conta mesmo fora da imagem: dá para ouvir o motor.
func _sees() -> bool:
	var to := other.position() + Vector3(0, 1.1, 0)
	var d := player.global_position.distance_to(to)
	if d > SIGHT:
		return false
	var cam := WorldRegistry.camera
	if d > 26.0 and cam != null and not cam.is_position_in_frustum(to):
		return false
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1.5, 0), to, 1)
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func is_seen() -> bool:
	return _seen


func in_patrol() -> bool:
	return patrol != null and player.ride == patrol


# ------------------------------------------------------------------ fuga

func _run(delta: float) -> void:
	var d := gap()
	_press(d, delta)
	_mark()
	_comment(delta)
	_say_where()
	quitting = quitting + delta if in_patrol() and patrol.siren == Vehicle.Siren.OFF else 0.0
	_boxed = _boxed + delta if other.v < 1.0 and d < BOXED_GAP and time > 2.5 else 0.0
	if quitting > QUIT:
		_call_off()
	elif _is_broken() and (d < SLACK or _seen):
		_close_in("bateu")
	elif _boxed > BOXED or flight.stuck and d < CORNERED:
		_close_in("cercado")
	elif pressure >= 1.0:
		_close_in("rendeu")
	elif unseen > LOSE_TIME and d > LOSE_NEAR or d > LOSE_DIST:
		_lose_sight()


## O cerco aperta com a viatura por perto e afrouxa quando ela fica para trás.
func _press(d: float, delta: float) -> void:
	var rate := 0.0
	if d > SLACK or not _seen:
		rate = -EASE
	else:
		rate = PRESS * clampf((FAR - d) / (FAR - NEAR), 0.0, 1.0) * lerpf(NERVE.x, NERVE.y, flight.nerve)
		if patrol.siren == Vehicle.Siren.SOUND:
			rate *= SIREN
	pressure = clampf(pressure + rate * delta, 0.0, 1.0)
	flight.pressure = pressure


## O carro dele não anda mais.
func _is_broken() -> bool:
	return other.loose and flight.stuck


## A viatura deu um tranco nele.
func hit(strength: float) -> void:
	worst = maxf(worst, strength)
	_hit_at = time
	if _hit_cd > 0.0 or phase != Phase.RUN:
		return
	_hit_cd = HIT_EVERY
	hits += 1
	pressure = minf(pressure + HIT + HIT_MORE * strength, 1.0)


## Ainda está sem controle por causa do tranco? (o que ele atingir agora é culpa de quem bateu)
func is_reeling() -> bool:
	return time - _hit_at < REEL


## Alguém precisou saltar da frente, por causa de um dos dois.
func _on_scared(_n: NPC, car: Vehicle, _speed: float) -> void:
	if phase == Phase.RUN and (car == patrol or car == other.body.awake):
		scares += 1


## Tem gente demais em volta para isso?
func is_risky() -> bool:
	return scares >= 2 or hits >= 3 or director.crowd.people_near(player.global_position, 45.0).size() >= 9


## Acabou a fuga: para ali, ou larga o carro e corre.
func _close_in(p_how: String) -> void:
	how = p_how
	WorldRegistry.clear_marker(MARKER)
	_stop_effects()
	var bails := file.bails and not is_dazed() and director.can_chase_from(other.position())
	DialogueManager.bark_as(stop.person.label(), PoliceText.line("transito/fuga/" + how, stop.person), other.body.awake)
	if not bails:
		_say_radio("fim")
		_end("parou")
		return
	phase = Phase.STOPPING
	_halt_t = 0.0
	flight.halt()


## O tranco foi forte: quem dirige está tonto.
func is_dazed() -> bool:
	return how == "bateu" and maxf(worst, other.hit) > DAZED


## Desligou a sirene e deixou ir.
func _call_off() -> void:
	how = "risco" if is_risky() else ""
	_say_radio("desistiu")
	_end("desistiu")


# ------------------------------------------------------------------ busca

func _lose_sight() -> void:
	phase = Phase.SEARCH
	search_time = 0.0
	_parked_t = 0.0
	_tipped = false
	_center = last_seen
	_radius = SEARCH_RADIUS.x
	_stop_effects()
	_say_radio("perdeu")
	if other.loose:
		return                               # bateu longe dos olhos: está onde bateu
	flight.calm_down()
	hide = PullOver.new()
	hide.quiet = true
	hide.anywhere = true
	hide.notice = 0.0
	hide.skip = _rng.randi_range(1, 2)
	hide.arrived.connect(_on_hidden)
	Traffic.current.assign(other, hide)


func _on_hidden() -> void:
	var car := other.body.awake
	car.set_engine(false)
	other.tended = true
	_empty = file.leaves
	if _empty:
		car.manned = false
		car.swing_door(0)
		car.refresh_lights()


func is_parked() -> bool:
	return other.v < 0.2 and (other.loose or hide != null and hide.phase == PullOver.Phase.DOCKED)


func _search(delta: float) -> void:
	search_time += delta
	var d := gap()
	_parked_t = _parked_t + delta if is_parked() else 0.0
	if not _tipped and _parked_t > TIP_AT:
		_tipped = true
		_radius = SEARCH_RADIUS.y
		_center = other.position() + Vector3(_rng.randf_range(-0.6, 0.6), 0.0, _rng.randf_range(-0.6, 0.6)) * _radius
		director.radio("fuga_dica", [["central", _line("central_dica", other.position())]])
	WorldRegistry.set_marker(MARKER, _center, {"kind": "area", "radius": _radius, "color": UITheme.DANGER, "label": "Procurar"})
	if not is_parked():
		if _spotted > 0.5 and d < SAW_AGAIN:
			_run_again()
	elif not _bolted and not _empty and not other.loose and _gives_away(d):
		_run_again()
	elif _spotted > 0.3 and d < (FOUND.x if player.ride != null else FOUND.y):
		_find()
	if phase == Phase.SEARCH and search_time > SEARCH_TIME:
		_say_radio("escapou")
		_end("escapou")


## A viatura se anuncia para quem está escondido?
func _gives_away(d: float) -> bool:
	if patrol.global_position.distance_to(other.position()) > HEARS:
		return false
	return patrol.siren == Vehicle.Siren.SOUND or patrol.siren == Vehicle.Siren.LIGHTS and _seen and d < NOTICES


func _run_again() -> void:
	if is_parked():
		_bolted = true
	var car := other.body.awake
	car.set_engine(true)
	other.tended = false
	hide = null
	_take_off(maxf(pressure * 0.6, 0.3))
	if in_patrol():
		patrol.set_siren_mode(Vehicle.Siren.SOUND)
	_say_radio("de_novo")


## Encostado, no escuro. Entrega-se, corre ou já foi embora.
func _find() -> void:
	how = "bateu" if other.loose else "achado"
	WorldRegistry.clear_marker(MARKER)
	if _empty:
		_say_radio("vazio")
		_end("vazio")
		return
	DialogueManager.bark_as(stop.person.label(), PoliceText.line("transito/fuga/" + how, stop.person), other.body.awake)
	if file.bails and not is_dazed() and director.can_chase_from(other.position()):
		_end("desceu")
		return
	_say_radio("fim")
	_end("parou")


# ------------------------------------------------------------------ ordem de Ventura

## O que o botão de ordem faz agora ("" = nada).
func verb() -> String:
	return "Mandar parar" if phase == Phase.RUN and in_patrol() and _seen and gap() < SHOUT_RANGE else ""


func can_shout() -> bool:
	return _shout_cd <= 0.0


## Pelo alto-falante. Raramente alguém para só por isso, mas pesa.
func order() -> void:
	if verb() == "" or not can_shout():
		return
	_shout_cd = SHOUT_EVERY
	AudioManager.play_sfx_3d("sirene_curta", patrol.global_position, -2.0, 1.0, 60.0)
	DialogueManager.bark_as("Ventura, no alto-falante", _line("ordem"), player)
	pressure = minf(pressure + SHOUT * (0.6 + stop.person.fear), 1.0)


# ------------------------------------------------------------------ rua, rádio e mapa

func _mark() -> void:
	WorldRegistry.set_marker(MARKER, other.position() if _seen else last_seen,
		{"color": UITheme.DANGER, "label": "Em fuga" if _seen else "Visto aqui", "framed": _seen and in_patrol()})


## Quem está na calçada vê passar.
func _comment(delta: float) -> void:
	_talk_t -= delta
	if _talk_t > 0.0 or other.v < 5.0:
		return
	_talk_t = 0.6
	for n in director.crowd.people_near(other.position(), TALK_RANGE):
		if n.mode == NPC.Mode.AMBIENT and not n.is_busy():
			n.notice(other.position(), 1.8)
			n.comment(PoliceText.line("transito/fuga/povo"))
			_talk_t = _rng.randf_range(4.0, 7.0)
			return


## Mudou de rua: Ventura vai dizendo por onde.
func _say_where() -> void:
	if _radio_t > 0.0 or not _seen or other.lane.junction != null:
		return
	var street := director.where(other.position())
	_radio_t = 0.5
	if street == _street or director.radio_net.is_busy():
		return
	_street = street
	_radio_t = RADIO_EVERY
	var lines := [["ventura", _line("radio_rumo")]]
	if _rng.randf() < 0.45:
		lines.append(["central", _line("central_rumo")])
	director.radio("fuga_rumo", lines)


func _say_radio(key: String) -> void:
	director.radio("fuga_" + key, [["ventura", _line("radio_" + key)], ["central", _line("central_" + key)]])


func _line(key: String, at: Vector3 = last_seen) -> String:
	var where := director.where(at)
	return PoliceText.line("transito/fuga/" + key, stop.person,
		file.words().merged({"na_rua": where, "Na_rua": where.left(1).to_upper() + where.substr(1), "rumo": director.toward(other.forward())}))


# ------------------------------------------------------------------ fim

func _stop_effects() -> void:
	director.camera_rig.chase = false
	AudioManager.stop_music(3.0)


func _end(outcome: String) -> void:
	if phase == Phase.OVER:
		return
	_close()
	ended.emit(outcome, how)


## Interrompe sem consequências (teletransporte, cinemática, fim da partida).
func cancel() -> void:
	if phase != Phase.OVER:
		_close()


func _close() -> void:
	phase = Phase.OVER
	_stop_effects()
	WorldRegistry.clear_marker(MARKER)
	if director.crowd.sense.scared.is_connected(_on_scared):
		director.crowd.sense.scared.disconnect(_on_scared)
	if flight != null and other.trip == flight:
		flight.calm_down()
