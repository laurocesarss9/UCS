# UCS: Rio Underworld — Arquitetura (versão 0.4.0-dev, Fase 4 em andamento)

Este documento descreve o que **está implementado** e como as peças conversam. O planejamento original
está em [`00_ANALISE_TECNICA.md`](00_ANALISE_TECNICA.md).

- Engine: Godot 4.8 (Forward+ no PC, Mobile no celular, Compatibilidade como alternativa), física Jolt.
- Linguagem: GDScript com tipagem estática. Identificadores em inglês, comentários e textos em português.
- 288 scripts e cerca de 74,2 mil linhas no jogo, mais 68 scripts e 22,8 mil linhas de testes e ferramentas.
  Nenhum asset externo além da fonte Barlow: geometria, personagens, materiais e áudio são gerados por
  código.
- **Conteúdo fora do código**: mapa, missões, diálogos, cinemáticas, personagens, itens e capítulos
  ficam em `data/*.json`. Criar uma missão nova não exige programar.

---

## 1. Árvore da cena em execução

```
Main (src/main.gd)            estados: CARREGANDO → MENU → JOGANDO ⇄ PAUSADO; do MENU também sai TESTANDO
├── UI (UIRoot, CanvasLayer)   HUD · controles de toque · diálogo · menus · mapa · resumo ·
│                              painel de desempenho · cinema/fade · tela de carregamento
├── Mundo (World)
│   ├── Estatico               malhas do cenário mescladas por célula de 128 m e por material
│   ├── Colisao                colisão estática criada direto no PhysicsServer3D
│   ├── Entidades              jogador, personagens da história, portas, evidências,
│   │                          viaturas, a multidão de pedestres (NPCs completos perto;
│   │                          figuração de fundo numa MultiMesh só, longe) e o trânsito
│   ├── Frota                  todos os carros que ninguém dirige, em MultiMesh
│   ├── Oceano · IluminacaoPublica · Ambiente (WorldEnvironment) · Sol
│   └── CicloDiaNoite · Clima
└── GameSession                câmera (CameraRig), cinemáticas, diretores de missão, de diálogo e da
                               polícia (abordagem, chamados, perseguição, confronto), direção da
                               viatura, garagem das bases, caminho no mapa, oferta do próximo capítulo,
                               ambiente sonoro e o ciclo de vida da partida
```

`Main` monta a UI, depois o mundo (com barra de progresso na tela de carregamento, cerca de 4,5 s) e
então a `GameSession`. O mesmo mundo serve ao menu principal (a câmera passeia pela cidade ao fundo) e
à partida.

## 2. Núcleo (autoloads)

| Autoload | Responsabilidade |
|---|---|
| `EventBus` | sinais globais: notificações, legendas, letterbox, fade, interação, evidência, ações de missão, cinemáticas, reputação |
| `Settings` | configurações do jogador (`user://settings.cfg`), perfil de qualidade, janela, áudio, escala da interface; ao fechar o jogo, espera a fila de segundo plano da engine (sem isso, a janela podia travar) |
| `InputConfig` | cria as ações de entrada (teclado, mouse, controle) e detecta o dispositivo em uso para os ícones |
| `GameState` | flags narrativas, reputação (comunidade, corporação, imprensa), inventário, evidências, anotações e conclusões da investigação, XP, patente e soldo dela, carteira (`earn`, `spend`), tempo de jogo |
| `WorldRegistry` | pontos de interesse e entidades nomeadas: é por aqui que missões e cinemáticas encontram "npc_rosa" ou "loja_conecta" |
| `AudioManager` | interface, efeitos (2D e posicionais), música com transição, vozes |
| `DialogueManager` | executa os grafos de diálogo e aplica efeitos das escolhas |
| `MissionManager` | máquina de objetivos das missões e ações de estado |
| `SaveSystem` | salvamento em JSON com "provedores" registrados pelos sistemas |

Os módulos se comunicam por sinais do `EventBus` e por estes autoloads. A UI nunca chama o mundo
diretamente e o mundo não conhece a UI.

## 3. Missões

Arquivo: `data/missions/<id>.json`. Uma missão é uma lista de objetivos executados em ordem.

| Tipo | Conclui quando |
|---|---|
| `goto` | o jogador chega a `radius` metros do alvo; com `car`, a HUD aponta a viatura enquanto dá para dirigi-la; com `on_foot`, só vale a pé, depois de descer |
| `talk` | o diálogo indicado termina (iniciado ao interagir com o personagem-alvo) |
| `interact` | o jogador interage com o alvo (porta, objeto) |
| `collect` | todas as evidências de `targets` foram coletadas (com área de investigação opcional) |
| `cinematic` | a cinemática termina ou é pulada |
| `wait` | passam `seconds` segundos |
| `confront` | a operação indicada em `operation` termina (ver [Operações de missão](#operações-de-missão)) |
| `watch` | a vigia indicada em `watch` termina (ver [Vigia, viagem e fuga](#vigia-viagem-e-fuga)) |
| `chase` | a perseguição indicada em `chase` termina, qualquer que seja o fim |

Cada objetivo pode ter `requires` (condição sobre flags; se falsa, o objetivo é pulado), `on_start` e
`on_complete` (listas de ações), `npc_dialogues` (falas extras liberadas durante o objetivo) e
`checkpoint` (salvamento automático ao concluir, ligado por padrão).

Fluxo:

```
MissionManager ──ações de estado──► GameState (flags, reputação, XP, itens, evidências)
       │
       └──ações de mundo──► EventBus.mission_action ──► MissionDirector
                                                          (portas, NPCs, viatura/sirene, clima, hora,
                                                           alerta no bairro, música, cinemáticas,
                                                           diálogos, rádio, fade)
Interactor ─► EventBus.interacted ─┐
EvidencePickup ─► evidence_collected ─┼─► MissionManager avança o objetivo
CinematicPlayer ─► cinematic_finished ─┘
```

A ação `{"action": "alerta", "district": "princesa", "active": true}` marca uma operação policial no
bairro (`EventBus.district_alert`): os moradores de lá vão para casa, ninguém novo aparece por lá e as
lojas baixam as portas, até a mesma ação com `"active": false`. Uma viatura com a sirene ligada faz
quem está a até 32 m parar e olhar.

Um trecho de missão pode ter **cenário**: `setups` descreve o que vale enquanto se está nele (portões
abertos, quem está em cena, relógio parado) em `enter`, e como desfazer em `leave`. O objetivo aponta com
`setup`. O cenário é montado ao entrar no trecho, refeito ao continuar um jogo salvo e desfeito na saída,
mesmo se a missão for abandonada.

A campanha (`Campaign`, `data/narrative/chapters.json`) sabe o que já foi concluído e guarda, ao fim de
cada missão, um **marco**: uma cópia do estado inteiro. Rejogar um capítulo pelo menu parte do marco do
anterior (ou de `assume`, quando não há marco). Quem segue na rua depois de concluir uma missão recebe o
próximo capítulo no mapa: a missão com `offer` (`StoryOffer`) começa quando Ventura chega ao lugar, com
o que ele tem e o que já fez, e nunca interrompe um chamado, uma abordagem ou uma conversa.

Ao concluir a missão, o `MissionManager` monta o resumo (tempo, evidências e ligações do caso, XP,
variação de reputação e as decisões listadas em `summary_flags`) e a UI mostra a tela de missão concluída.

Condições (usadas em `requires`, desvios de diálogo e ações com `if`):
`{"flag": "desfecho", "equals": "conduzido"}`, `{"flag": "carona"}` (verdadeira se ligada),
`{"not_flag": "x"}` ou uma lista delas (todas precisam valer).

## 4. Diálogos

Arquivo: `data/dialogues/<arquivo>.json`, chave `dialogues` → `{id: {"start", "lines"}}`.

```json
"p1": {
  "speaker": "pacheco", "vo": "m00_pac_001",
  "text": "Então você é o Ventura. A Major disse que você foi o primeiro da turma no curso.",
  "moods": {"pacheco": "ironia"},
  "choices": [
    {"text": "Fui. Mas curso é curso, sargento.", "set": {"postura": "humilde"}, "next": "p2a"},
    {"text": "Primeiro da turma e pronto pra rua.", "set": {"postura": "confiante"}, "next": "p2b"}
  ]
}
```

- `next` aponta para outra fala ou `end`; `branch` escolhe a próxima fala por condição.
- Escolhas aceitam `set` (flags), `rep` (reputação), `xp`, `item` e `evidence`; falas aceitam `effects`.
- `moods` muda a expressão de quem está na conversa (`{personagem: humor}`, de `expressoes.json`). Vale até
  outra fala mudar ou a conversa acabar. `poses` faz o mesmo com o corpo.
- Só quem fala mexe a boca (`DialogueManager.voice`), nos diálogos, no rádio, nas cinemáticas e nas frases
  soltas da rua.
- **Dublagem**: cada fala tem uma chave `vo`. Se existir `assets/audio/vo/pt_BR/<vo>.ogg`, a voz toca
  sozinha e a duração da fala acompanha o áudio. Hoje não há arquivos de voz: as falas aparecem como texto.
- Quatro peças cuidam de uma conversa: `DialogueManager` (estado e efeitos), `DialogueDirector` (trava o
  controle, vira os personagens, liga o letterbox e corta para quem fala), `DialogueShots` (a geometria
  de cada plano) e `DialogueBox` (texto com efeito de digitação e escolhas por teclado, controle, clique
  ou toque).
- Cada plano oferece vários lugares para a câmera, em ordem de preferência. O `DialogueDirector` testa
  todos com varreduras de colisão e fica com o que enxerga o rosto de quem fala sem parede ou corpo no
  caminho. Isso mantém os enquadramentos bons em cômodos apertados.
- Os planos: os dois de lado na abertura; depois, quem fala por cima do ombro de quem ouve. A câmera não
  troca de lado durante a conversa, para um olhar para o outro de um corte ao seguinte. A fala pode pedir
  outro plano em `shot`: `"close"`, fechado no rosto, com aproximação lenta e fundo desfocado (perfis
  `alto` e `ultra`), para o que pesa na história; `"wide"`, aberto, para uma ação de corpo inteiro. Use
  `"close"` com economia: poucas falas por conversa.
- `FaceLight` completa a luz do rosto de quem fala, só o que falta: quase nada ao sol, mais na sombra e à
  noite, e mais em pele escura, para a expressão se ler igual em todo mundo.

## 5. Cinemáticas

Arquivo: `data/cinematics/<arquivo>.json`. Uma cinemática é uma lista de planos:

- `from`/`to` (posição da câmera, com interpolação), `look`/`look_to` (para onde olha), `fov`, `duration`;
- posições em coordenadas do mundo `[x, y, z]` ou relativas a uma entidade
  `{"entity": "npc_pacheco", "offset": [x, y, z], "head": true}`;
- `fade_in`/`fade_out`, `subtitle` (legenda com personagem), `title` (cartela de título) e `actions`
  (as mesmas ações das missões);
- legenda de quem está em cena sai da boca da pessoa; a de Ventura é narração, sem mexer a boca
  (`"narration": true` ou `false` muda isso em qualquer uma). A ação `npc` aceita `mood`;
- `on_start`/`on_end` para preparar e desmontar a cena; `skippable` permite pular segurando a tecla.

## 6. Mundo

```
data/world/rio_fase1.json
   └─► CityLayout (determinístico pela semente): ruas, quadras, lotes, comunidade (FavelaLayout),
       orla, marcos, mobiliário urbano (StreetFurniture), âncoras, NPCs, evidências, POIs, bairros
         └─► construtores: TerrainBuilder · CityBuilder · CoastBuilder · FavelaBuilder ·
             InteriorBuilder · LandmarkBuilder · PropBuilder · SignBuilder
               └─► MeshBuilder → CellBatcher (uma malha por célula de 128 m e por material,
                   com distância de visibilidade) + StaticColliders (colisão sem milhares de nós)
```

- `TerrainField` é a fonte única de altura: terreno, casas do morro, escadarias, NPCs e câmera usam a mesma função. O
  relevo é cavado por baixo de cada beco e de cada escadaria (`add_carve`), com um patamar onde dois caminhos se cruzam:
  o que se vê é sempre o que se pisa.
- Materiais compartilhados (`Materials`) e shaders próprios (`shaders/`): fachada com janelas acesas à
  noite, chão molhado, vegetação ao vento, água, céu, terreno e personagens. Três parâmetros globais
  ligam tudo ao tempo e ao clima: `night_factor`, `wetness` e `wind_strength`. Semente que entra em sorteio
  dentro de um shader vai em `varying flat`: interpolada, muda no último bit de um pixel para o outro e o
  que foi sorteado vira pontilhado.
- `MapRenderer` desenha o minimapa e o mapa da cidade a partir do mesmo layout. No mapa (`MapScreen`), o nome de cada lugar
  vai para o lado em que não cai em cima de outro nome, de um ícone ou da legenda; onde não cabe, espera a aproximação.
- `CityLayout.roads` são as ruas da malha; a avenida da orla fica em `avenue`, como duas pistas de mão
  única. `is_carriageway(x, z)` diz se um ponto é asfalto de qualquer uma delas.
- Números da versão atual: 316 ruas, 110 quadras, 1467 lotes, 1462 prédios, 912 casas na comunidade,
  2994 degraus, 634 peças nas quadras com planta, 1409 postes, 894 árvores, 1751 veículos estacionados (283 são motos).
- As contas pesadas do carregamento correm em várias threads (`Util.in_parallel`): os blocos do relevo e as linhas do
  mapa. Cada tarefa só lê o layout, que já está pronto, e só escreve no que é dela; malha e colisão nascem no thread
  principal. `TerrainField` guarda os morros, os cortes e as áreas planas em baldes de 32 m, para um ponto só consultar o
  que chega a ele.

### Streaming por células

O mapa tem duas camadas. A **base** (relevo, ruas, prédios, casas da comunidade, orla, marcos e a casca
das lojas) é montada uma vez, no carregamento. O **detalhe** (postes, árvores, objetos, carros parados,
detalhes das casas do morro, postes e fios, letreiros e a mobília das lojas) é repartido pelo
`DetailIndex` em células de 128 m e carregado pelo `CellStreamer` em volta do jogador e da câmera. A base não precisa
disso: com o Porto Novo, a cidade inteira tem 26 MB de malhas nela, menos que os 33 MB do detalhe em volta do jogador
(`tools/build_world` mede as duas e o tempo de cada etapa do carregamento).

- `DetailBuilder` monta cada célula só com dados, no `WorkerThreadPool`; o thread principal só
  transforma o resultado em malhas, colisão e letreiros, com orçamento de 3 ms por quadro.
- Raio de carga: alcance da vegetação (380 m) × escala de detalhe do perfil de qualidade, com piso de
  170 m; a célula só sai 64 m depois (histerese). Teleporte e corte de câmera para longe montam o
  entorno imediato na hora; o menu pede antes as células do próximo plano.
- Sorteios por posição (`Util.pos_rng`): a célula sai igual em qualquer ordem de montagem.

### Comércio com interior

`ShopLayout` escolhe 155 lotes comerciais pelo letreiro (padaria, botequim, farmácia, barbearia, brechó, loja de surf e
alfaiataria) e define, só com dados, a porta de enrolar num vão da fachada, a sala, o horário de funcionamento e os
pontos de trabalho e de clientela, cada um com o trajeto da porta até ele contornando a mobília. `ShopBuilder` monta a
casca na camada base e a mobília na de detalhe; a barbearia e as lojas de roupa por dentro são de `StyleShops`.
`ShopDirector` abre e fecha as portas (`RollupDoor`) no horário sem trancar ninguém, acende a luz das lojas abertas mais
próximas e avisa quando o jogador entra; com alerta de operação no bairro, as lojas de lá baixam as portas. As vitrines
das fachadas seguem o mesmo horário (parâmetro global `world_hour`).

### Luz da rua e cores por renderizador

O jogo roda em três renderizadores (Forward+, Mobile e Compatibilidade), e as cores têm de sair iguais nos três.

- As cores do projeto são escritas em sRGB. Nenhum sombreador grava `to_linear()` direto em `ALBEDO` ou `EMISSION`:
  usa `paint_out`, `light_out`, `linear_in` e `added_out` (`shaders/common.gdshaderinc`), porque o de Compatibilidade
  espera sRGB onde os outros esperam linear.
- **Luz dos postes** (`LampMap`): uma imagem do mapa visto de cima, com a mancha de cada lâmpada, desenhada uma vez
  ao montar o mundo. Os sombreadores somam essa luz ao que estiver embaixo: chão, gente, carros, térreo dos
  prédios. O custo é o mesmo em qualquer aparelho, com quantos postes houver. Perto da câmera, onde o perfil permite,
  `StreetLights` põe lâmpadas de verdade (nenhuma no Baixo, até 24 no Ultra), e a imagem cede lugar.
- **Faróis** (`FleetLights`): manchas somadas ao chão numa MultiMesh só e, nos carros mais perto, um refletor de
  verdade (nenhum no Baixo, até 9 no Ultra).

### Tempo e clima

`TimeOfDay` move sol e lua, cores do céu, luz ambiente, neblina e exposição; a duração de um dia é
configurável (12 a 96 minutos). `Weather` tem os presets `limpo`, `nublado`, `chuva_leve`, `chuva`,
`tempestade` (com raios e trovões) e `neblina`, com transição suave, partículas de chuva que seguem a
câmera e chão que molha e seca aos poucos.

A sombra do sol tem borda suave, e a engine a calcula pela distância até quem faz a sombra: tudo que faz sombra precisa
caber no alcance dela, ou a sombra clareia em volta da câmera. `TimeOfDay` acerta esse alcance com a altura do sol
(`SHADE_HEIGHT` é o prédio mais alto do mapa; o teste da rotina cobra quando um mais alto chega) e encolhe junto a
abertura do sol, para a sombra de um poste não se perder.

## 7. Personagens, jogador e câmera

- `HumanoidMesh` gera a malha com esqueleto de 30 ossos (17 do corpo e 13 do rosto) e *skinning*;
  `Appearance` traduz `data/narrative/characters.json` (tom de pele, cabelo, roupa, altura, porte, barba
  e acessórios como colete, boné, rádio e mochila) em parâmetros e sorteia variações diversas para a
  multidão.
- **Cabeça** (`src/characters/head/`), a mesma técnica para todos, em dois níveis de detalhe:
  - `FaceSculpt`: a pele é uma grade de fatias horizontais, com colunas mais juntas no rosto e na boca.
    Um perfil por altura dá a forma (testa, mandíbula, queixo) e os relevos entram na frente:
    sobrancelhas, órbitas, maçãs, nariz com ponte, ponta e asas, filtro, lábios com arco do cupido,
    sulco nariz-boca e queixo. A linha da boca corta a grade em duas, costuradas nos cantos: o lábio de
    baixo desce sem rasgar a bochecha. A cor da pele vem de máscaras (lábio, rubor, olheira, sombra).
  - `FaceParts`: globos com íris e pupila, pálpebras de cima e de baixo como cascas sobre o globo, cílios,
    sobrancelhas, dentes, língua, orelhas e brincos.
  - `HeadHair` e `Headwear`: cabelo, barba, bigode, boné, boina, capuz, lenço e óculos, cascas recortadas
    pela linha do cabelo (em volta da orelha, com costeleta). A espessura negativa perto da borda faz o
    recorte cruzar a pele no lugar certo, sem degraus.
  - `HeadBuilder` junta tudo. **Personagens principais** (todo personagem de `characters.json` com
    `appearance`) são esculpidos um a um, com os traços de `appearance.face`: `width`, `jaw`, `chin`,
    `nose_w`, `nose_len`, `lips`, `cheek`, `brow`, `eyes` (cor), `age` (olheiras e sulcos) e `fem`
    (mandíbula, lábios, busto, cintura e quadril). **Gente da rua** usa um de 16 rostos prontos: as peças
    de cada rosto são montadas uma vez, em branco, e cada pessoa só tinge com a sua pele e o seu cabelo.
- **Rosto vivo** (`src/characters/face/`): `FaceRig` move os 13 ossos do rosto (mandíbula, lábios, cantos
  da boca, olhos, pálpebras e sobrancelhas).
  - Pisca num ritmo próprio, os olhos chegam ao alvo antes da cabeça e passeiam um pouco entre um ponto e
    outro; quem escuta olha para quem fala.
  - `LipSync` lê o texto da fala em português e monta a sequência de formas da boca (abertura, largura,
    lábios fechados em M/P/B, lábio nos dentes em F/V), com pausas na pontuação, sílabas fortes que a
    cabeça acompanha e sobrancelha que sobe no fim da pergunta. A sequência é ajustada ao tempo da fala na
    tela ou, quando houver dublagem, à duração do áudio.
  - Expressões em `data/narrative/expressoes.json`: 18 humores (cada um, uma lista de controles entre −1 e
    1) e o humor de cada pose. Quem manda numa cena é o diálogo; fora dela, a pose, o medo e a raiva de um
    confronto ou a reação a uma abordagem.
  - A mais de 14 m da câmera o rosto descansa, e só o relógio da fala continua. Custo: cerca de 20 µs por
    rosto por quadro.
- **Corpo dos personagens principais** (`HeroBody`): mãos com quatro dedos dobrados, polegar e unhas (luva
  tática sem unhas), gola, bainha das mangas, cós com cinto e fivela, braguilha e bolsos, solado e cadarço,
  bolso e cordões do moletom, joelheiras, bolsos de carga, emblema no braço e tarja de nome no colete. Com a
  cabeça, são 15 a 21 mil vértices, contra 3 a 5 mil de um pedestre.
- **Montagem fora do quadro**: a geometria é feita no `WorkerThreadPool` e só a entrega da malha à GPU
  fica no thread principal. Na carga, `HumanoidMesh.prebuild` monta em paralelo o elenco e as 80
  aparências da multidão de passagem, que ficam guardados. Morador e gente de chamado são pedidos um
  pouco antes de entrar em cena (`HumanoidMesh.request`), e só as 64 malhas mais recentes ficam na memória.
- `HumanoidRig` anima por código: parado, andar para qualquer lado, correr, agachar, cabeça que acompanha
  um alvo, gesto de fala, 40 poses (rádio, algemado, mãos à vista, ao volante, debruçado na janela de um carro, ferido,
  enfaixando) e as camadas de quem está armado. `reach` leva a mão a um ponto exato: volante, maçaneta, peitoril. Só
  as poses em uso entram na conta de cada quadro. Usa a mesma API de ossos de um modelo importado, então trocar por
  arte final não muda o controle.
- `Player`: movimento relativo à câmera, com aceleração, degraus de até 0,42 m, pulo, agachar, fôlego,
  vida e queda. Ao "morrer", a tela escurece e Ventura acorda na UPA.
- `CameraRig`: câmera sobre o ombro sem SpringArm; a cada quadro faz duas varreduras de esfera (pivô →
  ombro → atrás) e encurta o braço na hora ao encostar em parede, voltando devagar. Se ficar perto
  demais, esconde a malha do jogador. Também executa planos de cinemática e de diálogo.
- `NPC`: modo história (posição, pose e falas definidas no mapa e nas missões) e modo multidão
  (`Crowd`): segue um circuito de calçada ou um trajeto até um lugar, onde chega e assume a pose dele
  (sentado, em pé no balcão, braços cruzados), abre guarda-chuva quando chove e para para olhar uma
  sirene ligada por perto.

### Andar sem esbarrar

- **O que fica parado**: `WalkLines` ajeita as calçadas quando o mapa já está montado. Elas correm entre as árvores e os
  prédios e dão a volta no que é grande (bancas, quiosques, pilares dos Arcos) e nas filas de ônibus. `PedGraph` liga
  cada porta, banco e posto à rede sem atravessar nada: se há uma barraca, um muro ou uma cerca (`YardLayout.barriers`)
  entre o lugar e o ponto mais perto, ele se prende a outro a que se chegue. O `paths_test` percorre a malha inteira a pé,
  com o corpo de uma pessoa.
- **Quem vem**: `SidewalkSense` faz quem se cruza chegar para o lado. Cada pessoa olha 3 m adiante e combina o lado com a
  outra por uma conta que as duas fazem igual, sem conversar; passa e volta à linha em que andava. Não entra em parede,
  não desce do meio-fio e, numa escadaria, fica no mesmo degrau. Sem espaço, anda mais devagar. Custa de 0,02 ms (Baixo)
  a 0,15 ms (Ultra) por passo de física.
- **Os carros**: `RoadSense` tira a pessoa da frente de um carro que vem para cima dela (ver "Gente e carros").
- **Quem segue alguém** (`TrailFollower`): pisa no mesmo rastro, ou anda lado a lado, e desvia de árvore e poste.

### Rotina da cidade

Cada pessoa da cidade tem casa, trabalho e agenda: dado puro, derivado do mapa e da semente (a mesma
cidade tem sempre as mesmas pessoas). Ninguém é simulado longe do jogador. A situação de cada morador
numa hora qualquer sai do relógio, e só quem está por perto vira NPC.

```
CityLayout ─► PedGraph (rede de pedestres) ─► Citizens (lugares e agendas)
                                                   │ state_at(pessoa, hora, chuva, alertas)
Crowd (tique de 0,5 s; lotação = perfil de qualidade × hora × clima)
  ├─► CityRoutine: põe na rua quem a agenda deixa perto do jogador (tem prioridade)
  └─► multidão de passagem: completa a lotação em rotas e bancos perto do jogador
```

- `PedGraph`: calçadas em volta das quadras, faixas de pedestre, calçadão e os becos e escadarias da
  comunidade num `AStar3D` (cerca de 9,3 mil nós, todos ligados). Becos vizinhos do morro sem casa no
  meio ganham passagens laterais, e cada nó do morro guarda a distância pela rede até o asfalto para
  estimar viagens sem rodar o A*. Portas, bancos e pontos de ônibus entram como nós de entrada.
- `Citizens`: cerca de 1.700 pessoas. São 284 funcionários das lojas (em turnos), os donos das 8 biroscas, 73 pessoas com
  posto de trabalho na rua (`oficios.json`), 1.200 moradores com perfil (trabalhador, estudante, aposentado, em casa,
  ambulante e noturno) e 150 que passam pela barbearia ou por uma loja de roupa. A agenda cobre 24 h em trechos *parado
  no lugar* e *a caminho*. As distâncias são medidas a pé pela rede, não em linha reta. A agenda inclui padaria antes do
  trabalho, almoço no botequim, praça, praia, ônibus para outro bairro e bar à noite.
- **O número de um morador é o lugar dele na lista**, e a partida salva o guarda (quem Ventura já tratou bem ou mal). Por
  isso gente nova entra sempre no fim, como a que veio com a barbearia e as lojas de roupa (`_late`).
  Os lugares têm lotação e reserva, então duas pessoas nunca ocupam a mesma cadeira na mesma hora.
  Cada morador tem o seu sorteio (`_deal`, `_draw`): um ponto de ônibus ou uma loja a mais na cidade só muda a vida de
  quem for a eles, e os outros continuam os mesmos. Tudo é montado em menos de 1 s, no carregamento.
- `CityRoutine`: quem está a caminho surge no ponto certo do trajeto (fora da visão, ou longe) e segue
  andando; quem está num lugar visível (balcão, mesa do bar, banco, ponto de ônibus) fica lá com a pose
  do lugar. Ao entrar numa porta ou ficar longe, o NPC volta para o pool da `Crowd`. Na tela, as
  pessoas andam na velocidade real e chegam um pouco depois do relógio (a agenda conta o dobro dos
  metros por hora de jogo); longe da vista, a posição volta a seguir a agenda.
- **Quem trabalha na rua**: os planos das quadras do Porto Novo dizem onde há um posto (`posts`: feira, cais, terminal,
  barracão), o ofício, os turnos e, para quem descarrega, o percurso da carga. Cada turno é uma pessoa com casa e agenda
  (`Citizens._post_staff`). `Trades` lê `data/narrative/oficios.json` e veste a pessoa para o serviço (`Workwear`: colete,
  avental; `Headwear`: capacete) sem mexer em corpo, rosto ou temperamento. `Labor` é o que ela faz ali: mãos na bancada,
  prancheta, ou a carga nos braços até o fim do percurso e a volta. Chamada para uma conversa ou uma abordagem, larga o
  que leva e depois retoma. Com a lotação cheia, quem está num posto, ou a caminho de um, toma o lugar de alguém que
  ninguém está vendo, até 60% da lotação (`POST_SHARE`). Os turnos de cada posto são um pouco desencontrados, e quem acaba
  o seu só sai quando chega quem vem render (`_waits_relief`): a feira nunca fica às moscas.
- Chuva: quem estaria em lugar aberto vai para casa com passo apressado; debaixo do elevado ou de um galpão, o serviço
  continua. Operação policial (ação `alerta`): os moradores do bairro vão para casa e ninguém novo aparece por lá.
- O painel de desempenho (F3) mostra quantos NPCs estão na tela e quantos deles têm agenda.

### Multidão com nível de detalhe

Perto do jogador, quem passa é NPC completo (esqueleto, física, falas, reação à sirene). Mais longe,
é figurante da `FarCrowd`. Com isso a rua fica cheia até 110–200 m sem pagar um NPC por pessoa.

```
distância do jogador   0 ─────── 18 ─────── 30 ──────────── 46 ─────────────── alcance do perfil
NPC completo           ├─────────────────────────────────────┤ (surge até 44 m)
figurante                                   ├───────────────────────────────────────┤
troca                  sempre NPC │ vira NPC se houver vaga  │ NPC andando vira figurante
```

- `FarCrowd`: todos os figurantes numa `MultiMesh` só, com uma malha genérica de ~470 triângulos
  (`FarFigure`). É uma chamada de desenho, sem física e sem nó por pessoa. A posição é calculada no
  script, por rota de calçada; a caminhada (pernas, braços, balanço) é feita no shader
  `far_figure.gdshader`, com as mesmas fórmulas do `HumanoidRig`. Os dados por instância são linha
  da paleta, fase do passo, quanto está andando e cor do guarda-chuva.
- Paleta: uma linha por aparência da multidão (80 aparências, 16 por bairro) e uma coluna por região
  do corpo (pele, tronco, antebraço, quadril, coxa, canela, sapatos e cabelo). Assim o short mostra a
  perna, a manga comprida cobre o braço, o boné tem a cor da roupa e o careca não tem cabelo. O
  guarda-chuva usa as mesmas cores dos NPCs. As malhas dos NPCs dessas aparências (~5 ms cada) são
  montadas aos poucos, uma por quadro, logo depois do carregamento; no perfil de celular, sob demanda.
- Troca sem emenda: o figurante que chega a 30 m vira NPC com a mesma aparência, rota, destino,
  velocidade e fase do passo (`NPC.sync_walk`). Se a multidão estiver cheia, ele dá meia-volta; a
  menos de 18 m vira NPC de qualquer jeito. O NPC de passagem que se afasta além de 46 m vira
  figurante do mesmo jeito; sem vaga e fora da vista, só sai.
- Onde andam: nas mesmas rotas de calçada da multidão. O calçadão e a calçada da avenida pesam mais
  que as calçadas dos quarteirões, e no calçadão as pessoas se espalham pela largura (`width` da rota).
- Surgir: depois de um teleporte ou do carregamento, enquanto a imagem troca, a lotação inteira
  aparece de uma vez, inclusive à vista e perto. Depois, só fora da visão; figurante à vista, só
  além de 100 m. O sorteio do lugar já descarta as rotas fora do anel permitido, para não perder
  tentativas.
- Hora, clima e polícia: a lotação de figurantes segue a hora e o clima como a dos NPCs. Na chuva,
  70% abrem guarda-chuva e a praia esvazia. Em operação policial, quem está no bairro sai (fora da
  vista) e ninguém novo surge por lá até a operação acabar.
- Limites por perfil de qualidade (a lotação de NPCs inclui os moradores com agenda; valores às
  10h, com tempo bom):

  | Perfil | NPCs completos | Figurantes | Alcance | Sombra dos NPCs | Sombra dos figurantes |
  |---|---|---|---|---|---|
  | `baixo` (celular) | 11 | 50 | 110 m | até 18 m | não |
  | `medio` | 18 | 110 | 140 m | até 32 m | não |
  | `alto` | 30 | 220 | 170 m | sempre | sim |
  | `ultra` | 39 | 300 | 200 m | sempre | sim |

  Trocar o perfil no meio do jogo vale na hora; sem figuração (`npc_far` 0), os NPCs completos voltam
  a ocupar até 85 m, como antes.
- Custo, medido sem janela (`tools/crowd_bench`): cada figurante custa poucos microssegundos de CPU
  por quadro, contra dezenas de microssegundos de um NPC completo. Os números desta máquina estão
  em `docs/PROGRESSO.md`.
- O painel de desempenho (F3) mostra também quantos figurantes estão na rua.

## 8. Veículos e trânsito

```
VehicleCatalog ── modelos (dados), malhas por nível de detalhe, materiais
  ├─ Vehicle        o carro solto na física: 4 WheelSim, Drivetrain, VehicleVisual, VehicleAudio, VehicleFx
  │    ├─ Motorcycle  a moto: deita, para no descanso, cai e é levantada (BikeLift)
  │    ├─ Driving   Ventura ao volante: entrar, comandos, sirene, câmera (DriveCamera), descer
  │    └─ Seating   qualquer pessoa num banco: entra, acompanha o carro e desce       (Saddle, na moto)
  └─ Fleet          todos os outros carros, parados ou no trânsito, em MultiMesh
       └─ Traffic   quem está na rua: lotação, faixas, vez nos cruzamentos      (TrafficCar, um por motorista)
            ├─ SignalPlan · TrafficLights · Crosswalks     sinais e faixas de pedestres
            ├─ Corridor                                    a moto que passa entre as filas paradas   (Weaver)
            ├─ RoadTrip                                    quem tem destino: por onde segue e onde encosta
            │    ├─ BusTrip       ônibus de linha                          (BusService, BusBoarding)
            │    ├─ ServiceTrip   viatura e ambulância em serviço, com pressa          (Weaver)
            │    ├─ PullOver      a polícia mandou encostar                              (Curb)
            │    ├─ Roam          roda pelo bairro: o carro que alguém procura
            │    │    └─ Getaway  foge da viatura                                     (Wheelman)
            │    └─ Stranded      bateu e espera no meio da rua, com o trânsito dando a volta (TightSpot)
            └─ TrafficSound · FleetLights                  som e luz dos carros da rua
RoadNetwork ── faixas, conversões e cruzamentos, saídos do mapa          BusNetwork ── linhas e pontos
RoadMover ── o veículo visto de fora: é nesta lista que pedestres e motoristas olham para se desviar
```

### Carrocerias

Um modelo é um item de `data/vehicles/modelos.json`: medidas, poucas curvas (cintura, soleira, seção da lateral,
planta, teto), janelas, portas, faróis e mecânica. `CarForm` transforma as curvas em superfícies contínuas, e cada
nível de detalhe as amostra com a finura de que precisa. `CarBody` monta lataria, vidros, caixas de roda e portas;
`CarTrim`, os acabamentos; `CarCabin`, o interior; `TallBody` e `BusCabin`, o ônibus; `MotoBody`, as motos. Os onze
modelos são inventados.

| Modelo | Triângulos: dirigível | frota perto | média | longe |
|---|---|---|---|---|
| viatura (Cerrado 4x4) | 26.104 | 12.554 | 2.164 | 640 |
| hatch, sedã, táxi, SUV | 20,5 a 23,2 mil | 10 a 11,5 mil | 2 a 2,5 mil | cerca de 600 |
| furgão, picape, ambulância | 18,7 a 21,3 mil | 9,6 a 10,6 mil | 2,1 a 2,6 mil | cerca de 600 |
| ônibus | 40.868 | 22.518 | 4.294 | 636 |
| moto da polícia (Siriema 300) | 26.508 | 11.212 | 2.648 | 1.120 |
| moto (Maritaca 160), com quem a pilota na frota | 22.388 | 9.532 | 2.316 | 918 |

As malhas são esculpidas no `WorkerThreadPool` e guardadas. Pintura, placa, giro das rodas, esterço, portas e luzes
da frota vão em quatro números por carro (`INSTANCE_CUSTOM`), lidos em `vehicle.gdshaderinc`. Quem dirige e os
passageiros do ônibus fazem parte da malha (`CarPeople`): o sombreador decide, pela placa, quem está lá e como é.

### O carro que se dirige

- `Vehicle` é um corpo rígido com quatro rodas próprias: cada `WheelSim` procura o chão com um cilindro fino, que sobe
  o meio-fio sem tranco, e soma mola, amortecedor e pneu. `Drivetrain` é o motor com câmbio automático. O piso muda
  a aderência (asfalto, calçada, terra, areia). Quem dirige só mexe em `accel`, `steer_input` e `handbrake`.
- `Driving` leva Ventura à porta, senta, dirige e desce num lugar livre. A cada plantão, o veículo escolhido na garagem
  espera no meio-fio; lugar, estado e amassados entram no salvamento, para quando ele vier também na campanha. Capotado
  ou fora do mapa, volta para o último lugar em que esteve de pé.
- `DriveCamera` tem três vistas: perto, longe e de dentro, com painel, volante e retrovisor. De dentro, a coluna
  dianteira é mais fina que a chapa de fora, e olhar para trás esconde o corpo de quem dirige.
- Batida amassa a lataria no lugar do choque (`vehicle_dents.gdshaderinc`) e baixa o estado do carro: ele perde
  força, solta vapor e, por fim, não anda. Nada explode, e a oficina da base conserta.

### A moto

- `Motorcycle` é um `Vehicle`: mesmas rodas (um par de `WheelSim` lado a lado em cada eixo), mesmo motor, mesma avaria.
  O corpo físico é mantido em pé, e quem deita é o que se vê (`tilt`), em volta do pneu. A curva sai da inclinação:
  primeiro a moto deita, depois ela vira; devagar, manda o guidão. O quanto deita depende do piso, e na chuva é menos.
- Parada, tem três apoios: o pé de quem a pilota, o descanso lateral ou o chão. **Cai** com um tranco forte, ou com um
  empurrão bem menor se está no descanso. Caída, raspa no asfalto e ocupa o lugar que ocupa de fato (`footprint`), para
  gente e carros darem a volta. `BikeLift` é o gesto de levantá-la, o mesmo para Ventura e para um motociclista.
- `Saddle` é o banco dela: monta-se pelos dois lados, com as mãos nos punhos, os pés nas pedaleiras e o capacete na
  cabeça (`MotoHelmet`), que ao descer fica no banco. Pacheco não anda de moto, por causa do joelho, e vai de viatura;
  detido não vai na garupa.

### Gente nos bancos

- `Seating` serve a qualquer corpo com `HumanoidRig`: Ventura, o parceiro, o motorista que a polícia parou, quem vai
  detido no banco de trás. Leva a pessoa pela porta (a de trás abre para o lado contrário e é mais funda), senta-a e a
  mantém no lugar enquanto o carro anda.
- **Todo mundo cabe**: a folga entre o banco e o forro sai da própria lataria (`Vehicle.headroom`). Quem passa dela
  escorrega um pouco no banco (`HumanoidRig.slouch`). O `vehicle_test` senta gente de três alturas, com cabelo alto e de
  boné, em cada banco de cada modelo.
- `Motorist` diz quem dirige cada carro da rua. Tudo sai do modelo, da cor e da placa: o mesmo carro tem sempre a mesma
  pessoa, com a mesma cara, os mesmos papéis e os mesmos costumes.

### A frota

- Carro parado ou do trânsito não tem nó: é uma linha da `Fleet`, desenhada numa MultiMesh por modelo e por nível de
  detalhe, com a colisão feita direto no servidor de física.
- Um carro prestes a ser atingido por um `Vehicle` solto **acorda**: vira ele também um `Vehicle`, com física e
  amassados. São seis ao mesmo tempo, ou até doze se todos estão à vista. Acordado, ele é visto pelo trânsito e pelos
  pedestres, que o contornam. Longe e fora da vista, volta para a frota e para a vaga que o mapa lhe deu
  (`FleetCar.home`); se há alguém nela, espera onde está.
- `MotoBays` estaciona as motos: em grupos de até cinco, em ângulo, com a roda de trás no meio-fio, perto das portas
  mais movimentadas do comércio e só onde sobra vaga entre os carros. São 279, em 85 grupos.

### A garagem

- `Garage`, filha da `GameSession`, lê `data/vehicles/garagem.json` e põe um `Interactable` no quadro de chaves de cada
  base. Aberto, ele emite `opened(base)`; `Main` pede as fichas dos veículos (`sheets`) e as entrega à `GarageMenu`, que
  só mostra e devolve `take_keys`. `take()` recolhe o veículo que estava escolhido, põe o novo na vaga de saída,
  consertado, e o marca no mapa.
- A escolha é um texto só, `GameState.garagem`, e `start_shift()` decide com que veículo o plantão começa. Enquanto uma
  missão dirige a viatura (`mission_drives`), o quadro mostra tudo e não troca nada.
- Conserto e munição são do `PoliceDirector`, no pátio de qualquer base da lista (`Garage.yards`).
- `Vehicle.is_recognized()` responde, num lugar só, se quem está na rua vê ali a polícia: sempre, numa viatura com
  adesivo; na descaracterizada, só de luzes acesas. Quem reage à chegada de um carro (`CallRobbery`) pergunta aí.

### A economia

- O dinheiro mora em `GameState.money`, em reais inteiros, e só entra por `earn()` e sai por `spend()`, que devolve se
  deu para pagar. Vai com a carreira na partida salva; sem o campo, vale `OPENING_MONEY`.
- `Payroll`, filho da `GameSession`, soma o tempo de serviço (`GameState.duty_time`) e, a cada turno fechado, paga o que
  diz a patente em `GameState.RANKS`. Nada mais entra nessa conta. O pagamento espera Ventura estar livre (`is_free`).
- `Shopping`, também filho dela, põe-se como `scene` de quem está atendendo por perto (`stall_of`: o balcão de uma loja,
  o posto de um ofício, uma birosca ou alguém da história) e larga a pessoa quando Ventura se ocupa. A conversa é montada
  na hora a partir de `data/economy/comercio.json`, e cada escolha leva a mercadoria em `offer`: a chave `item` de um
  diálogo já quer dizer "ganhar um objeto da história". O que se escolhe vendo (`mostra`: roupa, corte e barba) leva à
  tela do `Wardrobe`, com o que aquela loja tem, e é ele quem cobra; `Shopping` só dá a fala de quem atende.
- Serviço da oficina é mercadoria com `servico`: `Shopping._quote()` pergunta a `OwnCar.needs()` quanto há para fazer e põe
  preço e tempo. Pago, `mend()` muda a carreira na hora, e `restore()` mostra o carro pronto com a tela escura.
- `InternalAffairs` cuida do dinheiro aceito numa parada. O valor é de `CarFile.bribe`, sorteado pela identidade do
  carro; o que se deve e os soldos retidos são contadores da folha de serviço (`service_count`), que toda partida salva já
  guarda. `Payroll` pula os turnos retidos, `Partner.walk_out()` tira Pacheco da patrulha, e a conta fecha quando uma
  conversa, da escrivã ou da história, grava a marca `propina_contou`.
- O que se comeu é `GameState.fed_time`, que vira `Player.breath` no gasto do disparo; o curativo comprado é
  `GameState.spare_kits`, e quem quer saber quantos há pergunta a `Gunplay.kit_count()`.
- Refeição, troca de roupa e curativo do hospital passam o relógio pelo mesmo caminho: `GameSession.pass_time()`.
- `Wardrobe`, filho da `GameSession`, é dono da aparência de Ventura e da folga. Guarda em `GameState.look` a roupa, o
  cabelo, a barba e o que ele comprou, e em `GameState.off_duty` se está à paisana. `look()` monta a aparência a partir
  de `characters.json` e de `data/economy/roupa.json`; `dress()` a põe no boneco e deixa pronta, em segundo plano, a farda
  com o cabelo novo. Quem precisa saber se Ventura está de serviço pergunta a `PoliceDirector.on_duty()`: `can_act()` e
  `can_talk()` dizem só se as mãos e a boca estão livres, e valem também na folga.
- `OwnCar`, filho da `GameSession`, cuida do carro de Ventura: um `Vehicle` do mapa como os outros (`base_carcara.json`),
  que `Driving.why_not()` só libera de folga. `GameState.own_car` guarda estado, sujeira e amassados. Escuta
  `condition_changed` e só anota quando o carro piora: quem o põe de volta na vaga chama `Vehicle.reset()`, que conserta,
  e `restore()` devolve o que a carreira diz. Viatura, para a polícia, é quem tem sirene (`patrol_car`, oficina da base).
- Na folga, batida e socorro são as mesmas cenas de sempre (`CarCrash`, `Accident`), com outras falas e outra conta:
  `CarCrash._amends()` diz quanto sai do bolso. `PoliceRadio` troca o rádio pelo celular, e `Driving` só corta o motor à
  distância de carro com sirene.
- `GarageMenu` e `LookMenu` são a mesma tela por baixo, `ShowroomMenu`: a lista, o prato, a ficha e os botões. O
  `Turntable` mostra um veículo ou uma pessoa.
- `StallFinder` (`src/debug/`) leva Ventura a qualquer balcão, para testes e fotos.

### A malha das ruas

`RoadNetwork` sai do mapa. Rua estreita tem uma faixa e mão única (`flow`, nas grades do arquivo do mapa); avenida tem
duas faixas por sentido, e dela não se vira à esquerda, a não ser que não haja outra saída. A faixa acaba na linha
de retenção, antes da faixa de pedestres. São 319 faixas (24 km), 486 conversões e 127 cruzamentos, 33 com sinal.

### Motoristas

- Cada `TrafficCar` olha em volta dez vezes por segundo e decide quanto acelerar pelo modelo de motorista inteligente
  (IDM): o espaço que quer do carro da frente cresce com a velocidade e com a pressa com que se aproxima. Linha de
  retenção, gente, faixa de pedestres e carro parado entram na mesma conta, como se fossem um carro à frente.
- **A vez no cruzamento é reservada** (`Traffic.claim`), e só por quem não cruza o caminho de outra reserva. Com
  sinal, no verde; sem sinal, passa quem chegou antes. Ninguém entra no cruzamento sem espaço para sair dele. Um ônibus
  precisa de mais espaço: enquanto espera por ele, quem vem da faixa ao lado para a mesma rua não passa na frente.
- **Mudar de faixa** leva tempo, e durante ela o carro conta nas duas, da frente ao para-choque de trás.
- **O que os tira do sossego**: sirene, tiro por perto, gente na pista, carro atravessado (contornam ou mudam de rua) e
  batida (param com o alerta ligado).
- **Atrás de quem bateu e não vai sair dali** (`TightSpot`), o motorista troca de faixa. Se parou perto demais, vira o
  volante até o batente ou recua, com a luz de ré acesa e nunca em cima de alguém; quem está atrás recua junto. Com a
  outra faixa cheia, ele pede passagem, e um deixa um entrar (`TrafficCar._let_in`).
- **Sirene atrás**: com lugar para encostar, encostam até a traseira alinhar e param; na fila do vermelho, avançam um
  pouco e abrem um corredor. Numa rua de uma faixa só, entre carros estacionados, parar prenderia a viatura: ali eles se
  apressam e saem na primeira esquina, e no vermelho olham e avançam (`TrafficCar.hurry`).
- **A moto usa o corredor** (`Corridor`): com a fila parada, passa entre as duas faixas da avenida, ou entre a fila e os
  carros estacionados, onde couber, e vai esperar o verde na frente. É a mesma busca por brechas da viatura com pressa
  (`Weaver`), sem os direitos dela. Quando a fila anda, a moto volta para o meio da faixa assim que não há ninguém ao
  lado, e quem vem atrás lhe dá lugar. Duas que chegam juntas à frente saem uma de cada vez se os caminhos se cruzam. Os
  carros contam com ela: não mudam de faixa nem viram por cima de quem passa.
- `Traffic` completa a lotação da hora (`data/world/transito.json`) até o limite do perfil: 18, 34, 56 ou 80 carros. A
  parte de motos também muda com a hora: 8% de madrugada, 17% no almoço, 22% à noite.
  Eles surgem e somem fora da vista ou muito longe, e se guiam por `RoadMover.all`, a mesma lista que os pedestres
  olham.

### Sinais e faixas de pedestres

`SignalPlan` calcula de quem é a vez só pelo relógio: quem desenha as luzes, os motoristas e os pedestres fazem a
mesma conta, sem estado para guardar. O ciclo tem 46,2 s, com onda verde nas avenidas. Da meia-noite às 5h os
sinais piscam em amarelo. `Crosswalks` sabe quem espera em cada faixa e a que fase ela obedece: a de quem chega ao
cruzamento pela rua que ela corta. O pedestre só sai da calçada se o vermelho dos carros dura o bastante para ele chegar
do outro lado ou, onde não há sinal, se nenhum carro chega antes disso. Boa parte dos motoristas para e dá a vez a quem
espera.

### Ônibus

- `BusNetwork` monta quatro linhas a partir de `data/world/onibus.json`, que só diz por onde cada uma passa. Cada
  abrigo vai para onde o ônibus consegue encostar: longe da esquina, sem árvore nem poste na frente das portas. Nas
  esquinas em que ele vira, sai o carro estacionado em que a carroceria encostaria (`_clear_corners`).
- Um ônibus longe do jogador é só uma conta (`BusTrip.drift`); perto, vira um `TrafficCar` que consulta a viagem para
  saber a faixa e o ponto. O motorista começa a virar antes, na medida da velocidade, e segura mais se ainda lhe falta
  rua para encostar (`LEAD`, `LATE`): assim a traseira entra junto, mesmo no ponto logo depois da esquina. Para com a
  porta junto do totem, abre, espera quem sobe e quem desce, fecha e sai quando há brecha: ninguém vem pela faixa nem
  passa ao lado, a viatura de quem joga inclusive (`RoadTrip._way_out`, a mesma regra de quem a polícia mandou encostar
  e das viaturas de apoio).
- Quem embarca e desembarca é gente da rotina: moradores que trabalham em outro bairro vão e voltam de ônibus.

### Quem vem com pressa

- A viatura de apoio e a ambulância são carros do trânsito com uma viagem (`ServiceTrip`): surgem de 60 a 330 m de
  distância, fora da vista, e seguem o caminho pelas faixas até o lugar escolhido. Perto dele calam a sirene e ficam
  só com as luzes. Dispensadas, viram carros comuns e somem como os outros.
- `Weaver` acha por onde passar: olha 62 m à frente, trata quem está na pista como um muro com começo, fim e
  velocidade, e escolhe a brecha mais larga até o próximo aperto. A rua adiante pode ser mais estreita; por isso ele
  guarda os limites da pista por trecho.
- No vermelho, elas diminuem, olham e passam; quem tem o verde dá a vez (`Traffic.claim`). Quem encostou antes do
  cruzamento perde a reserva que tinha, para não segurar a rua.
- O motorista comum só para de vez quando a sirene está a 24 m; até lá, segue encostado. Parar cedo demais prendia a fila
  entre ele e a viatura.
- Um carro que ninguém vê e que prende a viatura some; à vista, ela espera ou para a até 45 m, e quem desce vai a pé.

### Gente e carros

- Pedestre pula para fora do caminho de um carro que vem na direção dele e reclama. Atropelado, cai, consciente
  (`Accident`): Ventura pode parar, descer e ficar com a pessoa até o socorro vir, ou ir embora, e a conta chega.
- Vale o mesmo para o motociclista que cai, e `Accident.Cause` guarda por quê: a viatura bateu nele, um carro que ela
  empurrou o derrubou, quem fugia bateu nele, ou era ele quem fugia e escorregou. A responsabilidade, as falas e o rádio
  mudam com a causa; o socorro, não. Quem só levou um susto levanta a moto e segue.
- Quem a polícia parou e desceu volta ao carro contornando a lataria (`BackToCar`) e segue viagem.
- Bater num carro do trânsito faz o motorista descer (`CarCrash`): assumir, mandar para a perícia, empurrar a culpa
  ou ir embora mudam a reputação. Três batidas em 45 s contam como direção imprudente. A caminho de um chamado, com
  a sirene ligada, basta avisar a Central.

### O caminho no mapa

`RouteGuide` desenha o caminho no minimapa e no mapa: pelas ruas e respeitando a mão, para quem dirige; por calçadas,
becos e escadarias, para quem está a pé. O destino é o ponto marcado no mapa ou, sem ele, o chamado ou o objetivo.
Dirigindo, o painel mostra a próxima conversão e o nome da rua.

## 9. Trabalho policial

Princípios que valem para o módulo inteiro, cobrados pelos testes:

- **Ninguém é suspeito pela aparência ou pelo endereço.** Temperamento, pendência com a Justiça, o que a
  pessoa leva no bolso e como ela reage saem só da semente dela ou do caso escrito. Bairro, roupa e cor da
  pele não são parâmetros (`police_test` troca a aparência e o bairro da mesma semente e compara).
- **Correr não prova nada.** Gente inocente e assustada também corre.
- **Nada de procedimento real.** Revista, algema, socorro e confronto são encenados com poses e câmera.

```
PoliceDirector ── quem está na mira do olhar, a ordem de parada, uma ocorrência por vez, folha de serviço
  ├─ Encounter     abordagem: ORDEM → PARADA → CONVERSA → FIM     (PoliceReaction, PersonFile)
  │    └─ Struggle   disputa de ritmo quando alguém resiste à algema
  ├─ Pursuit       perseguição a pé: CORRIDA ⇄ BUSCA → CAPTURA    (Runner, CrowdParter)
  ├─ Custody       alguém algemado sob a guarda de Ventura         (TrailFollower, CustodyRide, CustodyTalk)
  │    ├─ StationDesk   o balcão da delegacia, onde a condução acaba     (CustodyDesk)
  │    ├─ HandoverPost  o plantão de uma base, que recebe no lugar dela   (CustodyDesk)
  │    └─ SupportUnit   a viatura de apoio, quando não há outra
  ├─ Partner       quem patrulha com Ventura                       (PartnerPost, PartnerChase, PartnerTalk)
  ├─ Witnesses     a plateia: para, comenta, filma; muda a reputação do que foi feito
  ├─ CallDirector  chamados da Central                             (CallScene e um tipo por arquivo)
  ├─ Promises      o que Ventura prometeu a comerciantes, com hora marcada
  ├─ RoadDuty      o trabalho ao volante
  │    ├─ TrafficStop   um carro mandado encostar, da ordem ao fim          (RoadWatch, StopTalk, CarFile)
  │    │    └─ CarChase     quem não para                                    (Getaway, Wheelman)
  │    └─ Accident · CarCrash   gente atropelada, batida com um carro da rua
  ├─ Gunplay       o equipamento na mão de Ventura                 (Firearm, Ballistics, CombatFx)
  └─ Confrontation um confronto armado (chamado de assalto ou operação de missão)
```

- **Um botão de ordem** (`order`), com o verbo conforme a situação: "Pedir para parar", "Mandar parar",
  "Segurar", "Se anunciar", "Conversar", "Larga a arma!". O `aim` aproxima a câmera para observar alguém de longe.
- **Quem é a pessoa** (`PersonFile`, `data/police/pessoas.json`): nome, idade, ocupação, de onde vem e para
  onde vai. Para o morador com agenda, as respostas saem da agenda dele de verdade.
- **A conversa** é um diálogo ao vivo (`DialogueManager.start_inline`): as opções são refeitas conforme o
  que já foi feito e o que apareceu. Os textos ficam em `data/police`, um arquivo por assunto (`abordagem`, `transito`,
  `distrital`, `postos`, `parceiro`, `chamados`, `confronto`), com marcadores de gênero e de nome (`{o}`, `{ele}`, `{nome_curto}`).
- **Fugitivo** (`Runner`): compara destinos da rede de pedestres pelo tempo (um trecho em que o
  perseguidor chegaria antes conta como perigo), corta esquinas, dá arranques e cansa. Antes de se dar por
  encurralado, olha de novo só para o lado contrário de quem vem. Sem fôlego, perde o passo aos poucos. Fora da vista, diminui e se mistura: aí valem a descrição da roupa e as testemunhas.
  Quem sai correndo do lado de Ventura não é segurado no primeiro instante (`Pursuit.LEAP`), e quem se solta
  da algema ainda o deixa sem equilíbrio (`Player.stagger`).
- **Descrição é de roupa e de direção**, nunca de cor da pele (`Descriptor`).
- **Viatura de apoio** (`SupportUnit`): atravessa o trânsito de verdade (ver "Quem vem com pressa"). Para onde a
  caminhada é menor: compara as oito ruas mais próximas pelo caminho das calçadas (a mais perto em linha reta pode
  ficar do outro lado do quarteirão), pula o trecho a que nenhuma rua leva (`ServiceTrip.has_way_in`), foge de esquina,
  faixa de pedestres e ponto de ônibus, e na mão única encosta do lado em que a pessoa está. No morro, onde não entra carro, espera na boca da comunidade, e o policial sobe para
  buscar a pessoa. A mesma classe faz a ambulância. Se Ventura bate nela, a corporação cobra; motorista civil nenhum
  desce.

### Mandar encostar

- `RoadWatch` são os olhos de Ventura ao volante: qual carro está na frente dele, pronto para a ordem, e quem anda fora
  da regra (farol apagado, lanterna queimada, pressa, sinal, celular). Uma infração só conta depois de um tempo à vista.
- `CarFile` é tudo o que há para saber de um carro: papéis, queixa de furto e o que há por trás dela, quem dirige, se
  fugiria e por quê. Sai da identidade do carro, então parar o mesmo duas vezes dá a mesma história. Bairro, modelo e
  aparência não entram na conta (`stop_test` confere).
- Quem recebe a ordem troca a sua viagem por um `PullOver`: leva um instante para entender, dá a seta e procura vaga
  (`Curb`) nesta rua ou na próxima; se alguma coisa fecha o caminho, para onde está. Preso num sinal fechado, espera o
  verde, a não ser que a ordem seja repetida ou a sirene toque atrás dele: aí olha e avança (`RoadTrip.is_waved_on`).
  Ventura desce, vai à janela, e a conversa (`StopTalk`) tem as escolhas de papéis, Central, multa e destino do carro.
  Se a pessoa desce, vira uma abordagem comum, na calçada.
- Com uma moto, quem conduz a cena é `RiderStop`: a pessoa espera sentada, desce para o lado da calçada quando Ventura
  chega a pé, deixa o capacete no banco e conversa em pé, frente a frente; os documentos passam de mão em mão. As falas
  que mudam de um veículo para o outro têm as duas versões no mesmo item (`{"carro": …, "moto": …}`), escolhidas por
  `PoliceText`; a validação dos dados não deixa ninguém falar de janela ou de porta a um motociclista.
- Do mesmo jeito, a fala que cita viatura, farda ou corporação tem a de serviço e a de folga (`{"farda": …, "folga": …}`),
  e cada lado pode ter as duas do veículo. A validação lê as duas, e nada do que se ouve na folga fala de viatura.

### Perseguição de carro

- `CarChase` tem duas fases. Na FUGA, ficar perto aperta o cerco até a pessoa desistir; rua fechada, batida forte ou
  carro quebrado também acabam com ela. Na BUSCA, o carro sumiu de vista e está encostado, com tudo apagado: quem
  chega de sirene ligada o espanta, quem chega quieto o encontra.
- `Getaway` escolhe a rua que o afasta da viatura e das filas, sem sair do mapa, e freia para quem está na pista.
  Depois de um tranco o carro está solto na física, e é `Wheelman` quem briga com o volante até voltar à faixa.
- O fim é a mesma conversa de uma parada, que agora sabe da fuga, ou uma corrida a pé (`Pursuit`), ou um carro vazio.
  O motivo (furto, mandado, carteira vencida, medo de falsa blitz ou de cobrança) só aparece aí.

### O parceiro

`Partner` cuida da presença e do movimento, e serve a qualquer personagem (`join(npc)`). Ele nunca conduz uma ocorrência:
isso é sempre do `PoliceDirector`.

- `PartnerPost` escolhe onde ele fica em cada situação: fora do quadro da conversa e nunca na pista.
- `PartnerChase` corta caminho para aparecer na frente de quem foge, avisa o que só ele vê e perde o fôlego.
- `PartnerTalk` fala só quando o rádio e os outros estão calados. Uma conversa cortada por um acontecimento volta depois,
  de onde parou, e nenhuma se repete antes de todas terem sido ouvidas. O que já foi dito fica guardado com a carreira.
- `RideWatch` é o que ele repara em como Ventura dirige.

### Da rua à delegacia

- `Custody` guarda como a condução começou (com motivo, com um achado de uma revista sem motivo, abusiva) e o que
  aconteceu no caminho: deixar a pessoa sozinha, bater com ela dentro, soltar.
- `CustodyRide` é o movimento: ir até a porta de trás, sentar com a mão de Ventura na cabeça, viajar, descer.
  `CustodyTalk`, as conversas: vinte na viagem, conforme a hora, a chuva e o motivo.
- `StationDesk` recebe no balcão. A escrivã pergunta, e dizer a verdade é uma escolha com consequência própria
  (`distrital.json`, `consequencias`). O inspetor leva a pessoa pela porta da custódia. Dias depois há notícia do caso.
- A sala é do `InteriorBuilder`, e a mobília e os lugares de cada um, do `StationBuilder`.
- `HandoverPost` é a base de um bairro: quem está de plantão ouve o relato e leva a pessoa para dentro. Vale o mesmo que a
  viatura de apoio, sem esperar por ela. Cada base é um ponto do mapa com `custody` (nome, quem atende, a porta), e a
  `Custody` aponta sempre para a `CustodyDesk` mais perto.

### Quem se machuca e quem cai na água

- `HealthCare` (partida) cuida nos pontos do mapa com `care`: a UPA e o Hospital do Porto. Ventura caído acorda no mais
  perto; machucado, pede atendimento a quem está na porta, e o relógio anda. Quem está sob custódia e se feriu na viatura
  também pode ser levado: contar ou esconder a batida pesa no fim, e a delegacia já recebe o papel (`postos.json`).
- `WaterRescue` (partida) cuida de quem cai na baía: a pé, Ventura nada até a escada de marinheiro mais perto
  (`CityLayout.way_out_of_water`); ao volante, a viatura afunda e volta ao último chão firme, mais gasta
  (`Vehicle.sunk`). Chamado, custódia e missão seguem de onde estavam.

### Chamados da Central

`CallDirector` oferece, de tempos em tempos, um tipo que faça sentido na hora: a alguns quarteirões, para quem está a pé,
ou a até 480 m, para quem tem a viatura à mão. Cada tipo herda de `CallScene` (`prepare` → `accept` → `enter` → `step`
→ `finish`) e diz o que acontece em cena: som alto, discussão, furto, pessoa perdida, mal súbito, ronda a pé, denúncia
vaga, assalto, carro com queixa de furto e batida entre dois carros. As pessoas são da multidão (`Crowd.borrow`) e
voltam para ela no fim. Para criar um tipo novo: um arquivo em `src/police/calls/`, os textos em `chamados.json` e o
caso em `tests/calls_test` ou, se for de carro, em `tests/road_calls_test`.

- **Um caso pode ter lugar, hora e ofício.** Em `chamados.json`, a variante com `lugar` (uma quadra com planta própria) e
  `em` (pontos dela) só acontece ali; `horas` diz quando, e `oficio` veste a pessoa para o trabalho (`Trades`). É assim que
  a fila de caminhões fica nos armazéns e o ensaio da ala, no barracão. As outras valem em qualquer calçada, menos na
  quadra marcada com `"closed": true`, onde só entra quem trabalha lá.
- **Cada bairro fala do que tem.** `rumos`, no mapa, dá nome às direções (na cidade velha se foge "sentido praia"; no
  porto, "sentido cais"); `no_bairro`, num tipo de chamado, troca as falas que só cabem num lugar; e a ambulância diz para
  onde leva (`HealthCare.way_to`).
- **Um chamado pode ser dono de um carro da rua.** `CallStolenCar` põe no trânsito um carro com a placa procurada
  (`Roam`) e espera a parada acabar (`wants_car`, `on_stop_ended`). A área de busca anda com ele, porque quem o vê passar
  liga para a Central. Há outros iguais na rua: vale a placa.
- **Ou de dois.** `CallCrash` para dois carros de verdade numa avenida movimentada (`Stranded`), com os amassados no lugar
  certo, e o trânsito dá a volta. Cada caso escrito diz quem errou e que pistas ficaram dentro, por fora e no asfalto; a decisão
  é julgada pelo que Ventura viu, e não só por acertar. O bate-boca é o `Quarrel`, o mesmo da discussão de rua.

### Confronto

`Confrontation` conduz a situação em quatro fases:

```
ESPREITA  ninguém percebeu Ventura: dá para chegar pelas costas e render em silêncio
IMPASSE   armas apontadas, ninguém disparou: a tensão sobe sozinha e a conversa (Parley) baixa
TIROS     cada lado procura proteção (Opponent, Ally); a rua corre (Panic)
DEPOIS    algemar quem se rendeu, socorrer quem caiu; viatura e ambulância vêm (Aftermath)
```

- **Quem ameaça só é ameaça enquanto está armado e de pé.** Ventura não aponta para quem não ameaça
  ninguém: com um morador, um rendido ou um ferido na mira, a arma abaixa sozinha. Balas só acertam quem
  faz parte do confronto. Ninguém morre: quem cai fica ferido e, sem socorro, piora.
- **Com as mãos** (`ConfrontHands`): render pelas costas, algemar, socorrer e levantar Ventura são
  encenações curtas em que o jogador fica sem o controle. O parceiro livre ajuda, mas deixa a vez para ele.
- **Nervo** (`Opponent.nerve`): cai com susto, perda de companhia, falta de munição e cerco. Sem nervo, a
  pessoa larga a arma. Dá para vencer um tiroteio sem acertar ninguém.
- **Conversa** (`Parley`): cada um tem um temperamento (medo, orgulho ou cabeça fria) que aparece nos
  gestos, e cada jeito de falar funciona de um jeito com cada um. A graça é olhar antes de escolher.
- **Lugar**: `WalkGrid` monta, da própria física, uma malha local de caminhada; `CoverFinder` procura
  proteção nela para suspeitos e parceiros, e `PlayerCover` cuida da cobertura do jogador.
- **Equipamentos** (`data/police/equipamentos.json`): fictícios, com números de jogabilidade. A pistola
  **Arara 9**, a arma de choque **Enguia** e o kit de curativos. A munição é reposta na base, quando a
  viatura de apoio chega e no começo de cada tentativa de uma operação.

### Operações de missão

O objetivo `confront` entrega o controle a uma operação de `data/police/operacoes.json`, conduzida por
`StoryFight`: onde é (em coordenadas do pátio), quem está lá e com que temperamento, quem só trabalha ali,
o que muda com o plano escolhido (`variantes`: tensão inicial, quem está onde, o que o parceiro faz), os
argumentos que só aquela história tem (`jeitos`, com condição) e para onde vai cada um quando acaba. O
jogador pode chegar por qualquer lado, qualquer que seja o plano. No fim, a operação grava como terminou
(`patio_como`) e como cada pessoa saiu (`patio_como_<chave>`), e a missão segue. Se Ventura cair, a missão
roda `on_retry`, volta a `retry_at` e ao objetivo `retry`.

Uma operação pode ter um **perigo** correndo por fora (`StoryDanger`): no ferro-velho, a prensa (`PressLine`), com
alguém preso no último carro da fila. Ligada, ela cobre o barulho dos passos; parada, todo mundo estranha o silêncio. Há
três jeitos de pará-la: quem comanda a desliga ao saber do menino, Ventura chega ao botão, ou o último carro emperra a
máquina. O pior que acontece é um braço quebrado (`caue_como`), e a tela conta quantos carros faltam. Cada plano pode
mudar o tempo que se tem (`primeiro`), pôr um civil na cena e dizer por onde ele foge (`civis`, `correm`).

### Vigia, viagem e fuga

- **Vigia** (`StoryWatch`, `data/police/vigias.json`): de longe e sem ser notado, ver o que acontece num lugar na hora em
  que acontece. O relógio da cena só anda com Ventura no ponto combinado, a pé, e corre quando não há nada para ver.
  Observar é manter o olhar em quem interessa até completar; o que passou se perdeu, menos o essencial, que o parceiro
  conta. Chegar perto demais fecha o portão antes da hora, e a história continua dali. Cada fato vira uma flag e, no fim,
  uma prova no caderno, com só o que foi visto.
- **Viagem**: num `goto` de viatura, a missão diz o carro, chama o parceiro para o banco do carona e lhe dá uma
  `conversa`, dita aos poucos, que cala quando a rua pede atenção e continua de onde parou. O texto do objetivo muda com
  o que falta: entrar no carro, seguir ou descer. Com a viatura quebrada, vale chegar a pé.
- **Fuga** (`StoryChase`, `data/police/fugas.json`): a perseguição de carro do plantão (`CarChase`), com um personagem ao
  volante e as falas dele. Alcançado, perdido ou deixado em paz, a história segue por um caminho próprio
  (`fuga_aguiar`). Atropelar alguém no meio fica gravado, e tem quem lembre.

## 10. Investigação

Recolher uma evidência é só o começo. No caderno, cada uma pode ser **examinada de perto**, o que se nota
vira **anotação** e duas anotações que se respondem viram **conclusão**. Tudo vem de
`data/narrative/analise.json`:

| Parte | O que diz |
|---|---|
| `casos` | um por missão: título e evidências |
| `exames` | por evidência: `objeto` (modelo e detalhes), `video` (gravação e detalhes) ou `relato` (frases da testemunha, com detalhe ou só um comentário) |
| `deducoes` | as perguntas do caso: quando aparecem (`abre`), que pares respondem (`liga`), a conclusão, a flag e o XP |
| `erros` | o que Ventura pensa quando duas fichas não se encaixam |

- `CaseFiles` tem só regra e dado: anotar, listar as fichas, saber que pergunta está aberta, ligar. Uma
  anotação é `evidência:ponto`; uma conclusão (`ded:pergunta`) também pode ser ligada. Quem guarda é o
  `GameState` (`notes`, `deductions`). Errar uma ligação não custa nada.
- `EvidenceModels` monta cada objeto duas vezes: a versão do mundo, leve, e a do exame, com textos legíveis.
  A de exame traz na meta `pontos` onde fica cada marca, para que lado a face aponta e o tamanho do
  detalhe. O papel usa o material `exam`: não molha com a chuva e tem fibra de papel.
- `RecordingScene` refaz a gravação da loja com os personagens de verdade, em 14 s. Cada detalhe só pode
  ser notado enquanto aparece (`WINDOWS`), e a imagem passa pelo `cctv.gdshader`.
- Na interface (`src/ui/notebook`): `EvidenceViewer` gira, aproxima e toca a gravação numa `ModelStudio`,
  que só redesenha quando algo muda; `TestimonyView` é a folha do bloco; `EvidenceTab` e `LinksTab` são as
  abas do `MissionLog`. Mouse, teclado, controle e toque chegam a tudo.
- **O que muda na história**: as conclusões acendem flags, e os diálogos têm desvios para elas. Quem
  investigou chega à conversa sabendo; quem não investigou ouve do outro personagem, e a missão segue do
  mesmo jeito. O objetivo com `"analise": true` lembra, no HUD, que há prova por analisar antes da conversa.

## 11. Interação

- `Interactable` (Area3D na camada de interação) descreve o que pode ser feito: "Conversar com Dona
  Rosa", "Examinar o DVR", "Bater na porta".
- `Interactor` (raio de 2,4 m) escolhe o melhor alvo por prioridade, ângulo e distância e mostra o aviso
  na tela com o botão do dispositivo em uso.
- `Door` (porta articulada), `EvidencePickup` (evidência com cartão de "nova pista"), `ObjectiveMarker`
  (losango âmbar sobre o alvo atual).

## 12. Interface

- `UIRoot` mantém uma pilha de menus e decide quando o HUD e os controles de toque aparecem.
- `UITheme` centraliza paleta, fontes e o `anchor()`, que prende cada painel a um canto ou borda: a
  interface se adapta a qualquer proporção de tela. Se ainda assim falta espaço (escala da interface no
  alto), `UIRoot.place_hud()` e `MenuScreen` encolhem o HUD e a tela só o bastante para caber. No celular, o
  HUD também recua do recorte da câmera.
- Durante cinemáticas e conversas (letterbox), o HUD some e ficam só legendas; o cartão de evidência
  espera a cena acabar.
- Telas: menu principal, capítulos, configurações (vídeo, áudio, controles, jogo), pausa, mapa,
  caderno de ocorrências, quadro de chaves da garagem, resumo da missão, créditos, confirmação, carregamento, teste de
  desempenho e painel de desempenho (F3).
- No controle, A confirma e B volta em qualquer menu: a engine só traz as direções, e o `InputConfig` acrescenta os
  dois. O mesmo B é o de agachar, e por isso o `Player` ignora o toque que acabou de tirar o jogo da pausa.
- `ModelStudio` é a bancada das telas que mostram um objeto de perto, com mundo, luz e câmera próprios: serve ao exame
  de evidências e ao `Turntable`, o prato em que gira o veículo da garagem. Só desenha quando pedem.
- **HUD de direção** (`DriveHud`): velocidade, giro, marcha, sirene, farol, estado do carro e a próxima conversão da
  rota; nas primeiras vezes, também os comandos. No toque, os botões de andar dão lugar aos pedais.
- **HUD do trabalho policial**: quatro painéis que só leem o `PoliceDirector` e não decidem nada. `PoliceHud`
  mostra o chamado da Central, quem está sendo observado, a perseguição, a plateia e a custódia; `RoadHud`, o carro
  na mira de uma ordem de encostar, com modelo, cor e placa, e quem Ventura viu errar; `CombatHud`,
  a mira, a munição, de onde veio o tiro, a tensão do impasse e a desconfiança de cada vigia; `StruggleHud`,
  a disputa da algema. A tensão e a disputa continuam na tela durante a conversa.
- **HUD da vigia** (`WatchHud`): a hora, um ponto por fato a observar, a atenção de quem é vigiado e o anel que se
  completa com o olhar em cima do que interessa. Enquanto se olha (`is_looking`), o cartão de quem passa na frente e o
  aviso de interação ficam calados (`PoliceHud.quiet`).
- Controles de toque: joystick virtual à esquerda, arrastar à direita para a câmera e botões que aparecem
  quando servem: AGIR, PULAR, AGACHAR, CORRER, ABORDAR (o rótulo muda com a situação; ao volante, é ENCOSTAR),
  OLHAR, pausa, MAPA, CADERNO e RÁDIO; no confronto, ARMA, FOGO, RECARGA, TROCAR e KIT, com a munição escrita
  neles. O toque também funciona como clique nos menus e nas falas, dois dedos (`Pinch`) aproximam o mapa e as
  provas, e o gesto de "voltar" do Android fecha a tela aberta ou pausa a partida. O desenho dos botões sai para as
  outras engines por `TouchControls.layout()`.

## 13. Configurações, qualidade e plataformas

- Perfis `baixo` (celular), `medio`, `alto` e `ultra` em `QualityProfiles`: escala de renderização,
  sombras, distância de visão, densidade de pedestres, figuração de fundo (quantidade, alcance e
  sombra), carros na rua, detalhe das carrocerias, lâmpadas e faróis de verdade, motores ouvidos ao mesmo tempo e
  efeitos. Todo sistema caro lê o perfil ativo (`Settings.profile`).
- Escolha de renderizador gravada em `user://override.cfg` (vale a partir do próximo início).
- Escala da interface via `content_scale_factor` (só a camada 2D).
- No celular: orientação paisagem, controles de toque automáticos, salvamento ao ir para segundo plano.

## 14. Salvamento

`user://saves/slot_0.json` é a campanha; `slot_1.json`, a carreira do plantão livre.

```
version · saved_at · game_state (flags, reputação, inventário, evidências, anotações, conclusões, XP, tempo,
                                 folha de serviço, promessas, casos entregues na delegacia, conversas com o parceiro
                                 e o marco do fim de cada missão)
mission (missão ativa, objetivo, coletas, missões concluídas)
player (posição, direção, vida) · world (hora, clima, chão molhado) · entities (NPCs, portas, viaturas)
```

- **Gravar não arrisca o que já existe.** O arquivo novo é escrito à parte e só então trocado: se o celular
  encerrar o jogo no meio, o anterior continua inteiro. O penúltimo fica em `slot_N.bak.json` e abre
  sozinho se o último não puder ser lido. Arquivo ilegível, ou de uma versão mais nova, é guardado em
  `slot_N.ilegivel.json` em vez de apagado.
- **Versões anteriores abrem nesta.** O que não existia na época começa vazio. O objetivo é salvo pelo nome,
  além do número, para continuar certo se uma atualização puser outro no meio da missão. `tests/saves` tem
  partidas gravadas por cada versão publicada, e o `save_test` abre todas.
- **O plantão guarda a carreira, não o lugar**: cada um começa na calçada, com a viatura no meio-fio.

Os sistemas registram provedores (`SaveSystem.register_provider(chave, ler, aplicar)`), então um sistema
novo entra no salvamento sem mexer no `SaveSystem`. Há salvamento automático ao concluir objetivos com
`checkpoint`, salvamento manual na pausa e salvamento quando o app vai para segundo plano no celular.

## 15. Áudio

Barramentos `Music`, `SFX`, `Ambience`, `Voice` e `UI`, cada um com volume próprio nas configurações.
`Ambience` mistura oito camadas em loop (cidade, praia, morro, noite, chuva, túnel, cais e gente conversando) conforme o
lugar, a hora, o clima e quanta gente há em volta. `SpotSounds` cuida do que vem de um lugar de tempos em tempos e está em
`data/world/sons.json`: gaivota por cima da água, apito de navio ao largo, contêiner no terminal, solda onde há quem solde.
Cada som diz de onde vem, de quanto em quanto tempo, em que horas e a que distância de quem ouve. O carro que se dirige tem motor em duas camadas (o tom acompanha o giro), pneus, sirene, buzina e batidas
(`VehicleAudio`); no trânsito, só os mais próximos são ouvidos, com o tom que cai quando passam (`TrafficSound`).
Todos os sons foram sintetizados por `tools/audio/gen_audio.py` e podem ser trocados por
gravações com o mesmo nome de arquivo.

## 16. Convenções

- Unidade: metro. Eixos: **x para leste, z para o sul** (o mar fica ao sul), y para cima.
- Frente de qualquer objeto é o **−Z local**; `yaw = atan2(−dir.x, −dir.z)`.
- Camadas de física:

| Camada | Valor | Uso |
|---|---|---|
| 1 | 1 | mundo (chão, prédios, terreno) |
| 2 | 2 | jogador |
| 3 | 4 | NPCs |
| 4 | 8 | veículos |
| 5 | 16 | áreas de interação |
| 6 | 32 | objetos de cenário |
| 7 | 64 | carros do trânsito em movimento: colidem, mas não empurram a câmera |

- Interpolação de física ligada para corpos que se movem e desligada para o cenário estático.

## 17. Como criar conteúdo

1. **Personagem**: acrescente em `data/narrative/characters.json` (nome, cor, aparência).
2. **NPC no mapa**: em `data/world/rio_fase1.json` → `npcs` (`id`, `character`, `pos`, `face`, `pose`, `barks`). Com `hours`
   (`[6, 20]`), fora de missão ele só está ali nesse horário; chega e sai quando ninguém está olhando.
3. **Evidência ou item**: descreva em `data/items.json` e posicione em `evidence` no mapa (por
   coordenada ou âncora) ou entregue por um diálogo (`effects.evidence`). Evidência precisa de caso e
   exame em `data/narrative/analise.json`; se for objeto, também do modelo em `EvidenceModels`.
4. **Diálogo**: um novo arquivo em `data/dialogues/`, com uma chave `vo` única por fala e a expressão de
   cada um em `moods`, onde o texto pedir. Confira os enquadramentos com `tools/talk_shots`, que monta a
   conversa sem precisar jogar a missão.
5. **Missão**: um arquivo em `data/missions/` e, se for abrir um capítulo, a referência em
   `data/narrative/chapters.json`.
6. **Veículo**: um item em `data/vehicles/modelos.json`; confira com `tools/vehicle_shots` e `tools/vehicle_bench`. Para
   circular, ele entra em `mistura`, em `data/world/transito.json`.
7. **Linha de ônibus**: em `data/world/onibus.json`, por onde ela passa (`via`) e quantos carros tem. A mão de uma rua
   estreita está em `flow`, no arquivo do mapa.
8. **Posto de trabalho**: em `posts`, no plano da quadra (`data/world/porto/*.json`): ofício, lugar, lado para onde olha,
   turnos e, se carrega peso, o percurso (`beat`) e a carga (`load`). Ofício novo entra em `data/narrative/oficios.json`.
9. Rode `tests/run_all.sh`: o validador acusa alvo inexistente, fala inalcançável, chave de dublagem
   repetida, flag nunca definida, cinemática citando entidade que não existe e outros erros.

## 18. Testes e ferramentas

Ver as seções "Testes" e "Ferramentas" do [`README.md`](../README.md). Tudo roda sem janela, com
`tests/run_all.sh`, vários de cada vez.

| Teste | O que cobra |
|---|---|
| `validate_data` | missões, diálogos, cinemáticas, casos, itens, sons e mapa coerentes entre si; e que nenhum teste ficou fora da bateria |
| `save_test` | salvamentos da 0.1.0, da 0.2.0, da 0.3.0 e da 0.4.0-dev (campanha e plantão) abrem; arquivo cortado ou de versão mais nova não se perde |
| `streaming_test`, `shops_test`, `routine_test`, `crowd_test` | mapa por células, comércio, agenda dos moradores, multidão com nível de detalhe |
| `workers_test` | cada posto de trabalho com uma pessoa por turno, a troca na feira, a carga levada e largada, a chuva, a ficha pelo ofício |
| `characters_test`, `faces_test` | malhas válidas e no orçamento; boca, olhar, piscada e expressões |
| `paths_test`, `manners_test` | a malha inteira a pé, sem chão enterrado nem coisa no caminho; quem se cruza desvia, sem passar por dentro do outro |
| `police_test`, `calls_test`, `pursuit_test` | abordagem até a entrega na viatura, cada tipo de chamado por todos os caminhos (e os casos do Porto Novo, no lugar e na hora deles), perseguição em cada bairro |
| `stop_test`, `chase_test`, `road_calls_test` | mandar encostar e cada desfecho, até no túnel e no elevado; fuga de carro, cerco, esconderijo e corrida a pé; carro furtado e batida, caso por caso |
| `partner_test`, `custody_test`, `support_test` | o parceiro em cada situação; o detido do banco de trás ao balcão, à base ou ao hospital; apoio e ambulância pelo trânsito |
| `sounds_test` | a camada certa em cada lugar, o burburinho da feira, e os sons que vêm de um lugar na hora e de onde devem |
| `places_test` | quem cai acorda no atendimento mais perto, o curativo, a volta de quem cai na baía |
| `combat_test`, `chapter_test` | cobertura, impasse, tiroteio e socorro; a operação da Boa Maré nos três planos |
| `story_test` | a viatura e o parceiro na missão, a conversa da viagem; a vigia, com e sem ser notado; a prensa parada pela fala, pelo botão ou tarde demais; a perseguição da história, por todos os desfechos |
| `vehicle_test` | malha das ruas, entrar e descer, robô ao volante, batida, carros parados que acordam e voltam para a vaga, salvar e voltar, atropelamento, caminho no mapa |
| `garage_test` | o quadro de chaves das duas bases, o que cada patente libera, a vaga ocupada, o plantão com o escolhido, a missão que cuida da própria viatura, quem reconhece a descaracterizada; conserto e munição |
| `economy_test` | o soldo de cada patente, e nenhum desfecho policial que renda dinheiro; a compra em cada balcão e em cada loja de roupa, o corte e a barba; a propina, o que ela custa e a devolução |
| `wardrobe_test` | a porta do vestiário nas duas bases, a troca de roupa, o que a folga desliga e a farda liga de volta, cabelo e barba, partida salva, a missão que chama Ventura de farda |
| `workshop_test` | o carro de Ventura: a vaga nas duas bases, a saída para a rua, quem dirige o quê, amassados, sujeira, partida salva e partida antiga; de folga na rua, a batida paga do bolso, o socorro pelo celular e o carro retido de quem foi embora; a oficina: entrar de carro, o orçamento, o conserto, a lavagem, quando não há serviço e o lembrete |
| `moto_test` | a moto deita para o lado certo, para no descanso, cai e é levantada; montar pelos dois lados, pilotar, o tombo de Ventura, o que interrompe cada gesto, a moto salva onde ficou |
| `fall_test` | motociclista derrubado: quem caiu e por culpa de quem, socorro e ambulância, a moto no chão com gente e trânsito em volta, quem se levanta e segue |
| `traffic_test` | ninguém bate, fura o vermelho nem fica preso, nem atrás de uma batida com a outra faixa cheia; quem chegou antes ao cruzamento passa antes; pedestre espera a vez; sirene, tiro e rua fechada; a moto no corredor, até a frente da fila e de volta à faixa |
| `bus_test` | as quatro linhas inteiras, parando em cada ponto; embarque, a saída do ponto com a viatura passando, moradores que vêm de ônibus, batida com passageiros |
| `evidence_test` | exame, anotação e ligação, por mouse, teclado, controle e toque |
| `ui_test` | menus, HUD e botões de toque em cada formato de tela: nada cortado, nada sobreposto, tudo responde |
| `--bot` | o Prólogo e as duas partes do Capítulo 1 jogados do menu ao fim, com escolhas diferentes, um jogo salvo na 0.1.0, no plantão, uma ocorrência de viatura do começo ao fim, e um dia de folga até a oficina |

- `tests/game_test.gd` é a base dos testes que jogam de verdade: monta o mundo, começa um plantão e traz os
  gestos de quem testa; `road_test`, em cima dela, é a dos que mandam um carro encostar. `ErrorCounter` reprova qualquer
  erro de script ou da engine.
- Os robôs dividem o mesmo jeito de andar (`BotStick`): empurram a direção como um jogador e desviam quando empacam. Ao
  volante é o `DriveBot`: segue a malha das ruas, anda atrás de quem se move, passa ao lado de quem está parado e, sem
  passagem, dá ré e tenta de novo. Os gestos de quem joga ficam em `BotHands` (apertar, andar, usar, ouvir, escolher,
  dirigir) e `BotPath` (a volta em torno de carros e gente). Se o robô derruba alguém, para, desce e socorre antes de
  seguir, como o jogo espera: quem vai embora tem a viatura bloqueada.
- No plantão, o `ShiftBot` leva a viatura até o Centro e o `DutyBot` alcança um carro com queixa de furto, manda encostar,
  conversa, detém, leva e entrega na delegacia. Depois o `ShiftBot` monta na moto do pátio da base, sai pelo portão, vai
  até a orla parando nos sinais e desce. O `LeaveBot` joga a folga: troca de roupa no vestiário, atravessa a cidade no
  carro de Ventura, entra na oficina e paga o conserto e a lavagem. Como esses robôs vão no jogo exportado, os pacotes
  prontos também são conferidos assim.
- Na campanha, o `PlaythroughBot` joga cada tipo de objetivo e entrega o que é de rua ao `StoryBot` (dirigir até o lugar,
  sair de um pátio pelo portão, manter o olhar no que a vigia pede, seguir o carro que foge) e ao `OperationBot` (o plano
  combinado, a porta fechada em que se espera a hora de entrar, o botão da prensa, o impasse). `--desde=<objetivo>` começa
  de um ponto da missão, como quem continua um jogo salvo ali, e `--ate=<objetivo>` para nele.
- `tools/story_shots` abre cada objetivo de uma missão direto no lugar dele e fotografa os planos da cinemática e as
  falas da conversa. Serve de revisão e confere se cada cenário basta sozinho para quem continua dali.
- As ferramentas de foto (`tools/*_shots`, base comum em `shot_stage`) montam a cena pedida e gravam imagens
  para conferência. Entre uma foto e outra o 3D fica desligado (`Photo`), o que as deixa rápidas mesmo sem
  placa de vídeo. O robô usa o mesmo recurso.
- Medição de desempenho: `tools/build_world` (montagem do mapa), `tools/crowd_bench` (multidão),
  `tools/traffic_bench` (trânsito, patrulha e carros soltos) e `tools/police_bench` (abordagem, conversa, perseguição e
  tiroteio), com o tempo real de cada quadro (`FrameCost`). `tools/vehicle_bench` é a pista de provas de cada modelo.
- Teste de desempenho no aparelho: `Benchmark` (`src/gameplay/benchmark.gd`) leva a câmera por
  `data/performance/cenas.json` com a sessão no menu, sem partida: Ventura fica escondido e acompanha a câmera, porque é
  em volta dele que a rua se enche. `PerfMeter` (`src/core/perf_meter.gd`) mede cada quadro e pergunta a memória ao
  sistema, para ele e para o painel F3. `Main` abre pelo menu de configurações ou por `--avaliar`, e volta tudo ao lugar no
  fim. A tela (`BenchmarkScreen`) só mostra; a conferência contra a meta de cada aparelho é do `ucs desempenho`.
