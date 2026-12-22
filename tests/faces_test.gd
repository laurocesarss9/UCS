extends Node
## Teste dos rostos vivos (FaceSculpt, FaceParts, FaceRig, LipSync):
##   1. em todo rosto (elenco e multidão), os dois lábios se juntam nos cantos, com os mesmos pesos: a
##      boca abre sem rasgar a bochecha; fechada, não deixa fresta;
##   2. abrir a boca desce o lábio de baixo, não o de cima; piscar cobre o olho; a expressão move as
##      sobrancelhas e volta ao repouso;
##   3. leitura labial: formas certas, pausas na pontuação, duração, perguntas, e nenhuma fala da
##      história precisa ser corrida demais para caber no tempo de leitura;
##   4. o olhar chega ao alvo (olhos + cabeça) e pisca num ritmo humano;
##   5. longe da câmera o rosto descansa, e a fala termina na hora certa mesmo assim;
##   6. diálogo: só quem fala mexe a boca, as expressões entram na fala certa e somem no fim;
##   7. custo por rosto.
##
## Uso: godot --headless --path . res://tests/faces_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

const H := preload("res://src/characters/humanoid_mesh.gd")

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	_meshes()
	_mouth_and_lids()
	_moods()
	_lip_sync()
	_story_lines()
	await _gaze()
	_blinks()
	_far()
	await _dialogue()
	_cost()
	_finish()


# ------------------------------------------------------------------ 1. a pele

func _meshes() -> void:
	var faces: Array = []
	for id in Appearance.story_characters():
		faces.append([id, HeadBuilder.face_of(Appearance.for_character(id)), FaceSculpt.HERO])
	for i in HeadBuilder.FACES.size():
		faces.append(["multidão %d" % i, HeadBuilder.face_of({"face_id": i}), FaceSculpt.CROWD])
	for f: Array in faces:
		var s := FaceSculpt.surface(f[1], f[2])
		var m: int = s.mouth
		var ph: PackedFloat32Array = s.ph
		var corner: float = s.corner
		var corners := 0
		var torn := 0
		var gap := 0
		for j in ph.size():
			var up: Vector3 = s.pts[m][j]
			var low: Vector3 = s.pts[m + 1][j]
			if absf(absf(ph[j]) - corner) < 1e-3:
				corners += 1
			if absf(ph[j]) >= corner - 1e-3:
				if up.distance_to(low) > 1e-5 or not _same(s.wts[m][j], s.wts[m + 1][j]):
					torn += 1
			elif low.y < up.y - 1e-5:
				gap += 1
		_check(corners == 2, "%s: %d colunas nos cantos da boca (esperava 2)" % [f[0], corners])
		_check(torn == 0, "%s: a pele rasga em %d colunas fora da boca" % [f[0], torn])
		_check(gap == 0, "%s: boca fechada com fresta em %d colunas" % [f[0], gap])
	print("[rostos] %d rostos com a boca costurada nos cantos" % faces.size())


func _same(a: Dictionary, b: Dictionary) -> bool:
	for k: int in a.keys() + b.keys():
		if absf(float(a.get(k, 0.0)) - float(b.get(k, 0.0))) > 1e-4:
			return false
	return true


# ------------------------------------------------------------------ 2. boca, pálpebras, expressões

func _mouth_and_lids() -> void:
	var rig := _person("nando")
	var face := HeadBuilder.face_of(rig.appearance)
	var s := FaceSculpt.surface(face, FaceSculpt.HERO)
	var mid := (s.ph as PackedFloat32Array).size() / 2
	var m: int = s.mouth
	var up0 := _skinned(rig, s.pts[m][mid], s.wts[m][mid])
	var low0 := _skinned(rig, s.pts[m + 1][mid], s.wts[m + 1][mid])
	rig.face.pose_mouth(1.0, 0.0, 0.0, 0.0)
	var up1 := _skinned(rig, s.pts[m][mid], s.wts[m][mid])
	var low1 := _skinned(rig, s.pts[m + 1][mid], s.wts[m + 1][mid])
	_check(low0.y - low1.y > 0.008 and low0.y - low1.y < 0.030, "boca toda aberta: o lábio de baixo desceu %.1f mm" % ((low0.y - low1.y) * 1000.0))
	_check(absf(up1.y - up0.y) < 0.004, "boca toda aberta: o lábio de cima andou %.1f mm" % ((up1.y - up0.y) * 1000.0))
	# nos cantos, os dois lábios continuam juntos em qualquer forma
	var corner_j := -1
	for j in (s.ph as PackedFloat32Array).size():
		if absf(s.ph[j] - float(s.corner)) < 1e-3:
			corner_j = j
	for shape: String in LipSync.SHAPES:
		var v: Vector4 = LipSync.SHAPES[shape]
		rig.face.pose_mouth(v.x, v.y, v.z, v.w)
		var a := _skinned(rig, s.pts[m][corner_j], s.wts[m][corner_j])
		var b := _skinned(rig, s.pts[m + 1][corner_j], s.wts[m + 1][corner_j])
		_check(a.distance_to(b) < 1e-4, "forma '%s': os lábios se separam no canto" % shape)
	rig.face.pose_mouth(0.0, 0.0, 0.0, 0.0)
	_check(_skinned(rig, s.pts[m + 1][mid], s.wts[m + 1][mid]).distance_to(low0) < 1e-4, "a boca não volta ao repouso")
	# arredondar estreita, esticar alarga
	var w0 := _corner_x(rig, s, corner_j)
	rig.face.pose_mouth(0.2, 1.0, 0.0, 0.0)
	var wide := _corner_x(rig, s, corner_j)
	rig.face.pose_mouth(0.2, -1.0, 0.0, 0.0)
	var round := _corner_x(rig, s, corner_j)
	_check(wide > w0 + 0.0015 and round < w0 - 0.003, "boca esticada/redonda sem diferença (%.1f / %.1f / %.1f mm)" % [round * 1000, w0 * 1000, wide * 1000])
	# pálpebras: abertas deixam a pupila à vista; fechadas, a de cima encontra a de baixo
	rig.face.close_eyes(0.0)
	_check(_lid_edge(rig, true) > 0.16 and _lid_edge(rig, false) < -0.16, "olho aberto não mostra a pupila (%.2f a %.2f rad)" % [
		_lid_edge(rig, false), _lid_edge(rig, true)])
	rig.face.close_eyes(1.0)
	_check(_lid_edge(rig, true) <= _lid_edge(rig, false) + 0.02, "piscando, sobra uma fresta de %.2f rad" % (_lid_edge(rig, true) - _lid_edge(rig, false)))
	rig.queue_free()


func _corner_x(rig: HumanoidRig, s: Dictionary, j: int) -> float:
	return _skinned(rig, s.pts[s.mouth][j], s.wts[s.mouth][j]).x


## Elevação (rad) da borda da pálpebra direita, no meio do olho.
func _lid_edge(rig: HumanoidRig, upper: bool) -> float:
	var f := HeadBuilder.face_of(rig.appearance)
	var rot := rig.skeleton.get_bone_pose_rotation(H.LID_R if upper else H.LOWLID_R).get_euler().x
	return FaceParts.lid_edge(0.0, upper, f) + rot


## Ponto da pele (relativo a FaceSculpt.C) depois dos ossos, no espaço do personagem.
func _skinned(rig: HumanoidRig, p: Vector3, w: Dictionary) -> Vector3:
	var sk := rig.skeleton
	var head := sk.get_bone_global_pose(H.HEAD)
	var out := Vector3.ZERO
	var total := 0.0
	for b: int in w:
		out += (sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse() * (FaceSculpt.C + p)) * float(w[b])
		total += float(w[b])
	# no referencial da cabeça: o balanço do corpo não conta
	return sk.get_bone_global_rest(H.HEAD) * (head.affine_inverse() * (out / total)) - FaceSculpt.C


func _moods() -> void:
	var rig := _person("ventura")
	var rest := _brow(rig)
	rig.mood = "raiva"
	_run(rig, 1.5)
	var angry := _brow(rig)
	rig.mood = "surpresa"
	_run(rig, 1.5)
	var amazed := _brow(rig)
	_check(angry.y < rest.y - 0.002 and amazed.y > rest.y + 0.003, "sobrancelhas: raiva %.1f mm, surpresa %.1f mm" % [
		(angry.y - rest.y) * 1000, (amazed.y - rest.y) * 1000])
	rig.mood = ""
	_run(rig, 2.0)
	_check(_brow(rig).distance_to(rest) < 0.0003, "a expressão não volta ao repouso")
	rig.pose = "cower"
	_run(rig, 1.5)
	_check(rig.face.pose_mood == "medo" and _brow(rig).y > rest.y + 0.001, "quem se encolhe deveria mostrar medo")
	rig.pose = "idle"
	rig.arms = "aim"
	_run(rig, 0.2)
	_check(rig.face.pose_mood == "firme", "quem mira deveria ficar com o rosto firme")
	rig.queue_free()


func _brow(rig: HumanoidRig) -> Vector3:
	return rig.skeleton.get_bone_pose_position(H.BROW_R)


# ------------------------------------------------------------------ 3. leitura labial

func _lip_sync() -> void:
	var mapa := LipSync.from_text("mapa")
	var kinds := []
	for v in mapa.shapes:
		for k: String in LipSync.SHAPES:
			var s: Vector4 = LipSync.SHAPES[k]
			if is_equal_approx(s.y, v.y) and is_equal_approx(s.z, v.z) and is_equal_approx(s.w, v.w):
				kinds.append(k)
				break
	_check(kinds == ["m", "a", "m", "a"], "'mapa' virou %s" % [kinds])
	_check(LipSync.from_text("fala").at(0.01).w > 0.9, "F deveria levar o lábio aos dentes")
	_check(LipSync.from_text("tatu").at(0.27).y < -0.5, "U deveria arredondar a boca")
	var plain := LipSync.from_text("eu vou eu volto").length
	var paused := LipSync.from_text("eu vou, eu volto").length
	_check(paused > plain + 0.12, "vírgula sem pausa (%.2f s, %.2f s)" % [plain, paused])
	_check(LipSync.from_text("um").length < LipSync.from_text("uma frase bem mais comprida que a outra").length, "duração não cresce com o texto")
	_check(LipSync.from_text("... 123 !").shapes.size() > 0 and LipSync.from_text("...").at(0.1).x < 0.01, "silêncio com a boca aberta")
	_check(LipSync.from_text("").at(0.0) == Vector4.ZERO, "texto vazio")
	var q := LipSync.from_text("Você viu alguma coisa?")
	_check(q.asks.size() == 1 and q.ask(q.asks[0] - 0.05) > 0.8 and q.ask(0.0) < 0.05, "a pergunta não foi percebida")
	_check(q.beats.size() >= 3, "poucas sílabas fortes (%d)" % q.beats.size())
	var a := LipSync.from_text("O morro inteiro estava olhando.")
	var b := LipSync.from_text("O morro inteiro estava olhando.")
	_check(a.times == b.times and a.shapes == b.shapes, "a mesma fala deveria dar o mesmo movimento")
	a.fit(5.0)
	_check(is_equal_approx(a.length, 5.0) and a.times[a.times.size() - 1] <= 5.0 and a.at(5.1) == Vector4.ZERO, "não coube na duração da dublagem")
	_check(absf(LipSync.babble(2.5, 7).length - 2.5) < 0.01, "conversa de fundo com duração errada")


## Nenhuma fala da história precisa de uma boca rápida demais para terminar no tempo de leitura.
func _story_lines() -> void:
	var worst := 0.0
	var worst_id := ""
	var n := 0
	for id: String in DialogueManager.dialogues:
		var lines: Dictionary = DialogueManager.dialogues[id].lines
		for lid: String in lines:
			var text := str(lines[lid].get("text", ""))
			if text == "":
				continue
			n += 1
			var rate := LipSync.from_text(text).rush(DialogueManager.reading_time(text) - 0.5)
			if rate > worst:
				worst = rate
				worst_id = "%s:%s" % [id, lid]
	_check(worst < 1.3, "%s: a boca teria que correr %.2fx para caber" % [worst_id, worst])
	print("[rostos] %d falas; a mais apertada cabe %.2fx (%s)" % [n, worst, worst_id])


# ------------------------------------------------------------------ 4. olhar e piscadas

func _gaze() -> void:
	var rig := _person("duarte")
	await get_tree().process_frame
	var head := rig.head_position()
	for t: Vector3 in [Vector3(0, 0, -2), Vector3(1.2, 0.1, -2), Vector3(-1.5, 0.0, -1.5), Vector3(0.3, 0.5, -2), Vector3(0.2, -0.6, -2), Vector3(0, 0, -0.6)]:
		rig.look_target = head + t
		_run(rig, 2.0)
		var sk := rig.skeleton
		var eye := sk.global_transform * sk.get_bone_global_pose(H.EYE_R)
		var to := ((rig.look_target as Vector3) - eye.origin).normalized()
		var off := rad_to_deg((-eye.basis.z).normalized().angle_to(to))
		_check(off < 4.0, "olhando para %s, o olho erra por %.1f°" % [t, off])
	rig.look_target = null
	rig.queue_free()


func _blinks() -> void:
	var rig := _person("rosa")
	rig.face.calm = false
	var n := 0
	var shut := false
	for i in 60 * 60:
		rig.face.update(1.0 / 60.0, null)
		var now := rig.face.blink_amount() > 0.9
		if now and not shut:
			n += 1
		shut = now
	_check(n >= 10 and n <= 40, "%d piscadas em um minuto" % n)
	rig.queue_free()


# ------------------------------------------------------------------ 5. longe da câmera

func _far() -> void:
	var rig := _person("nonato")
	rig.say("Vi o rapaz passar correndo bem aqui na frente da banca.")
	var t := rig.face.speech_length()
	_run(rig, 0.5)
	rig.update_interval = 4
	_run(rig, 0.1)
	var still := true
	for b in range(H.BODY_BONES, H.BONES.size()):
		still = still and rig.skeleton.get_bone_pose_rotation(b).is_equal_approx(Quaternion.IDENTITY)
	_check(still, "longe da câmera, o rosto deveria estar em repouso")
	_check(rig.talking, "longe, a fala parou antes da hora")
	_run(rig, t)
	_check(not rig.talking, "longe, a fala nunca acaba")
	rig.queue_free()


# ------------------------------------------------------------------ 6. diálogo

func _dialogue() -> void:
	var a := _npc("rosa")
	var b := _npc("nonato")
	await get_tree().process_frame
	DialogueManager.start_inline("teste_rostos", {"start": "1", "lines": {
		"1": {"speaker": "rosa", "text": "Até que enfim! Faz quase uma hora que eu liguei.", "moods": {"rosa": "irritado", "nonato": "preocupado"}, "next": "2"},
		"2": {"speaker": "nonato", "text": "Bom dia, chefia.", "moods": {"nonato": "sorriso"}, "next": "end"}}}, {"rosa": a, "nonato": b})
	_check(a.rig.talking and not b.rig.talking, "fala 1: só a Dona Rosa deveria estar falando")
	_check(a.rig.mood == "irritado" and b.rig.mood == "preocupado", "fala 1: expressões erradas")
	await get_tree().create_timer(0.3).timeout
	DialogueManager.advance()
	_check(b.rig.talking and not a.rig.talking, "fala 2: só o Seu Nonato deveria estar falando")
	_check(a.rig.mood == "irritado" and b.rig.mood == "sorriso", "fala 2: expressões erradas")
	await get_tree().create_timer(0.3).timeout
	DialogueManager.advance()
	_check(not DialogueManager.is_active() and not a.rig.talking and not b.rig.talking, "alguém ficou falando depois do fim")
	_check(a.rig.mood == "" and b.rig.mood == "", "as expressões ficaram depois do fim")
	# frase solta na rua: fala uma pessoa de cada vez
	a.comment("Com licença...")
	_check(a.rig.talking, "comentário sem mexer a boca")
	b.comment("Pois não?")
	_check(b.rig.talking and not a.rig.talking, "duas pessoas falando ao mesmo tempo")
	DialogueManager.hush()
	_check(not b.rig.talking, "hush() não calou ninguém")
	a.queue_free()
	b.queue_free()


func _npc(id: String) -> NPC:
	var n := NPC.new()
	add_child(n)
	n.setup_ambient(Appearance.for_character(id), [] as Array[String], "princesa")
	return n


# ------------------------------------------------------------------ 7. custo

func _cost() -> void:
	var rig := _person("ventura")
	rig.face.calm = false
	rig.say("Eu precisava que você largasse aquela arma, e que todo mundo saísse daqui vivo.")
	var t0 := Time.get_ticks_usec()
	for i in 400:
		rig.face.update(1.0 / 60.0, Vector3(0.2, 0.1, -2.0))
	var us := (Time.get_ticks_usec() - t0) / 400.0
	print("[rostos] %.0f µs por rosto por quadro" % us)
	_check(us < 400.0, "rosto caro: %.0f µs por quadro" % us)
	rig.queue_free()


# ------------------------------------------------------------------ ajudas

func _person(id: String) -> HumanoidRig:
	var rig := HumanoidRig.new()
	add_child(rig)
	rig.setup(Appearance.for_character(id))
	rig.set_process(false)
	rig.face.calm = true
	_run(rig, 1.0)
	return rig


func _run(rig: HumanoidRig, seconds: float) -> void:
	for i in maxi(1, int(seconds * 60.0)):
		rig.step(1.0 / 60.0)


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("[rostos] FALHA: " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("[rostos] OK — %d verificações" % checks)
		get_tree().quit(0)
	else:
		print("[rostos] %d FALHAS em %d verificações:\n  - %s" % [failures.size(), checks, "\n  - ".join(failures)])
		get_tree().quit(1)
