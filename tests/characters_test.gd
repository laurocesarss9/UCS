extends Node
## Teste do gerador de personagens (HumanoidMesh, HeadBuilder, HeroBody). O rosto em movimento (boca,
## olhos, expressões) é do faces_test.
##   1. todo personagem da história (characters.json com "appearance") vira um personagem detalhado;
##   2. a malha de cada um é válida: sem NaN, índices dentro da malha, pesos somando 1 em ossos que
##      existem no esqueleto, normais unitárias;
##   3. orçamento: o detalhe existe (bem mais vértices que um pedestre) mas cabe no limite;
##   4. o rosto está no lugar: olhos à frente da pele e dentro da cabeça, boca abaixo do nariz,
##      cabelo e boné por fora da pele;
##   5. montagem determinística e cache por aparência (rosto diferente = malha diferente);
##   6. pedestres aleatórios continuam leves e válidos (ombros e braços mudaram para todos);
##   7. tempo de montagem dos personagens principais;
##   8. capacete de moto: cobre a cabeça inteira (nem pele, nem cabelo, nem chapéu por fora do casco), em qualquer pessoa;
##   9. poses de chão (sentado, ajoelhado, ferido, caído…): nada do corpo afunda no piso, e os pés encostam nele.
##
## Uso: godot --headless --path . res://tests/characters_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

const HERO_MAX_VERTS := 40000
const NPC_MAX_VERTS := 6000
const FLOOR_POSES := ["wounded", "tumble", "sit_floor", "sit_cuffed", "kneel", "tend", "cower", "stunned", "tired", "heave"]
const SINKS := 0.05          # folga (m): a roupa de quem senta amassa um pouco

var failures: PackedStringArray = []
var checks := 0


func _ready() -> void:
	var heroes := Appearance.story_characters()
	_check(heroes.size() >= 7, "esperava 7 personagens com aparência, achei %d" % heroes.size())
	var bones := HumanoidMesh.BONES.size()

	# 6 (antes, para comparar): pedestres aleatórios
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var npc_max := 0
	for i in 30:
		var a := Appearance.random(rng, ["praia", "centro", "morro", ""][i % 4])
		var m := HumanoidMesh.build(a)
		var n := _validate(m, "pedestre %d" % i, bones)
		npc_max = maxi(npc_max, n)
	_check(npc_max <= NPC_MAX_VERTS, "pedestre com %d vértices (limite %d)" % [npc_max, NPC_MAX_VERTS])
	print("[personagens] 30 pedestres aleatórios válidos; o maior tem %d vértices" % npc_max)

	# 1-4: personagens principais
	var t0 := Time.get_ticks_usec()
	var keys := {}
	var fastest := INF           # o melhor tempo: com o computador ocupado, a média mente
	for id in heroes:
		var t1 := Time.get_ticks_usec()
		HumanoidMesh.build(Appearance.for_character(id))
		fastest = minf(fastest, (Time.get_ticks_usec() - t1) / 1000.0)
	for id in heroes:
		var a := Appearance.for_character(id)
		_check(bool(a.get("hero", false)), "%s não ficou marcado como personagem principal" % id)
		var face := HeadBuilder.face_of(a)
		for k: String in FaceSculpt.DEFAULT:
			_check(face.has(k), "%s: rosto sem o parâmetro %s" % [id, k])
		var m := HumanoidMesh.build(a)
		var n := _validate(m, id, bones)
		_check(n > npc_max * 2, "%s: só %d vértices (pedestre tem até %d): o detalhe não entrou" % [id, n, npc_max])
		_check(n <= HERO_MAX_VERTS, "%s: %d vértices (limite %d)" % [id, n, HERO_MAX_VERTS])
		_face_checks(m, id, a, face)
		keys[Appearance.key(a)] = id
		print("[personagens] %-10s %6d vértices, %6d triângulos" % [id, n, _tris(m)])
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	await _threads(heroes)
	_check(keys.size() == heroes.size(), "dois personagens com a mesma chave de cache")
	print("[personagens] %d personagens principais montados e conferidos em %.0f ms (o mais rápido em %.0f ms)" % [
		heroes.size(), build_ms, fastest])
	_check(fastest < 400.0, "montagem lenta: %.0f ms no personagem mais rápido" % fastest)

	_helmet_checks(rng, bones)
	await _floor_checks(["diego", "ventura"])

	# 5: determinismo e cache
	var v1 := Appearance.for_character("pacheco")
	var m1 := HumanoidMesh.build(v1)
	var m2 := HumanoidMesh.build(v1)
	_check(_digest(m1) == _digest(m2), "montar o mesmo personagem duas vezes dá malhas diferentes")
	HumanoidMesh.clear_cache()
	var c1 := HumanoidMesh.get_mesh(v1)
	_check(HumanoidMesh.get_mesh(Appearance.for_character("pacheco")) == c1, "cache não reaproveitou a malha")
	var v2 := v1.duplicate(true)
	var f2: Dictionary = (v2.get("face", {}) as Dictionary).duplicate()
	f2["jaw"] = 1.3
	v2["face"] = f2
	_check(Appearance.key(v2) != Appearance.key(v1), "rosto diferente com a mesma chave de cache")
	_check(_digest(HumanoidMesh.get_mesh(v2)) != _digest(c1), "mudar a mandíbula não mudou a malha")
	var plain := v1.duplicate(true)
	plain.erase("hero")
	_check(_verts(HumanoidMesh.get_mesh(plain)) * 2 < _verts(c1), "sem 'hero' a malha deveria ser a simples")
	HumanoidMesh.clear_cache()

	# grade da cabeça
	var ph := FaceSculpt.columns(FaceSculpt.DEFAULT, FaceSculpt.HERO)
	_check(ph.size() == FaceSculpt.COLS[0], "colunas da cabeça: %d (esperava %d)" % [ph.size(), FaceSculpt.COLS[0]])
	var inc := true
	for j in range(1, ph.size()):
		inc = inc and ph[j] > ph[j - 1]
	_check(inc and ph[0] >= -PI - 1e-4 and ph[ph.size() - 1] < PI, "colunas da cabeça fora de ordem")
	_check(ph[ph.size() / 2 + 1] - ph[ph.size() / 2] < 0.6 * (ph[1] - ph[0]), "rosto deveria ter colunas mais juntas que a nuca")
	var ys := FaceSculpt.rows(FaceSculpt.HERO)
	var dec := true
	for i in range(1, ys.size()):
		dec = dec and ys[i] < ys[i - 1]
	_check(dec, "fatias da cabeça fora de ordem")
	for k: float in FaceSculpt.KEY_ROWS:
		_check(ys.has(k), "fatia obrigatória %.4f sumiu" % k)
	_finish()


## Confere a malha e devolve o número de vértices.
func _validate(m: ArrayMesh, label: String, bone_count: int) -> int:
	_check(m != null and m.get_surface_count() == 1, "%s: malha sem superfície" % label)
	if m == null or m.get_surface_count() == 0:
		return 0
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := v.size()
	_check(nr.size() == n and col.size() == n and bo.size() == n * 4 and we.size() == n * 4,
		"%s: arrays com tamanhos diferentes" % label)
	_check(idx.size() % 3 == 0 and idx.size() > 0, "%s: índices não formam triângulos" % label)
	var bad_v := 0
	var bad_n := 0
	var bad_w := 0
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in n:
		var p := v[i]
		if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
			bad_v += 1
			continue
		lo = lo.min(p)
		hi = hi.max(p)
		if absf(nr[i].length() - 1.0) > 0.02:
			bad_n += 1
		var sw := 0.0
		for k in 4:
			sw += we[i * 4 + k]
			if we[i * 4 + k] > 0.0 and (bo[i * 4 + k] < 0 or bo[i * 4 + k] >= bone_count):
				bad_w += 1
		if absf(sw - 1.0) > 0.01:
			bad_w += 1
	_check(bad_v == 0, "%s: %d vértices com NaN/INF" % [label, bad_v])
	_check(bad_n == 0, "%s: %d normais não unitárias" % [label, bad_n])
	_check(bad_w == 0, "%s: %d vértices com pesos inválidos" % [label, bad_w])
	var bad_i := 0
	for i in idx:
		if i < 0 or i >= n:
			bad_i += 1
	_check(bad_i == 0, "%s: %d índices fora da malha" % [label, bad_i])
	# o corpo inteiro cabe num humano em pé (pés no chão, cabeça entre 1,6 e 2,0 m)
	_check(lo.y > -0.02 and lo.y < 0.02, "%s: pés em y=%.3f" % [label, lo.y])
	_check(hi.y > 1.55 and hi.y < 2.0, "%s: topo em y=%.3f" % [label, hi.y])
	_check(hi.x - lo.x < 0.9 and hi.z - lo.z < 0.7, "%s: largura fora do normal (%s)" % [label, hi - lo])
	return n


## Rosto: olhos na órbita, boca abaixo do nariz, cabelo e chapéu por fora da pele.
## Montagem em paralelo e em segundo plano: a mesma malha de quem é montado na hora, e a memória de
## quem já passou não cresce para sempre.
func _threads(heroes: Array[String]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var looks: Array[Dictionary] = [Appearance.for_character(heroes[0]), Appearance.for_character(heroes[1])]
	for i in 24:
		looks.append(Appearance.random(rng, Crowd.GROUPS[i % Crowd.GROUPS.size()]))
	var alone: Array[String] = []
	for a in looks:
		alone.append(_digest(HumanoidMesh.build(a)))
	HumanoidMesh.clear_cache()
	await HumanoidMesh.prebuild(looks, get_tree())
	var different := 0
	for i in looks.size():
		different += int(_digest(HumanoidMesh.get_mesh(looks[i])) != alone[i])
	_check(different == 0, "%d de %d malhas montadas em paralelo saíram diferentes" % [different, looks.size()])
	var someone := Appearance.random(rng, "praia")
	_check(not HumanoidMesh.request(someone), "malha nunca pedida dada como pronta")
	_check(HumanoidMesh.request(someone), "o segundo pedido deveria achar a malha pronta ou em montagem")
	_check(_digest(HumanoidMesh.get_mesh(someone)) == _digest(HumanoidMesh.build(someone)), "malha pedida em segundo plano saiu diferente")
	for i in HumanoidMesh.RECENT_MAX + 6:
		HumanoidMesh.request(Appearance.random(rng, "centro"))
	while not HumanoidMesh._jobs.is_empty():
		await get_tree().process_frame
		HumanoidMesh.request(looks[0])
	_check(HumanoidMesh._recent.size() <= HumanoidMesh.RECENT_MAX, "%d malhas de passagem guardadas" % HumanoidMesh._recent.size())
	_check(HumanoidMesh._fixed.size() == looks.size(), "as malhas da carga deveriam ficar guardadas")
	HumanoidMesh.clear_cache()


func _face_checks(m: ArrayMesh, id: String, a: Dictionary, face: Dictionary) -> void:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var c := FaceSculpt.C
	for sx: float in [-1.0, 1.0]:
		var skin_z := (c + FaceSculpt.face_at(0.0322 * sx, -0.003, face)).z
		var front := INF
		var count := 0
		for i in v.size():
			var p := v[i]
			if col[i].a > 0.95 and p.y > 1.6 and signf(p.x) == sx and absf(p.x) < 0.06:
				front = minf(front, p.z)
				count += 1
		_check(count > 100, "%s: olho %s sem vértices (%d)" % [id, "direito" if sx > 0 else "esquerdo", count])
		# o globo aparece à frente da pele da órbita (as pálpebras cobrem a diferença), atrás da sobrancelha
		var brow_z := (c + FaceSculpt.face_at(0.0322 * sx, FaceSculpt.BROW_Y, face)).z
		_check(front < skin_z - 0.001 and front > skin_z - 0.013 and front > brow_z,
			"%s: olho %s fora da órbita (frente %.4f, pele %.4f, sobrancelha %.4f)" % [
				id, "direito" if sx > 0 else "esquerdo", front, skin_z, brow_z])
	var nose := FaceSculpt.face_at(0.0, FaceSculpt.NOSE_Y, face)
	var lip := FaceSculpt.face_at(0.0, FaceSculpt.UPPER_Y, face)
	var cheek := FaceSculpt.face_at(0.05, -0.035, face)
	_check(nose.z < lip.z - 0.008, "%s: o nariz não sobressai da boca (%.4f vs %.4f)" % [id, nose.z, lip.z])
	_check(nose.z < cheek.z - 0.015, "%s: o nariz não sobressai da bochecha" % id)
	_check(FaceSculpt.lip_r2(0.0, FaceSculpt.UPPER_Y, face).x < 1.0 and FaceSculpt.lip_r2(0.0, FaceSculpt.LOWER_Y, face).y < 1.0,
		"%s: lábios fora do lugar" % id)
	_check(FaceSculpt.lip_r2(0.04, FaceSculpt.MOUTH_Y, face).x > 1.0, "%s: boca larga demais" % id)
	# cabelo (alfa K_HAIR) acima das sobrancelhas e algo cobrindo o alto da cabeça
	var hair := 0
	var top := -INF
	for i in v.size():
		var p := v[i] - c
		top = maxf(top, p.y)
		if p.y > 0.03 and absf(col[i].a - HumanoidMesh.K_HAIR) < 0.05:
			hair += 1
	var extras: Array = a.get("extras", [])
	if String(a.get("hair", "")) not in ["bald", "wrap"] and not ("hood" in extras):
		_check(hair > 200, "%s: cabelo sem vértices na cabeça (%d)" % [id, hair])
	if String(a.get("hair", "")) != "bald" or "cap" in extras or "cap_flat" in extras or "hood" in extras:
		_check(top > FaceSculpt.PROFILE[0][0] + 0.003, "%s: nada cobrindo o alto da cabeça (topo %.3f)" % [id, top])


## De capacete, a cabeça inteira fica dentro do casco, e a pessoa continua com o corpo e a roupa dela.
func _helmet_checks(rng: RandomNumberGenerator, bones: int) -> void:
	var people: Array[Dictionary] = [Appearance.for_character("ventura"), Appearance.for_character("pacheco")]
	for i in 12:
		people.append(Appearance.random(rng, ["praia", "centro", "morro", "porto"][i % 4]))
	for i in people.size():
		var a := people[i]
		var id := "de capacete, pessoa %d (cabelo %s)" % [i, a.get("hair", "")]
		var on := Appearance.helmeted(a, "#B3282D")
		_check(Appearance.key(on) != Appearance.key(a), "%s: a mesma chave de cache de quem está sem ele" % id)
		var m := HumanoidMesh.build(on)
		_validate(m, id, bones)
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var out := 0
		var hair := 0
		var top := -INF
		for k in v.size():
			var p := v[k] - FaceSculpt.C
			if p.y < -0.1:
				continue
			top = maxf(top, p.y)
			hair += int(absf(col[k].a - HumanoidMesh.K_HAIR) < 0.05)
			if col[k].a < 0.05:
				var depth := MotoHelmet.FRONT if p.z < 0.0 else MotoHelmet.BACK
				var shell := MotoHelmet.at(p.y, atan2(p.x / MotoHelmet.SIDE, -p.z / depth), 0.0) - FaceSculpt.C
				out += int(Vector2(p.x, p.z).length() > Vector2(shell.x, shell.z).length() + 0.001)
		_check(out == 0, "%s: %d pontos de pele por fora do casco" % [id, out])
		_check(hair == 0, "%s: %d pontos de cabelo aparecendo" % [id, hair])
		_check(top > MotoHelmet.MID + MotoHelmet.UP - 0.01, "%s: o casco não fecha em cima (topo %.3f)" % [id, top])
		var hats := (on.extras as Array).filter(func(x: String) -> bool: return x in Appearance.HATS)
		_check(hats == ["moto_helmet"] or hats.is_empty(), "%s: ficou de %s por baixo" % [id, hats])
	print("[personagens] %d pessoas de capacete conferidas" % people.size())


## Cada pose que usa o chão, com a malha inteira nos ossos: o ponto mais baixo do corpo e o de cada pé.
func _floor_checks(who: Array[String]) -> void:
	for id in who:
		var rig := HumanoidRig.new()
		add_child(rig)
		rig.setup(Appearance.for_character(id))
		await get_tree().process_frame
		for pose: String in FLOOR_POSES:
			rig.pose = pose
			rig.step(1.0)
			await get_tree().process_frame
			await get_tree().process_frame
			var low := _lowest(rig)
			for bone: int in low:
				_check(float(low[bone]) > -SINKS, "%s em \"%s\": %s fica %.0f cm dentro do chão" % [
					id, pose, HumanoidMesh.BONES[bone][0], -100.0 * float(low[bone])])
			if pose != "tumble":
				for foot: int in [HumanoidMesh.FOOT_L, HumanoidMesh.FOOT_R]:
					_check(float(low[foot]) < SINKS, "%s em \"%s\": o pé está a %.0f cm do chão" % [id, pose, 100.0 * float(low[foot])])
		rig.queue_free()
	print("[personagens] poses de chão: %d, com o corpo inteiro acima do piso" % FLOOR_POSES.size())


## O ponto mais baixo (altura, no espaço do boneco) da pele presa a cada osso.
func _lowest(rig: HumanoidRig) -> Dictionary:
	var out := {}
	var sk := rig.skeleton
	var xf: Array[Transform3D] = []
	for i in sk.get_bone_count():
		xf.append(sk.transform * sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse())
	var mesh := rig.mesh_instance.mesh
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / v.size()
		for i in v.size():
			var y := 0.0
			var top := 0.0
			var main := 0
			for k in range(i * per, i * per + per):
				if w[k] > 0.0:
					y += (xf[bones[k]] * v[i]).y * w[k]
					if w[k] > top:
						top = w[k]
						main = bones[k]
			out[main] = minf(float(out.get(main, INF)), y)
	return out


func _verts(m: ArrayMesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()


func _tris(m: ArrayMesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func _digest(m: ArrayMesh) -> String:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var acc := Vector3()
	for i in v.size():
		acc += v[i] * float(i % 97 + 1)
	return "%d|%.5f|%.5f|%.5f" % [v.size(), acc.x, acc.y, acc.z]


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures.append(msg)
		push_error("[personagens] FALHA: " + msg)


func _finish() -> void:
	if failures.is_empty():
		print("[personagens] OK — %d verificações" % checks)
		get_tree().quit(0)
	else:
		print("[personagens] %d FALHAS em %d verificações:\n  - %s" % [failures.size(), checks, "\n  - ".join(failures)])
		get_tree().quit(1)
