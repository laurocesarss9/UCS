class_name SurfaceTable
extends RefCounted
## Fachadas e pisos do jogo são desenhados pelos sombreadores (shaders/facade.gdshader e ground.gdshader), que não
## atravessam para outra engine. Aqui cada estilo vira um ladrilho que se repete: nome, quantos metros ele cobre e de que
## altura da parede sai. SurfaceBaker pinta as texturas; ScenerySource escreve as coordenadas para elas.

## Estilo de MeshBuilder → [nome, largura (m), altura (m), altura onde começa (m)].
const WALLS := {
	0: ["fachada_moderna", 12.4, 11.8, 29.5], 2: ["fachada_colonial", 13.6, 12.0, 4.6], 4: ["fachada_vidro", 12.0, 14.4, 14.4],
	5: ["fachada_tijolo_aparente", 13.2, 13.75, 0.0], 6: ["fachada_reboco", 13.2, 13.75, 0.0], 7: ["fachada_bloco", 13.2, 13.75, 0.0],
	8: ["fachada_institucional", 11.2, 14.0, 0.0], 9: ["laje", 8.0, 8.0, 0.0], 10: ["telhado_ceramico", 4.0, 5.0, 0.0],
	11: ["parede_lisa", 8.0, 8.0, 8.0], 12: ["parede_interna", 8.0, 8.0, 8.0], 13: ["tijolo", 4.0, 4.0, 8.0],
}
## Térreos diferentes do resto: estilo → [nome, largura, altura, onde começa]. Acima dele vale o andar do estilo `ABOVE`.
const GROUND_FLOOR := {
	1: ["fachada_loja", 13.8, 4.2, 0.0], 2: ["fachada_colonial_terreo", 13.6, 4.6, 0.0], 3: ["fachada_colonial_loja", 13.6, 4.6, 0.0],
}
const ABOVE := {1: 0, 2: 2, 3: 2}
## Estilos medidos no chão (x e z), e não ao longo da parede.
const LYING := [9, 10]
## Tipo de piso → [nome, largura (m), comprimento (m)].
const FLOORS := {
	0: ["piso_asfalto", 8.0, 8.0], 1: ["piso_pedra_portuguesa", 4.8, 4.8], 2: ["piso_calcadao_ondas", 5.2, 6.0], 3: ["piso_cimentado", 8.0, 8.0],
	4: ["piso_granito", 4.8, 4.8], 5: ["piso_pintura", 4.0, 4.0], 6: ["piso_grama", 8.0, 8.0], 7: ["piso_meio_fio", 4.0, 4.0],
	8: ["piso_terra", 8.0, 8.0], 9: ["piso_lajota", 2.4, 2.4], 10: ["piso_cimento_queimado", 4.0, 4.0], 11: ["piso_patio", 8.4, 8.4],
}
const CHECKERED := "piso_lajota_xadrez"         # a lajota de dois tons (UV2.x = 1)
const TINTED_FLOORS := [5, 9, 10]               # os que levam a cor do vértice
## Superfície lisa ou de ruído: não tem desenho para casar na emenda, então a emenda é larga.
const PLAIN := ["laje", "parede_lisa", "parede_interna", "piso_asfalto", "piso_cimentado", "piso_pintura", "piso_grama", "piso_meio_fio",
	"piso_terra", "piso_cimento_queimado"]


## Todas as superfícies: nome → {shader, kind, width, height, from, checker}.
static func all() -> Dictionary:
	var out := {}
	for list: Dictionary in [WALLS, GROUND_FLOOR]:
		for style: int in list:
			var s: Array = list[style]
			out[s[0]] = {"shader": "facade", "kind": style, "width": s[1], "height": s[2], "from": s[3], "checker": 0.0}
	for kind: int in FLOORS:
		var s: Array = FLOORS[kind]
		out[s[0]] = {"shader": "ground", "kind": kind, "width": s[1], "height": s[2], "from": 0.0, "checker": 0.0}
	out[CHECKERED] = (out.piso_lajota as Dictionary).merged({"checker": 1.0}, true)
	return out


## Alturas (m) em que a parede troca de ladrilho: o pé e o fim do térreo.
static func breaks(style: int) -> Array[float]:
	var out: Array[float] = []
	if not LYING.has(style):
		out.append(0.0)
	if GROUND_FLOOR.has(style):
		out.append(float(GROUND_FLOOR[style][2]))
	return out


## O ladrilho de um pedaço de parede, pela altura do meio dele.
static func wall_at(style: int, height: float) -> Array:
	if height < 0.0 and not LYING.has(style):
		return WALLS[11]
	if GROUND_FLOOR.has(style):
		return GROUND_FLOOR[style] if height < float(GROUND_FLOOR[style][2]) else WALLS[ABOVE[style]]
	return WALLS[style]
