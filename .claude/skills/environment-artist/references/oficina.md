# Oficina: material, forma, som

Conferido no código. Se algo aqui discordar dele, o código manda: corrija esta página.

## Material

Um material por tipo de superfície, em `src/world/materials.gd`, pedido por nome: `Materials.get_material("prop")`.

| Nome | Para |
|---|---|
| `facade` | paredes de prédio; o estilo vai em `UV2.y` |
| `ground` | chão; o tipo vai em `UV2.y` |
| `terrain`, `water`, `rock`, `foliage` | morro, mar e baía, pedra, folha |
| `prop` | todo objeto solto, do poste ao guindaste |
| `interior`, `exam` | mobília dentro de loja; prova na mão, no caderno |
| `tunnel_ground`, `tunnel_facade`, `tunnel_prop` | os mesmos, dentro do túnel: sem chuva nem sol |
| `character`, `lamp`, `sky` | gente, lâmpada, céu |

No `prop`, **o alfa da cor diz de que a peça é feita**:

| Constante | Valor | O quê |
|---|---|---|
| `K_MATTE` | 0,0 | concreto, madeira, pano, papel |
| `K_PLASTIC` | 0,2 | plástico, ferro pintado fosco |
| `K_PAINT` | 0,4 | pintura de carro, esmalte |
| `K_METAL` | 0,6 | aço, alumínio |
| `K_GLASS` | 0,8 | vidro |
| `K_EMISSIVE` | 1,0 | aceso; `UV2` = força de noite (x) e de dia (y) |

Antes de pedir material novo, tente uma classe e uma cor destas. Material novo é chamada de desenho a mais em cada
célula.

**Estilos de fachada** (`MeshBuilder.STYLE_*`): `RES_MODERN`, `RES_COMMERCIAL`, `COLONIAL`, `COLONIAL_COMMERCIAL`,
`OFFICE`, `FAVELA_BRICK`, `FAVELA_PAINTED`, `FAVELA_BLOCK`, `INSTITUTIONAL`, `ROOF_FLAT`, `ROOF_TILE`, `PLAIN`,
`INDOOR`, `BRICK`.

**Pisos** (`MeshBuilder.G_*`): `ASPHALT`, `MOSAIC`, `WAVES`, `CONCRETE`, `GRANITE`, `PAINT`, `GRASS`, `CURB`, `DIRT`,
`TILE`, `INDOOR`, `YARD`.

## Forma

`MeshBuilder` junta triângulos e vira a face para o lado da normal que você pede. Cor no vértice, `uv` em metros.

| Quero | Função |
|---|---|
| parede, piso, prédio, telhado de quatro águas | `add_wall`, `add_floor`, `add_building`, `add_hip_roof` |
| caixa reta, girada, de canto redondo | `add_box`, `add_box_xf`, `add_rounded_box` |
| cilindro, cano entre dois pontos | `add_cylinder`, `add_tube` |
| vaso, barril, coluna: um perfil girado | `add_lathe` |
| qualquer face | `add_tri`, `add_quad`, `add_quad_colors` |
| malha pronta da engine | `add_primitive`, `add_mesh_arrays` |

- No mapa, a malha vai para `CellBatcher.mb("prop", posição)`, que agrupa por célula de 128 m. Grupos: `prop` (some a
  300 m), `prop_big` (nunca some), `facade`, `ground`, `foliage`, `interior` (some a 60 m) e os `tunnel_*`.
- Construtor roda **fora da linha principal**: só conta, sem nó, sem recurso da placa.
- Sorteio sempre por `Util.pos_rng(posição, sal)`: a célula sai igual em qualquer ordem.

### Peça nova de cenário

1. Tamanho em `PieceBuilder.FEET`; se não barra quem anda, também em `FLAT`.
2. A malha numa função de `src/world/builders/square_props.gd` (praça, rua) ou `port_props.gd` (porto), com a frente
   para −Z. Use `_p(b, xf)` para desenhar em coordenadas da peça e `b.box_shape(...)` para a colisão.
3. Um caso em `PieceBuilder.near`. Se faz diferença no horizonte, a silhueta em `PieceBuilder.far`, que carrega no
   início e pesa em todo mundo: só para coisa grande.
4. Lâmpada: em `PieceBuilder.lamps`, para ela iluminar de verdade.
5. Peça na planta de uma quadra, `ucs teste places`, `ucs teste streaming`, foto de perto e de longe.
6. A ficha de como se usa vai em `.claude/skills/level-designer/references/formato-do-mapa.md`.

## Gente

- Personagem da história: `appearance` em `data/narrative/characters.json`. O rosto se faz com `face`: `width`, `jaw`,
  `chin`, `nose_w`, `nose_len`, `lips`, `cheek`, `brow`, `eyes`, `age`, `fem`.
- Roupa de quem trabalha: `data/narrative/oficios.json`. A roupa não mexe em corpo, rosto nem temperamento.
- Expressão: `data/narrative/expressoes.json`, valores entre −1 e 1. `ucs foto face humores` mostra todas.
- Teto: 40 mil vértices no personagem de história, 6 mil no pedestre. O teste `characters` reprova quem passar.
- Objeto na mão: `HandProp`. A mão precisa fechar em volta dele: olhe de perto.

## Veículo

Um modelo é um item de `data/vehicles/modelos.json`: medidas e curvas, não malha. `form`, `trim` e `cabin` são seus;
`mechanics` (`mass`, `torque`, `gears`…) é de `gameplay-programmer`. Quatro níveis: dirigível, perto, médio, longe.
Compare os quatro: a troca não pode mudar a cor nem a altura do teto.

Adesivo é um atlas lido pela mesma regra em todo carro; o desenho dele está no alto de
`tools/vehicles/gen_liveries.py`. Placa usa um formato que não existe no Brasil: não mude.

## Sombreador

- `shaders/common.gdshaderinc` tem os ruídos e as saídas de cor. **Nunca grave cor direto** em `ALBEDO` ou `EMISSION`:

  | Você tem | Use |
  |---|---|
  | uma cor escrita à mão ou no vértice | `paint_out` |
  | o resultado de uma conta de luz | `light_out` |
  | uma textura, para entrar na conta | `linear_in` |
  | uma luz somada ao chão | `added_out` |

- Luz de poste vem de `lamps.gdshaderinc`: some-a em material novo de rua, ou ele fica apagado à noite.
- Parâmetros do mundo já prontos: `night_factor`, `wetness`, `wind_strength`, `world_hour`.
- Detalhe menor que um pixel tem de sumir (`fwidth`), senão ferve quando a câmera anda.
- Erro de sombreador não aparece em teste sem janela: só numa foto. Procure `SHADER ERROR` no registro dela.

## Som

`tools/audio/gen_audio.py` sintetiza tudo. Receita nova: uma função que devolve a onda, o nome dela em `CATALOG` (e em
`LOOPS`, se repete) e `python3 tools/audio/gen_audio.py <nome>`.

- Efeito: mono, sem silêncio na ponta, com `normalize` no mesmo pico dos sons parecidos (a maioria entre −2 e −6 dB). O
  que se repete perto do jogador varia em tom ao tocar.
- Repetição: emenda sem estalo; confira as duas pontas da onda.
- Som de lugar (gaivota, apito, solda) é dado, em `data/world/sons.json`: de onde, de quanto em quanto tempo, a que
  horas.
- Gravação de verdade entra com o mesmo nome de arquivo, e nada muda no código.

## Para as outras engines

- Sai em glTF: malha, esqueleto, UV e cor de vértice. **Material por sombreador não sai**: anote cor, rugosidade e metal
  na ficha, pela tabela de classes acima.
- A frente aqui é −Z; no glTF é +Z. Quem exporta gira 180° em Y. Regras em
  [As três versões](../../../../Documentation/CROSS_PLATFORM.md).
