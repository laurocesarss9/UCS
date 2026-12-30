class_name CarShell
extends RefCounted
## Junta a lataria de um veículo: recebe superfícies em grade da metade direita, espelha, solda as normais
## pela posição (o brilho corre de uma peça para a outra sem emenda) e entrega cada peça (corpo, portas) num
## MeshBuilder, com os vidros à parte.
##
## Cores e classes de material vão no vértice (shaders/vehicle.gdshaderinc): COLOR.rgb = cor, COLOR.a =
## classe, UV2.x = canal de luz.

## Classes de material (COLOR.a).
const MATTE := 0.0
const RUBBER := 0.1
const PLASTIC := 0.2
const FABRIC := 0.3
const PAINT := 0.4
const CHROME := 0.5
const METAL := 0.6
const GLASS := 0.8
const LENS := 0.9
const LAMP := 1.0

## Canais de luz (UV2.x). INSIDE: o que a luz do salão do ônibus clareia à noite. STROBE_A e B: a sirene escondida, de
## lente fumê, que apagada não se vê; o sombreador compensa o escuro da lente.
enum Lamp { NONE, HEAD, DAY, TAIL, STOP, REVERSE, LEFT, RIGHT, SIREN_A, SIREN_B, DASH, SIGN, INSIDE, STROBE_A, STROBE_B }

## O que se mexe dentro da malha (UV2.y; ver move_part em shaders/vehicle.gdshaderinc). As folhas das portas de
## ônibus giram em volta da borda da frente (LEAF_FRONT) ou da de trás.
enum Moves { NO, WHEEL_REAR, WHEEL_FRONT, PERSON, LEAF_FRONT, LEAF_BACK, FORK, STAND }

## Materiais prontos: [cor + classe, canal].
enum Mat { PAINT, GAP, TRIM, RUBBER, GLASS, CHROME, METAL, DARK, FABRIC, PANEL, LENS, TAIL_LENS, HEAD, DAY, TAIL, STOP,
	REVERSE, TURN_L, TURN_R, WHITE, SIREN_A, SIREN_B, DASH, PAINT_IN, AMBER, SILVER, LINER,
	IN_WALL, IN_FLOOR, IN_SEAT, IN_SHELL, IN_POLE, IN_LAMP, PANE, STROBE_A, STROBE_B }

const LOOK := {
	Mat.PAINT: [Color(1, 1, 1, PAINT), Lamp.NONE],
	Mat.PAINT_IN: [Color(0.55, 0.55, 0.55, PAINT), Lamp.NONE],
	Mat.GAP: [Color(0.02, 0.02, 0.022, MATTE), Lamp.NONE],
	Mat.TRIM: [Color(0.07, 0.072, 0.076, PLASTIC), Lamp.NONE],
	Mat.RUBBER: [Color(0.05, 0.05, 0.052, RUBBER), Lamp.NONE],
	Mat.GLASS: [Color(0.1, 0.12, 0.125, GLASS), Lamp.NONE],
	Mat.CHROME: [Color(0.78, 0.79, 0.8, CHROME), Lamp.NONE],
	Mat.METAL: [Color(0.42, 0.43, 0.45, METAL), Lamp.NONE],
	Mat.SILVER: [Color(0.66, 0.67, 0.69, METAL), Lamp.NONE],
	Mat.DARK: [Color(0.035, 0.035, 0.038, MATTE), Lamp.NONE],
	Mat.FABRIC: [Color(0.13, 0.135, 0.145, FABRIC), Lamp.NONE],
	Mat.PANEL: [Color(0.1, 0.1, 0.105, PLASTIC), Lamp.NONE],
	Mat.LINER: [Color(0.55, 0.54, 0.52, FABRIC), Lamp.NONE],
	Mat.LENS: [Color(0.12, 0.125, 0.13, LENS), Lamp.NONE],
	Mat.TAIL_LENS: [Color(0.36, 0.02, 0.025, LENS), Lamp.NONE],
	Mat.AMBER: [Color(0.75, 0.3, 0.03, LENS), Lamp.NONE],
	Mat.WHITE: [Color(0.9, 0.9, 0.88, PLASTIC), Lamp.NONE],
	Mat.HEAD: [Color(0.95, 0.96, 1.0, LAMP), Lamp.HEAD],
	Mat.DAY: [Color(0.9, 0.95, 1.0, LAMP), Lamp.DAY],
	Mat.TAIL: [Color(0.85, 0.03, 0.03, LAMP), Lamp.TAIL],
	Mat.STOP: [Color(0.85, 0.03, 0.03, LAMP), Lamp.STOP],
	Mat.REVERSE: [Color(0.92, 0.92, 0.9, LAMP), Lamp.REVERSE],
	Mat.TURN_L: [Color(1.0, 0.45, 0.05, LAMP), Lamp.LEFT],
	Mat.TURN_R: [Color(1.0, 0.45, 0.05, LAMP), Lamp.RIGHT],
	Mat.SIREN_A: [Color(1.0, 0.07, 0.06, LAMP), Lamp.SIREN_A],
	Mat.SIREN_B: [Color(0.1, 0.25, 1.0, LAMP), Lamp.SIREN_B],
	Mat.DASH: [Color(0.05, 0.12, 0.15, LAMP), Lamp.DASH],
	# salão do ônibus; PANE = janela opaca, de longe, que acende com ele
	Mat.IN_WALL: [Color(0.66, 0.66, 0.63, PLASTIC), Lamp.INSIDE],
	Mat.IN_FLOOR: [Color(0.23, 0.24, 0.25, RUBBER), Lamp.INSIDE],
	Mat.IN_SEAT: [Color(0.1, 0.24, 0.46, FABRIC), Lamp.INSIDE],
	Mat.IN_SHELL: [Color(0.36, 0.38, 0.41, PLASTIC), Lamp.INSIDE],
	Mat.IN_POLE: [Color(0.94, 0.7, 0.07, PLASTIC), Lamp.INSIDE],
	Mat.IN_LAMP: [Color(0.93, 0.97, 1.0, LAMP), Lamp.INSIDE],
	Mat.PANE: [Color(0.1, 0.12, 0.125, GLASS), Lamp.INSIDE],
	Mat.STROBE_A: [Color(0.105, 0.004, 0.004, LAMP), Lamp.STROBE_A],
	Mat.STROBE_B: [Color(0.004, 0.012, 0.105, LAMP), Lamp.STROBE_B],
}

## Peças: as da direita espelham nas da esquerda.
enum Part { BODY, DOOR_FR, DOOR_RR, DOOR_FL, DOOR_RL, FORK, LEGS, SWING, STAND }
const PART_NAMES := ["corpo", "porta_dd", "porta_td", "porta_de", "porta_te", "garfo", "canelas", "balanca", "descanso"]
const MIRROR_PART := {Part.BODY: Part.BODY, Part.DOOR_FR: Part.DOOR_FL, Part.DOOR_RR: Part.DOOR_RL}
const MIRROR_MAT := {Mat.TURN_R: Mat.TURN_L, Mat.STROBE_B: Mat.STROBE_A}

const WELD := 4096.0
const HOLE := -1
const LEFT_ONLY := 4096          # somado ao código da célula: vão só na direita (porta de ônibus)

var solid: Dictionary = {}       # Part → MeshBuilder
var glass: Dictionary = {}       # Part → MeshBuilder (só quando os vidros são transparentes)
## Vidros numa malha própria (transparentes) ou junto da lataria (opacos).
var clear_glass := false

var _ids: Dictionary = {}
var _pos := PackedVector3Array()
var _sum := PackedVector3Array()
var _quads := PackedInt32Array()       # 4 vértices soldados, material, peça, lados (7 por quadrilátero)

enum { RIGHT_SIDE, BOTH_SIDES, LEFT_SIDE }


func builder(part: int, see_through: bool = false) -> MeshBuilder:
	var d := glass if see_through and clear_glass else solid
	if not d.has(part):
		d[part] = MeshBuilder.new()
	return d[part]


static func code(mat: int, part: int = Part.BODY) -> int:
	return mat + part * 64


## Superfície em grade: rows[i][j]. `cell` (i, j) → code(material, peça) ou HOLE. `out` diz para onde olha a
## célula `probe`; o resto da grade acompanha.
func grid(rows: Array, cell: Callable, group: int, out: Vector3, probe: Vector2i = Vector2i.ZERO, mirror: bool = true) -> void:
	var ni := rows.size()
	var nj := (rows[0] as PackedVector3Array).size()
	var ids: Array[PackedInt32Array] = []
	for r: PackedVector3Array in rows:
		var line := PackedInt32Array()
		line.resize(nj)
		for j in nj:
			line[j] = _weld(r[j], group)
		ids.append(line)
	var pi := clampi(probe.x, 0, ni - 2)
	var pj := clampi(probe.y, 0, nj - 2)
	var test := _face((rows[pi] as PackedVector3Array)[pj], (rows[pi] as PackedVector3Array)[pj + 1],
		(rows[pi + 1] as PackedVector3Array)[pj + 1], (rows[pi + 1] as PackedVector3Array)[pj])
	var flip := test.dot(out) < 0.0
	for i in ni - 1:
		for j in nj - 1:
			var c := int(cell.call(i, j))
			if c == HOLE:
				continue
			var sides := BOTH_SIDES if mirror else RIGHT_SIDE
			if c >= LEFT_ONLY:
				c -= LEFT_ONLY
				sides = LEFT_SIDE
			var a := ids[i][j]
			var b := ids[i][j + 1]
			var d := ids[i + 1][j]
			var e := ids[i + 1][j + 1]
			var n := _face(_pos[a], _pos[b], _pos[e], _pos[d])
			if flip:
				n = -n
			_sum[a] += n
			_sum[b] += n
			_sum[e] += n
			_sum[d] += n
			# a ordem guardada já é a de desenho (horária vista de fora)
			if flip:
				_quads.append_array([a, b, e, d, c % 64, c / 64, sides])
			else:
				_quads.append_array([a, d, e, b, c % 64, c / 64, sides])


## Normal (com o tamanho da área) do quadrilátero a, b, c, d em volta do perímetro.
static func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> Vector3:
	return (c - a).cross(d - b)


func _weld(p: Vector3, group: int) -> int:
	var k := Vector4i(roundi(p.x * WELD), roundi(p.y * WELD), roundi(p.z * WELD), group)
	var id := int(_ids.get(k, -1))
	if id < 0:
		id = _pos.size()
		_ids[k] = id
		_pos.append(p)
		_sum.append(Vector3.ZERO)
	return id


## Passa as superfícies para os MeshBuilder das peças. `with_glass`: só opaco (falso) deixa tudo junto.
func finish() -> void:
	var normals := PackedVector3Array()
	normals.resize(_sum.size())
	for i in _sum.size():
		var n := _sum[i]
		if absf(_pos[i].x) < 0.0005:
			n.x = 0.0           # no eixo do carro a superfície continua do outro lado
		normals[i] = n.normalized() if n.length_squared() > 1e-16 else Vector3.UP
	var index: Dictionary = {}
	var q := 0
	while q < _quads.size():
		var mat := _quads[q + 4]
		var part := _quads[q + 5]
		if _quads[q + 6] != LEFT_SIDE:
			_emit(index, normals, q, mat, part, false)
		if _quads[q + 6] != RIGHT_SIDE:
			_emit(index, normals, q, int(MIRROR_MAT.get(mat, mat)), int(MIRROR_PART[part]), true)
		q += 7
	_ids.clear()
	_pos.clear()
	_sum.clear()
	_quads.clear()


func _emit(index: Dictionary, normals: PackedVector3Array, q: int, mat: int, part: int, mirrored: bool) -> void:
	var mb := builder(part, mat == Mat.GLASS)
	var look: Array = LOOK[mat]
	var v := PackedInt32Array([0, 0, 0, 0])
	for k in 4:
		var id := _quads[q + k]
		var key := id * 4096 + mat * 32 + part * 2 + int(mirrored)
		var at := int(index.get(key, -1))
		if at < 0:
			var p := _pos[id]
			var n := normals[id]
			if mirrored:
				p.x = -p.x
				n.x = -n.x
			at = mb.verts.size()
			mb.verts.append(p)
			mb.normals.append(n)
			mb.colors.append(look[0])
			mb.uvs.append(Vector2.ZERO)
			mb.uv2s.append(Vector2(look[1], 0.0))
			index[key] = at
		v[k] = at
	if mirrored:
		mb.indices.append_array([v[0], v[2], v[1], v[0], v[3], v[2]])
	else:
		mb.indices.append_array([v[0], v[1], v[2], v[0], v[2], v[3]])


# ------------------------------------------------------------------ peças soltas (dos dois lados)

static func look(mat: int) -> Color:
	return LOOK[mat][0]


static func channel(mat: int) -> Vector2:
	return Vector2(LOOK[mat][1], 0.0)


## Material pelo nome usado nos dados (data/vehicles/modelos.json).
static func mat_named(id: String) -> int:
	assert(Mat.has(id), "material de veículo desconhecido: " + id)
	return Mat[id]
