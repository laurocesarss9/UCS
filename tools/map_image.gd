extends Node
## Desenha o mapa visto de cima, para conferência. Dois assuntos:
##   camadas  postes, árvores, carros, objetos, pontos do mapa e personagens (MapRenderer com `debug`)
##   ruas     a malha de quem dirige (RoadNetwork): cada faixa vai do escuro (começo) ao claro (fim);
##            azul = rua, amarelo = conversão, vermelho = fechada, quadrado branco = linha de retenção
## Uso: godot --headless --path . res://tools/map_image.tscn -- <saida.png> [ruas|camadas] [px_por_metro]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "user://mapa.png"
	var subject := args[1] if args.size() > 1 else "ruas"
	var scale := float(args[2]) if args.size() > 2 else 2.0
	var layout := CityLayout.load_from_file("res://data/world/rio_fase1.json")
	var img := MapRenderer.render(layout, scale, subject == "camadas")
	if subject == "ruas":
		_streets(layout, img, scale)
	img.save_png(out_path)
	print("[mapa] %s salvo em %s (%d×%d)" % [subject, out_path, img.get_width(), img.get_height()])
	get_tree().quit()


func _streets(layout: CityLayout, img: Image, scale: float) -> void:
	var o := layout.bounds.position
	var net := layout.streets
	var put := func(p: Vector3, size: float, c: Color) -> void:
		var q := Vector2(p.x - o.x, p.z - o.y) * scale
		img.fill_rect(Rect2i(Vector2i(q - Vector2.ONE * size * 0.5), Vector2i.ONE * maxi(1, int(size))), c)
	for car in layout.cars:
		put.call(car.pos, 1.6 * scale, Color(0.55, 0.5, 0.6))
	for l in net.lanes:
		var hue := Color(0.3, 0.6, 1.0) if l.junction == null else Color(1.0, 0.8, 0.1)
		if not l.open:
			hue = Color(1.0, 0.15, 0.15)
		var s := 0.0
		while s <= l.length:
			put.call(l.at(s), 0.7 * scale, hue.darkened(0.65).lerp(hue.lightened(0.4), s / l.length))
			s += 0.5
		if l.junction == null:
			put.call(l.at(l.length), 1.6 * scale, Color.WHITE)
	for j in net.junctions:
		put.call(j.center, 2.0 * scale, Color(0.2, 1.0, 0.3) if j.lights else Color.WHITE)
	var turns := net.lanes.filter(func(l: RoadNetwork.Lane) -> bool: return l.junction != null).size()
	print("[mapa] %d faixas, %d conversões, %d cruzamentos (%d com sinal), %.1f km abertos, %d fechadas" % [net.lanes.size() - turns, turns,
		net.junctions.size(), net.junctions.filter(func(j: RoadNetwork.Junction) -> bool: return j.lights).size(), net.open_length() / 1000.0,
		net.lanes.filter(func(l: RoadNetwork.Lane) -> bool: return not l.open).size()])
