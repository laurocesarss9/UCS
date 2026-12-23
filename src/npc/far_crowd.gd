class_name FarCrowd
extends Node3D
## Figuração de fundo: pedestres de passagem longe do jogador (de ~30 m a ~170 m), todos numa
## MultiMesh só (FarFigure): uma chamada de desenho, sem física, sem esqueleto e sem nós por
## pessoa. Andam pelas mesmas rotas de calçada da multidão (layout.walk_loops); a posição é
## calculada aqui e a caminhada (pernas e braços) no shader.
##
## Quem chega perto vira NPC completo da Crowd, com a mesma aparência, rota e passo; o NPC de
## passagem que se afasta vira figurante. De longe a troca não aparece.
## Quantidade: perfil de qualidade (npc_far) × hora do dia × clima (Crowd.activity_factor);
## alcance: far_range do perfil.

const NEAR := 30.0          # mais perto que isso, vira NPC completo (de longe a troca não aparece)
const FORCE_NEAR := 18.0    # ... mesmo com a multidão cheia (de perto não pode ser figurante)
const SPAWN_IN := 46.0      # surge a partir daqui, fora da visão
const VIEW_POP := 100.0     # além disso pode surgir mesmo na frente da câmera
const MAX := 320
const TICK := 0.5
const STRIDE := 1.35        # metros por ciclo de passo andando (HumanoidRig)
const TURN := 7.0
const STRIDE_FLOATS := 20   # transformação (12) + cor (4, sempre branca: ver FleetCar.write) + dados (4)

var crowd: Crowd
var mm: MultiMesh
var count := 0
var stats := {"surgiram": 0, "viraram_npc": 0, "vieram_da_multidao": 0}

var _mmi: MultiMeshInstance3D
var _loops: Array[PackedVector3Array] = []
var _sides: Array[PackedVector3Array] = []   # em cada ponto delas, um metro para o lado
var _closed := PackedByteArray()
# figurantes ativos: índices 0..count-1 (compactos; quem sai troca de lugar com o último)
var _pos := PackedVector3Array()
var _yaw := PackedFloat32Array()
var _loop := PackedInt32Array()
var _target := PackedInt32Array()
var _dir := PackedInt32Array()
var _lane := PackedFloat32Array()    # metros para o lado da linha da rota
var _speed := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _walk := PackedFloat32Array()
var _wait := PackedFloat32Array()
var _cool := PackedFloat32Array()
var _row := PackedInt32Array()
var _scale := PackedVector3Array()
var _umb := PackedByteArray()        # 0 sem guarda-chuva; 1..N cor (Crowd.UMBRELLA_COLORS)
var _district := PackedStringArray()
var _buf := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _accum := 0.0
var _force_fill := true
var _shown := -1


func setup(c: Crowd) -> void:
	name = "Figuracao"
	crowd = c
	_rng.seed = c.layout.seed_value + 991
	for loop: Dictionary in c.layout.walk_loops:
		_loops.append(loop["points"])
		_sides.append(loop["sides"])
		_closed.append(1 if bool(loop.get("closed", false)) else 0)
	_pos.resize(MAX)
	_yaw.resize(MAX)
	_loop.resize(MAX)
	_target.resize(MAX)
	_dir.resize(MAX)
	_lane.resize(MAX)
	_speed.resize(MAX)
	_phase.resize(MAX)
	_walk.resize(MAX)
	_wait.resize(MAX)
	_cool.resize(MAX)
	_row.resize(MAX)
	_scale.resize(MAX)
	_umb.resize(MAX)
	_district.resize(MAX)
	_buf.resize(MAX * STRIDE_FLOATS)
	_buf.fill(1.0)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = FarFigure.mesh()
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "Figurantes"
	_mmi.multimesh = mm
	_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mat := ShaderMaterial.new()
	mat.shader = FarFigure.material().shader
	mat.set_shader_parameter("palette", _palette())
	mat.set_shader_parameter("umbrella_row", crowd.appearance_rows())
	_mmi.material_override = mat
	add_child(_mmi)
	apply_profile()
	if not EventBus.player_teleported.is_connected(_on_teleported):
		EventBus.player_teleported.connect(_on_teleported)


## Sombra dos figurantes conforme o perfil de qualidade; perfil sem figuração tira todos já.
func apply_profile() -> void:
	var on := bool(Settings.profile.get("far_shadows", false))
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if int(Settings.profile.get("npc_far", 0)) <= 0 and count > 0:
		clear()


## Paleta: uma linha por aparência da multidão (Crowd.appearance_of_row), uma coluna por região;
## na última linha, as cores de guarda-chuva.
func _palette() -> ImageTexture:
	var rows := crowd.appearance_rows()
	var width := maxi(FarFigure.PALETTE_SLOTS, Crowd.UMBRELLA_COLORS.size())
	var img := Image.create_empty(width, rows + 1, false, Image.FORMAT_RGBA8)
	for r in rows:
		var cols := FarFigure.palette_row(crowd.appearance_of_row(r))
		for s in FarFigure.PALETTE_SLOTS:
			img.set_pixel(s, r, cols[s])
	for i in Crowd.UMBRELLA_COLORS.size():
		var c: Color = Crowd.UMBRELLA_COLORS[i]
		img.set_pixel(i, rows, Color(c.r, c.g, c.b, 0.2))
	return ImageTexture.create_from_image(img)


func _umbrella_color(k: int) -> Color:
	return Crowd.UMBRELLA_COLORS[maxi(0, _umb[k] - 1)]


func _random_umbrella() -> int:
	return 1 + _rng.randi() % Crowd.UMBRELLA_COLORS.size()


## Até onde vai a figuração (perfil far_range).
func far_range() -> float:
	return float(Settings.profile.get("far_range", 170.0))


func target_count() -> int:
	if crowd == null or not crowd.enabled:
		return 0
	return mini(MAX, int(round(float(Settings.profile.get("npc_far", 0)) * crowd.activity_factor())))


func clear() -> void:
	count = 0
	_force_fill = true
	_upload()


func _on_teleported(_p: Vector3) -> void:
	clear()


# ------------------------------------------------------------------ ciclo

func _process(delta: float) -> void:
	var player := WorldRegistry.player
	if player == null or crowd == null:
		return
	var center := crowd.focus()
	_accum += delta
	if _accum >= TICK:
		_accum = 0.0
		_tick(center)
	_move(delta, center)
	_upload()


func _upload() -> void:
	if _shown != count:
		_shown = count
		mm.visible_instance_count = count
	if count > 0:
		RenderingServer.multimesh_set_buffer(mm.get_rid(), _buf)


## Anda com todos e entrega à Crowd quem chegou perto.
func _move(delta: float, center: Vector3) -> void:
	var near2 := NEAR * NEAR
	var k := 0
	while k < count:
		var p := _pos[k]
		var dx := p.x - center.x
		var dz := p.z - center.z
		var d2 := dx * dx + dz * dz
		_cool[k] -= delta
		if d2 < near2 and absf(p.y - center.y) < 15.0 and _cool[k] <= 0.0:
			if _promote(k, d2 < FORCE_NEAR * FORCE_NEAR):
				continue    # o último figurante veio para o lugar k
		if _wait[k] > 0.0:
			_wait[k] -= delta
			_walk[k] = move_toward(_walk[k], 0.0, delta * 3.0)
		else:
			var w := move_toward(_walk[k], 1.0, delta * 2.0)
			_walk[k] = w
			var t := _loops[_loop[k]][_target[k]] + _sides[_loop[k]][_target[k]] * _lane[k]
			var to := t - p
			var dist := Vector2(to.x, to.z).length()
			var step := _speed[k] * w * delta
			if dist <= step or dist < 0.05:
				p = t
				_next_point(k)
			else:
				p += to * (step / dist)
				_yaw[k] = lerp_angle(_yaw[k], atan2(-to.x, -to.z), minf(1.0, delta * TURN))
			_pos[k] = p
			_phase[k] = fposmod(_phase[k] + delta * _speed[k] * w / STRIDE, 1.0)
		_write(k)
		k += 1


func _next_point(k: int) -> void:
	var li := _loop[k]
	var n := _loops[li].size()
	if _closed[li] == 1:
		_target[k] = posmod(_target[k] + _dir[k], n)
	else:
		var ni := _target[k] + _dir[k]
		if ni < 0 or ni >= n:
			_dir[k] = -_dir[k]
			ni = _target[k] + _dir[k]
		_target[k] = clampi(ni, 0, n - 1)
	# pausas ocasionais, como os pedestres completos
	if _rng.randf() < 0.12:
		_wait[k] = _rng.randf_range(1.5, 4.0)


## Vira NPC completo. Com a multidão cheia, dá meia-volta (ou, perto demais, entra assim mesmo).
func _promote(k: int, force: bool) -> bool:
	var ok := crowd.adopt_far(_row[k], _district[k], _pos[k], _yaw[k], _loop[k], _target[k], _dir[k], _lane[k],
		_speed[k] * maxf(_walk[k], 0.3), _phase[k], _umb[k] > 0, _umbrella_color(k), force)
	if ok:
		stats.viraram_npc += 1
		_remove(k)
		return true
	_cool[k] = 1.5
	var t := _loops[_loop[k]][_target[k]]
	var player := WorldRegistry.player
	if player != null and (t - _pos[k]).dot(player.global_position - _pos[k]) > 0.0:
		_turn_around(k)
	return false


func _turn_around(k: int) -> void:
	var li := _loop[k]
	var n := _loops[li].size()
	_dir[k] = -_dir[k]
	var ni := _target[k] + _dir[k]
	if _closed[li] == 1:
		ni = posmod(ni, n)
	_target[k] = clampi(ni, 0, n - 1)


## Entrada e saída de figurantes (a cada TICK).
func _tick(center: Vector3) -> void:
	var target := target_count()
	var far := far_range()
	var cam := get_viewport().get_camera_3d()
	var k := count - 1
	while k >= 0:
		var p := _pos[k]
		var d := p.distance_to(center)
		var gone := d > far or absf(p.y - center.y) > 45.0
		if not gone and crowd.alerts.has(_district[k]) and (d > 90.0 or not _in_view(cam, p)):
			gone = true
		# excesso (anoitecendo, começou a chover): sai quem ninguém está vendo
		if not gone and count > target + 4 and d > SPAWN_IN and not _in_view(cam, p):
			gone = true
		if gone:
			_remove(k)
		k -= 1
	if count >= target:
		_force_fill = false
		return
	var budget := target - count if _force_fill else 8
	var min_d := NEAR if _force_fill else SPAWN_IN
	var cand := crowd.route_samples_near(center, far - 8.0, min_d)
	if cand.is_empty():
		_force_fill = false
		return
	var raining := crowd.is_raining()
	# Recomeço (teleporte, carregamento): a lotação inteira de uma vez, inclusive à vista e já a
	# partir de NEAR, porque a imagem está trocando. Depois, só aos poucos e fora da visão.
	var max_tries := budget * 12
	var tries := 0
	while count < target and budget > 0 and tries < max_tries:
		tries += 1
		var r := crowd.route_sample(cand[_rng.randi() % cand.size()])
		if not crowd.route_weight_ok(r, Crowd.FAR_BLOCK_WEIGHT):
			continue
		var lane := crowd.route_lane(r, _rng)
		var p: Vector3 = r.pos + r.side * lane
		var d := p.distance_to(center)
		if d < min_d or d > far - 8.0 or absf(p.y - center.y) > 40.0:
			continue
		var district := str(r.get("district", ""))
		if crowd.alerts.has(district):
			continue
		if district == "praia" and raining and _rng.randf() < 0.7:
			continue
		if not _force_fill and d < VIEW_POP and _in_view(cam, p):
			continue
		_spawn(r, p, lane, district, raining)
		budget -= 1
	_force_fill = false


func _in_view(cam: Camera3D, p: Vector3) -> bool:
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 1.0, 0))


func _spawn(r: Dictionary, p: Vector3, lane: float, district: String, raining: bool) -> void:
	var k := count
	count += 1
	var dir := 1 if _rng.randf() < 0.5 else -1
	var target := int(r.next) if dir == 1 else int(r.prev)
	var row := crowd.random_row(district)
	var pts := _loops[int(r.loop)]
	_pos[k] = p
	var to := pts[target] - _pos[k]
	_yaw[k] = atan2(-to.x, -to.z)
	_loop[k] = int(r.loop)
	_target[k] = target
	_dir[k] = dir
	_lane[k] = lane
	_speed[k] = _rng.randf_range(1.05, 1.5)
	_phase[k] = _rng.randf()
	_walk[k] = 1.0
	_wait[k] = 0.0
	_cool[k] = 0.0
	_row[k] = row
	_scale[k] = FarFigure.instance_scale(crowd.appearance_of_row(row))
	_umb[k] = _random_umbrella() if raining and _rng.randf() < 0.7 else 0
	_district[k] = district
	stats.surgiram += 1
	_write_static(k)
	_write(k)


## NPC de passagem que se afastou: continua como figurante. Falso se não couber ou se ele não
## estiver andando por uma rota de calçada.
func adopt(npc: NPC) -> bool:
	if count >= mini(MAX, target_count() + 4) or npc.appearance_row < 0:
		return false
	var st := npc.route_state()
	if st.is_empty():
		return false
	var k := count
	count += 1
	_pos[k] = npc.global_position
	_yaw[k] = npc.rotation.y
	_loop[k] = npc.route_loop
	_target[k] = int(st[0])
	_dir[k] = int(st[1])
	_lane[k] = npc.route_lane
	_speed[k] = float(st[2])
	_phase[k] = npc.walk_phase()
	_walk[k] = 1.0
	_wait[k] = 0.0
	_cool[k] = 2.0
	_row[k] = npc.appearance_row
	_scale[k] = FarFigure.instance_scale(crowd.appearance_of_row(npc.appearance_row))
	_umb[k] = 0
	if npc.has_umbrella():
		_umb[k] = maxi(1, Crowd.UMBRELLA_COLORS.find(npc.umbrella_color) + 1)
	_district[k] = npc.district
	stats.vieram_da_multidao += 1
	_write_static(k)
	_write(k)
	return true


## Chuva começou ou parou: guarda-chuvas de quem está na rua.
func refresh_umbrellas(raining: bool) -> void:
	for k in count:
		var want := raining and _rng.randf() < 0.7
		_umb[k] = _random_umbrella() if want else 0
		_write_static(k)


func _remove(k: int) -> void:
	var last := count - 1
	if k != last:
		_pos[k] = _pos[last]
		_yaw[k] = _yaw[last]
		_loop[k] = _loop[last]
		_target[k] = _target[last]
		_dir[k] = _dir[last]
		_lane[k] = _lane[last]
		_speed[k] = _speed[last]
		_phase[k] = _phase[last]
		_walk[k] = _walk[last]
		_wait[k] = _wait[last]
		_cool[k] = _cool[last]
		_row[k] = _row[last]
		_scale[k] = _scale[last]
		_umb[k] = _umb[last]
		_district[k] = _district[last]
		_write_static(k)
		_write(k)
	count = last


## Parte do buffer que muda pouco: escala em y, linha da paleta e guarda-chuva.
func _write_static(k: int) -> void:
	var o := k * STRIDE_FLOATS
	_buf[o + 1] = 0.0
	_buf[o + 4] = 0.0
	_buf[o + 5] = _scale[k].y
	_buf[o + 6] = 0.0
	_buf[o + 9] = 0.0
	_buf[o + 16] = float(_row[k])
	_buf[o + 19] = float(_umb[k])


## Posição, direção e passo (a cada quadro). Linhas da matriz 3×4: rotação em y × escala.
func _write(k: int) -> void:
	var o := k * STRIDE_FLOATS
	var p := _pos[k]
	var w := _scale[k].x
	var c := cos(_yaw[k]) * w
	var s := sin(_yaw[k]) * w
	_buf[o] = c
	_buf[o + 2] = s
	_buf[o + 3] = p.x
	_buf[o + 7] = p.y
	_buf[o + 8] = -s
	_buf[o + 10] = c
	_buf[o + 11] = p.z
	_buf[o + 17] = _phase[k]
	_buf[o + 18] = _walk[k]


## Figurante fixo num ponto, com a fase do passo dada (ferramentas de captura e testes; desligue o
## processamento do nó para ele não andar).
func debug_place(pos: Vector3, yaw: float, row: int, phase: float, walk: float, umbrella: int) -> void:
	var k := count
	count += 1
	_pos[k] = pos
	_yaw[k] = yaw
	_loop[k] = 0
	_target[k] = 0
	_dir[k] = 1
	_speed[k] = 0.0
	_phase[k] = phase
	_walk[k] = walk
	_wait[k] = 0.0
	_cool[k] = 1e9
	_row[k] = row
	_scale[k] = FarFigure.instance_scale(crowd.appearance_of_row(row))
	_umb[k] = umbrella
	_district[k] = ""
	_write_static(k)
	_write(k)
	_upload()


## Figurantes ativos (para testes e depuração): [{pos, row, loop, target, dir, district, umbrella,
## yaw, phase, walk}].
func walkers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in count:
		out.append({"pos": _pos[k], "row": _row[k], "loop": _loop[k], "target": _target[k], "dir": _dir[k],
			"district": _district[k], "umbrella": _umb[k] > 0, "yaw": _yaw[k], "phase": _phase[k],
			"walk": _walk[k]})
	return out
