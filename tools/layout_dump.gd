extends Node
## Impressão digital do mapa: escreve tudo o que sai do layout (ruas, quadras, lotes, mobiliário, lojas, faixas,
## moradores) em linhas de texto, uma por coisa. Comparar dois arquivos mostra o que uma mudança mexeu:
##   godot --headless --path . res://tools/layout_dump.tscn -- <saida.txt>
##   comm -3 <(sort antes.txt) <(sort depois.txt)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if not args.is_empty() else "user://layout.txt"
	var l := CityLayout.load_from_file(World.MAP_PATH)
	var f := FileAccess.open(path, FileAccess.WRITE)
	for name: String in ["roads", "avenue", "blocks", "lots", "lamps", "trees", "props", "cars", "walls", "signs", "shops",
			"crossings", "walk_loops", "solids", "ambient_spots", "pois", "npcs", "evidence", "map_labels"]:
		for e: Variant in l.get(name):
			f.store_line(name + " " + _text(e))
	for h in l.favela.houses:
		f.store_line("house " + _text(h))
	for a: String in l.anchors:
		f.store_line("anchor " + a + " " + _text(l.anchors[a]))
	for j in l.streets.junctions:
		f.store_line("junction %s luz=%s" % [_text(j.rect), j.lights])
	for n in l.streets.lanes:
		f.store_line("lane %s aberta=%s cega=%s pts=%s" % [n.junction != null, n.open, n.blind, _text(n.pts)])
	for line in l.bus.lines:
		f.store_line("bus %s %.1f m, %d pontos" % [line.id, line.length, line.stops.size()])
	for st in l.bus.stops:
		f.store_line("stop " + _text(st.pos))
	var c := l.citizens
	for p in c.people:
		var plan := ""
		for seg: Array in p.plan:
			plan += "[%.2f %.2f %d %s]" % [seg[0], seg[1], seg[2], _text(c.places[int(seg[3])].pos)]
		f.store_line("person %s %s %s casa=%s %s" % [p.seed, p.group, p.profile, _text(c.places[int(p.home)].pos), plan])
	f.close()
	print("[layout_dump] ", ProjectSettings.globalize_path(path))
	get_tree().quit()


func _text(v: Variant) -> String:
	match typeof(v):
		TYPE_FLOAT:
			return "%.3f" % v
		TYPE_VECTOR2:
			return "(%.2f %.2f)" % [v.x, v.y]
		TYPE_VECTOR3:
			return "(%.2f %.2f %.2f)" % [v.x, v.y, v.z]
		TYPE_RECT2:
			return "R(%.2f %.2f %.2f %.2f)" % [v.position.x, v.position.y, v.size.x, v.size.y]
		TYPE_COLOR:
			return "#" + (v as Color).to_html()
		TYPE_TRANSFORM3D:
			return _text(v.origin) + _text(v.basis.z)
		TYPE_DICTIONARY:
			var out := "{"
			for k: Variant in v:
				if not (str(k) in ["index", "block", "lot", "shop_index", "lot_index", "junction", "region"]):       # posições nas listas, que podem andar
					out += "%s:%s " % [k, _text(v[k])]
			return out + "}"
		TYPE_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
			var out := "["
			for e: Variant in v:
				out += _text(e) + " "
			return out + "]"
		TYPE_OBJECT:
			return "<%s>" % (v as Object).get_class()
	return str(v)
