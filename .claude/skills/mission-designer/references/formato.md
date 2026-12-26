# Formato dos arquivos da história

Tudo aqui foi conferido no motor (`src/missions/`, `src/gameplay/mission_director.gd`, `src/dialogue/`) e no validador
(`tests/validate_data.gd`). Exemplo completo: [exemplo.md](exemplo.md).

| O quê | Onde |
|---|---|
| missão, um arquivo por missão | `data/missions/<id>.json` |
| diálogos da missão | `data/dialogues/<id>.json` |
| cinemáticas da missão | `data/cinematics/<id>.json` |
| elenco, capítulos, rostos, exames | `data/narrative/characters.json`, `chapters.json`, `expressoes.json`, `analise.json` |
| itens e provas | `data/items.json` |
| vigia, operação, fuga | `data/police/vigias.json`, `operacoes.json`, `fugas.json` |

Lugar no chão é `[x, z]`; ponto de câmera é `[x, y, z]` ou `{"entity", "offset", "head"}`. Ângulo em graus: 0 norte,
90 oeste, 180 sul, −90 leste. No lugar de `yaw`, prefira `"face": [x, z]`, o ponto para onde a pessoa olha.

## Missão

| Campo | Para quê |
|---|---|
| `id`, `title`, `chapter`, `description` | como aparece no menu de capítulos |
| `after` | a missão que vem antes |
| `assume` | marcas dadas como verdadeiras quando se começa direto por ela |
| `start` | `{"hour", "weather"}` de quando ela abre |
| `offer` | convite na rua: `target`, `radius`, `label`, `text`, `if`. Exige condição, e a missão tem de abrir com cinemática |
| `setups` | os cenários dos trechos: `{"nome": {"enter": [ações], "leave": [ações]}}` |
| `conversas` | o que o parceiro diz no caminho: `{"nome": [[quem, fala, condição?], …]}` |
| `objectives` | a lista, em ordem |
| `summary_flags` | o que o resumo final conta das escolhas: `{"flag", "labels": {valor: texto}}` |
| `next_mission`, `next_text` | para onde aponta quando acaba |

O capítulo aparece no menu por `data/narrative/chapters.json`, que cita a missão que o abre.

## Objetivo

Comuns a todos: `id`, `type`, `text` (o que o jogador lê), `dica`, `setup`, `requires` (condição; sem ela valer, o
objetivo é pulado), `on_start`, `on_complete`, `checkpoint` (`false` não salva ali), `announce` (`false` não avisa),
`npc_dialogues`.

| `type` | Campos próprios | Conclui quando |
|---|---|---|
| `cinematic` | `cinematic` | ela acaba ou é pulada |
| `talk` | `target`, `dialogue`, `radius`, `hide_waypoint`, `analise` (lembra de examinar as provas antes) | o diálogo termina |
| `goto` | `target`, `radius`; de carro: `car`, `on_foot`, `car_text`, `park_text` | Ventura chega, no modo pedido |
| `interact` | `target` | o objeto é usado |
| `collect` | `targets`, `area`, `area_radius`; `text` aceita `{count}` e `{total}` | todas as provas foram achadas |
| `wait` | `seconds` | o tempo passa |
| `confront` | `operation`, `retry`, `lost_flag`, `retry_at`, `on_retry` | a operação acaba, bem ou mal |
| `watch` | `watch` | a vigia termina |
| `chase` | `chase` | alcançou, escapou ou desistiu |

- `npc_dialogues` dá a outra pessoa uma conversa durante o objetivo: `{"npc_x": "dlg_y"}`, ou
  `{"npc_x": {"dialogue", "if", "evidence", "then": [ações]}}`. Com `evidence`, falar com ela conta como achar a prova.
- `confront`: `retry` é o **id** de um objetivo anterior, para onde se volta se Ventura cai; `retry_at` é uma ação
  `teleport_player` com o lugar.

## Condição

`{"flag": "x"}`, `{"flag": "x", "equals": "y"}`, `{"flag": "x", "differs": "y"}`, `{"not_flag": "x"}`. Uma lista exige
todas. Toda marca citada precisa ser definida por algum diálogo ou ação, ou o validador reprova.

## Ações

Todas aceitam `if` (condição) e `"ao_continuar": true`, que faz a ação valer **só** quando um jogo salvo está abrindo: é
como se repõe o que uma cinemática pulada teria feito. Escreva cada uma de modo que rodar duas vezes não estrague nada.

**Estado**

| Ação | Campos |
|---|---|
| `set_flag` | `flag`, `value` (padrão `true`) |
| `rep` | `faction` (`comunidade`, `corporacao`, `imprensa`), `delta` |
| `xp` | `amount` |
| `item`, `evidence` | `id` |
| `notify` | `text`, `kind`: `info`, `positive`, `negative`, `objective`, `xp`, `rank`, `item` |
| `set_chapter` | `chapter` |

**Mundo e gente**

| Ação | Campos |
|---|---|
| `npc` | `id`, `visible`, `talk`, `mood`, `leva`, `solta`, `place` ou `place_at`, `face` ou `yaw`, `pose`, `when_hidden`, `walk` (lista de pontos), `speed`, `arrive_pose` |
| `partner` | `id`; `{"fica": true}` sem `id`: ele fica |
| `conversa` | `id` de `conversas`; sem `id`, encerra |
| `door` | `id`, `locked`, `open`, `instant` |
| `vehicle` | `id`, `visible`, `place`, `yaw` ou `face`, `repair`, `locked` (o motivo que o jogador lê; `""` destranca) |
| `siren` | `id`, `on` |
| `crowd` | `enabled` |
| `alerta` | `district`, `active`: operação policial no bairro, os moradores se recolhem |
| `prensa` | `id`, `modo` (`tampa`, `fila`, `parada`, `abrir`, `nova`) e os tempos dela |
| `set_weather` | `id` (`limpo`, `nublado`, `chuva_leve`, `chuva`, `tempestade`, `neblina`), `transition` |
| `set_time` | `hour`, `paused` |

**Jogador e tela**

| Ação | Campos |
|---|---|
| `teleport_player` | `pos` ou `target`, `offset`, `face` ou `yaw` |
| `player_pose`, `player_control` | `pose`; `enabled` |
| `fade` | `to_black`, `duration` |
| `title_card` | `title`, `subtitle`, `duration` |
| `play_cinematic` | `id` |
| `dialogue`, `radio` | `dialogue`; `radio` fala sem câmera de conversa |
| `music`, `stop_music`, `sfx` | `name`, `fade`; `name`, `volume` |
| `confront`, `watch`, `chase` | `id`. O objetivo do mesmo nome já dispara a sua: não repita |
| `save` | grava |

`leva` e `solta` aceitam o que está em `HandProp`; poses, o que está em `HumanoidRig`; expressões, as 18 de
`expressoes.json`. O validador diz a palavra que não existe.

## Diálogo

```json
{"dialogues": {"dlg_x": {"start": "a1", "lines": {
	"a1": {"speaker": "marlene", "moods": {"marlene": "preocupado"}, "vo": "m90_mar_001", "text": "…", "next": "a2"},
	"a2": {"branch": [{"if": {"flag": "x"}, "next": "b1"}, {"next": "c1"}]}
}}}}
```

- Sem `next`, a fala encerra (`"end"` também). Desvio (`branch`) sempre tem um último caminho sem `if`.
- `choices`: até três, cada uma com `text`, `next` e, se quiser, `set`, `rep`, `xp`, `item`, `evidence`, `if`.
- `effects` numa fala dá `set`, `rep`, `evidence` a quem a ouviu.
- `moods`: `neutro serio firme raiva irritado desconfiado preocupado medo triste abatido dor surpresa sorriso ironia
  alivio pensando cansado esforco`. `poses` muda o corpo de quem está na cena.
- `shot`: `"close"` ou `"wide"`; sem ele, o diretor de cena escolhe.
- `vo` único no jogo inteiro: `m<nn>_<três letras>_<número>`. Fala que sai aposenta o código.

## Cinemática

`letterbox`, `skippable` (sempre `true`), `on_start`, `shots`, `on_end`. Cada plano: `duration`, `from` → `to` (câmera),
`look` → `look_to` (alvo), `fov`, `ease`, `fade_in`, `fade_out`, `subtitle` (`{"speaker", "text"}`), `title`, `actions`,
`if` (plano que só existe para uma escolha).

- `"entity": "player"` com `offset` acompanha a pessoa; `offset` é no corpo dela: x à direita, y para cima, −z à frente.
- Câmera entre 1,5 e 1,7 m para gente; nunca atravessa parede. Confira com `--planos=sim`.
- `on_start` tira o controle, `on_end` devolve.

## Prova e caderno

1. O item em `data/items.json`: `{"ev_x": {"name", "category": "evidencia", "description"}}`.
2. Como se consegue: ponto no mapa (lista `evidence` da região, pedida a `level-designer`), `effects.evidence` numa
   fala, ou `on_complete` de um objetivo.
3. O exame em `analise.json` → `exames`: `tipo` `objeto` (girar o modelo), `video` (voltar e adiantar) ou `relato`
   (sublinhar), com `pontos` a notar.
4. A pergunta em `deducoes`: `caso`, `pergunta`, `abre` (provas necessárias), `liga` (pares que respondem), `conclusao`,
   `flag`, `xp`. Aceite mais de um par: quem raciocina por outro caminho também acerta.
5. O caso em `casos`, com a lista de provas.

O jogo nunca exige a dedução para seguir. Ela dá uma fala a mais, uma vantagem ou a verdade mais cedo.

## Vigia, operação e fuga

O `_doc` no alto de cada arquivo explica campo a campo. O que não muda:

- **Vigia**: o relógio corre dentro da cena (`relogio`). O que se perde, o parceiro conta (`contado`).
- **Operação**: quem está armado entra em `envolvidos`, com medo e orgulho; quem só trabalha ali, em `civis`. Sempre há
  um jeito de acabar conversando (`jeitos`).
- **Fuga**: `calma` e `folego` de quem foge, falas por aperto do cerco, e três fins que seguem em frente: alcançado,
  escapou, desistiu.
