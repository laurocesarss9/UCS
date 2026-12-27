class_name ResourcePalette
extends RefCounted
## As cores e os acabamentos de uma família de recursos em duas texturas pequenas (cor; e aspereza com metal). Cada par de
## cor e acabamento vira um quadradinho, e cada triângulo aponta para o seu. Assim um carro inteiro usa um material só, e
## qualquer engine o abre certo, sem depender de cor por vértice nem do nosso sombreador.

const CELL := 4                         # lado de cada quadradinho (px): com o vizinho longe, a cor não vaza
const SIDE := 32                        # quadradinhos por lado: 1.024 pares por família

var title: String
var side := SIDE
var _place: Dictionary = {}             # cor e acabamento → posição
var _looks: Array[Array] = []           # posição → [cor, aspereza, metal]


## `per_side`: mais quadradinhos por lado, para o que tem cor demais (o mapa inteiro).
func _init(family: String, per_side: int = SIDE) -> void:
	title = family
	side = per_side


## O que está em cada posição: [cor, aspereza, metal], com os dois últimos de 0 a 255.
func listed() -> Array:
	return _looks.map(func(l: Array) -> Array: return [(l[0] as Color).to_html(false), roundi(l[1] * 255.0), roundi(l[2] * 255.0)])


## Começa de onde outra exportação parou (`listed`): o que ela gravou continua apontando para a cor certa.
func resume(looks: Array) -> void:
	for l: Array in looks:
		uv_of(Color.html(l[0]), float(l[1]) / 255.0, float(l[2]) / 255.0)


## Coordenada do quadradinho desta cor (o alfa não conta) com este acabamento.
func uv_of(color: Color, roughness: float, metallic: float) -> Vector2:
	var key := Vector3i(color.to_rgba32() | 255, roundi(roughness * 255.0), roundi(metallic * 255.0))
	var at: int = _place.get(key, -1)
	if at < 0:
		at = _looks.size()
		assert(at < side * side, "paleta %s cheia" % title)
		_place[key] = at
		_looks.append([Color(color.r, color.g, color.b), roughness, metallic])
	return (Vector2(at % side, at / side) + Vector2(0.5, 0.5)) / side


## {cor, acabamento}: a de cor em sRGB; a de acabamento como o glTF manda (verde = aspereza, azul = metal).
func images() -> Dictionary:
	var px := CELL * side
	var color := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	var finish := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	color.fill(Color(0.5, 0.5, 0.5))
	finish.fill(Color(1.0, 1.0, 0.0))
	for i in _looks.size():
		var box := Rect2i(Vector2i(i % side, i / side) * CELL, Vector2i(CELL, CELL))
		color.fill_rect(box, _looks[i][0])
		finish.fill_rect(box, Color(1.0, _looks[i][1], _looks[i][2]))
	return {"cor": color, "acabamento": finish}
