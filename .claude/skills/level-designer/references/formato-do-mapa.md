# Formato dos arquivos do mapa

Tudo conferido em `src/world/layout/` e nos dados que existem. Metros; x leste, z sul; ângulo em graus: 0 olha para o
norte, 90 para o oeste, 180 para o sul, −90 para o leste.

## Arquivo de região (`data/world/<id>.json`)

| Campo | O que é |
|---|---|
| `id`, `name`, `seed` | identidade e semente do sorteio. A semente nunca muda depois de publicada |
| `bounds`, `area` | limites e os retângulos `[x0, z0, x1, z1]` que a região ocupa |
| `residents` | quantos moradores com casa e agenda |
| `districts` | bairros: `id`, `name`, `subtitle`, `label` (ponto do nome no mapa), `map_color`, `rects`, `rumos` (o que o rádio diz para cada lado: `{"n": "os trilhos"}`) |
| `hills`, `cuts`, `bay` | relevo: morro com `center`, `radius`, `height`, `power`, `noise`, `rock_from`; corte com `rect`, `level`, `blend`; água com `quay`, `depth`, `shore` |
| `grids` | malha de ruas, veja abaixo |
| `joins`, `unsigned` | retângulos em que duas malhas se encostam; cruzamento sem placa |
| `ways` | túnel e viaduto: `plan` (pontos `[x, z, raio da curva]`), `profile` (`[distância, altura]`), `parts` (`[até, "surface" ou "tunnel" ou "viaduct", nome]`), `lanes`, `speed` em m/s |
| `special_blocks` | quadra com plano: `id`, `at` (um ponto dentro dela), `type` (`plano`, `base`, `praca`…), `name`, `plan` |
| `special_lots` | prédio com interior: `rect`, `kind`, `floors`, `shop`, `interior`, `door` |
| `pois` | lugares com nome no mapa: `id`, `name`, `pos`, `icon`; que atendem o jogador: `care` (socorro) e `custody` (entrega de detido) |
| `npcs` | gente com nome: `id`, `character`, `pos`, `face` ou `yaw`, `pose`, `barks`, `hours` |
| `props_fixed` | objeto único: banca, carro da história (`"hidden": true` até a missão mostrar) |
| `evidence` | prova no mundo: `id`, `label`, `model`, e `pos` ou `anchor` |

Só o primeiro arquivo tem `regions` (a lista das outras), `water_level`, `coast`, `favela`, `landmarks` e
`player_spawn`.

### Uma malha (`grids`)

```json
{"id": "porto_oeste", "district": "porto", "style": "colonial",
 "xs": [190, 300, 400, 500], "zs": [-600, -540, -480],
 "road_width": 8.0, "sidewalk": 3.0,
 "flow": {"x:190": "n", "x:300": "s", "z:-600": "e"},
 "x_names": ["Rua do Mirante", "Rua do Guindaste", "Rua da Cordoaria", "Rua do Carvoeiro"],
 "z_names": ["Rua dos Armazéns", "Rua da Alfândega Nova", "Rua do Senado Velho"]}
```

`xs` são ruas que correm no sentido norte-sul, no x dado; `zs`, as leste-oeste. `flow` é a mão de cada rua estreita:
alterne, para que toda quadra tenha volta. `wide` dá a largura de uma avenida: `{"z:-150": 16}`. `skip_*`, `spans` e
`merge` tiram ou juntam pedaços. `cut` diz que a malha termina nas pontas em vez de seguir.

## Plano de quadra (`data/world/<regiao>/<quadra>.json`)

Coordenadas `[u, v]` a partir do **centro da quadra**: u para o leste, v para o sul. Retângulos `[u0, v0, u1, v1]`. A
quadra útil é a que sobra por dentro da calçada: numa malha de 100 × 60 m com rua de 8 e calçada de 3, são 86 × 46 m.

**Repetição**, em qualquer item: `at` sozinho põe um; com `to` e `every`, uma fileira; com `grid: [n, m, du, dv]`, uma
malha. `skip: [2, 5]` pula alguns. `colors` e `kind` em lista são sorteio.

| Campo | O que põe |
|---|---|
| `floor`, `floors` | piso da quadra e os de cima: `concrete granite mosaic waves grass dirt yard asphalt tile paint`; `raise` e `curb` fazem canteiro |
| `lots` | prédio ou fileira: `rect`, `style` (`sobrado sobrado_loja predio predio_loja escritorio publico liso tijolo`), `floors: [2, 3]`, `front` (`"s"`, `"ew"`), `split: 5`, `shops: ["PADARIA DO LARGO", ""]`, `roof: "hip"`, `id` |
| `wall`, `gates`, `signs` | muro com `height`, `color` e `sides`; portão com `side`, `at`, `width`, `height`, `kind` (`abrir`, `correr`, `vao`), `locked`, `label`; letreiro do muro |
| `warehouse`, `office` | galpão aberto para o sul (`"open": "n"`: para o norte), ou vários em `warehouses`, e escritório com interior |
| `trees`, `lamps` | `oiti`, `palmeira_imperial`…; luz `street`, `tall`, `colonial` ou de pátio, sem tipo |
| `props` | objeto de rua: `bench bin flagpole bar_table guard_booth banca coffee_cart orelhao` |
| `pieces` | peças maiores, na tabela abaixo |
| `cars` | carros parados: `kind` (de `modelos.json`), `color`, `chance` |
| `fences` | cerca `low`, `mesh`, `rail` ou `grille` numa linha de pontos |
| `notices` | letreiro solto: `text`, `h` (altura), `width`, `height`, `yaw` |
| `walks` | caminhos por dentro, em `points`. **Precisam encostar na calçada** (até 3 m) e desviar das peças |
| `posts` | quem trabalha: `trade` (de `oficios.json`), `yaw`, `pose`, `shifts: [[6, 13], [13, 20]]`; com carga, `beat` e `load` |
| `spots` | lugar de ficar: `pose`, `yaw`, `hours`. Num banco, prefira `"sit": 0.5` (chance de alguém sentar) |
| `sides`, `walk`, `closed` | lado sem rua nem muro (`{"e": "cais"}`); lados com calçada (`"sw"`); fechado a quem não trabalha lá |
| `map` | cor da quadra no mapa |

### Peças (`pieces`), com a planta em metros

| Grupo | Tipos |
|---|---|
| pátio e ferro-velho | `container` 2,44 × 6,06 · `shell` 1,72 × 4,1 · `truck` 2,35 × 7,6 · `skip` 1,8 × 3,4 · `crate` 1,05 · `bale` 1,15 × 1,05 · `tyres` 0,7 · `drum` 0,6 · `pallets` 1,2 × 1 · `barrier` 2 × 0,5 · `shelf` `boxes` `scrap` `scale` `bench` |
| porto | `quay_crane` 16 × 20 · `old_crane` 6,4 · `ship` 18 × 112 · `boat` 3,4 × 10 · `wagon` 13 × 2,9 · `track` 2,4 × 16 · `trailer` 2,5 × 14,6 · `stacker` 4,2 × 8,6 · `bollard` `fender` `ladder` `anchor` · `gatehouse` 2 × 1,8 |
| oficina | `press` 3,2 × 5,4 · `conveyor` 2,2 × 18 · `car_lift` 3,4 × 4,6 · `tool_bench` 3 × 0,8 |
| praça e feira | `bandstand` 8,6 · `stall` 3 × 1,9 · `food_truck` 5,4 × 2,3 · `samba_table` 5,2 × 3 · `game_table` 1,9 · `planter` 2,4 × 1 · `bush` 1,4 · `obelisk` 2,6 · `board` |
| esporte | `lines` (quadra pintada) · `goal` · `quarter_pipe` · `funbox` · `gym` |
| base da polícia | `key_board` 1,6 × 0,3 (quadro de chaves, de costas para a parede) · `lines` com `"kind": "exit"` (vaga de saída: moldura e seta para a frente dela) |
| construção | `hall` (armazém fechado) · `entry` (portaria encostada na fachada) · `canopy` · `helipad` · `mast` · `stairs` · `terrace` · `module` 6,06 × 2,44 · `float` (carro alegórico) |

Pintura (`lines`) em cima de um piso `asphalt` pede `"lift": 0.016`, a altura dele: sem isso, fica escondida por baixo.
`levels: [1, 3]` empilha contêineres. `id` numa peça cria a âncora `<quadra>:<id>`, usada por missão e cinemática.

### Exemplo: praça pequena que funciona

Para uma quadra útil de 86 × 46 m. Passa no validador do jeito que está.

```json
{
	"_doc": "Praça de bairro: sombra, banca, mesa de jogo e dois caminhos que cruzam a quadra. Metros a partir do centro.",
	"floor": "granite",
	"map": "#6E716C",
	"floors": [
		{"kind": "grass", "rect": [-38, -20, -8, -6], "raise": 0.03, "curb": 0.12, "map": "#4F6B45"},
		{"kind": "grass", "rect": [8, -20, 38, -6], "raise": 0.03, "curb": 0.12, "map": "#4F6B45"}
	],
	"trees": [
		{"type": "oiti", "at": [-34, -13], "to": [-12, -13], "every": 11},
		{"type": "oiti", "at": [12, -13], "to": [34, -13], "every": 11}
	],
	"lamps": [{"type": "colonial", "at": [-30, 6], "to": [30, 6], "every": 20}],
	"props": [
		{"type": "bench", "at": [-24, -3.5], "to": [-12, -3.5], "every": 6, "yaw": 180, "sit": 0.4},
		{"type": "bench", "at": [12, -3.5], "to": [24, -3.5], "every": 6, "yaw": 180, "sit": 0.4},
		{"type": "bin", "at": [-8, -3.5], "yaw": 0},
		{"type": "coffee_cart", "at": [-20, 13.2], "yaw": 0, "name": "CAFÉ DA PRAÇA"}
	],
	"pieces": [{"type": "game_table", "at": [20, 14], "yaw": 0, "sit": 0.5}],
	"posts": [{"trade": "cafezinho", "at": [-20, 14], "yaw": 0, "shifts": [[6, 12], [12, 18]]}],
	"walks": [
		{"points": [[-43, 0], [-20, 0], [0, 0], [20, 0], [43, 0]]},
		{"points": [[0, -23], [0, 0], [0, 23]]}
	]
}
```

## O que o validador cobra

- Peça, piso, fachada, veículo, ofício e pose com nome que existe.
- Piso e prédio dentro da quadra; prédio nunca sobre outro; nada dentro de parede.
- Cada ponto de `walks` ligado às calçadas da cidade.
- Cada posto livre para uma pessoa em pé, com uma pessoa por turno, turno de até 10 h, e o caminho da carga desimpedido.
- Todo alvo de missão, NPC, porta e âncora citado nos dados existe.
