extends Node
## Ferramenta: imprime dados do layout (quadras especiais, alturas) para roteirizar cinemáticas.

func _ready() -> void:
	var layout := CityLayout.load_from_file("res://data/world/rio_fase1.json")
	for b in layout.blocks:
		if str(b.get("special", "")) != "":
			print("block ", b.special, " rect=", b.rect, " inner=", b.get("inner"))
	var pts := {"spawn": Vector2(-252, -205), "pacheco": Vector2(-246, -213), "loja": Vector2(-178, 20),
		"rosa": Vector2(-176, 19.8), "nonato": Vector2(-128.7, 20.3), "mochila": Vector2(-112.3, 20.4),
		"entrada": Vector2(100.5, -64), "assoc": Vector2(104, -81.5), "diego_porta": Vector2(134.9, -153.5),
		"diego": Vector2(141.6, -155.2), "viatura": Vector2(93.2, -44), "mirante": Vector2(212, -237),
		"upa": Vector2(-405, 106), "arcos": Vector2(-150, -400), "posto5": Vector2(-40, 252)}
	for k: String in pts:
		var p: Vector2 = pts[k]
		print(k, " surf=", snappedf(layout.surface_height(p.x, p.y), 0.01), " terr=", snappedf(layout.terrain.height(p.x, p.y), 0.01),
			" district=", layout.district_at(p.x, p.y).get("id", ""))
	for x in range(40, 260, 20):
		var row := ""
		for z in range(-20, -280, -20):
			row += "%6.1f" % layout.terrain.height(x, z)
		print("x=", x, " ", row)
	for path in layout.favela.paths:
		var pp: PackedVector3Array = path.points
		print("path ", path.name, " main=", path.main, " n=", pp.size(), " start=", pp[0], " end=", pp[pp.size() - 1])
	print("coast ", layout.coast)
	get_tree().quit()
