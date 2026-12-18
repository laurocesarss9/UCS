extends Node
## Diagnóstico: verifica as malhas dos personagens (AABB, vértices inválidos).


func _ready() -> void:
	var data: Variant = Util.load_json("res://data/narrative/characters.json")
	for id: String in (data as Dictionary).get("characters", {}).keys():
		var a := Appearance.for_character(id)
		var m := HumanoidMesh.get_mesh(a)
		var bad := 0
		var verts := 0
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			verts += v.size()
			for p in v:
				if not p.is_finite():
					bad += 1
		print("%-10s superfícies=%d vértices=%d inválidos=%d aabb=%s extras=%s" % [id, m.get_surface_count(), verts, bad, str(m.get_aabb()), str(a.get("extras", []))])
	get_tree().quit()
