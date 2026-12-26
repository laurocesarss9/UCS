extends Node
## Confere os arquivos que o conversor gravou para cada engine, com um leitor que não é o do Blender: o do Godot (glTF) e o
## ufbx (FBX). Para cada um, aplica a conta que o importador da engine faz e compara com o que os dados do jogo dizem: caixa,
## número de triângulos, peças, ossos e, nos movimentos, onde cada junta está ao longo do tempo. É a prova de que tamanho,
## frente e lado saem certos antes de abrir a engine.
##   godot --headless --path . res://tools/export/check_resources.tscn -- <lista.json>
## A lista vem de tools/studio/recursos.py: [{arquivo, engine, frente, min, max, triangulos, malhas, materiais, ossos, base}],
## com a caixa no espaço do jogo (metros, frente em −z). `base` é o arquivo de origem, só nos movimentos.

const SLACK := 0.004                    # diferença aceita na caixa e nas juntas (m)
const MOMENTS := 6                      # quantas vezes, ao longo do movimento, as juntas são comparadas

var _errors := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var list: Array = Util.load_json(args[0]) if not args.is_empty() else []
	for entry: Dictionary in list:
		var problems := _check(entry)
		if not problems.is_empty():
			_errors += 1
			print("[confere] ERRO %s: %s" % [entry.arquivo, "; ".join(problems)])
	print("[confere] %d arquivos, %d com erro" % [list.size(), _errors])
	get_tree().quit(1 if _errors > 0 or list.is_empty() else 0)


## O que a engine faz com um ponto do arquivo (já em metros, y para cima, como o Godot o lê).
static func in_engine(engine: String, p: Vector3) -> Vector3:
	match engine:
		"unity":
			return Vector3(-p.x, p.y, p.z)              # troca a mão invertendo o x
		"unreal":
			return Vector3(p.x, p.z, p.y) * 100.0       # z para cima, em centímetros
	return p


## Onde um ponto do jogo tem de cair em cada engine (a tabela da seção 5 de Documentation/CROSS_PLATFORM.md). Na Unreal,
## gente olha para +y, como o manequim dela; o resto, para +x.
static func from_game(engine: String, p: Vector3, front: String = "") -> Vector3:
	match engine:
		"unity":
			return Vector3(p.x, p.y, -p.z)
		"unreal":
			return (Vector3(-p.x, -p.z, p.y) if front == "y" else Vector3(-p.z, p.x, p.y)) * 100.0
	return p


func _check(e: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var root := _open(String(e.arquivo))
	if root == null:
		out.append("não abriu")
		return out
	var engine := String(e.engine)
	var front := String(e.get("frente", ""))
	var scale := 100.0 if engine == "unreal" else 1.0
	var got := {"box": AABB(), "first": true, "triangles": 0, "meshes": [] as Array[String],
		"materials": {}, "bones": [] as Array[String], "crooked": ""}
	_walk(root, Transform3D.IDENTITY, engine, got)
	if e.has("base"):
		_compare_joints(root, e, scale, out)
	else:
		var want := AABB(from_game(engine, Util.vec3(e.min), front), Vector3.ZERO).expand(from_game(engine, Util.vec3(e.max), front))
		var box: AABB = got.box
		if box.position.distance_to(want.position) > SLACK * scale or box.end.distance_to(want.end) > SLACK * scale:
			out.append("caixa %s a %s, devia ser %s a %s" % [box.position, box.end, want.position, want.end])
	root.free()
	if got.crooked != "":
		out.append("a pose de repouso não bate com a da malha em " + got.crooked)
	if int(got.triangles) != int(e.triangulos):
		out.append("%d triângulos, deviam ser %d" % [got.triangles, e.triangulos])
	for name: String in e.get("malhas", []):
		if not (got.meshes as Array).has(name):
			out.append("falta a malha " + name)
	var names: Array = got.materials.keys()             # é pelo nome que a engine troca cada um pelo dela
	names.sort()
	if names != e.get("materiais", names):
		out.append("materiais %s, deviam ser %s" % [names, e.materiais])
	for name: String in e.get("ossos", []):
		if not (got.bones as Array).has(name):
			out.append("falta o osso " + name)
	return out


func _open(path: String) -> Node:
	var doc: GLTFDocument = FBXDocument.new() if path.ends_with(".fbx") else GLTFDocument.new()
	var state: GLTFState = FBXState.new() if path.ends_with(".fbx") else GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		return null
	return doc.generate_scene(state)


func _walk(n: Node, at: Transform3D, engine: String, got: Dictionary) -> void:
	var here := at * (n as Node3D).transform if n is Node3D else at
	if n is Skeleton3D:
		for i in (n as Skeleton3D).get_bone_count():
			got.bones.append((n as Skeleton3D).get_bone_name(i))
	if n is MeshInstance3D:
		got.meshes.append(String(n.name))
		if not ResourceModel.is_collision(String(n.name)):
			var xf := here
			if n.skin != null:
				xf = _bind(n, got)
			var mesh: ArrayMesh = n.mesh
			for s in mesh.get_surface_count():
				var material := mesh.surface_get_material(s)
				got.materials[material.resource_name if material != null else "(nenhum)"] = true
				var arrays := mesh.surface_get_arrays(s)
				got.triangles += ResourceModel.indices_of(arrays).size() / 3
				if "_LOD" in n.name and not String(n.name).ends_with("_LOD0"):
					continue
				for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
					var p := in_engine(engine, xf * v)
					got.box = AABB(p, Vector3.ZERO) if got.first else (got.box as AABB).expand(p)
					got.first = false
	for c in n.get_children():
		_walk(c, here, engine, got)


## Onde o esqueleto em repouso põe a malha. Todos os ossos têm de concordar: se um discorda, o corpo entorta na engine.
static func _bind(mi: MeshInstance3D, got: Dictionary) -> Transform3D:
	var sk := mi.get_node(mi.skeleton) as Skeleton3D
	var at := _world(sk)
	var first := Transform3D.IDENTITY
	for i in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(i)
		if bone < 0:
			bone = sk.find_bone(mi.skin.get_bind_name(i))
		var here := at * sk.get_bone_global_rest(bone) * mi.skin.get_bind_pose(i)
		if i == 0:
			first = here
		elif (here * Vector3(0.1, 1.0, 0.1)).distance_to(first * Vector3(0.1, 1.0, 0.1)) > SLACK:
			got.crooked = sk.get_bone_name(bone)
	return first


static func _world(n: Node) -> Transform3D:
	var at := Transform3D.IDENTITY
	while n is Node3D:
		at = (n as Node3D).transform * at
		n = n.get_parent()
	return at


# ------------------------------------------------------------------ movimento

func _compare_joints(root: Node, e: Dictionary, scale: float, out: Array[String]) -> void:
	var base := _open(String(e.base))
	if base == null:
		out.append("a base não abriu")
		return
	var ours := _clip(base)
	var theirs := _clip(root)
	if ours == null or theirs == null:
		out.append("sem movimento")
	elif absf(ours.length - theirs.length) > 0.5 / PeopleSource.FPS:
		out.append("dura %.3f s, devia durar %.3f s" % [theirs.length, ours.length])
	else:
		var worst := 0.0
		var where := ""
		for k in MOMENTS:
			var t := ours.length * k / (MOMENTS - 1)
			var want := _joints(base, ours, t)
			var got := _joints(root, theirs, t)
			for bone: String in want:
				if not got.has(bone):
					continue                    # a falta de osso é conferida à parte
				var p := from_game(e.engine, ResourceModel.turned(want[bone]), String(e.get("frente", "")))
				var d := p.distance_to(in_engine(e.engine, got[bone]))
				if d > worst:
					worst = d
					where = "%s aos %.2f s" % [bone, t]
		if worst > SLACK * scale:
			out.append("a junta %s está a %.3f do lugar" % [where, worst / scale])
	base.free()


static func _clip(root: Node) -> Animation:
	for p: AnimationPlayer in root.find_children("*", "AnimationPlayer", true, false):
		for name in p.get_animation_list():
			return p.get_animation(name)
	return null


## Posição de cada osso num instante do movimento, sem precisar pôr a cena para rodar.
static func _joints(root: Node, clip: Animation, t: float) -> Dictionary:
	var sk := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var at := _world(sk)
	var pose: Array[Transform3D] = []
	for i in sk.get_bone_count():
		pose.append(sk.get_bone_rest(i))
	for k in clip.get_track_count():
		var bone := sk.find_bone(clip.track_get_path(k).get_concatenated_subnames())
		if bone < 0:
			continue
		match clip.track_get_type(k):
			Animation.TYPE_POSITION_3D:
				pose[bone].origin = clip.position_track_interpolate(k, t)
			Animation.TYPE_ROTATION_3D:
				pose[bone].basis = Basis(clip.rotation_track_interpolate(k, t))
	var out := {}
	for i in sk.get_bone_count():
		var above := sk.get_bone_parent(i)
		if above >= 0:                          # o pai vem sempre antes do filho
			pose[i] = pose[above] * pose[i]
		out[sk.get_bone_name(i)] = at * pose[i].origin
	return out
