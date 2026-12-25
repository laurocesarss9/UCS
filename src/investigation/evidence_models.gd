class_name EvidenceModels
extends RefCounted
## Modelos das evidências. `build` faz a versão que fica no mundo; `build_close`, a que se examina no
## caderno, com textos legíveis e os lugares que contam alguma coisa, com os mesmos ids de
## data/narrative/analise.json. Medidas em metros, no tamanho real.
##
## Meta "pontos": id → [onde fica a marca, para onde a face aponta, centro do detalhe, meia largura e meia altura].
## A marca fica ao lado do detalhe, para não cobrir o que se quer ler.

const BLACK := Color(0.07, 0.07, 0.08, Materials.K_MATTE)
const STRAP := Color(0.12, 0.12, 0.13, Materials.K_MATTE)
const PAPER := Color(0.97, 0.96, 0.9, Materials.K_MATTE)
const INK := Color(0.16, 0.2, 0.42)
const PEN_RED := Color(0.75, 0.1, 0.1)
const STAMP := Color(0.12, 0.2, 0.62)
const YELLOW := Color(0.98, 0.78, 0.05, Materials.K_PLASTIC)
const LIFT := 0.0007                   # quanto o texto fica acima da superfície
## Como cada modelo aparece ao abrir o exame: giro e inclinação em graus, raio (m) que precisa caber na tela e
## centro em torno do qual gira.
const VIEW := {
	"backpack": {"yaw": -24.0, "pitch": 10.0, "radius": 0.29, "center": Vector3(0, 0.03, 0)},
	"notebook": {"yaw": 0.0, "pitch": 62.0, "radius": 0.224, "center": Vector3(0, 0.012, 0)},
	"desk_radio": {"yaw": 152.0, "pitch": 14.0, "radius": 0.215, "center": Vector3(0.01, 0.1, 0)},
	"receipt": {"yaw": 168.0, "pitch": 4.0, "radius": 0.205, "center": Vector3.ZERO},
	"phone_tray": {"yaw": -14.0, "pitch": 48.0, "radius": 0.275, "center": Vector3(0, 0.02, 0)},
	"weigh_book": {"yaw": 0.0, "pitch": 62.0, "radius": 0.228, "center": Vector3(0, 0.015, 0)},
	"receipt_pad": {"yaw": 0.0, "pitch": 64.0, "radius": 0.142, "center": Vector3(0.004, 0.01, 0)},
	"phone_pad": {"yaw": 0.0, "pitch": 62.0, "radius": 0.098, "center": Vector3(0.008, 0.008, 0)},
	"slip": {"yaw": 172.0, "pitch": 4.0, "radius": 0.13, "center": Vector3.ZERO},
	"hour_sheet": {"yaw": 0.0, "pitch": 66.0, "radius": 0.128, "center": Vector3(0, 0.004, 0)},
}


static func build(model: String) -> Node3D:
	var mb := MeshBuilder.new()
	match model:
		"backpack":
			mb.add_box(Vector3(-0.17, 0.0, -0.1), Vector3(0.17, 0.42, 0.1), BLACK)
			mb.add_box(Vector3(-0.14, 0.06, 0.1), Vector3(0.14, 0.26, 0.17), STRAP)
			mb.add_box(Vector3(-0.16, 0.42, -0.08), Vector3(0.16, 0.46, 0.08), STRAP)
			mb.add_box(Vector3(-0.1, 0.1, -0.13), Vector3(-0.06, 0.4, -0.1), STRAP)
			mb.add_box(Vector3(0.06, 0.1, -0.13), Vector3(0.1, 0.4, -0.1), STRAP)
			mb.add_box(Vector3(0.11, 0.28, 0.17), Vector3(0.15, 0.33, 0.19), YELLOW)
			var mi := mb.to_instance(Materials.get_material("prop"), "Mochila")
			mi.rotation = Vector3(0.0, 0.0, -1.2)      # largada de lado
			mi.position = Vector3(0, 0.17, 0)
			var root := Node3D.new()
			root.add_child(mi)
			return root
		"phone_box":
			_phone_box(mb)
			return mb.to_instance(Materials.get_material("prop"), "Caixa")
		"notebook":
			_notebook(mb)
			return mb.to_instance(Materials.get_material("prop"), "Caderno")
		"desk_radio":
			_desk_radio(mb)
			return mb.to_instance(Materials.get_material("prop"), "Radio")
		"receipt":
			_receipt(mb)
			return mb.to_instance(Materials.get_material("prop"), "Recibo")
		"phone_tray":
			_phone_tray(mb)
			return mb.to_instance(Materials.get_material("prop"), "Bandeja")
		"weigh_book", "receipt_pad", "phone_pad":
			ScrapyardPapers.on_desk(mb, model)
			return mb.to_instance(Materials.get_material("prop"), "Papel")
	return null


## Versão de perto, para o exame. Os pontos ficam na meta "pontos" do nó.
static func build_close(model: String) -> Node3D:
	match model:
		"backpack":
			return _close_backpack()
		"notebook":
			return _close_notebook()
		"desk_radio":
			return _close_radio()
		"receipt":
			return _close_receipt()
		"phone_tray":
			return _close_tray()
		"weigh_book", "receipt_pad", "phone_pad", "slip", "hour_sheet":
			return ScrapyardPapers.close(model)
	return null


# ------------------------------------------------------------------ versões do mundo

static func _phone_box(mb: MeshBuilder) -> void:
	var card := Color(0.62, 0.47, 0.3, Materials.K_MATTE)
	mb.add_box(Vector3(-0.28, 0.0, -0.2), Vector3(0.28, 0.26, 0.2), card)
	mb.add_box(Vector3(-0.3, 0.26, -0.2), Vector3(-0.02, 0.27, 0.2), card.darkened(0.1))
	for k in 6:
		var x := -0.22 + (k % 3) * 0.15
		var z := -0.12 + (k / 3) * 0.13
		var y := 0.27 + (k % 2) * 0.004
		mb.add_box(Vector3(x, y, z), Vector3(x + 0.12, y + 0.05, z + 0.08), Color(0.92, 0.92, 0.94, Materials.K_PLASTIC))


## Caderno de capa dura aberto, com linhas escritas e duas riscadas de vermelho.
static func _notebook(mb: MeshBuilder) -> void:
	mb.add_box(Vector3(-0.225, 0.0, -0.155), Vector3(0.225, 0.008, 0.155), Color(0.36, 0.09, 0.1, Materials.K_PLASTIC))
	for s: float in [-1.0, 1.0]:
		var x0 := minf(s * 0.004, s * 0.212)
		mb.add_box(Vector3(x0, 0.008, -0.145), Vector3(x0 + 0.208, 0.02, 0.145), Color(0.93, 0.91, 0.84, Materials.K_MATTE))
		for k in 9:
			var z := -0.118 + k * 0.028
			var crossed := s < 0.0 and k in [3, 6]
			mb.add_box(Vector3(x0 + 0.018, 0.02, z), Vector3(x0 + 0.018 + (0.17 if crossed else 0.09 + 0.02 * (k * 7 % 4)), 0.0206, z + 0.006),
				_matte(PEN_RED) if crossed else _matte(INK))
	mb.add_tube(Vector3(0.06, 0.027, 0.02), Vector3(0.17, 0.027, 0.1), 0.005, 0.004, 6, Color(0.08, 0.16, 0.5, Materials.K_PLASTIC))


## Rádio de mesa ligado: visor aceso, botão com fita adesiva marcando a posição e microfone no gancho.
static func _desk_radio(mb: MeshBuilder) -> void:
	var body := Color(0.13, 0.14, 0.15, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.17, 0.0, -0.11), Vector3(0.17, 0.12, 0.11), body)
	mb.add_box(Vector3(-0.15, 0.055, -0.114), Vector3(0.0, 0.1, -0.11), Color(1.0, 0.62, 0.18, Materials.K_EMISSIVE), Vector2(2.6, 2.2), true)
	mb.add_box(Vector3(-0.15, 0.02, -0.114), Vector3(0.0, 0.042, -0.11), Color(0.3, 0.31, 0.33, Materials.K_METAL))
	mb.add_cylinder(Vector3(0.09, 0.066, -0.13), 0.028, 0.028, 0.028, 12, Color(0.55, 0.56, 0.58, Materials.K_METAL))
	mb.add_box(Vector3(0.055, 0.098, -0.1155), Vector3(0.125, 0.112, -0.11), Color(0.93, 0.92, 0.86, Materials.K_MATTE))
	mb.add_box(Vector3(0.185, 0.0, -0.06), Vector3(0.235, 0.085, 0.0), body.lightened(0.08))
	mb.add_tube(Vector3(0.2, 0.01, 0.0), Vector3(0.15, 0.04, 0.06), 0.006, 0.006, 5, body)
	mb.add_tube(Vector3(-0.15, 0.12, 0.08), Vector3(-0.19, 0.62, 0.1), 0.006, 0.003, 5, Color(0.6, 0.61, 0.63, Materials.K_METAL))


## Recibo preso por um alfinete, com um carimbo redondo.
static func _receipt(mb: MeshBuilder) -> void:
	var ink := Color(0.2, 0.22, 0.26, Materials.K_MATTE)
	mb.add_box(Vector3(-0.13, -0.19, -0.006), Vector3(0.13, 0.17, -0.002), PAPER)
	mb.add_box(Vector3(-0.1, 0.115, -0.0072), Vector3(0.05, 0.138, -0.006), ink)
	for k in 5:
		mb.add_box(Vector3(-0.1, 0.075 - k * 0.032, -0.0072), Vector3(0.1 - 0.035 * float(k % 3), 0.083 - k * 0.032, -0.006), ink)
	_ring(mb, Vector3(0.05, -0.12, -0.0075), [0.052, 0.036], 0.0028, _matte(STAMP), 18)
	mb.add_box(Vector3(0.022, -0.128, -0.0078), Vector3(0.078, -0.112, -0.006), _matte(STAMP))
	mb.add_cylinder(Vector3(0.0, 0.142, -0.012), 0.009, 0.009, 0.018, 8, Color(0.85, 0.12, 0.1, Materials.K_PLASTIC))


## Bandeja de aparelhos separados para desmontar, vários com um resto de etiqueta branca.
static func _phone_tray(mb: MeshBuilder) -> void:
	_tray(mb)
	for k in 10:
		var x := -0.215 + (k % 5) * 0.1
		var z := -0.15 + (k / 5) * 0.16
		var c := Color.from_hsv(float(k * 37 % 100) / 100.0, 0.25, 0.14 + 0.07 * (k % 4), Materials.K_PLASTIC)
		mb.add_box(Vector3(x, 0.012, z), Vector3(x + 0.072, 0.024, z + 0.14), c)
		if k % 3 != 1:
			mb.add_box(Vector3(x + 0.008, 0.024, z + 0.05), Vector3(x + 0.046, 0.0252, z + 0.085), Color(0.95, 0.95, 0.93, Materials.K_MATTE))


static func _tray(mb: MeshBuilder) -> void:
	var tray := Color(0.62, 0.16, 0.14, Materials.K_PLASTIC)
	mb.add_box(Vector3(-0.27, 0.0, -0.18), Vector3(0.27, 0.012, 0.18), tray, Vector2.ZERO, true)
	for s: float in [-1.0, 1.0]:
		mb.add_box(Vector3(minf(s * 0.27, s * 0.255), 0.0, -0.18), Vector3(maxf(s * 0.27, s * 0.255), 0.05, 0.18), tray, Vector2.ZERO, true)
		mb.add_box(Vector3(-0.27, 0.0, minf(s * 0.18, s * 0.165)), Vector3(0.27, 0.05, maxf(s * 0.18, s * 0.165)), tray, Vector2.ZERO, true)


# ------------------------------------------------------------------ mochila

## Em pé e aberta: o crachá pende do lado, o bilhete sai do bolso da frente, a receita, da boca, por trás.
static func _close_backpack() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var cloth := Color(0.1, 0.104, 0.12, Materials.K_MATTE)
	var pocket := Color(0.15, 0.156, 0.175, Materials.K_MATTE)
	var piping := Color(0.26, 0.27, 0.3, Materials.K_MATTE)
	var leather := Color(0.27, 0.18, 0.11, Materials.K_PLASTIC)
	var metal := Color(0.62, 0.63, 0.66, Materials.K_METAL)
	mb.add_rounded_box(_at(Vector3(0, 0.0, 0)), Vector3(0.32, 0.42, 0.16), 0.055, cloth, 5)
	_cup(mb, Vector3(0.3215, 0.4215, 0.1615), 0.0555, -0.155, leather)
	# bolso da frente, com o debrum e o zíper em volta da boca
	mb.add_rounded_box(_at(Vector3(0, -0.075, 0.085)), Vector3(0.25, 0.2, 0.07), 0.03, pocket, 4)
	_piping(mb, Vector3(0, -0.075, 0.1195), Vector2(0.196, 0.146), 0.028, 0.0022, piping)
	for k in 26:
		var x := -0.112 + k * 0.009
		if absf(x - 0.008) > 0.056:
			mb.add_box_xf(_at(Vector3(x, 0.0215 - 0.35 * maxf(absf(x) - 0.095, 0.0), 0.112)), Vector3(0.0055, 0.0042, 0.0042), metal)
	mb.add_rounded_box(_at(Vector3(0.114, 0.006, 0.114)), Vector3(0.007, 0.022, 0.003), 0.0014, metal, 2)
	# boca aberta: forro escuro por dentro e a tampa caída para a frente, presa na borda
	mb.add_rounded_box(_at(Vector3(0, 0.196, -0.004)), Vector3(0.26, 0.044, 0.112), 0.02, Color(0.025, 0.025, 0.03, Materials.K_MATTE), 4)
	mb.add_rounded_box(_at(Vector3(0, 0.2, 0.062), Vector3(0.5, 0, 0)), Vector3(0.282, 0.016, 0.052), 0.0075, cloth.lightened(0.05), 3)
	mb.add_rounded_box(_at(Vector3(0, 0.128, 0.0925), Vector3(-0.06, 0, 0)), Vector3(0.282, 0.142, 0.016), 0.0075, cloth.lightened(0.05), 3)
	_piping(mb, Vector3(0, 0.128, 0.1012), Vector2(0.264, 0.124), 0.02, 0.002, piping)
	for s: float in [-1.0, 1.0]:
		# fivelas da tampa e tiras de compressão nos lados
		mb.add_rounded_box(_at(Vector3(0.08 * s, 0.07, 0.106)), Vector3(0.026, 0.05, 0.005), 0.0022, piping, 2)
		mb.add_rounded_box(_at(Vector3(0.08 * s, 0.047, 0.1085)), Vector3(0.034, 0.02, 0.008), 0.003, Color(0.05, 0.05, 0.055, Materials.K_PLASTIC), 2)
		mb.add_rounded_box(_at(Vector3(0.1605 * s, -0.12, -0.002)), Vector3(0.004, 0.02, 0.062), 0.0018, piping, 2)
		mb.add_rounded_box(_at(Vector3(0.1625 * s, -0.12, 0.012)), Vector3(0.006, 0.027, 0.02), 0.0026, Color(0.05, 0.05, 0.055, Materials.K_PLASTIC), 2)
		# alças dos ombros: acolchoadas em cima, fita embaixo
		_ribbon(mb, [Vector3(0.05 * s, 0.19, -0.07), Vector3(0.07 * s, 0.165, -0.115), Vector3(0.088 * s, 0.02, -0.135), Vector3(0.096 * s, -0.07, -0.1)], 0.046, 0.014, pocket)
		_ribbon(mb, [Vector3(0.096 * s, -0.07, -0.1), Vector3(0.1 * s, -0.11, -0.09), Vector3(0.108 * s, -0.15, -0.084), Vector3(0.112 * s, -0.19, -0.076)], 0.022, 0.004, piping)
		mb.add_rounded_box(_at(Vector3(0.0965 * s, -0.074, -0.1005), Vector3(-0.25, 0, 0)), Vector3(0.034, 0.02, 0.009), 0.003, Color(0.05, 0.05, 0.055, Materials.K_PLASTIC), 2)
	# alça de mão, tombada para trás
	_ribbon(mb, [Vector3(-0.045, 0.2, -0.072), Vector3(-0.04, 0.196, -0.118), Vector3(0.04, 0.196, -0.118), Vector3(0.045, 0.2, -0.072)], 0.012, 0.012, piping)
	# chaveiro amarelo no zíper
	mb.add_tube(Vector3(0.114, -0.005, 0.1145), Vector3(0.122, -0.036, 0.118), 0.0012, 0.0012, 6, metal)
	mb.add_rounded_box(_at(Vector3(0.123, -0.058, 0.119), Vector3(0, 0.2, 0.12)), Vector3(0.03, 0.044, 0.008), 0.0035, YELLOW, 3)
	# o crachá: cordão azul gasto pendurado numa argola do lado direito
	var hook := Vector3(0.163, 0.155, 0.0)
	mb.add_rounded_box(_at(hook), Vector3(0.008, 0.014, 0.012), 0.003, metal, 2)
	for s: float in [-1.0, 1.0]:
		_ribbon(mb, [hook, hook + Vector3(0.004, -0.03, 0.016 * s), Vector3(0.169, 0.105, 0.017 * s), Vector3(0.1695, 0.0785, 0.002 * s)], 0.0075, 0.0011, Color(0.2, 0.42, 0.66, Materials.K_MATTE))
	mb.add_rounded_box(_at(Vector3(0.1695, 0.0735, -0.001)), Vector3(0.004, 0.013, 0.009), 0.0015, metal, 2)
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Mochila"))

	var badge := _sheet(root, "Cracha", Vector3(0.169, 0.018, -0.002), Vector3.RIGHT, Vector2(0.064, 0.098), Color(0.96, 0.97, 0.98, Materials.K_PLASTIC), -0.04)
	_fill_badge(badge)
	var note := _sheet(root, "Bilhete", Vector3(0.008, 0.032, 0.1235), Vector3(0, 0.12, 1).normalized(), Vector2(0.1, 0.062), PAPER, 0.07)
	_crease(note, Vector2(0.1, 0.062))
	_write(note, "6, na caixa.\nAté sexta.", Vector2(-0.004, 0.003), 0.0165, Color(0.1, 0.1, 0.13), 0.22)
	var recipe := _sheet(root, "Receita", Vector3(-0.012, 0.268, -0.046), Vector3(0.0, 0.26, -0.97).normalized(), Vector2(0.15, 0.125), PAPER, -0.05)
	_fill_recipe(recipe)
	return _with_points(root, {
		"cracha": [Vector3(0.172, -0.026, -0.03), Vector3.RIGHT, Vector3(0.172, 0.018, -0.002), Vector2(0.052, 0.068)],
		"bilhete": [Vector3(0.056, 0.012, 0.127), Vector3.BACK, Vector3(0.008, 0.032, 0.127), Vector2(0.068, 0.046)],
		"receita": [Vector3(-0.082, 0.283, -0.048), Vector3(0, 0.26, -0.97).normalized(), Vector3(-0.012, 0.268, -0.048), Vector2(0.096, 0.08)],
	})


static func _fill_badge(s: Node3D) -> void:
	_patch(s, Vector2(0, 0.038), Vector2(0.064, 0.022), Color(0.12, 0.42, 0.62, Materials.K_PLASTIC))
	_print(s, "PROJETO", Vector2(0, 0.043), 0.0062, Color.WHITE)
	_print(s, "SABIÁ SOCIAL", Vector2(0, 0.0345), 0.0084, Color.WHITE)
	_portrait(s, Vector2(0, 0.007), 0.036, Color("#7A4B2E"), Color("#120C08"), Color(0.86, 0.88, 0.9), Color(0.62, 0.78, 0.88))
	_print(s, "DIEGO S.", Vector2(0, -0.021), 0.0112, Color(0.1, 0.12, 0.16))
	_print(s, "INFORMÁTICA", Vector2(0, -0.031), 0.0066, Color(0.3, 0.34, 0.4))
	_write(s, "Diego Santos", Vector2(0.0, -0.041), 0.0072, INK, 0.3)


static func _fill_recipe(s: Node3D) -> void:
	_print(s, "RECEITUÁRIO", Vector2(0, 0.049), 0.0105, Color(0.16, 0.24, 0.34))
	_patch(s, Vector2(0, 0.0415), Vector2(0.128, 0.0008), Color(0.16, 0.24, 0.34, Materials.K_MATTE))
	_write(s, "Lúcia Santos", Vector2(-0.02, 0.031), 0.012, INK, 0.25)
	_write(s, "Insulina — uso contínuo", Vector2(-0.004, 0.0155), 0.0115, INK, 0.25)
	for k in 3:
		var t := _sub(s, Vector2(-0.034 + k * 0.034, -0.014 - k * 0.0135), 0.12 - k * 0.09)
		_frame(t, Vector2(0.056, 0.0165), 0.0011, Color(0.78, 0.12, 0.12, Materials.K_MATTE))
		_print(t, "EM FALTA", Vector2.ZERO, 0.0125, Color(0.78, 0.12, 0.12))


# ------------------------------------------------------------------ bandeja de celulares

static func _close_tray() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var red := Color(0.6, 0.15, 0.13, Materials.K_PLASTIC)
	mb.add_rounded_box(_at(Vector3(0, 0.006, 0)), Vector3(0.54, 0.012, 0.36), 0.004, red, 2)
	for s: float in [-1.0, 1.0]:
		mb.add_rounded_box(_at(Vector3(0.2625 * s, 0.026, 0)), Vector3(0.015, 0.052, 0.36), 0.006, red.lightened(0.03), 3)
		mb.add_rounded_box(_at(Vector3(0, 0.026, 0.1725 * s)), Vector3(0.54, 0.052, 0.015), 0.006, red.lightened(0.03), 3)
		mb.add_rounded_box(_at(Vector3(0.2712 * s, 0.032, 0)), Vector3(0.002, 0.018, 0.1), 0.0009, Color(0.16, 0.04, 0.04, Materials.K_MATTE), 2)
	var metal := Color(0.6, 0.62, 0.65, Materials.K_METAL)
	# dez aparelhos, cada um num ponto do desmonte: fechado, sem tampa, só a placa
	for k in 10:
		var c := Vector3(-0.2 + (k % 5) * 0.1, 0.0175, -0.082 + (k / 5) * 0.163)
		var xf := Transform3D(Basis(Vector3.UP, (float(k * 53 % 17) - 8.0) * 0.008), c)
		var shell := Color.from_hsv(float(k * 37 % 100) / 100.0, 0.22, 0.13 + 0.08 * (k % 4), Materials.K_PLASTIC)
		mb.add_rounded_box(xf, Vector3(0.074, 0.009, 0.148), 0.0042, shell, 3)
		if k in [1, 5, 8]:
			_opened(mb, xf)
		elif k == 7:
			mb.add_rounded_box(xf.translated_local(Vector3(0, 0.0036, 0)), Vector3(0.069, 0.0026, 0.142), 0.0012, Color(0.02, 0.02, 0.03, Materials.K_PLASTIC), 2)
		else:
			_camera_bump(mb, xf, metal)
	# chave de precisão e parafusos soltos
	var handle := Transform3D(Basis(Vector3(0, 0, 1), -PI * 0.5) * Basis(Vector3.RIGHT, 0.05), Vector3(0.05, 0.0295, 0.004))
	mb.add_lathe(handle, [Vector2(0.0, 0.0), Vector2(0.004, 0.0006), Vector2(0.0036, 0.02), Vector2(0.0042, 0.026), Vector2(0.0042, 0.07), Vector2(0.002, 0.078), Vector2(0.0, 0.078)],
		12, Color(0.85, 0.5, 0.1, Materials.K_PLASTIC))
	mb.add_lathe(handle, [Vector2(0.0013, 0.078), Vector2(0.0013, 0.11), Vector2(0.0006, 0.114), Vector2(0.0, 0.114)], 8, metal)
	for k in 9:
		mb.add_lathe(_at(Vector3(-0.047 + 0.011 * (k % 3) + 0.004 * (k % 2), 0.012, -0.005 + 0.007 * (k / 3))),
			[Vector2(0.0019, 0.0), Vector2(0.0019, 0.0011), Vector2(0.0012, 0.0016), Vector2(0.0, 0.0016)], 10, metal)
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Bandeja"))

	# restos de etiqueta: rasgadas, não descoladas. Numa delas ainda se lê o fim do número.
	for k in [0, 2, 3, 6, 9]:
		var at := Vector3(-0.2 + (k % 5) * 0.1, 0.0224, -0.082 + (k / 5) * 0.163 + 0.018)
		var tag := _torn(root, at, 0.044 if k == 3 else 0.026 + 0.004 * (k % 3), 0.03 if k == 3 else 0.02)
		if k == 3:
			_print(tag, "TE 14", Vector2(0.004, 0.0045), 0.0135, Color(0.1, 0.1, 0.12))
			for b in 11:
				_patch(tag, Vector2(-0.0085 + b * 0.0025, -0.0068), Vector2(0.0007 + 0.0007 * (b * 5 % 3), 0.0075), Color(0.1, 0.1, 0.12, Materials.K_MATTE))
	# o que ainda acende: papel de parede em degradê, a foto e o aviso
	var lit := _sheet(root, "Tela", Vector3(0.0, 0.0246, 0.081), Vector3.UP, Vector2(0.064, 0.136), Color(0.02, 0.03, 0.05, Materials.K_PLASTIC), (float(7 * 53 % 17) - 8.0) * 0.008)
	_gradient(lit, Vector2.ZERO, Vector2(0.064, 0.136), Color(0.1, 0.22, 0.5, Materials.K_EMISSIVE), Color(0.62, 0.8, 0.94, Materials.K_EMISSIVE), 0.62)
	_portrait(lit, Vector2(0, -0.026), 0.062, Color("#8A5A38"), Color("#1B120C"), Color(0.96, 0.97, 0.99), Color(0.5, 0.74, 0.92), true)
	_patch(lit, Vector2(0, 0.036), Vector2(0.056, 0.019), Color(0.05, 0.08, 0.16, Materials.K_PLASTIC))
	_print(lit, "23 chamadas perdidas", Vector2(0.0, 0.036), 0.0054, Color.WHITE)
	_patch(lit, Vector2(0, 0.0605), Vector2(0.012, 0.0016), Color(0.02, 0.03, 0.05, Materials.K_MATTE))
	# a giz, no fundo
	var under := _sheet(root, "Fundo", Vector3(0.02, -0.0004, 0.0), Vector3.DOWN, Vector2(0.3, 0.16), red, 0.06)
	_write(under, "22H", Vector2.ZERO, 0.105, Color(0.9, 0.89, 0.85), 0.14)
	for k in 5:
		_patch(under, Vector2(-0.075 + k * 0.034, -0.052 + 0.003 * (k % 2)), Vector2(0.036, 0.0022), Color(0.9, 0.89, 0.85, Materials.K_MATTE))
	_speckle(under, Rect2(-0.1, -0.058, 0.2, 0.112), 190, 0.0032, red)
	return _with_points(root, {
		"etiqueta": [Vector3(0.127, 0.026, -0.046), Vector3.UP, Vector3(0.1, 0.026, -0.064), Vector2(0.034, 0.026)],
		"foto": [Vector3(0.024, 0.027, 0.075), Vector3.UP, Vector3(0.0, 0.027, 0.082), Vector2(0.044, 0.08)],
		"giz": [Vector3(0.115, -0.002, 0.03), Vector3.DOWN, Vector3(0.02, -0.002, 0.0), Vector2(0.108, 0.07)],
	})


static func _camera_bump(mb: MeshBuilder, xf: Transform3D, metal: Color) -> void:
	mb.add_rounded_box(xf.translated_local(Vector3(-0.02, 0.0052, -0.054)), Vector3(0.024, 0.0026, 0.027), 0.0012, Color(0.05, 0.05, 0.06, Materials.K_PLASTIC), 2)
	for k in 2:
		var at := xf.translated_local(Vector3(-0.02, 0.0062, -0.0605 + k * 0.013))
		mb.add_lathe(at, [Vector2(0.005, 0.0), Vector2(0.005, 0.0011), Vector2(0.0044, 0.0015), Vector2(0.0037, 0.0015), Vector2(0.0035, 0.0008)], 24, metal)
		mb.add_lathe(at, [Vector2(0.0036, 0.0008), Vector2(0.002, 0.0011), Vector2(0.0, 0.0012)], 20, Color(0.1, 0.13, 0.22, Materials.K_GLASS))


## Aparelho sem a tampa: placa verde, bateria e o cabo solto.
static func _opened(mb: MeshBuilder, xf: Transform3D) -> void:
	mb.add_box_xf(xf.translated_local(Vector3(0, 0.0046, 0)), Vector3(0.066, 0.0008, 0.14), Color(0.05, 0.05, 0.055, Materials.K_MATTE))
	mb.add_rounded_box(xf.translated_local(Vector3(0.008, 0.0058, 0.012)), Vector3(0.042, 0.003, 0.078), 0.0014, Color(0.16, 0.17, 0.19, Materials.K_PLASTIC), 2)
	mb.add_box_xf(xf.translated_local(Vector3(0, 0.0055, -0.05)), Vector3(0.06, 0.0014, 0.034), Color(0.06, 0.3, 0.17, Materials.K_PLASTIC))
	for k in 6:
		mb.add_box_xf(xf.translated_local(Vector3(-0.022 + (k % 3) * 0.02, 0.0067, -0.058 + (k / 3) * 0.015)), Vector3(0.012, 0.0014, 0.009), Color(0.12, 0.12, 0.13, Materials.K_PLASTIC))
	mb.add_box_xf(xf.translated_local(Vector3(-0.024, 0.0066, 0.01)), Vector3(0.007, 0.0006, 0.09), Color(0.85, 0.52, 0.12, Materials.K_MATTE))


# ------------------------------------------------------------------ caderno de entregas

const ROWS_LEFT := [["dia 02", "KZT-1907", "lote 09"], ["dia 05", "HRB-3310", "lote 10"], ["dia 09", "", ""], ["dia 13", "KZT-1907", "lote 11"],
	["dia 17", "LUA-0442", "lote 12"], ["dia 23", "", ""], ["dia 26", "HRB-3310", "lote 13"]]
const ROWS_RIGHT := [["dia 03", "KZT-1907", "lote 14", "3h10", "—"], ["dia 08", "LUA-0442", "sucata", "9h00", "ok"], ["dia 11", "HRB-3310", "sucata", "8h40", "ok"],
	["dia 15", "LUA-0442", "sucata", "9h20", "ok"]]


const ROW := 0.0262                    # altura da pauta


static func _close_notebook() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var cover := Color(0.34, 0.085, 0.095, Materials.K_PLASTIC)
	for s: float in [-1.0, 1.0]:
		mb.add_rounded_box(_at(Vector3(0.116 * s, 0.004, 0)), Vector3(0.222, 0.008, 0.31), 0.003, cover, 3)
		# folhas um pouco desalinhadas, umas sobre as outras
		for k in 6:
			mb.add_rounded_box(_at(Vector3(s * (0.1125 - k * 0.0007), 0.0092 + k * 0.002, 0.0004 * (k * 5 % 3))), Vector3(0.205 - k * 0.0014, 0.002, 0.292 - k * 0.0006), 0.0009,
				Color(0.93, 0.91, 0.84, Materials.K_MATTE).darkened(0.035 * (k % 2)), 2)
	mb.add_rounded_box(_at(Vector3(0, 0.0028, 0)), Vector3(0.016, 0.0056, 0.31), 0.0026, cover.darkened(0.25), 3)
	for k in 13:
		var z := -0.132 + k * 0.022
		var ring: Array[Vector3] = []
		for i in 9:
			var a := PI * i / 8.0
			ring.append(Vector3(cos(a) * 0.0115, 0.0175 + sin(a) * 0.0085, z))
		for i in 8:
			mb.add_tube(ring[i], ring[i + 1], 0.0011, 0.0011, 6, Color(0.62, 0.63, 0.65, Materials.K_METAL))
	# caneta atravessada no pé da página
	var pen := Transform3D(Basis(Vector3.UP, 0.18) * Basis(Vector3(0, 0, 1), -PI * 0.5), Vector3(0.064, 0.0262, 0.1295))
	mb.add_lathe(pen, [Vector2(0.0, 0.0), Vector2(0.0009, 0.001), Vector2(0.0034, 0.0125)], 14, Color(0.75, 0.76, 0.78, Materials.K_METAL))
	mb.add_lathe(pen, [Vector2(0.0037, 0.0125), Vector2(0.0043, 0.022), Vector2(0.0043, 0.12), Vector2(0.0036, 0.128), Vector2(0.0, 0.129)], 14, Color(0.08, 0.16, 0.5, Materials.K_PLASTIC))
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Caderno"))
	var size := Vector2(0.198, 0.286)
	var paper := Color(0.93, 0.91, 0.84, Materials.K_MATTE)
	var left := _sheet(root, "Esquerda", Vector3(-0.1105, 0.0207, 0), Vector3.UP, size, paper)
	var right := _sheet(root, "Direita", Vector3(0.1105, 0.0207, 0), Vector3.UP, size, paper)
	var cols_left := [-0.076, -0.018, 0.05]
	var cols_right := [-0.08, -0.036, 0.012, 0.053, 0.084]
	for page: Node3D in [left, right]:
		var cols := cols_left if page == left else cols_right
		var heads := ["DATA", "PLACA", "CARGA", "HORA", "NOTA"]
		for c in cols.size():
			_print(page, heads[c], Vector2(cols[c], 0.127), 0.0068, Color(0.45, 0.3, 0.3))
		for k in 10:
			_patch(page, Vector2(0, 0.1185 - k * ROW), Vector2(0.186, 0.0004), Color(0.62, 0.7, 0.8, Materials.K_MATTE))
	for i in ROWS_LEFT.size():
		var y := 0.105 - i * ROW
		var row: Array = ROWS_LEFT[i]
		_write(left, str(row[0]), Vector2(cols_left[0], y), 0.0112, INK, 0.2)
		if row[1] == "":
			_stroke(left, Vector2(-0.096, y - 0.001), Vector2(-0.056, y + 0.0015), 0.0015, PEN_RED)
			_write(left, "limpar até meio-dia", Vector2(0.012, y), 0.0125, PEN_RED, 0.25)
			_stroke(left, Vector2(-0.038, y - 0.0085), Vector2(0.064, y - 0.0072), 0.0008, PEN_RED)
		else:
			_write(left, str(row[1]), Vector2(cols_left[1], y), 0.0112, INK, 0.2)
			_write(left, str(row[2]), Vector2(cols_left[2], y), 0.0112, INK, 0.2)
	for i in ROWS_RIGHT.size():
		for c in 5:
			_write(right, str(ROWS_RIGHT[i][c]), Vector2(cols_right[c], 0.105 - i * ROW), 0.0098, INK, 0.2)
	var today := 0.105 - 5.0 * ROW
	_write(right, "HOJE", Vector2(-0.078, today), 0.013, INK, 0.2)
	_write(right, "Porto Novo", Vector2(-0.026, today), 0.0135, INK, 0.2)
	_write(right, "cheio", Vector2(0.033, today), 0.011, INK, 0.2)
	_stroke(right, Vector2(-0.094, today - 0.0088), Vector2(-0.002, today - 0.0078), 0.0011, INK)
	# marca de copo na página da esquerda
	var cup := _sub(left, Vector2(0.04, -0.098), 0.3)
	_ring_flat(cup, Vector2.ZERO, [0.0275], 0.0011, Color(0.8, 0.74, 0.62, Materials.K_MATTE), 40, 0.82)
	_ring_flat(cup, Vector2(0.0012, 0.0008), [0.0258], 0.0005, Color(0.84, 0.79, 0.68, Materials.K_MATTE), 40, 0.6)
	return _with_points(root, {
		"datas": [Vector3(-0.0365, 0.024, 0.0 - (0.105 - 2.0 * ROW)), Vector3.UP, Vector3(-0.123, 0.024, 0.0 - (0.105 - 3.5 * ROW)), Vector2(0.1, 0.06)],
		"lote14": [Vector3(0.2135, 0.024, -0.105), Vector3.UP, Vector3(0.112, 0.024, -0.105), Vector2(0.1, 0.0145)],
		"porto": [Vector3(0.166, 0.024, 0.0 - today), Vector3.UP, Vector3(0.082, 0.024, 0.0 - today), Vector2(0.082, 0.018)],
	})


# ------------------------------------------------------------------ rádio

static func _close_radio() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	var body := Color(0.13, 0.14, 0.15, Materials.K_PLASTIC)
	var metal := Color(0.6, 0.61, 0.63, Materials.K_METAL)
	var rubber := Color(0.05, 0.05, 0.055, Materials.K_MATTE)
	mb.add_rounded_box(_at(Vector3(0, 0.063, 0)), Vector3(0.34, 0.122, 0.22), 0.012, body, 4)
	mb.add_rounded_box(_at(Vector3(0, 0.063, -0.108)), Vector3(0.32, 0.104, 0.008), 0.0035, Color(0.2, 0.21, 0.225, Materials.K_PLASTIC), 3)
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.08, 0.08]:
			mb.add_lathe(_at(Vector3(s * 0.14, -0.006, z)), [Vector2(0.0, 0.0), Vector2(0.01, 0.0), Vector2(0.012, 0.003), Vector2(0.012, 0.01)], 16, rubber)
			_screw(mb, _facing(Vector3(s * 0.152, 0.063 + 0.043 * signf(z), -0.1122), Vector3.FORWARD), 0.0036, metal)
		for k in 6:
			mb.add_rounded_box(_at(Vector3(0.1702 * s, 0.05 + k * 0.009, 0.045)), Vector3(0.0015, 0.0036, 0.07), 0.0007, rubber, 2)
	# visor aceso, alto-falante e botões
	mb.add_rounded_box(_at(Vector3(-0.08, 0.085, -0.1118)), Vector3(0.142, 0.044, 0.004), 0.0018, Color(0.05, 0.05, 0.055, Materials.K_PLASTIC), 2)
	for k in 7:
		mb.add_rounded_box(_at(Vector3(-0.08, 0.021 + k * 0.0056, -0.1125)), Vector3(0.132, 0.0024, 0.003), 0.001, rubber, 2)
	_knob(mb, Vector3(0.078, 0.066, -0.112), 0.024, 0.019, metal)
	_knob(mb, Vector3(0.132, 0.042, -0.112), 0.0115, 0.013, metal)
	_knob(mb, Vector3(0.132, 0.082, -0.112), 0.0115, 0.013, metal)
	mb.add_rounded_box(_at(Vector3(0.078, 0.0825, -0.1318)), Vector3(0.0026, 0.0125, 0.0022), 0.0006, Color(0.95, 0.95, 0.95, Materials.K_MATTE), 2)
	mb.add_lathe(_facing(Vector3(0.024, 0.024, -0.112), Vector3.FORWARD), [Vector2(0.0056, 0.0), Vector2(0.0056, 0.002), Vector2(0.004, 0.0026)], 16, metal)
	mb.add_lathe(_facing(Vector3(0.024, 0.024, -0.1125), Vector3.FORWARD), [Vector2(0.004, 0.0015), Vector2(0.003, 0.004), Vector2(0.0, 0.0048)], 14, Color(0.95, 0.12, 0.08, Materials.K_EMISSIVE), Vector2(1.3, 1.3))
	# atrás: grades, tomada da antena, fio com a volta caída na bancada
	for k in 9:
		mb.add_rounded_box(_at(Vector3(-0.125 + k * 0.011, 0.064, 0.1105)), Vector3(0.0045, 0.07, 0.002), 0.0008, rubber, 2)
	mb.add_lathe(_at(Vector3(-0.15, 0.122, 0.085)), [Vector2(0.0095, 0.0), Vector2(0.0095, 0.006), Vector2(0.007, 0.009), Vector2(0.007, 0.016), Vector2(0.003, 0.018)], 18, metal)
	mb.add_tube(Vector3(-0.15, 0.134, 0.085), Vector3(-0.172, 0.25, 0.092), 0.0034, 0.003, 10, metal)
	mb.add_tube(Vector3(-0.172, 0.25, 0.092), Vector3(-0.19, 0.345, 0.098), 0.0022, 0.0017, 10, metal)
	mb.add_lathe(_at(Vector3(-0.19, 0.344, 0.098)), [Vector2(0.0, 0.0), Vector2(0.0034, 0.002), Vector2(0.0034, 0.006), Vector2(0.0, 0.008)], 12, metal)
	mb.add_lathe(_facing(Vector3(0.13, 0.034, 0.11), Vector3.BACK), [Vector2(0.0075, 0.0), Vector2(0.0075, 0.007), Vector2(0.0045, 0.013), Vector2(0.0045, 0.018)], 14, rubber)
	_wire(mb, [Vector3(0.13, 0.034, 0.126), Vector3(0.132, 0.03, 0.185), Vector3(0.12, -0.002, 0.16), Vector3(0.06, -0.0015, 0.17)], 0.0032, rubber)
	_wire(mb, [Vector3(0.06, -0.0015, 0.17), Vector3(0.0, -0.0015, 0.18), Vector3(-0.01, -0.0015, 0.145), Vector3(-0.09, -0.0015, 0.15)], 0.0032, rubber)
	# microfone no gancho, com o fio enrolado
	var mic := _at(Vector3(0.196, 0.062, -0.03), Vector3(0, 0, 0.05))
	mb.add_rounded_box(mic, Vector3(0.032, 0.088, 0.054), 0.012, body.lightened(0.07), 4)
	mb.add_rounded_box(mic.translated_local(Vector3(0.0165, 0.012, 0.0)), Vector3(0.004, 0.03, 0.016), 0.0018, Color(0.75, 0.22, 0.12, Materials.K_PLASTIC), 2)
	for k in 5:
		mb.add_rounded_box(mic.translated_local(Vector3(0.0158, -0.012 - k * 0.0058, 0.0)), Vector3(0.0015, 0.0022, 0.026), 0.0006, rubber, 2)
	var last := Vector3(0.196, 0.018, -0.03)
	for k in range(1, 73):
		var t := k / 72.0
		var a := t * TAU * 9.0
		var p := Vector3(lerpf(0.196, 0.16, t), lerpf(0.012, 0.0045, t) + sin(a) * 0.0055, lerpf(-0.03, 0.1, t) + cos(a) * 0.0055)
		mb.add_tube(last, p, 0.0014, 0.0014, 6, rubber)
		last = p
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Radio"))
	var screen := _sheet(root, "Visor", Vector3(-0.08, 0.085, -0.1142), Vector3.FORWARD, Vector2(0.13, 0.034), Color(0.98, 0.5, 0.1, Materials.K_EMISSIVE), 0.0, Vector2(0.75, 0.75))
	_print(screen, "CANAL 07", Vector2(0, 0.0), 0.022, Color(0.12, 0.05, 0.0))
	var tape := _sheet(root, "Fita", Vector3(0.078, 0.1035, -0.1128), Vector3.FORWARD, Vector2(0.062, 0.0165), Color(0.93, 0.92, 0.84, Materials.K_MATTE), 0.05)
	_write(tape, "ELES", Vector2(0, 0.0), 0.0165, Color(0.1, 0.1, 0.14), 0.18)
	var plate := _sheet(root, "Plaqueta", Vector3(0.07, 0.074, 0.1106), Vector3.BACK, Vector2(0.09, 0.046), Color(0.72, 0.73, 0.75, Materials.K_METAL))
	_print(plate, "PATRIMÔNIO", Vector2(0.012, 0.014), 0.0082, Color(0.1, 0.1, 0.12))
	_print(plate, "0", Vector2(-0.009, -0.003), 0.0135, Color(0.1, 0.1, 0.12))
	_ring_flat(plate, Vector2(-0.029, 0.0), [0.0112, 0.0092], 0.0007, Color(0.12, 0.14, 0.2, Materials.K_MATTE), 28, 0.72)
	for k in 5:
		var a := PI * 0.5 + TAU * k / 5.0
		if k != 3:
			_stroke(plate, Vector2(-0.029, 0.0), Vector2(-0.029, 0.0) + Vector2.from_angle(a) * 0.006, 0.0022, Color(0.12, 0.14, 0.2))
	for k in 16:
		var c := Vector2(0.002 + float(k * 7 % 16) * 0.0021, -0.0075 + float(k * 11 % 16) * 0.0009)
		var a := 0.62 + 0.09 * float(k * 5 % 4) - (1.5 if k % 5 == 2 else 0.0)
		var d := Vector2.from_angle(a) * (0.006 + 0.0019 * (k % 4))
		_stroke(plate, c - d, c + d, 0.0009 + 0.0004 * (k % 2), Color(0.52, 0.53, 0.55) if k % 3 else Color(0.86, 0.87, 0.89))
	return _with_points(root, {
		"fita": [Vector3(0.0415, 0.1015, -0.115), Vector3.FORWARD, Vector3(0.078, 0.1035, -0.115), Vector2(0.042, 0.017)],
		"placa": [Vector3(0.108, 0.057, 0.113), Vector3.BACK, Vector3(0.07, 0.074, 0.113), Vector2(0.06, 0.036)],
	})


# ------------------------------------------------------------------ recibo

static func _close_receipt() -> Node3D:
	var root := Node3D.new()
	var mb := MeshBuilder.new()
	mb.add_rounded_box(_at(Vector3.ZERO), Vector3(0.26, 0.36, 0.0012), 0.0005, PAPER, 2)
	root.add_child(mb.to_instance(Materials.get_material("exam"), "Papel"))
	var ink := Color(0.13, 0.14, 0.17)
	var front := _sheet(root, "Frente", Vector3(0, 0, -0.0008), Vector3.FORWARD, Vector2(0.258, 0.358), PAPER)
	for y: float in [0.06, -0.06]:
		_patch(front, Vector2(0, y), Vector2(0.258, 0.0009), Color(0.85, 0.83, 0.76, Materials.K_MATTE))
		_patch(front, Vector2(0, y + 0.0009), Vector2(0.258, 0.0006), Color(1.0, 0.99, 0.95, Materials.K_MATTE))
	_print(front, "TERMO DE SAÍDA", Vector2(-0.034, 0.148), 0.0195, ink)
	_patch(front, Vector2(0, 0.133), Vector2(0.22, 0.0012), _matte(ink))
	_print(front, "LOTE 14", Vector2(-0.07, 0.108), 0.024, ink)
	_print(front, "212 aparelhos", Vector2(0.056, 0.1075), 0.0145, ink)
	_print(front, "Liberado para reciclagem", Vector2(-0.026, 0.08), 0.0165, ink)
	for k in 2:
		_patch(front, Vector2(-0.01, 0.046 - k * 0.0175), Vector2(0.2, 0.0007), Color(0.6, 0.62, 0.66, Materials.K_MATTE))
	_print(front, "Ordem judicial nº", Vector2(-0.066, 0.0525), 0.0105, ink)
	_print(front, "Destino:", Vector2(-0.0885, 0.035), 0.0105, ink)
	_write(front, "Boa Maré", Vector2(-0.042, 0.036), 0.0135, INK, 0.25)
	_depot_stamp(front, Vector2(0.046, -0.07), 0.16, "14")
	_depot_signature(front, Vector2(0.003, -0.095))
	_patch(front, Vector2(0.0, -0.128), Vector2(0.15, 0.0008), Color(0.6, 0.62, 0.66, Materials.K_MATTE))
	_print(front, "Responsável", Vector2(0.0, -0.137), 0.0095, ink)
	_hole(front, Vector2(0.0, 0.168))
	var back := _sheet(root, "Verso", Vector3(0, 0, 0.0008), Vector3.BACK, Vector2(0.258, 0.358), PAPER)
	for y: float in [0.06, -0.06]:
		_patch(back, Vector2(0, y), Vector2(0.258, 0.0008), Color(0.87, 0.85, 0.78, Materials.K_MATTE))
	_write(back, "G. — metade agora,\nmetade na entrega.", Vector2(-0.01, 0.028), 0.0215, Color(0.36, 0.36, 0.38), 0.24)
	_hole(back, Vector2(0.0, 0.168))
	return _with_points(root, {
		"lote14": [Vector3(0.018, 0.108, -0.002), Vector3.FORWARD, Vector3(0.032, 0.094, -0.002), Vector2(0.092, 0.036)],
		"carimbo": [Vector3(-0.108, -0.034, -0.002), Vector3.FORWARD, Vector3(-0.046, -0.07, -0.002), Vector2(0.068, 0.068)],
		"verso": [Vector3(0.09, 0.014, 0.002), Vector3.BACK, Vector3(-0.01, 0.028, 0.002), Vector2(0.1, 0.038)],
	})


## Carimbo redondo do depósito de apreendidos, com o nome em volta e falhas de tinta; no meio, o número do lote.
static func _depot_stamp(s: Node3D, at: Vector2, turn: float, lot: String, size: float = 1.0) -> void:
	var st := _sub(s, at, turn)
	st.scale = Vector3(size, size, 1.0)
	_ring_flat(st, Vector2.ZERO, [0.056, 0.0535, 0.037], 0.0011, _matte(STAMP), 48)
	var around := "DEPÓSITO DE BENS APREENDIDOS ·"
	for k in around.length():
		var a := PI * 0.5 - TAU * (k + 0.5) / around.length()
		var l := _sub(st, Vector2(cos(a), sin(a)) * 0.0452, a - PI * 0.5)
		_print(l, around[k], Vector2.ZERO, 0.0108, STAMP)
	_print(st, lot, Vector2(0, 0.0035), 0.034, STAMP)
	_print(st, "SAÍDA", Vector2(0, -0.0175), 0.0092, STAMP)
	_speckle(st, Rect2(-0.058, -0.058, 0.116, 0.116), 120, 0.0011, PAPER)


## Assinatura de quem responde pelo depósito: a mesma mão em todo papel que passa por ele, sempre com a tinta
## arrastada para a direita.
static func _depot_signature(s: Node3D, at: Vector2, size: float = 1.0) -> void:
	var g := _sub(s, at, 0.0)
	g.scale = Vector3(size, size, 1.0)
	var dark := Color(0.09, 0.1, 0.2)
	var last := Vector2.ZERO
	for k in 91:
		var t := k / 90.0
		var p := Vector2(-0.059 + 0.118 * t + 0.0052 * sin(t * 44.0), -0.004 + 0.008 * t + 0.0135 * (1.0 - 0.6 * t) * sin(t * 21.0 + 0.4) + 0.005 * sin(t * 44.0 + 1.4) * (1.0 - t))
		if k > 0:
			_stroke(g, last, p, 0.0012 + 0.0004 * sin(t * 21.0), dark)
		last = p
	for k in 9:
		var y := -0.013 + 0.0024 * k
		_stroke(g, Vector2(0.023 + 0.004 * (k * 5 % 4), y), Vector2(0.071 + 0.005 * (k * 3 % 4), y + 0.0014), 0.0011, PAPER.lerp(dark, 0.2 - 0.012 * k))


static func _hole(s: Node3D, at: Vector2) -> void:
	_patch(s, at, Vector2(0.0042, 0.0042), Color(0.24, 0.17, 0.12, Materials.K_MATTE))


# ------------------------------------------------------------------ peças de desenho

static func _matte(c: Color) -> Color:
	return Color(c.r, c.g, c.b, Materials.K_MATTE)


static func _at(p: Vector3, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(euler), p)


static func _with_points(root: Node3D, points: Dictionary) -> Node3D:
	root.set_meta("pontos", points)
	return root


## Tira achatada que segue uma curva de Bézier (alças, cordões).
static func _ribbon(mb: MeshBuilder, bezier: Array, width: float, depth: float, col: Color) -> void:
	var a: Vector3 = bezier[0]
	for k in range(1, 15):
		var b := (bezier[0] as Vector3).bezier_interpolate(bezier[1], bezier[2], bezier[3], k / 14.0)
		var y := (b - a).normalized()
		var side := Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.BACK
		if depth < 0.002 and absf(y.x) < 0.8:
			side = Vector3.BACK                         # cordão encostado na lateral: largura ao longo de z
		var x := (side - y * y.dot(side)).normalized()
		mb.add_rounded_box(Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), Vector3(width, a.distance_to(b) + depth * 0.6, depth), depth * 0.48, col, 2)
		a = b


## Reforço que veste o fundo de um volume arredondado: a mesma forma, cortada em `top`.
static func _cup(mb: MeshBuilder, size: Vector3, radius: float, top: float, col: Color) -> void:
	var part := MeshBuilder.new()
	part.add_rounded_box(Transform3D.IDENTITY, size, radius, col, 6)
	for i in part.verts.size():
		part.verts[i].y = minf(part.verts[i].y, top)
	mb.append_builder(part)


## Fio redondo ao longo de uma curva de Bézier.
static func _wire(mb: MeshBuilder, bezier: Array, radius: float, col: Color) -> void:
	var a: Vector3 = bezier[0]
	for k in range(1, 21):
		var b := (bezier[0] as Vector3).bezier_interpolate(bezier[1], bezier[2], bezier[3], k / 20.0)
		mb.add_tube(a, b, radius, radius, 8, col)
		a = b


## Debrum: contorno arredondado, em relevo, no plano XY.
static func _piping(mb: MeshBuilder, center: Vector3, size: Vector2, radius: float, thick: float, col: Color) -> void:
	var pts: Array[Vector3] = []
	var h := size * 0.5 - Vector2.ONE * radius
	for c: Array in [[Vector2(h.x, h.y), 0.0], [Vector2(-h.x, h.y), PI * 0.5], [Vector2(-h.x, -h.y), PI], [Vector2(h.x, -h.y), PI * 1.5]]:
		for i in 5:
			var p := (c[0] as Vector2) + Vector2.from_angle(float(c[1]) + PI * 0.5 * i / 4.0) * radius
			pts.append(center + Vector3(p.x, p.y, 0.0))
	for i in pts.size():
		mb.add_tube(pts[i], pts[(i + 1) % pts.size()], thick, thick, 6, col)


## Base cujo eixo Y aponta para `normal`, para peças torneadas presas numa face.
static func _facing(at: Vector3, normal: Vector3) -> Transform3D:
	return Transform3D(Basis(Quaternion(Vector3.UP, normal)), at)


static func _screw(mb: MeshBuilder, xf: Transform3D, r: float, col: Color) -> void:
	mb.add_lathe(xf, [Vector2(r, 0.0), Vector2(r, r * 0.35), Vector2(r * 0.7, r * 0.55), Vector2(0.0, r * 0.6)], 14, col)
	mb.add_box_xf(xf.translated_local(Vector3(0, r * 0.6, 0)), Vector3(r * 1.3, r * 0.08, r * 0.28), Color(0.05, 0.05, 0.055, Materials.K_MATTE))


## Botão giratório de frente para −Z, com a borda chanfrada e o miolo rebaixado.
static func _knob(mb: MeshBuilder, center: Vector3, radius: float, depth: float, col: Color) -> void:
	var r := radius
	mb.add_lathe(_facing(center, Vector3.FORWARD), [Vector2(r * 1.12, 0.0), Vector2(r * 1.12, depth * 0.12), Vector2(r, depth * 0.16), Vector2(r * 0.95, depth * 0.88),
		Vector2(r * 0.86, depth), Vector2(r * 0.74, depth), Vector2(r * 0.7, depth * 0.94), Vector2(0.0, depth * 0.94)], 36, col)
	for k in 18:
		var a := TAU * k / 18.0
		var d := Vector3(cos(a), sin(a), 0.0)
		mb.add_tube(center + d * r * 0.985 + Vector3(0, 0, -depth * 0.18), center + d * r * 0.94 + Vector3(0, 0, -depth * 0.86), r * 0.035, r * 0.035, 5, col.darkened(0.45))


static func _ring(mb: MeshBuilder, center: Vector3, radii: Array, thick: float, col: Color, seg: int) -> void:
	for k in seg:
		var a := TAU * k / seg
		var b := TAU * (k + 1) / seg
		for r: float in radii:
			mb.add_tube(center + Vector3(cos(a), sin(a), 0) * r, center + Vector3(cos(b), sin(b), 0) * r, thick, thick, 4, col)


## Folha (papel, etiqueta, tela) de frente para `normal`: quem escreve nela usa x para a direita e y para cima
## de quem lê. `turn` gira a folha no próprio plano. Papel fosco ganha beirada encardida.
static func _sheet(parent: Node3D, sheet_name: String, at: Vector3, normal: Vector3, size: Vector2, col: Color, turn: float = 0.0,
		uv2: Vector2 = Vector2.ZERO) -> Node3D:
	var up := Vector3.UP if absf(normal.y) < 0.9 else (Vector3.FORWARD if normal.y > 0.0 else Vector3.BACK)
	var x := up.cross(normal).normalized()
	var s := Node3D.new()
	s.name = sheet_name
	s.transform = Transform3D(Basis(x, normal.cross(x), normal) * Basis(Vector3.BACK, turn), at)
	parent.add_child(s)
	s.add_child(_aged_paper(size, col, hash(sheet_name)) if col.a < 0.1 else _quad(Vector2.ZERO, size, col, 0.0, uv2))
	s.set_meta("camada", 1)
	return s


static func _aged_paper(size: Vector2, col: Color, seed_value: int) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value % 1000
	noise.frequency = 18.0
	var mb := MeshBuilder.new()
	var n := Vector2i(maxi(4, int(size.x / 0.011)), maxi(4, int(size.y / 0.011)))
	var shade := func(p: Vector2) -> Color:
		var edge := maxf(absf(p.x) / size.x, absf(p.y) / size.y) * 2.0
		var dirt := clampf(noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5, 0.0, 1.0)
		var k := 0.05 * dirt + 0.12 * smoothstep(0.8, 1.0, edge) * dirt
		return Color(col.r * (1.0 - k * 0.8), col.g * (1.0 - k), col.b * (1.0 - k * 1.5), col.a)
	for j in n.y:
		for i in n.x:
			var a := Vector2(float(i) / n.x - 0.5, float(j) / n.y - 0.5) * size
			var b := Vector2(float(i + 1) / n.x - 0.5, float(j + 1) / n.y - 0.5) * size
			var c := [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
			var at := mb.verts.size()
			mb.add_quad_colors(Vector3(a.x, a.y, 0), Vector3(b.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(a.x, b.y, 0), Vector3.BACK,
				shade.call(c[0]), shade.call(c[1]), shade.call(c[2]), shade.call(c[3]), Vector2.ZERO)
			for q in 4:
				mb.uvs[at + q] = c[q]                   # em metros, para a fibra do papel
	return mb.to_instance(Materials.get_material("exam"), "Folha", false)


## Outro sistema de eixos sobre a mesma folha, deslocado e girado (carimbos, letras em volta de um círculo).
static func _sub(s: Node3D, at: Vector2, turn: float) -> Node3D:
	var n := Node3D.new()
	n.transform = Transform3D(Basis(Vector3.BACK, turn), Vector3(at.x, at.y, _layer(s)))
	n.set_meta("camada", 0)
	s.add_child(n)
	return n


## Cada desenho fica um fio acima do anterior, para não brigar pelo mesmo plano.
static func _layer(s: Node3D) -> float:
	var k := int(s.get_meta("camada", 1))
	s.set_meta("camada", k + 1)
	return LIFT * (0.35 + 0.06 * k)


static func _quad(at: Vector2, size: Vector2, col: Color, z: float, uv2: Vector2 = Vector2.ZERO) -> MeshInstance3D:
	var mb := MeshBuilder.new()
	var h := size * 0.5
	mb.add_quad(Vector3(at.x - h.x, at.y - h.y, z), Vector3(at.x + h.x, at.y - h.y, z), Vector3(at.x + h.x, at.y + h.y, z), Vector3(at.x - h.x, at.y + h.y, z),
		Vector3.BACK, col, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, uv2)
	return mb.to_instance(Materials.get_material("exam"), "Forma", false)


static func _patch(s: Node3D, at: Vector2, size: Vector2, col: Color) -> void:
	s.add_child(_quad(at, size, col, _layer(s)))


static func _stroke(s: Node3D, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var t := _sub(s, (a + b) * 0.5, (b - a).angle())
	t.add_child(_quad(Vector2.ZERO, Vector2(a.distance_to(b) + width * 0.6, width), _matte(col), 0.0))


static func _frame(s: Node3D, size: Vector2, width: float, col: Color) -> void:
	for k: float in [-1.0, 1.0]:
		_patch(s, Vector2(0, k * size.y * 0.5), Vector2(size.x, width), col)
		_patch(s, Vector2(k * size.x * 0.5, 0), Vector2(width, size.y), col)


## Aro desenhado; `arc` < 1 deixa a volta incompleta.
static func _ring_flat(s: Node3D, at: Vector2, radii: Array, width: float, col: Color, seg: int, arc: float = 1.0) -> void:
	var mb := MeshBuilder.new()
	for r: float in radii:
		for k in int(seg * arc):
			var a := Vector2.from_angle(TAU * k / seg)
			var b := Vector2.from_angle(TAU * (k + 1) / seg)
			var p := func(v: Vector2, q: float) -> Vector3: return Vector3(at.x + v.x * q, at.y + v.y * q, 0.0)
			mb.add_quad(p.call(a, r - width), p.call(b, r - width), p.call(b, r + width), p.call(a, r + width), Vector3.BACK, col,
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var mi := mb.to_instance(Materials.get_material("exam"), "Aro", false)
	mi.position.z = _layer(s)
	s.add_child(mi)


## Pintinhas da cor do fundo por cima de um desenho: giz falhado, carimbo com pouca tinta.
static func _speckle(s: Node3D, area: Rect2, count: int, size: float, col: Color) -> void:
	var mb := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	for k in count:
		var c := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		var r := size * rng.randf_range(0.3, 1.0)
		var turn := rng.randf() * TAU
		var pts: Array[Vector3] = []
		for i in 5:
			var p := c + Vector2.from_angle(turn + TAU * i / 5.0) * r * rng.randf_range(0.4, 1.0) * Vector2(1.6, 0.7)
			pts.append(Vector3(p.x, p.y, 0.0))
		for i in range(1, 4):
			mb.add_tri(pts[0], pts[i], pts[i + 1], Vector3.BACK, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var mi := mb.to_instance(Materials.get_material("exam"), "Falhas", false)
	mi.position.z = _layer(s) + LIFT * 0.4
	s.add_child(mi)


## Faixa vertical em degradê, de cima para baixo.
static func _gradient(s: Node3D, at: Vector2, size: Vector2, top: Color, bottom: Color, energy: float) -> void:
	var mb := MeshBuilder.new()
	var h := size * 0.5
	mb.add_quad_colors(Vector3(at.x - h.x, at.y - h.y, 0), Vector3(at.x + h.x, at.y - h.y, 0), Vector3(at.x + h.x, at.y + h.y, 0), Vector3(at.x - h.x, at.y + h.y, 0),
		Vector3.BACK, bottom, bottom, top, top, Vector2(energy, energy))
	var mi := mb.to_instance(Materials.get_material("exam"), "Fundo", false)
	mi.position.z = _layer(s)
	s.add_child(mi)


## Vinco de papel dobrado.
static func _crease(s: Node3D, size: Vector2) -> void:
	_patch(s, Vector2(0, -0.002), Vector2(size.x, 0.0007), Color(0.78, 0.76, 0.69, Materials.K_MATTE))
	_patch(s, Vector2(size.x * 0.02, 0), Vector2(0.0007, size.y), Color(0.82, 0.8, 0.73, Materials.K_MATTE))


## Pedaço de etiqueta rasgado: a borda esquerda é um serrilhado irregular.
static func _torn(parent: Node3D, at: Vector3, width: float, height: float) -> Node3D:
	var s := Node3D.new()
	s.name = "Etiqueta"
	s.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.BACK, 0.06), at)
	parent.add_child(s)
	var mb := MeshBuilder.new()
	var steps := 7
	for k in steps:
		var y0 := -height * 0.5 + height * k / steps
		var y1 := -height * 0.5 + height * (k + 1) / steps
		var x0 := -width * 0.5 + width * 0.12 * float((k * 5 + 2) % 4) / 3.0
		var x1 := -width * 0.5 + width * 0.12 * float((k * 5 + 7) % 4) / 3.0
		mb.add_quad(Vector3(x0, y0, 0), Vector3(width * 0.5, y0, 0), Vector3(width * 0.5, y1, 0), Vector3(x1, y1, 0), Vector3.BACK, Color(0.95, 0.95, 0.93, Materials.K_MATTE),
			Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	s.add_child(mb.to_instance(Materials.get_material("exam"), "Papel", false))
	return s


## Retrato simples: fundo, ombros, cabeça, cabelo e rosto. `kid`: uniforme com gola e sorriso maior.
static func _portrait(s: Node3D, at: Vector2, h: float, skin: Color, hair: Color, shirt: Color, bg: Color, kid: bool = false) -> void:
	var u := h * 0.5
	if not kid:
		_patch(s, at, Vector2(h * 0.86, h), _matte(bg))
	_disc(s, at + Vector2(0, -u * (0.95 if kid else 0.98)), Vector2(u * 0.72, u * 0.52), shirt, 0.0, PI)
	_disc(s, at + Vector2(0, -u * 0.42), Vector2(u * 0.17, u * 0.26), skin.darkened(0.12))
	if kid:
		_disc(s, at + Vector2(0, -u * 0.5), Vector2(u * 0.25, u * 0.13), Color(0.12, 0.26, 0.56))
	_disc(s, at + Vector2(0, u * 0.2), Vector2(u * 0.4, u * 0.48), hair)
	_disc(s, at + Vector2(0, u * 0.06), Vector2(u * 0.33, u * 0.42), skin)
	for k: float in [-1.0, 1.0]:
		_disc(s, at + Vector2(k * u * 0.13, u * 0.11), Vector2(u * 0.045, u * 0.05), Color(0.07, 0.05, 0.04))
	_disc(s, at + Vector2(0, -u * 0.1), Vector2(u * (0.15 if kid else 0.13), u * (0.1 if kid else 0.075)), Color(0.96, 0.94, 0.92), PI, TAU)


static func _disc(s: Node3D, at: Vector2, radii: Vector2, col: Color, from: float = 0.0, to: float = TAU) -> void:
	var mb := MeshBuilder.new()
	var seg := 24
	for k in seg:
		var a := lerpf(from, to, float(k) / seg)
		var b := lerpf(from, to, float(k + 1) / seg)
		mb.add_tri(Vector3(at.x, at.y, 0), Vector3(at.x + cos(a) * radii.x, at.y + sin(a) * radii.y, 0), Vector3(at.x + cos(b) * radii.x, at.y + sin(b) * radii.y, 0),
			Vector3.BACK, _matte(col), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var mi := mb.to_instance(Materials.get_material("exam"), "Disco", false)
	mi.position.z = _layer(s)
	s.add_child(mi)


## Texto impresso, com `h` de altura de letra.
static func _print(s: Node3D, text: String, at: Vector2, h: float, col: Color) -> Label3D:
	return _label(s, text, at, h, col, UITheme.font(UITheme.FONT_TITLE), 0.0)


## Texto escrito à mão: letra mais fina e inclinada.
static func _write(s: Node3D, text: String, at: Vector2, h: float, col: Color, slant: float) -> Label3D:
	return _label(s, text, at, h, col, UITheme.font(UITheme.FONT_CONDENSED), slant)


static func _label(s: Node3D, text: String, at: Vector2, h: float, col: Color, f: Font, slant: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = f
	l.font_size = 96
	l.pixel_size = h / 96.0 * 1.12
	l.outline_size = 0
	l.modulate = Color(col.r, col.g, col.b)
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.transform = Transform3D(Basis(Vector3.RIGHT, Vector3(slant, 1, 0), Vector3.BACK), Vector3(at.x, at.y, _layer(s) + LIFT * 0.3))
	s.add_child(l)
	return l
