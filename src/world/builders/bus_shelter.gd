class_name BusShelter
extends RefCounted
## Abrigo de ponto de ônibus: estrutura de aço com a cobertura em balanço, vidro no fundo, banco ripado, um cartaz
## iluminado e, no meio-fio, o totem com as linhas que param ali (BusNetwork). De frente para a rua (−Z); +X é o
## rumo dos ônibus. A faixa da frente do abrigo fica livre: a calçada passa por ela.

const STEEL := Color(0.2, 0.215, 0.23, 0.6)
const ROOF := Color(0.8, 0.81, 0.8, 0.2)
const GLASS := Color(0.7, 0.8, 0.85, 0.8)
const WOOD := Color(0.5, 0.34, 0.2, 0.0)
const BLUE := Color(0.05, 0.2, 0.47, 0.2)
const TEAL := Color(0.04, 0.4, 0.36, 0.2)
const WHITE := Color(0.93, 0.94, 0.93, 0.2)
const LIT := Vector2(1.1, 0.0)
const BACK := 0.6                      # onde fica o vidro do fundo
const TOTEM := Vector3(2.15, 0.0, -1.45)
const LAMP := Vector3(-0.05, 2.47, -0.42)
## Cartazes: [título, linha de baixo, fundo, letras]. Tudo daqui mesmo.
const POSTERS := [
	["CONECTA CELL", "TELA QUEBRADA? A GENTE RESOLVE", Color(0.98, 0.86, 0.2), Color(0.12, 0.12, 0.14)],
	["DOE SANGUE", "HEMOCENTRO DO CENTRO VELHO", Color(0.95, 0.93, 0.9), Color(0.68, 0.07, 0.09)],
	["CINEMA NA PRAÇA", "SÁBADO, 19 H · ENTRADA FRANCA", Color(0.98, 0.62, 0.3), Color(0.16, 0.07, 0.2)],
	["RÁDIO MORRO VIVO", "98,7 · A VOZ DO SABIÁ", Color(0.55, 0.86, 0.72), Color(0.04, 0.16, 0.16)],
	["FEIRA DE ORGÂNICOS", "DOMINGO, NO CALÇADÃO", Color(0.8, 0.92, 0.55), Color(0.1, 0.24, 0.08)],
	["VACINE SEU BICHO", "POSTO DA PRINCESA, ATÉ SEXTA", Color(0.72, 0.86, 0.98), Color(0.07, 0.16, 0.38)],
]


static func build(p: PropBuilder.P, batcher: CellBatcher, pr: Dictionary, layout: CityLayout) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.07)
	for x: float in [-1.76, -0.62, 0.52, 1.66]:
		p.box(Vector3(x, 1.23, BACK), Vector3(0.06, 2.46, 0.1), STEEL)
		p.box_r(Vector3(x, 2.47, -0.1), Vector3(0.05, 0.08, 1.4), tilt, STEEL)
	p.box_r(Vector3(-0.05, 2.545, -0.08), Vector3(3.9, 0.05, 1.56), tilt, ROOF)
	p.box(Vector3(-0.05, 2.6, -0.87), Vector3(3.9, 0.2, 0.035), BLUE)
	p.box(LAMP, Vector3(2.9, 0.03, 0.09), Color(0.96, 0.97, 1.0, 1.0), Vector2(1.6, 0.0))
	for k in 3:
		var x := -1.19 + 1.14 * k
		if k == 0:
			_poster(p, batcher, POSTERS[int(pr.get("stop", 0)) % POSTERS.size()], Vector3(x, 1.36, BACK))
		else:
			p.box(Vector3(x, 1.36, BACK), Vector3(1.06, 1.72, 0.02), GLASS)
		for y: float in [0.46, 2.26]:
			p.box(Vector3(x, y, BACK), Vector3(1.1, 0.05, 0.05), STEEL)
	_bench(p)
	_totem(p, batcher, pr.get("lines", []))
	var xf := p.xf
	batcher.box_shape(xf * Vector3(-0.05, 1.25, BACK), Vector3(3.5, 2.5, 0.16), xf.basis)
	batcher.box_shape(xf * Vector3(-0.16, 0.24, 0.32), Vector3(1.8, 0.48, 0.4), xf.basis)
	batcher.cylinder_shape(xf * TOTEM, 0.09, 2.7)
	var under := xf * LAMP
	batcher.mb("light_pool", under).add_height_grid(under.x, under.z, 3.4, 1, PropBuilder.pool_height(layout), Color(0.9, 0.95, 1.0) * 0.6)


## Banco: o assento fica na altura em que as pessoas sentam nos outros bancos da cidade.
static func _bench(p: PropBuilder.P) -> void:
	for x: float in [-0.86, 0.54]:
		p.box(Vector3(x, 0.22, 0.32), Vector3(0.06, 0.44, 0.34), STEEL)
	for k in 4:
		p.box(Vector3(-0.16, 0.46, 0.16 + k * 0.105), Vector3(1.8, 0.035, 0.08), WOOD)


## Cartaz com luz por trás, dos dois lados do vidro.
static func _poster(p: PropBuilder.P, batcher: CellBatcher, art: Array, at: Vector3) -> void:
	p.box(at, Vector3(1.08, 1.8, 0.09), STEEL)
	var bg: Color = art[2]
	var ink: Color = art[3]
	p.box(at, Vector3(0.96, 1.66, 0.104), Color(bg, 1.0), LIT)
	for s: float in [-1.0, 1.0]:
		var face := at + Vector3(0, 0, 0.055 * s)
		var yaw := p.xf.basis.get_euler().y + (0.0 if s < 0.0 else PI)
		# faixa e disco na cor das letras, para o cartaz não ser só texto
		p.box(face + Vector3(0, -0.5, 0), Vector3(0.96, 0.42, 0.004), Color(ink, 0.2))
		p.disc(face + Vector3(0, 0.5, 0.004 * s), Vector3(0, 0, s), 0.2, 20, Color(ink, 0.2))
		p.disc(face + Vector3(0.06, 0.56, 0.007 * s), Vector3(0, 0, s), 0.15, 18, Color(bg, 1.0), LIT)
		_text(p, batcher, art[0], face + Vector3(0, 0.02, 0), yaw, 0.92, 0.24, ink)
		_text(p, batcher, art[1], face + Vector3(0, -0.5, 0), yaw, 0.9, 0.1, bg)


## Totem do meio-fio: o ônibus em pictograma e uma tira para cada linha, para quem vem pela calçada dos dois lados.
static func _totem(p: PropBuilder.P, batcher: CellBatcher, lines: Array) -> void:
	p.box(TOTEM + Vector3(0, 1.36, 0), Vector3(0.07, 2.72, 0.07), STEEL)
	p.box(TOTEM + Vector3(0, 0.03, 0), Vector3(0.24, 0.06, 0.24), STEEL)
	var c := TOTEM + Vector3(0, 2.4, 0.3)
	p.box(c, Vector3(0.05, 0.56, 0.52), BLUE)
	for s: float in [-1.0, 1.0]:
		var f := c + Vector3(0.026 * s, 0.0, 0.0)
		p.box(f + Vector3(0, 0.02, 0), Vector3(0.01, 0.34, 0.3), WHITE)
		p.box(f + Vector3(0.002 * s, 0.075, 0), Vector3(0.01, 0.12, 0.24), BLUE)
		for z: float in [-0.1, 0.1]:
			p.box(f + Vector3(0.002 * s, -0.08, z), Vector3(0.01, 0.04, 0.05), BLUE)
			p.box(f + Vector3(0, -0.175, z), Vector3(0.01, 0.05, 0.06), WHITE)
	var yaw := p.xf.basis.get_euler().y
	for i in lines.size():
		var at := TOTEM + Vector3(0, 2.03 - i * 0.17, 0.42)
		p.box(at, Vector3(0.045, 0.15, 0.76), TEAL)
		for s: float in [-1.0, 1.0]:
			_text(p, batcher, "%s  %s" % lines[i], at + Vector3(0.023 * s, 0, 0), yaw - PI * 0.5 * s, 0.74, 0.14, Color.WHITE)


static func _text(p: PropBuilder.P, batcher: CellBatcher, text: String, at: Vector3, yaw: float, w: float, h: float, ink: Color) -> void:
	batcher.add_sign({"text": text, "pos": p.xf * at, "yaw": yaw, "width": w, "height": h, "color": Color(ink, 1.0), "bg": Color(0, 0, 0, 0),
		"kind": "street"})
