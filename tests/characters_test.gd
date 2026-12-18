extends Node
## Teste do gerador de personagens (HumanoidMesh, HeroHead, HeroBody):
##   1. todo personagem da história (characters.json com "appearance") vira um personagem detalhado;
##   2. a malha de cada um é válida: sem NaN, índices dentro da malha, pesos somando 1 em ossos que
##      existem no esqueleto, normais unitárias;
##   3. orçamento: o detalhe existe (bem mais vértices que um pedestre) mas cabe no limite;
##   4. o rosto está no lugar: olhos à frente da pele e dentro da cabeça, boca abaixo do nariz,
##      cabelo e boné por fora da pele;
##   5. montagem determinística e cache por aparência (rosto diferente = malha diferente);
##   6. pedestres aleatórios continuam leves e válidos (ombros e braços mudaram para todos);
##   7. tempo de montagem dos personagens principais.
##
## Uso: godot --headless --path . res://tests/characters_test.tscn
## Sai com código 0 se tudo estiver certo e 1 se houver falha.

const HERO_MAX_VERTS := 40000
const NPC_MAX_VERTS := 6000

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
		var m := HumanoidMesh._build(a)
		var n := _validate(m, "pedestre %d" % i, bones)
		npc_max = maxi(npc_max, n)
	_check(npc_max <= NPC_MAX_VERTS, "pedestre com %d vértices (limite %d)" % [npc_max, NPC_MAX_VERTS])
	print("[personagens] 30 pedestres aleatórios válidos; o maior tem %d vértices" % npc_max)

	# 1-4: personagens principais
	var t0 := Time.get_ticks_usec()
	var keys := {}
	for id in heroes:
		var a := Appearance.for_character(id)
		_check(bool(a.get("hero", false)), "%s não ficou marcado como personagem principal" % id)
		var face := HeroHead.params(a)
		for k: String in HeroHead.DEFAULT_FACE:
			_check(face.has(k), "%s: rosto sem o parâmetro %s" % [id, k])
		var m := HumanoidMesh._build(a)
		var n := _validate(m, id, bones)
		_check(n > npc_max * 2, "%s: só %d vértices (pedestre tem até %d): o detalhe não entrou" % [id, n, npc_max])
		_check(n <= HERO_MAX_VERTS, "%s: %d vértices (limite %d)" % [id, n, HERO_MAX_VERTS])
		_face_checks(m, id, a, face)
		keys[Appearance.key(a)] = id
		print("[personagens] %-10s %6d vértices, %6d triângulos" % [id, n, _tris(m)])
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(keys.size() == heroes.size(), "dois personagens com a mesma chave de cache")
	print("[personagens] %d personagens principais montados em %.0f ms (%.1f ms cada)" % [
		heroes.size(), build_ms, build_ms / heroes.size()])
	_check(build_ms / heroes.size() < 400.0, "montagem lenta: %.0f ms por personagem" % (build_ms / heroes.size()))

	# 5: determinismo e cache
	var v1 := Appearance.for_character("pacheco")
	var m1 := HumanoidMesh._build(v1)
	var m2 := HumanoidMesh._build(v1)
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
	var ph := HeroHead._phis()
	_check(ph.size() == HeroHead.COLS, "colunas da cabeça: %d (esperava %d)" % [ph.size(), HeroHead.COLS])
	var inc := true
	for j in range(1, ph.size()):
		inc = inc and ph[j] > ph[j - 1]
	_check(inc and ph[0] >= -PI - 1e-4 and ph[ph.size() - 1] < PI, "colunas da cabeça fora de ordem")
	_check(ph[ph.size() / 2 + 1] - ph[ph.size() / 2] < 0.6 * (ph[1] - ph[0]), "rosto deveria ter colunas mais juntas que a nuca")
	var ys := HeroHead._rows()
	var dec := true
	for i in range(1, ys.size()):
		dec = dec and ys[i] < ys[i - 1]
	_check(dec, "fatias da cabeça fora de ordem")
	for k: float in HeroHead.KEY_ROWS:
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
func _face_checks(m: ArrayMesh, id: String, a: Dictionary, face: Dictionary) -> void:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var c := HeroHead.C
	for sx: float in [-1.0, 1.0]:
		var skin_z := (c + HeroHead.face_at(0.0322 * sx, -0.003, face)).z
		var front := INF
		var count := 0
		for i in v.size():
			var p := v[i]
			if col[i].a > 0.95 and p.y > 1.6 and signf(p.x) == sx and absf(p.x) < 0.06:
				front = minf(front, p.z)
				count += 1
		_check(count > 100, "%s: olho %s sem vértices (%d)" % [id, "direito" if sx > 0 else "esquerdo", count])
		# o globo aparece entre 1 e 8 mm à frente da pele da órbita
		_check(front < skin_z - 0.001 and front > skin_z - 0.008,
			"%s: olho %s fora da órbita (frente %.4f, pele %.4f)" % [id, "direito" if sx > 0 else "esquerdo", front, skin_z])
	var nose := HeroHead.face_at(0.0, -0.035, face)
	var lip := HeroHead.face_at(0.0, -0.0552, face)
	var cheek := HeroHead.face_at(0.05, -0.035, face)
	_check(nose.z < lip.z - 0.008, "%s: o nariz não sobressai da boca (%.4f vs %.4f)" % [id, nose.z, lip.z])
	_check(nose.z < cheek.z - 0.015, "%s: o nariz não sobressai da bochecha" % id)
	var lr := HeroHead._lip_r2(0.0, -0.0552, face)
	_check(lr.x < 0.2 and HeroHead._lip_r2(0.0, -0.0638, face).y < 0.2, "%s: lábios fora do lugar" % id)
	_check(HeroHead._lip_r2(0.04, -0.0552, face).x > 1.0, "%s: boca larga demais" % id)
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
	_check(top > HeroHead.PROFILE[0][0] + 0.003, "%s: nada cobrindo o alto da cabeça (topo %.3f)" % [id, top])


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
