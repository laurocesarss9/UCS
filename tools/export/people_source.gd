class_name PeopleSource
extends RefCounted
## Gente e movimento para o pipeline: as malhas do HumanoidMesh com o esqueleto de 30 ossos, e os movimentos do HumanoidRig
## amostrados quadro a quadro (no jogo eles são conta, não arquivo). O que construir está na `receita` da ficha:
##   {"de": "personagem"}                  aparência de data/narrative/characters.json, pelo ID
##   {"de": "figurante", "semente": n, "bairro": …}   pessoa sorteada como as da calçada
##   {"de": "manequim"}                    corpo neutro
##   {"de": "movimento", "speed" | "pose" | "arms" …, "seconds": s}
## No arquivo, a pose de repouso é em T, a que a Unity, o Mixamo e os artistas esperam; no jogo, os braços repousam ao longo
## do corpo. A troca é exata: com os braços de volta para baixo, cada vértice cai onde o jogo o põe. Os ossos nascem sem giro.

const FAMILY := "gente"
const FPS := 30
## Material e aspereza de cada classe de vértice, na ordem e com os limites de shaders/character.gdshader.
const LOOKS := [["pele", 0.58], ["tecido", 0.82], ["camuflado", 0.88], ["couro", 0.45], ["cabelo", 0.55], ["olhos", 0.1]]
const SETTLE := 1.5                     # tempo para a pose assentar antes de gravar (s)
const JOIN := 6                         # quadros em que o fim do movimento se acerta com o começo
const ARMS := {HumanoidMesh.UARM_L: -1.0, HumanoidMesh.LARM_L: -1.0, HumanoidMesh.HAND_L: -1.0,
	HumanoidMesh.UARM_R: 1.0, HumanoidMesh.LARM_R: 1.0, HumanoidMesh.HAND_R: 1.0}      # osso do braço → lado


class SkinSorter:
	extends ResourceModel.Sorter

	func sort(a: Array, t: Vector3i) -> bool:
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var kinds := [PeopleSource.kind_of(c[t.x].a), PeopleSource.kind_of(c[t.y].a), PeopleSource.kind_of(c[t.z].a)]
		kinds.sort()                            # a do meio é a que aparece duas vezes, quando alguma aparece
		material = PeopleSource.LOOKS[kinds[1]][0]
		for k in 3:                             # posição na pose de repouso: serve de desenho para o pano e o camuflado
			uv[k] = (a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[t[k]]
			uv2[k] = (a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[t[k]]
		return true

	func color_at(c: Color) -> Color:
		return Color(c.r, c.g, c.b).srgb_to_linear()


static func build(card: Dictionary, category: String, parent: Node) -> ResourceModel:
	var out := ResourceModel.new(card.id, category)
	var recipe: Dictionary = card.receita
	out.skeleton = true
	if String(recipe.de) == "movimento":
		_body(out, _mannequin(), 0)
		out.clip = _sample(recipe, parent)
		out.extra = {"segundos": snappedf(out.clip.seconds, 0.001), "quadros": out.clip.frames, "velocidade": snappedf(out.clip.speed, 0.001),
			"ciclo": recipe.get("arms", "") != "reload"}       # recarregar acontece uma vez; o resto emenda e repete
		return out
	var look := _look(card.id, recipe)
	_body(out, look, 0)
	if bool(look.get("hero", false)):               # de longe, a versão simples da mesma pessoa
		var simple := look.duplicate()
		simple.hero = false
		_body(out, simple, 1)
	out.extra = {"escala": snappedf(float(look.height), 0.001), "ossos": HumanoidMesh.BONES.size()}
	return out


## Posição em LOOKS: 0 a 0,1 é pele, daí de 0,2 em 0,2.
static func kind_of(alpha: float) -> int:
	return clampi(floori((alpha + 0.1) / 0.2), 0, LOOKS.size() - 1)


static func _look(id: String, recipe: Dictionary) -> Dictionary:
	match String(recipe.de):
		"personagem":
			return Appearance.for_character(id)
		"figurante":
			var rng := RandomNumberGenerator.new()
			rng.seed = int(recipe.semente)
			return Appearance.random(rng, String(recipe.get("bairro", "")))
	return _mannequin()


static func _mannequin() -> Dictionary:
	return Appearance.from_dict({"skin": "#A9B0B6", "hair": "bald", "top": "#8A949D", "bottom": "#6B7680", "shoes": "#4C555D"})


static func _body(out: ResourceModel, look: Dictionary, lod: int) -> void:
	var arrays := HumanoidMesh.build(look).surface_get_arrays(0)
	_open_arms(arrays)
	out.add(out.piece("%s_corpo_LOD%d" % [out.id, lod]), arrays, SkinSorter.new())


# ------------------------------------------------------------------ pose em T

## Giro que leva um osso do braço para baixo até a horizontal (identidade para os outros).
static func arm_turn(bone: int) -> Quaternion:
	return Quaternion(Vector3.BACK, float(ARMS.get(bone, 0.0)) * PI * 0.5)


static func _shoulder(side: float) -> Vector3:
	var at := Vector3.ZERO
	var b := HumanoidMesh.UARM_L if side < 0.0 else HumanoidMesh.UARM_R
	while b >= 0:
		at += HumanoidMesh.BONES[b][2]
		b = int(HumanoidMesh.BONES[b][1])
	return at


## Abre os braços da malha. Perto do ombro o vértice é de dois ossos: desfaz-se a mistura dos dois, e não só o giro.
static func _open_arms(arrays: Array) -> void:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	for i in v.size():
		var arm := 0.0
		var side := 0.0
		for k in 4:
			if ARMS.has(bones[i * 4 + k]):
				arm += weights[i * 4 + k]
				side = ARMS[bones[i * 4 + k]]
			elif weights[i * 4 + k] <= 0.0:
				bones[i * 4 + k] = 0                 # o glTF pede osso zero onde não há peso
		if arm <= 0.0:
			continue
		var down := Basis(Quaternion(Vector3.BACK, -side * PI * 0.5))
		var mix := Basis(Vector3.RIGHT.lerp(down.x, arm), Vector3.UP.lerp(down.y, arm), Vector3.BACK.lerp(down.z, arm))
		var pivot := _shoulder(side)
		var back := mix.inverse()
		v[i] = back * (v[i] - (pivot - down * pivot) * arm)
		n[i] = (back * n[i]).normalized()
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_BONES] = bones


# ------------------------------------------------------------------ movimento

## {bones: [nome], rotations: [[Quaternion por quadro] por osso], hips: [Vector3 por quadro], frames, seconds}. Só o corpo: o
## rosto fica em repouso, para a engine animar por cima.
static func _sample(recipe: Dictionary, parent: Node) -> Dictionary:
	seed(1)
	var rig := HumanoidRig.new()
	rig.setup(_mannequin())
	parent.add_child(rig)
	rig.set_process(false)
	rig.speed = float(recipe.get("speed", 0.0))
	rig.crouch = float(recipe.get("crouch", 0.0))
	rig.airborne = bool(recipe.get("airborne", false))
	rig.pose = String(recipe.get("pose", "idle"))
	rig.arms = String(recipe.get("arms", ""))
	var side: Array = recipe.get("strafe", [0, 1])
	rig.strafe = Vector2(side[0], side[1])
	rig.lean = float(recipe.get("lean", 0.0))
	var dt := 1.0 / FPS
	for k in int(SETTLE * FPS):
		rig.step(dt)
	var seconds := float(recipe.get("seconds", 0.0))
	if rig.speed > 0.05:                            # um ciclo inteiro, dos dois pés
		var before := rig.walk_phase()
		var frames := 0
		var travelled := 0.0
		while travelled < 0.999 and frames < 200:
			rig.step(dt * 0.25)
			travelled += absf(angle_difference(before * TAU, rig.walk_phase() * TAU)) / TAU
			before = rig.walk_phase()
			frames += 1
		seconds = frames * 0.25 / FPS
	var count := maxi(2, roundi(seconds * FPS))
	var step := seconds / count                     # o ciclo inteiro cabe em quadros inteiros: a velocidade muda um nada
	rig._time = 0.0
	var out := {"bones": [], "rotations": [], "hips": [], "frames": count, "seconds": float(count) / FPS,
		"speed": rig.speed * seconds * FPS / count}
	for b in HumanoidMesh.BODY_BONES:
		out.bones.append(HumanoidMesh.BONES[b][0])
		out.rotations.append([])
	for k in count + 1:
		if rig.arms == "reload":
			rig.reload_t = float(k) / count
		if rig.pose == "heave":
			rig.effort = 0.5 - 0.5 * cos(TAU * k / count)
		for b in HumanoidMesh.BODY_BONES:
			var above := int(HumanoidMesh.BONES[b][1])
			out.rotations[b].append(arm_turn(above) * rig.skeleton.get_bone_pose_rotation(b) * arm_turn(b).inverse())
		out.hips.append(rig.skeleton.get_bone_pose_position(HumanoidMesh.HIPS))
		rig.step(step)
	for k in range(count - JOIN + 1, count + 1):    # o último quadro é igual ao primeiro
		if k <= 0:
			continue
		var w := smoothstep(0.0, 1.0, float(k - (count - JOIN)) / JOIN)
		for b in HumanoidMesh.BODY_BONES:
			out.rotations[b][k] = (out.rotations[b][k] as Quaternion).slerp(out.rotations[b][0], w)
		out.hips[k] = (out.hips[k] as Vector3).lerp(out.hips[0], w)
	rig.free()
	return out


# ------------------------------------------------------------------ cena

## O esqueleto do jogo em T e já virado para +z. Os ossos continuam sem giro: só as posições mudam.
static func skeleton() -> Skeleton3D:
	var sk := HumanoidMesh.create_skeleton()
	sk.name = "Esqueleto"
	for i in sk.get_bone_count():
		var at := arm_turn(sk.get_bone_parent(i)) * sk.get_bone_rest(i).origin
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, ResourceModel.turned(at)))
	sk.reset_bone_poses()
	return sk


static func animation(clip: Dictionary, path: String) -> Animation:
	var a := Animation.new()
	a.length = clip.seconds
	a.loop_mode = Animation.LOOP_LINEAR
	var step: float = clip.seconds / clip.frames
	for b in (clip.bones as Array).size():
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, "%s:%s" % [path, clip.bones[b]])
		for k in clip.frames + 1:
			var q: Quaternion = clip.rotations[b][k]
			a.rotation_track_insert_key(t, k * step, Quaternion(-q.x, q.y, -q.z, q.w))
	var hips := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(hips, "%s:%s" % [path, clip.bones[0]])
	for k in clip.frames + 1:
		a.position_track_insert_key(hips, k * step, ResourceModel.turned(clip.hips[k]))
	return a


static func shared_materials() -> Dictionary:
	var out := {}
	for look: Array in LOOKS:
		var m := ResourceMaterials.plain(look[0], Color.WHITE, look[1], 0.0)
		m.vertex_color_use_as_albedo = true
		out[look[0]] = m
	return out
