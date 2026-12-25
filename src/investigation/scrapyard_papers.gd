class_name ScrapyardPapers
extends EvidenceModels
## Os papéis do caso "Dois Pesos" (Capítulo 1, parte 2): do ferro-velho, o livro de pesagem, o talão de saída e o bloco
## do telefone; da base, a cautela da viatura e a folha das três horas. Desenhados com as peças de EvidenceModels, que
## os entrega por nome (`build`, `build_close`).

const LEAF := Color(0.91, 0.88, 0.78, Materials.K_MATTE)
const RULE := Color(0.7, 0.72, 0.72, Materials.K_MATTE)
const BROWN := Color(0.42, 0.2, 0.12)
const PENCIL := Color(0.3, 0.3, 0.32)
const STEEL := Color(0.62, 0.63, 0.65, Materials.K_METAL)
## Livro: à esquerda, o que entrou, com o peso da balança e o da nota; à direita, quem deve.
const WEIGHED := [["03", "lote 14", "42", "12"], ["04", "motor", "1.220", "640"], ["07", "fio de cobre", "410", "180"], ["09", "lataria", "2.300", "1.100"],
	["11", "roda e pneu", "760", "300"], ["14", "fio de cobre", "356", "90"], ["16", "bateria", "528", "210"], ["17", "motor", "1.040", "512"]]
const OWED := [["Diego S.", "60", "6 na caixa"], ["Bira M.", "180", "gerência"], ["Jussara", "25", "faxina"], ["Naldo", "90", "frete"],
	["Cauê C.", "38", "bota, almoço"]]
const BOOK_ROW := 0.0275
const STUBS := ["09", "10", "11", "12", "13", "14"]


# ------------------------------------------------------------------ versões do mundo

static func on_desk(mb: MeshBuilder, model: String) -> void:
	match model:
		"weigh_book":
			mb.add_box(Vector3(-0.24, 0.0, -0.168), Vector3(0.24, 0.008, 0.168), Color(0.11, 0.2, 0.17, Materials.K_MATTE))
			for s: float in [-1.0, 1.0]:
				var x0 := minf(s * 0.007, s * 0.228)
				mb.add_box(Vector3(x0, 0.008, -0.158), Vector3(x0 + 0.221, 0.028, 0.158), LEAF)
				for k in 9:
					var z := -0.118 + k * BOOK_ROW
					mb.add_box(Vector3(x0 + 0.014, 0.028, z), Vector3(x0 + 0.075 + 0.016 * (k * 5 % 3), 0.0286, z + 0.006), _matte(INK))
					mb.add_box(Vector3(x0 + 0.13, 0.028, z), Vector3(x0 + 0.155, 0.0286, z + 0.006), _matte(INK))
					mb.add_box(Vector3(x0 + 0.175, 0.028, z), Vector3(x0 + 0.198, 0.0286, z + 0.006), _matte(PEN_RED if s > 0.0 and k == 7 else INK))
			mb.add_cylinder(Vector3(-0.2, 0.028, 0.132), 0.0145, 0.0125, 0.03, 12, Color(0.78, 0.6, 0.26, Materials.K_METAL))
		"receipt_pad":
			mb.add_box(Vector3(-0.085, 0.0, -0.054), Vector3(0.127, 0.013, 0.054), PAPER)
			mb.add_box(Vector3(-0.087, 0.0, -0.055), Vector3(-0.073, 0.0138, 0.055), Color(0.62, 0.14, 0.12, Materials.K_PLASTIC))
			mb.add_box(Vector3(-0.018, 0.013, -0.043), Vector3(0.045, 0.0136, -0.036), Color(0.13, 0.14, 0.17, Materials.K_MATTE))
			for k in 3:
				mb.add_box(Vector3(-0.018, 0.013, -0.018 + k * 0.016), Vector3(0.05, 0.0135, -0.017 + k * 0.016), Color(0.6, 0.62, 0.66, Materials.K_MATTE))
			mb.add_cylinder(Vector3(0.092, 0.0128, -0.004), 0.03, 0.03, 0.001, 18, _matte(STAMP))
			mb.add_cylinder(Vector3(0.092, 0.013, -0.004), 0.0275, 0.0275, 0.0012, 18, PAPER)
			mb.add_box(Vector3(0.072, 0.0135, -0.007), Vector3(0.112, 0.0145, -0.001), _matte(STAMP))
		"phone_pad":
			mb.add_box(Vector3(-0.046, 0.0, -0.066), Vector3(0.046, 0.011, 0.066), PAPER)
			mb.add_box(Vector3(-0.046, 0.0, -0.07), Vector3(0.046, 0.015, -0.06), STEEL)
			for k in 3:
				mb.add_box(Vector3(-0.034, 0.011, -0.04 + k * 0.022), Vector3(0.012 + 0.012 * (k % 2), 0.0118, -0.034 + k * 0.022), _matte(INK))
			mb.add_tube(Vector3(0.06, 0.006, -0.05), Vector3(0.066, 0.006, 0.085), 0.0045, 0.0038, 6, Color(0.1, 0.1, 0.12, Materials.K_PLASTIC))


## Versão de perto, para o exame.
static func close(model: String) -> Node3D:
	match model:
		"weigh_book":
			return _close_book()
		"receipt_pad":
			return _close_pad()
		"phone_pad":
			return _close_phone()
		"slip":
			return _close_slip()
		"hour_sheet":
			return _close_hours()
	return null


# ------------------------------------------------------------------ livro de pesagem

static func _close_book() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var cloth := Color(0.1, 0.19, 0.16, Materials.K_MATTE)
	var leather := Color(0.34, 0.16, 0.1, Materials.K_PLASTIC)
	var top := 0.0282
	for s: float in [-1.0, 1.0]:
		mb.add_rounded_box(_at(Vector3(0.1215 * s, 0.004, 0)), Vector3(0.237, 0.008, 0.336), 0.003, cloth, 3)
		for z: float in [-1.0, 1.0]:
			mb.add_rounded_box(_at(Vector3(0.2275 * s, 0.0042, 0.1555 * z)), Vector3(0.03, 0.0096, 0.03), 0.003, leather, 3)
		for k in 9:
			mb.add_rounded_box(_at(Vector3(s * (0.1225 - k * 0.0006), 0.0095 + k * 0.0022, 0.0005 * (k * 5 % 3))), Vector3(0.2115 - k * 0.0012, 0.0022, 0.318 - k * 0.0006), 0.001,
				LEAF.darkened(0.05 * (k % 2)), 2)
		# a folha desce para a costura
		for k in 7:
			var a := Vector3(s * 0.0185 * k / 7.0, 0, 0)
			var b := Vector3(s * 0.0185 * (k + 1) / 7.0, 0, 0)
			a.y = top - 0.0145 * pow(1.0 - k / 7.0, 2.2)
			b.y = top - 0.0145 * pow(1.0 - (k + 1) / 7.0, 2.2)
			var n := Vector3(-(b.y - a.y) * s, absf(b.x - a.x), 0).normalized()
			var p := a if s > 0.0 else b
			var q := b if s > 0.0 else a
			var h := Vector3(0, 0, 0.1565)
			mb.add_quad(p + h, q + h, q - h, p - h, n, LEAF.darkened(0.3 * pow(1.0 - k / 7.0, 1.6)), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, Vector2.ZERO)
	mb.add_rounded_box(_at(Vector3(0, 0.003, 0)), Vector3(0.03, 0.006, 0.337), 0.0028, leather, 3)
	# fitilho e o peso de latão que segura a página
	_ribbon(mb, [Vector3(0.004, 0.0158, -0.15), Vector3(0.006, 0.0163, 0.0), Vector3(0.003, 0.0163, 0.1), Vector3(0.012, 0.012, 0.186)], 0.007, 0.0008, Color(0.62, 0.1, 0.1, Materials.K_MATTE))
	mb.add_lathe(_at(Vector3(-0.196, top, 0.128)), [Vector2(0.0, 0.0), Vector2(0.0135, 0.0), Vector2(0.0145, 0.0018), Vector2(0.0145, 0.02), Vector2(0.0125, 0.0226), Vector2(0.0052, 0.0236),
		Vector2(0.004, 0.0265), Vector2(0.0064, 0.0298), Vector2(0.0056, 0.0334), Vector2(0.0, 0.0346)], 28, Color(0.78, 0.6, 0.26, Materials.K_METAL))
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Livro"))
	var size := Vector2(0.205, 0.312)
	var left := _sheet(root, "Entradas", Vector3(-0.1212, top + 0.0005, 0), Vector3.UP, size, LEAF)
	var right := _sheet(root, "Fiado", Vector3(0.1212, top + 0.0005, 0), Vector3.UP, size, LEAF)
	for page: Node3D in [left, right]:
		for k in 11:
			_patch(page, Vector2(0, 0.1145 - k * BOOK_ROW), Vector2(0.194, 0.0004), RULE)
	_print(left, "ENTRADAS", Vector2(-0.066, 0.138), 0.0105, BROWN)
	_print(right, "FIADO", Vector2(-0.078, 0.138), 0.0105, BROWN)
	var cols := [-0.088, -0.045, 0.024, 0.074]
	for c in 4:
		_print(left, ["DIA", "CARGA", "BALANÇA", "NOTA"][c], Vector2(cols[c], 0.122), 0.007, BROWN)
	for x: float in [0.0, 0.05]:
		_patch(left, Vector2(x, 0.0055), Vector2(0.0005, 0.234), RULE)
	for i in WEIGHED.size():
		for c in 4:
			_write(left, str(WEIGHED[i][c]), Vector2(cols[c], 0.1 - i * BOOK_ROW), 0.0118, INK, 0.2)
	_disc(left, Vector2(0.082, -0.132), Vector2(0.0105, 0.0135), LEAF.darkened(0.07))
	var owe := [-0.064, 0.004, 0.06]
	for c in 3:
		_print(right, ["NOME", "QUILO", "PAGA COM"][c], Vector2(owe[c], 0.122), 0.007, BROWN)
	for i in OWED.size():
		for c in 3:
			_write(right, str(OWED[i][c]), Vector2(owe[c], 0.1 - i * BOOK_ROW), 0.0118, INK, 0.2)
	# os antigos, embaixo, de outra caneta: o tempo já comeu a tinta
	var old := Color(0.4, 0.38, 0.4)
	_print(right, "ANTIGOS", Vector2(-0.076, 0.1 - 5.5 * BOOK_ROW), 0.0075, BROWN)
	for i in 2:
		for c in 3:
			_write(right, str([["Nilton P.", "120", "quitou"], ["Caio V.", "340", ""]][i][c]), Vector2(owe[c], 0.1 - (6.5 + i) * BOOK_ROW), 0.0118, old, 0.2)
	var last := 0.1 - 7.5 * BOOK_ROW
	_write(right, "repassado à Firma", Vector2(0.0595, last), 0.0104, PEN_RED, 0.22)
	_stroke(right, Vector2(0.027, last - 0.0082), Vector2(0.091, last - 0.0074), 0.0009, PEN_RED)
	_disc(right, Vector2(-0.086, last - 0.02), Vector2(0.012, 0.009), LEAF.darkened(0.06))
	return _with_points(root, {
		"dois_pesos": [Vector3(-0.0712, top + 0.004, -0.1385), Vector3.UP, Vector3(-0.0722, top + 0.004, -0.0045), Vector2(0.052, 0.13)],
		"gente": [Vector3(0.2115, top + 0.004, -0.1385), Vector3.UP, Vector3(0.1212, top + 0.004, -0.045), Vector2(0.102, 0.072)],
		"caio": [Vector3(0.2115, top + 0.004, 0.0785), Vector3.UP, Vector3(0.1192, top + 0.004, 0.0 - last), Vector2(0.102, 0.0135)],
	})


# ------------------------------------------------------------------ talão de saída

## Talão com o próximo termo já carimbado e assinado, um solto por baixo e os canhotos do que já saiu, num clipe.
static func _close_pad() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	mb.add_rounded_box(_at(Vector3(0.021, 0.0015, 0)), Vector3(0.214, 0.003, 0.11), 0.001, Color(0.52, 0.43, 0.32, Materials.K_MATTE), 2)
	for k in 8:
		mb.add_rounded_box(_at(Vector3(0.021 + 0.0004 * (k * 3 % 4), 0.0036 + k * 0.0012, 0.0004 * (k * 5 % 3))), Vector3(0.21, 0.0012, 0.105), 0.0005, PAPER.darkened(0.04 * (k % 2)), 2)
	mb.add_rounded_box(_at(Vector3(-0.0795, 0.0068, 0)), Vector3(0.014, 0.0146, 0.111), 0.002, Color(0.6, 0.13, 0.11, Materials.K_PLASTIC), 3)
	for z: float in [-0.032, 0.032]:
		mb.add_rounded_box(_at(Vector3(-0.0795, 0.0143, z)), Vector3(0.0012, 0.0012, 0.012), 0.0005, STEEL, 2)
	# clipe dos canhotos
	_wire(mb, [Vector3(-0.1535, 0.0075, -0.03), Vector3(-0.128, 0.0076, -0.03), Vector3(-0.128, 0.0076, -0.022), Vector3(-0.1535, 0.0075, -0.022)], 0.0006, STEEL)
	_wire(mb, [Vector3(-0.1535, 0.0075, -0.022), Vector3(-0.163, 0.0075, -0.022), Vector3(-0.163, 0.0075, -0.028), Vector3(-0.1535, 0.0075, -0.028)], 0.0006, STEEL)
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Talao"))
	var ink := Color(0.13, 0.14, 0.17)
	var loose := _sheet(root, "Solto", Vector3(0.082, 0.0006, 0.047), Vector3.UP, Vector2(0.157, 0.104), PAPER, 0.16)
	_fill_term(loose, ink)
	var stub := _sheet(root, "Canhoto", Vector3(-0.0505, 0.0138, 0), Vector3.UP, Vector2(0.041, 0.104), PAPER)
	for k in 3:
		_print(stub, ["LOTE", "DATA", "PARA"][k], Vector2(-0.0105, 0.034 - k * 0.028), 0.0048, ink)
		_patch(stub, Vector2(0, 0.022 - k * 0.028), Vector2(0.034, 0.0005), RULE)
	var main := _sheet(root, "Termo", Vector3(0.0485, 0.0138, 0), Vector3.UP, Vector2(0.157, 0.104), PAPER)
	for k in 26:
		_patch(main, Vector2(-0.0782, 0.05 - k * 0.004), Vector2(0.0006, 0.0022), Color(0.62, 0.62, 0.6, Materials.K_MATTE))
	_fill_term(main, ink)
	for k in STUBS.size():
		var s := _sheet(root, "Lote" + STUBS[k], Vector3(-0.128 + 0.0012 * (k * 5 % 3), 0.0006 + k * 0.0012, -0.036 + k * 0.0105), Vector3.UP, Vector2(0.058, 0.03), PAPER, 0.03 * (float(k * 5 % 4) - 1.5))
		_write(s, "lote " + STUBS[k], Vector2(0.004, 0.0098), 0.0074, INK, 0.2)
		if k == STUBS.size() - 1:
			_write(s, "212 ap.", Vector2(0.004, -0.0025), 0.0068, INK, 0.2)
	return _with_points(root, {
		"em_branco": [Vector3(0.049, 0.0175, -0.0045), Vector3.UP, Vector3(0.0135, 0.0175, -0.0075), Vector2(0.045, 0.024)],
		"borrao": [Vector3(-0.0205, 0.0175, 0.0455), Vector3.UP, Vector3(0.0325, 0.0175, 0.033), Vector2(0.049, 0.0135)],
		"canhotos": [Vector3(-0.128, 0.0105, 0.041), Vector3.UP, Vector3(-0.128, 0.0105, -0.009), Vector2(0.034, 0.045)],
	})


## Termo de saída em branco, mas já com o carimbo e a assinatura do depósito.
static func _fill_term(s: Node3D, ink: Color) -> void:
	_print(s, "TERMO DE SAÍDA", Vector2(-0.034, 0.0405), 0.0086, ink)
	_patch(s, Vector2(0, 0.0335), Vector2(0.142, 0.0007), _matte(ink))
	for k in 3:
		var y := 0.021 - k * 0.0155
		_print(s, ["LOTE", "Destino", "Data"][k], Vector2(-0.0625, y), 0.0056, ink)
		_patch(s, Vector2(-0.024, y - 0.0032), Vector2(0.052, 0.0005), RULE)
	_depot_stamp(s, Vector2(0.0445, 0.0035), -0.12, "", 0.6)
	_depot_signature(s, Vector2(-0.019, -0.0315), 0.62)
	_patch(s, Vector2(-0.019, -0.0405), Vector2(0.088, 0.0005), RULE)
	_print(s, "Responsável", Vector2(-0.019, -0.0455), 0.0046, ink)


# ------------------------------------------------------------------ bloco do telefone

static func _close_phone() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	mb.add_rounded_box(_at(Vector3(0, 0.0012, 0)), Vector3(0.094, 0.0024, 0.134), 0.001, Color(0.45, 0.36, 0.26, Materials.K_MATTE), 2)
	for k in 8:
		mb.add_rounded_box(_at(Vector3(0.0003 * (k * 5 % 3), 0.003 + k * 0.001, 0.0003 * (k * 7 % 4))), Vector3(0.092, 0.001, 0.131), 0.0004, PAPER.darkened(0.04 * (k % 2)), 2)
	for k in 15:
		var x := -0.0406 + k * 0.0058
		var last := Vector3(x, 0.0106, -0.0585)
		for i in range(1, 9):
			var a := PI * i / 8.0
			var p := Vector3(x, 0.0068 + cos(a - PI * 0.5) * 0.0068 + 0.0038 * cos(a), -0.0625 - sin(a) * 0.0062 + 0.004 * cos(a))
			mb.add_tube(last, p, 0.0006, 0.0006, 6, STEEL)
			last = p
	# caneta presa por um barbante
	var pen := Transform3D(Basis(Vector3.UP, 0.09) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0635, 0.0045, 0.06))
	mb.add_lathe(pen, [Vector2(0.0, 0.0), Vector2(0.0009, 0.001), Vector2(0.0034, 0.0125)], 14, Color(0.75, 0.76, 0.78, Materials.K_METAL))
	mb.add_lathe(pen, [Vector2(0.0037, 0.0125), Vector2(0.0043, 0.022), Vector2(0.0043, 0.112), Vector2(0.0036, 0.12), Vector2(0.0, 0.121)], 14, Color(0.1, 0.1, 0.12, Materials.K_PLASTIC))
	_wire(mb, [Vector3(0.0525, 0.0045, -0.06), Vector3(0.05, 0.004, -0.095), Vector3(0.02, 0.002, -0.098), Vector3(0.0, 0.0025, -0.088)], 0.0009, Color(0.8, 0.76, 0.66, Materials.K_MATTE))
	_wire(mb, [Vector3(0.0, 0.0025, -0.088), Vector3(-0.012, 0.003, -0.082), Vector3(-0.02, 0.005, -0.075), Vector3(-0.0235, 0.0085, -0.067)], 0.0009, Color(0.8, 0.76, 0.66, Materials.K_MATTE))
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Bloco"))
	var s := _sheet(root, "Folha", Vector3(0, 0.0109, 0.0035), Vector3.UP, Vector2(0.09, 0.122), PAPER)
	for k in 8:
		_patch(s, Vector2(0, 0.041 - k * 0.0118), Vector2(0.082, 0.0004), RULE)
	_print(s, "GALEGO AUTOPEÇAS USADAS", Vector2(0, -0.0545), 0.0046, BROWN)
	_write(s, "9h  ligou", Vector2(-0.0165, 0.0465), 0.0096, INK, 0.2)
	_write(s, "10h  HOJE", Vector2(-0.006, 0.0225), 0.0148, INK, 0.2)
	_circled(s, Vector2(-0.0062, 0.0228), Vector2(0.0335, 0.0125), 0.0008, PEN_RED)
	_write(s, "esvaziar", Vector2(-0.0145, -0.0045), 0.0122, INK, 0.2)
	_write(s, "A.", Vector2(0.024, -0.033), 0.0135, INK, 0.2)
	for k in 2:
		_stroke(s, Vector2(0.0145, -0.0425 - k * 0.0022), Vector2(0.0345, -0.0415 - k * 0.0024), 0.0009, INK)
	return _with_points(root, {
		"dez_horas": [Vector3(0.0365, 0.0145, -0.0305), Vector3.UP, Vector3(-0.006, 0.0145, -0.0193), Vector2(0.037, 0.0145)],
		"letra": [Vector3(0.0005, 0.0145, 0.0385), Vector3.UP, Vector3(0.0245, 0.0145, 0.0405), Vector2(0.015, 0.0125)],
	})


## Volta de caneta em torno de uma palavra: não fecha bem e passa do começo.
static func _circled(s: Node3D, at: Vector2, radii: Vector2, width: float, col: Color) -> void:
	var last := Vector2.ZERO
	for k in 47:
		var a := 2.3 - TAU * k / 42.0
		var p := at + Vector2(cos(a), sin(a)) * radii * (1.0 + 0.0022 * k)
		if k > 0:
			_stroke(s, last, p, width, col)
		last = p


# ------------------------------------------------------------------ cautela da viatura

## Segunda via da cautela; no verso, grampeada por engano, uma nota de loja.
static func _close_slip() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var paper := Color(0.95, 0.95, 0.83, Materials.K_MATTE)
	mb.add_rounded_box(_at(Vector3.ZERO), Vector3(0.15, 0.205, 0.001), 0.0004, paper, 2)
	mb.add_rounded_box(_at(Vector3(0.012, 0.022, 0.0011), Vector3(0, 0, 0.05)), Vector3(0.0848, 0.1088, 0.0014), 0.0003, Color(0.8, 0.62, 0.6, Materials.K_MATTE), 2)
	mb.add_rounded_box(_at(Vector3(0.012, 0.0715, 0.0026), Vector3(0, 0, 0.2)), Vector3(0.0105, 0.0009, 0.0009), 0.0004, STEEL, 2)
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Papel"))
	var ink := Color(0.12, 0.2, 0.3)
	var front := _sheet(root, "Frente", Vector3(0, 0, -0.0007), Vector3.FORWARD, Vector2(0.149, 0.204), paper)
	_print(front, "DEPÓSITO · CHAVES E CAUTELAS", Vector2(0, 0.0905), 0.0056, ink)
	_print(front, "CAUTELA DE VIATURA", Vector2(0, 0.077), 0.0112, ink)
	_patch(front, Vector2(0, 0.0675), Vector2(0.13, 0.0009), _matte(ink))
	var rows := [["Prefixo", "Carcará 14"], ["Motorista", "Sd. D. Ventura"], ["Saída", "7h20"], ["Volta", ""]]
	for k in rows.size():
		var y := 0.0525 - k * 0.0195
		_print(front, rows[k][0], Vector2(-0.052, y), 0.0066, ink)
		_patch(front, Vector2(0.018, y - 0.0045), Vector2(0.1, 0.0005), RULE)
		_write(front, rows[k][1], Vector2(0.012, y + 0.0012), 0.0105, INK, 0.2)
	_depot_signature(front, Vector2(-0.006, -0.049), 0.88)
	_patch(front, Vector2(0, -0.0635), Vector2(0.122, 0.0005), RULE)
	_print(front, "Subten. O. Aguiar", Vector2(0, -0.0715), 0.0074, ink)
	_print(front, "2ª VIA — MOTORISTA", Vector2(0, -0.0925), 0.0046, ink)
	var back := _sheet(root, "Verso", Vector3(0, 0, 0.0007), Vector3.BACK, Vector2(0.149, 0.204), paper)
	_patch(back, Vector2(0, 0.002), Vector2(0.149, 0.0006), Color(0.86, 0.85, 0.74, Materials.K_MATTE))
	var pink := Color(0.98, 0.8, 0.77, Materials.K_MATTE)
	var note := _sheet(root, "Nota", Vector3(0.012, 0.022, 0.0019), Vector3.BACK, Vector2(0.084, 0.108), pink, 0.05)
	_print(note, "CASA DO UNIFORME", Vector2(0, 0.0435), 0.0072, Color(0.2, 0.36, 0.3))
	_patch(note, Vector2(0, 0.0365), Vector2(0.07, 0.0006), Color(0.2, 0.36, 0.3, Materials.K_MATTE))
	_write(note, "1 jaleco branco, M", Vector2(0, 0.0225), 0.0088, INK, 0.2)
	_write(note, "bordar: enfermagem", Vector2(0, 0.0065), 0.0082, INK, 0.2)
	_write(note, "sinal pago", Vector2(-0.012, -0.0125), 0.0088, INK, 0.2)
	_write(note, "retirar sexta", Vector2(-0.009, -0.0275), 0.0088, INK, 0.2)
	_patch(note, Vector2(0, -0.0405), Vector2(0.07, 0.0006), RULE)
	return _with_points(root, {
		"assinatura": [Vector3(0.0665, -0.034, -0.0025), Vector3.FORWARD, Vector3(0.0, -0.05, -0.0025), Vector2(0.066, 0.0165)],
		"jaleco": [Vector3(-0.0435, 0.057, 0.004), Vector3.BACK, Vector3(0.012, 0.022, 0.004), Vector2(0.05, 0.06)],
	})


# ------------------------------------------------------------------ folha das três horas

static func _close_hours() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var paper := Color(0.95, 0.9, 0.66, Materials.K_MATTE)
	mb.add_rounded_box(_at(Vector3(0, 0.0005, 0)), Vector3(0.15, 0.001, 0.206), 0.0004, paper, 2)
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Papel"))
	var s := _sheet(root, "Folha", Vector3(0, 0.0012, 0), Vector3.UP, Vector2(0.149, 0.205), paper)
	for k in 11:
		_patch(s, Vector2(0, 0.0745 - k * 0.0155), Vector2(0.149, 0.0004), Color(0.62, 0.7, 0.78, Materials.K_MATTE))
	_patch(s, Vector2(-0.0575, 0), Vector2(0.0005, 0.205), Color(0.85, 0.5, 0.46, Materials.K_MATTE))
	for y: float in [0.034, -0.034]:
		_patch(s, Vector2(0, y), Vector2(0.149, 0.0008), paper.darkened(0.12))
		_patch(s, Vector2(0, y + 0.0009), Vector2(0.149, 0.0006), paper.lightened(0.3))
	_write(s, "PORTO, hoje", Vector2(-0.021, 0.0825), 0.0112, INK, 0.16)
	_stroke(s, Vector2(-0.048, 0.0755), Vector2(0.01, 0.0763), 0.0009, INK)
	var rows := [["Depósito", "10h"], ["Sala de rádio", "11h"], ["Garagem", "12h"]]
	for k in rows.size():
		var y := 0.0515 - k * 0.0232
		_write(s, rows[k][0], Vector2([-0.0315, -0.023, -0.0325][k], y), 0.0116, INK, 0.16)
		for d in range([3, 6, 3][k], 16):
			_patch(s, Vector2(-0.018 + d * 0.0045, y - 0.0035), Vector2(0.0011, 0.0011), _matte(INK))
		_write(s, rows[k][1], Vector2(0.063, y), 0.0128, INK, 0.16)
	_write(s, "quem avisa, avisa", Vector2(-0.0255, -0.0405), 0.0098, PENCIL, 0.22)
	_write(s, "1h antes", Vector2(0.036, -0.0405), 0.0108, PENCIL, 0.22)
	_circled(s, Vector2(0.036, -0.0403), Vector2(0.0225, 0.0092), 0.0008, PENCIL)
	_write(s, "H. D.", Vector2(0.05, -0.083), 0.0105, INK, 0.16)
	return _with_points(root, {
		"salas": [Vector3(0.0395, 0.0045, -0.0815), Vector3.UP, Vector3(0.0085, 0.0045, -0.0283), Vector2(0.072, 0.0385)],
		"regra": [Vector3(-0.004, 0.0045, 0.0585), Vector3.UP, Vector3(0.0, 0.0045, 0.0405), Vector2(0.066, 0.0125)],
	})
