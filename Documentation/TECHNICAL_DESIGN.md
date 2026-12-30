# Desenho técnico

Como o UCS é construído por dentro e as regras que mantêm o projeto de pé. Aqui estão as decisões, os contratos entre os
módulos e os limites; a descrição peça por peça da versão Godot está em
[docs/01_ARQUITETURA.md](../docs/01_ARQUITETURA.md), que é a referência quando os dois parecerem discordar.

| Procurando… | Vá para |
|---|---|
| o que cada mecânica faz, com números | [GAMEPLAY_SYSTEMS.md](GAMEPLAY_SYSTEMS.md) |
| como uma classe funciona | [docs/01_ARQUITETURA.md](../docs/01_ARQUITETURA.md) e o comentário `##` no alto do script |
| o que vale para Unreal e Unity | [CROSS_PLATFORM.md](CROSS_PLATFORM.md) |
| quem cuida de qual arquivo | [registry/areas.json](registry/areas.json) e `python3 tools/studio/ucs.py dono <arquivo>` |
| em que estado está cada sistema | [registry/systems.json](registry/systems.json) e `python3 tools/studio/ucs.py sistema <id>` |

## 1. As três versões

| Versão | Papel | Onde vive | Estado |
|---|---|---|---|
| **Godot 4.8** | base: prova as mecânicas, guarda as regras, a história e o mapa, e roda os testes | este repositório | jogável, 0.4.0 em desenvolvimento |
| **Unreal Engine** | versão principal, para PC | repositório próprio (proposta) | planejada |
| **Unity** | versão para celular | repositório próprio (proposta) | planejada |

O que passa de uma para outra é **conteúdo e regra, nunca código**: dados em JSON e CSV, IDs, números, textos, sons e
modelos em formato aberto. Este repositório é a fonte: uma missão muda aqui primeiro e segue para as outras no pacote de
conteúdo.

## 2. Camadas

```
        ui            telas, HUD, toque                       lê o estado, pede por sinal
        ─────────────────────────────────────────────
        gameplay      a partida: junta as peças               pode conhecer todo mundo
        police · combat · missions · dialogue · cinematics · investigation
        ─────────────────────────────────────────────
        npc · traffic · player · vehicles · characters · interaction · audio
        ─────────────────────────────────────────────
        world         mapa, construção, clima, carregamento   não sabe que existe missão nem tela
        ─────────────────────────────────────────────
        core          autoloads, eventos, estado, salvar      não sabe de ninguém acima
        data/*.json   conteúdo                                não sabe de engine nenhuma
```

Regras que `python3 tools/studio/ucs.py conferir codigo` cobra:

1. `world` não usa classe de `ui` nem de `missions`. Avisa pelo `EventBus`.
2. `core` não usa classe de quem o usa (`npc`, `police`, `combat`, `traffic`, `vehicles`, `ui`).
3. `world/layout` é dado puro: não chama quem constrói (`world/builders`). Quatro exceções antigas estão listadas na
   ferramenta e não devem crescer.
4. Nada do jogo depende de `src/debug` (os robôs), fora do ponto de partida em `src/main.gd`.
5. Script com até 1.200 linhas, com um comentário `##` no alto dizendo **por uma** responsabilidade.
6. Trecho igual em dois lugares vira função de uma classe comum.

## 3. Módulos

| Pasta | Responde por | Costuma usar | Detalhes |
|---|---|---|---|
| `src/core/` | eventos, configurações, estado da partida, salvamento, entrada, utilidades | — | [§2](../docs/01_ARQUITETURA.md#2-núcleo-autoloads), [§13](../docs/01_ARQUITETURA.md#13-configurações-qualidade-e-plataformas), [§14](../docs/01_ARQUITETURA.md#14-salvamento) |
| `src/world/` | mapa, construções, clima, luz, lojas, células | core | [§6](../docs/01_ARQUITETURA.md#6-mundo) |
| `src/characters/` | corpo, rosto, roupa e gesto | core, world | [§7](../docs/01_ARQUITETURA.md#7-personagens-jogador-e-câmera) |
| `src/player/` | Ventura a pé e as câmeras, a pé e ao volante | characters, vehicles | [§7](../docs/01_ARQUITETURA.md#7-personagens-jogador-e-câmera) |
| `src/npc/` | pedestre, multidão, agenda, ofícios | world, characters | [§7](../docs/01_ARQUITETURA.md#rotina-da-cidade) |
| `src/vehicles/` | física, catálogo, frota, bancos, carrocerias | world, characters | [§8](../docs/01_ARQUITETURA.md#8-veículos-e-trânsito) |
| `src/traffic/` | motoristas, sinais, ônibus, viagens com destino | world, vehicles | [§8](../docs/01_ARQUITETURA.md#motoristas) |
| `src/police/` | abordagem, chamados, perseguição, custódia, parceiro | npc, traffic, vehicles, dialogue | [§9](../docs/01_ARQUITETURA.md#9-trabalho-policial) |
| `src/combat/` | confronto, cobertura, conversa armada | police, npc | [§9](../docs/01_ARQUITETURA.md#confronto) |
| `src/missions/`, `src/dialogue/`, `src/cinematics/` | motores da história | core | [§3](../docs/01_ARQUITETURA.md#3-missões), [§4](../docs/01_ARQUITETURA.md#4-diálogos), [§5](../docs/01_ARQUITETURA.md#5-cinemáticas) |
| `src/investigation/` | provas, exame e dedução | core, world | [§10](../docs/01_ARQUITETURA.md#10-investigação) |
| `src/gameplay/` | monta a partida e liga as peças: missão no mundo, rota no mapa, operação, vigia e fuga da história, atendimento e resgate | todas | [§1](../docs/01_ARQUITETURA.md#1-árvore-da-cena-em-execução) |
| `src/ui/` | tudo que aparece na tela | core, e leitura do resto | [§12](../docs/01_ARQUITETURA.md#12-interface) |
| `src/audio/` | ambiência, sons de lugar, sons gerados | core, world | [§15](../docs/01_ARQUITETURA.md#15-áudio) |
| `src/debug/` | robôs que jogam e painel de desempenho | todas | [§18](../docs/01_ARQUITETURA.md#18-testes-e-ferramentas) |

## 4. Contratos

O que uma parte promete à outra. Mudar um contrato afeta quem está dos dois lados: passa pelo `ucs-architect` e, se mexe
em como o jogo se organiza, pela autorização de quem dirige o projeto.

| Contrato | Promessa | Onde |
|---|---|---|
| **EventBus** | sinais com nome no passado para fatos (`evidence_collected`) e `_requested` para pedidos (`fade_requested`). Quem emite não sabe quem ouve | `src/core/event_bus.gd` |
| **Provedor de salvamento** | `SaveSystem.register_provider(chave, ler, aplicar)`: `ler` devolve só tipos de JSON; `aplicar` tolera campo que falta | `src/core/save_system.gd` |
| **Condição** | `{"flag", "equals"}`, `{"flag", "differs"}`, `{"not_flag"}` ou uma lista (todas valem). A mesma em missão, diálogo, cena e operação | `src/core/util.gd` |
| **Ação** | `{"action": nome, …}`: as de estado o `MissionManager` faz; as de mundo o `MissionDirector` faz | `src/missions/`, `src/gameplay/mission_director.gd` |
| **Entidade nomeada** | história e cena acham gente e lugar pelo ID no `WorldRegistry`, nunca por caminho de nó | `src/core/world_registry.gd` |
| **Interactable** | o que se pode fazer com algo, com texto, prioridade e quando está disponível | `src/interaction/interactable.gd` |
| **RoadMover** | todo veículo que anda fora da faixa entra nesta lista; pedestre e motorista só olham para ela | `src/vehicles/road_mover.gd` |
| **CallScene** | um chamado é `prepare → accept → enter → step → finish`; a gente emprestada da multidão volta no fim | `src/police/calls/` |
| **CustodyDesk** | todo lugar que recebe um detido responde às mesmas perguntas | `src/police/` |
| **Ponte da multidão** | `Crowd.borrow` / `dismiss`: quem pega alguém da rua devolve | `src/npc/crowd.gd` |
| **Perfil de qualidade** | todo sistema caro lê `Settings.profile` e aceita mudar no meio do jogo | `src/core/quality_profiles.gd` |

## 5. Dados

**Regra de ouro:** se quem escreve história ou monta o mapa pode querer mudar, é dado; se é regra de funcionamento, é
código com constante nomeada. Texto que o jogador lê nunca fica no código, a não ser rótulo de tela.

Todo arquivo de `data/`, com o sistema que o lê e o quanto dele serve às outras engines:

<!-- gerado: conteudo -->
| Arquivo | O que tem | Portabilidade | Observação |
|---|---|---|---|
| `data/items.json` | Equipamento de Ventura e provas: nome, descrição e categoria | total |  |
| `data/missions/*.json` | Missões: objetivos em ordem, condições, pontos de retorno, o que cada um muda no mundo | converter | Posições e ângulos do mapa dentro das ações |
| `data/dialogues/*.json` | Conversas em grafo: falas, humor, escolhas, consequências e o código da voz (`vo`) | total | `shot` é o plano de câmera sugerido |
| `data/cinematics/*.json` | Cenas: planos de câmera, legendas e ações | converter | Posições da câmera; `fov` é o ângulo vertical |
| `data/narrative/analise.json` | O que há para notar em cada prova, casos e deduções | parcial | `modelo` é a peça gerada no Godot |
| `data/narrative/barks.json` | Falas soltas da rua por bairro, hora e clima | total |  |
| `data/narrative/chapters.json` | Capítulos, resumo e o que libera cada um | total |  |
| `data/narrative/characters.json` | Personagens: nome, papel, cor da legenda e aparência | parcial | `appearance` descreve o corpo gerado no Godot; serve de ficha para o modelo final |
| `data/narrative/expressoes.json` | Dezoito humores em pesos por parte do rosto, e o humor de cada pose | converter | Vira pesos de blend shape nas outras engines |
| `data/narrative/oficios.json` | Ofícios de rua: roupa, posto, turno, falas | parcial | `traje` usa as peças de roupa do Godot |
| `data/police/abordagem.json` | Falas de uma abordagem e o que cada desfecho muda (reputação, XP, registro) | total |  |
| `data/police/chamados.json` | Dez tipos de chamado: rádio, peso, horário, falas e desfechos | total |  |
| `data/police/confronto.json` | Perfis de quem ameaça, falas e consequências | total |  |
| `data/police/direcao.json` | Quase atropelamento, queda, batida: falas e consequências | total |  |
| `data/police/distrital.json` | Viagem até a delegacia, balcão, registros e notícia do caso | total |  |
| `data/police/equipamentos.json` | Equipamento de mão, fictício: alcance, dano, precisão, som | total |  |
| `data/police/fugas.json` | Perseguição da história: carro, largada, falas e fim | converter | Posições no mapa |
| `data/police/operacoes.json` | Operações: gente no lugar, entradas, rondas, perigo e desfechos | converter | Posições no mapa |
| `data/police/parceiro.json` | Tudo que Pacheco diz, por situação, e as conversas dele | total |  |
| `data/police/pessoas.json` | Nomes, ocupações, pertences e pendências de quem é abordado | total |  |
| `data/police/postos.json` | Entrega na base e atendimento no hospital | total |  |
| `data/police/transito.json` | Conversa com quem é parado no trânsito, chances e consequências | total |  |
| `data/police/vigias.json` | Vigia: relógio, falas e fatos na hora de cada um | converter | Posições no mapa |
| `data/vehicles/modelos.json` | Treze modelos: nome, massa, motor, marchas, aderência, o que cada um faz na pista e a forma da carroceria | parcial | `mechanics` vale nas três; `form`, `trim` e `cabin` geram a malha no Godot |
| `data/vehicles/placas.json` | Textos das placas fictícias, na ordem em que estão na imagem | total |  |
| `data/economy/soldo.json` | Soldo: o que a Central e Ventura dizem quando um turno fecha | total |  |
| `data/economy/comercio.json` | Comércio: o que se compra, por quanto, de quem, e o que se diz no balcão | total |  |
| `data/economy/propina.json` | Propina: quanto um motorista oferece, o que a Corregedoria diz e a conversa para devolver | total |  |
| `data/economy/roupa.json` | Roupa, cabelo e barba de Ventura: aparência, preço e onde se compra, e o que se diz quando ele entra ou sai de folga | total |  |
| `data/vehicles/garagem.json` | Quadro de chaves das bases: que veículos há, a patente que libera cada um e o texto da ficha | total |  |
| `data/performance/cenas.json` | A volta do teste de desempenho: lugar, hora, clima, câmera e duração de cada cena | converter | Posições no mapa; a mesma volta nas três engines |
| `data/performance/aparelhos.json` | Classes de aparelho Android e PC: perfil inicial, tela, quadros, memória e tamanho de cena esperados | total | Proposta de partida: nenhuma medida em aparelho |
| `data/world/rio_fase1.json` | Zona Sul, Centro Velho, Arcos e morro: limites, relevo, ruas, bairros, lugares | converter | O gerador do Godot monta quadras e prédios a partir daqui |
| `data/world/porto_novo.json` | Porto Novo: baía, morros, ruas, túnel, elevado e lugares | converter | O gerador do Godot monta quadras e prédios a partir daqui |
| `data/world/base_carcara.json` | Pátio da base do Grupamento Carcará | converter | Plano de quadra |
| `data/world/patio_alfandega.json` | Pátio da Boa Maré, cenário da primeira operação | converter | Plano de quadra |
| `data/world/porto/*.json` | Quadras do porto: armazéns, base, hospital, ferro-velho, praças, terminal, ferrovia | converter | Planos de quadra |
| `data/world/onibus.json` | Linhas, letreiros, trajetos e pontos | converter | Pontos no mapa |
| `data/world/sons.json` | Sons que vêm de um lugar de tempos em tempos | total |  |
| `data/world/transito.json` | Movimento por hora e mistura de veículos | total |  |
<!-- fim -->

**IDs.** Todo personagem, missão, lugar, prova, fala, flag, veículo e chamado tem um ID em
[registry/ids.csv](registry/ids.csv). Um ID nunca muda de nome nem é reaproveitado: o que sai do jogo vira `aposentado`.
Partidas salvas, vozes gravadas e as outras engines dependem disso. Formatos, por tipo:

| Tipo | Formato | Exemplo |
|---|---|---|
| missão | `m<nn>_<nome>` | `m02_dois_pesos` |
| diálogo, cinemática | `dlg_<nome>`, `cin_<nome>` | `dlg_m01_carimbo`, `cin_prologo_intro` |
| fala (voz) | `m<nn>_<personagem>_<número>` | `m00_pac_001` |
| prova | `ev_<nome>` | `ev_livro_pesagem` |
| personagem, lugar, veículo, item, chamado | `snake_case`, sem acento | `pacheco`, `hospital_porto` |
| flag | `snake_case`, em português, dizendo o fato | `prometeu_ligacao` |

## 6. Salvamento

- Campanha e plantão têm arquivos separados; o plantão guarda só a carreira.
- **Partida de versão publicada abre em qualquer versão seguinte.** Campo novo começa vazio; campo antigo não muda de
  sentido. `tests/saves` guarda partidas reais da 0.1.0, da 0.2.0, da 0.3.0 e da 0.4.0-dev, e o `save_test` abre
  todas.
- O que um sistema novo guarda tem um valor padrão que reproduz o jogo de antes. *Exemplo:* `GameState.garagem` ausente
  quer dizer "saiu com a viatura", que é como todo plantão começa hoje.
- Ao publicar uma versão, grave uma partida dela em `tests/saves`.

## 7. Tempo real

| Regra | Por quê |
|---|---|
| Física a 60 passos por segundo, com interpolação; regra de jogo no passo de física, enfeite no quadro | o jogo se comporta igual a 30 e a 144 quadros |
| Trabalho pesado fora do quadro, no `WorkerThreadPool`: só lê dado pronto e só escreve no que é dele | nó, física e placa de vídeo só no thread principal |
| Entregar em fatias: o detalhe do mapa tem 3 ms por quadro | sem tranco ao andar |
| Carro parado, figurante e poste não são nós: são linhas de uma `MultiMesh` e corpos no servidor de física | dá para ter 1.750 carros e 300 figurantes |
| Longe, conta em vez de simulação: ônibus, morador e sinal de trânsito sabem onde estão pelo relógio | a cidade inteira existe sem custar |
| Sorteio por semente e por posição, nunca por ordem de chamada | a cidade é a mesma em toda partida, e um teste que falha falha de novo |

### Orçamento de cada quadro

O alvo é 60 quadros por segundo no PC (16,7 ms) e 30 no celular (33,3 ms). Metade fica para a engine e o desenho:
**scripts e física somados não passam de 8 ms** no pior caso medido, no perfil Ultra. A tabela de referência e como
medir estão em [TESTING_GUIDE.md](TESTING_GUIDE.md#6-medir-desempenho).

<!-- gerado: valores celula. perfil. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Perfil baixo: trânsito | 18 carros | `perfil.baixo.carros` | `src/core/quality_profiles.gd:PROFILES.baixo.cars` |
| Perfil baixo: densidade de pedestres | 0.35 × | `perfil.baixo.pessoas` | `src/core/quality_profiles.gd:PROFILES.baixo.npc_density` |
| Perfil baixo: figurantes | 50 pessoas | `perfil.baixo.figurantes` | `src/core/quality_profiles.gd:PROFILES.baixo.npc_far` |
| Perfil baixo: distância do detalhe | 70 m | `perfil.baixo.detalhe` | `src/core/quality_profiles.gd:PROFILES.baixo.detail_distance` |
| Perfil baixo: escala do desenho | 0.7 × | `perfil.baixo.escala` | `src/core/quality_profiles.gd:PROFILES.baixo.render_scale` |
| Perfil médio: trânsito | 34 carros | `perfil.medio.carros` | `src/core/quality_profiles.gd:PROFILES.medio.cars` |
| Perfil médio: densidade de pedestres | 0.6 × | `perfil.medio.pessoas` | `src/core/quality_profiles.gd:PROFILES.medio.npc_density` |
| Perfil médio: figurantes | 110 pessoas | `perfil.medio.figurantes` | `src/core/quality_profiles.gd:PROFILES.medio.npc_far` |
| Perfil médio: distância do detalhe | 120 m | `perfil.medio.detalhe` | `src/core/quality_profiles.gd:PROFILES.medio.detail_distance` |
| Perfil médio: escala do desenho | 0.85 × | `perfil.medio.escala` | `src/core/quality_profiles.gd:PROFILES.medio.render_scale` |
| Perfil alto: trânsito | 56 carros | `perfil.alto.carros` | `src/core/quality_profiles.gd:PROFILES.alto.cars` |
| Perfil alto: densidade de pedestres | 1 × | `perfil.alto.pessoas` | `src/core/quality_profiles.gd:PROFILES.alto.npc_density` |
| Perfil alto: figurantes | 220 pessoas | `perfil.alto.figurantes` | `src/core/quality_profiles.gd:PROFILES.alto.npc_far` |
| Perfil alto: distância do detalhe | 200 m | `perfil.alto.detalhe` | `src/core/quality_profiles.gd:PROFILES.alto.detail_distance` |
| Perfil alto: escala do desenho | 1 × | `perfil.alto.escala` | `src/core/quality_profiles.gd:PROFILES.alto.render_scale` |
| Perfil ultra: trânsito | 80 carros | `perfil.ultra.carros` | `src/core/quality_profiles.gd:PROFILES.ultra.cars` |
| Perfil ultra: densidade de pedestres | 1.3 × | `perfil.ultra.pessoas` | `src/core/quality_profiles.gd:PROFILES.ultra.npc_density` |
| Perfil ultra: figurantes | 300 pessoas | `perfil.ultra.figurantes` | `src/core/quality_profiles.gd:PROFILES.ultra.npc_far` |
| Perfil ultra: distância do detalhe | 280 m | `perfil.ultra.detalhe` | `src/core/quality_profiles.gd:PROFILES.ultra.detail_distance` |
| Perfil ultra: escala do desenho | 1 × | `perfil.ultra.escala` | `src/core/quality_profiles.gd:PROFILES.ultra.render_scale` |
| Lado de uma célula | 128 m | `celula.lado` | `src/world/builders/cell_batcher.gd:CELL` |
| Raio carregado no perfil cheio | 380 m | `celula.raio` | `src/world/streaming/cell_streamer.gd:BASE_RADIUS` |
| Tempo por quadro para montar detalhe | 3000 µs | `celula.orcamento` | `src/world/streaming/cell_streamer.gd:COMMIT_BUDGET_USEC` |
<!-- fim -->

## 8. Onde encaixar o que é novo

| Quero… | Comece por | Não faça |
|---|---|---|
| uma missão | um arquivo em `data/missions/`, com objetivos dos nove tipos | script para uma missão só |
| um tipo novo de objetivo | sinal de fim no `EventBus` + diretor em `src/gameplay/`, como `StoryWatch` | `if` com nome de missão no `MissionManager` |
| um chamado da Central | um arquivo em `src/police/calls/` que herda de `CallScene` e os textos em `chamados.json` | outra lista de chamados |
| um veículo | um item em `data/vehicles/modelos.json` | classe por modelo |
| um comportamento de motorista | uma viagem que herda de `RoadTrip` | mexer no `TrafficCar` para um caso só |
| um lugar que atende o jogador | um ponto no mapa com o serviço (`care`, `custody`) | coordenada no código |
| um ofício de rua | `oficios.json` e `posts` no plano da quadra | NPC fixo |
| uma tela | uma classe em `src/ui/menus/` que herda de `MenuScreen` | tela que chama o mundo direto |
| algo que se salva | um provedor no `SaveSystem` | escrever arquivo por conta própria |
| um som | `tools/audio/gen_audio.py` e `AudioManager` | tocar por um nó solto |
| uma cor ou luz em sombreador | as funções de `shaders/common.gdshaderinc` | `to_linear()` direto |

Antes de criar qualquer classe: `python3 tools/studio/ucs.py buscar <palavras>`. Ela procura em sistemas, scripts,
dados, roadmap e documentos.

## 9. Decisões registradas

Uma decisão só muda com motivo novo, escrito aqui. Mudança de estrutura precisa de autorização de quem dirige o projeto.

| Nº | Decisão | Motivo | Desde |
|---|---|---|---|
| D-01 | A base é feita em Godot 4.8 | única engine que o ambiente de desenvolvimento compila, roda e testa sozinho; licença MIT ([análise](../docs/00_ANALISE_TECNICA.md)) | F1 |
| D-02 | Conteúdo em JSON, sem nada de engine | a história e o mapa servem às três versões | F1 |
| D-03 | Nenhum recurso de fora, só a fonte Barlow | sem risco de licença; tudo se refaz a partir do repositório | F1 |
| D-04 | Geometria, som e gesto gerados por código na base | não há programa de modelagem no ambiente; a arte final entra nas versões finais | F1 |
| D-05 | Prédios mesclados por célula, um sombreador de fachada | milhares de construções em poucas chamadas de desenho | F1 |
| D-06 | Agenda é dado puro, sem simular quem está longe | 1.500 moradores sem custo por morador | F2 |
| D-07 | Três renderizadores com a mesma cor, pelas funções de saída comuns | o mesmo jogo num PC antigo e num celular | F4 |
| D-08 | Carro do trânsito não é nó de física até alguém bater nele | dezenas de motoristas por alguns microssegundos cada | F4 |
| D-09 | Sinal de trânsito calculado só pelo relógio | luz, motorista e pedestre nunca discordam | F4 |
| D-10 | Ninguém morre em cena; carro não explode | decisão de conteúdo, cobrada por teste | F3 |
| D-11 | Unreal e Unity recebem um pacote de conteúdo com versão, e cada uma tem o próprio código | as engines têm linguagens, física e eixos diferentes ([regras](CROSS_PLATFORM.md)) | F4 |
| D-12 | Um agente por área, com trava de arquivo por especialista | dois agentes não mexem no mesmo arquivo sem combinar ([áreas](registry/areas.json)) | F4 |
| D-13 | Nenhum plugin no projeto da Godot; os avaliados se provam num laboratório, em projetos separados | dois deles têm nome igual ao de classe nossa, um impede o jogo de compilar, e o jogo já faz o que eles fazem ([laboratório](TOOLS_ECOSYSTEM.md#o-laboratório-da-godot)) | F4 |
| D-14 | Modelos, texturas, sons e cidade saem do jogo para arquivo, com ficha e versão por engine | o mesmo recurso serve às três, com origem e licença conhecidas ([esteira](ASSET_PIPELINE.md)) | F4 |
| D-15 | O jogo mede o próprio desempenho, na mesma volta em qualquer engine | sem placa de vídeo no desenvolvimento, quem tem o aparelho mede com um botão; e o número compara ([classes](CROSS_PLATFORM.md#11-perfis-e-classes-de-aparelho)) | F4 |
| D-16 | O projeto da Unreal e o da Unity nascem de um modelo guardado aqui, e os scripts deles se ensaiam numa engine simulada | não há editor no desenvolvimento: o ensaio, com o pacote de verdade, acha o nosso erro antes de alguém abrir a engine; o projeto em si vive no repositório da versão ([modelos](../engines/README.md)) | F4 |
| D-17 | Na Unity, o que vem da base usa um sombreador escrito à mão e a cidade carrega em cenas, uma por quadrado; Shader Graph e Addressables ficam para quando fizerem falta | uma regra de cor só, conferida com a da base; e pacote separado só vale quando houver o que baixar depois ([guia](../engines/unity/README.md)) | F4 |
| D-18 | Ferramenta de fora é assunto de uma Skill, `game-tools-integrator`, sem agente próprio | todos os especialistas precisam dela, e os arquivos já têm dono | F4 |
| D-19 | Só o servidor MCP do projeto fica ligado; os outros conectores entram a pedido, e o de cada editor mora no projeto da engine | conector ligado pesa na conversa inteira e aumenta o que o Claude alcança ([lugares](MCP_ARCHITECTURE.md#2-três-lugares-e-por-quê)) | F4 |
| D-20 | O servidor MCP é uma porta para os comandos `ucs`: sem SDK, sem dado próprio, um processo por chamada | nenhuma dependência nova; a resposta sai sempre do arquivo como está; teste que trava ou é cancelado não derruba a conversa ([por dentro](MCP_ARCHITECTURE.md#3-o-servidor-do-projeto-por-dentro)) | F4 |
| D-21 | Defeito do jogo tem número e mora em `registry/bugs.json`; nenhum se apaga | o que ficava só na conversa e no commit se perdia ([guia](TESTING_GUIDE.md#9-encontrou-um-problema)) | F4 |

## 10. Dívida conhecida

Funciona e está coberto pela bateria; anotado para não ser redescoberto. Nada daqui justifica mexer num sistema pronto
sem um motivo do roadmap.

| O quê | Onde | Efeito hoje |
|---|---|---|
| `player_spawned(player)` é emitido sem o argumento | `src/gameplay/game_session.gd` | nenhum: ninguém escuta. Quem for escutar corrige antes |
| Sinais que ninguém escuta | `src/core/event_bus.gd`; veja `ucs.py conferir codigo` | nenhum |
| Partes que supõem porta e banco de trás | `partner.gd`, `custody_ride.gd`, `support_unit.gd`, `car_chase.gd` em `src/police/` | a moto não leva parceiro nem detido, e é assim mesmo |
| `traffic.gd` perto do limite de linhas | `src/traffic/traffic.gd` | a próxima responsabilidade nova vai para outra classe |
| A pose de quem anda é uma função de 300 linhas | `src/characters/humanoid_rig.gd` | difícil de ler; sai junto com a animação final, nas outras engines |
| Câmera, hora do dia e materiais sem teste próprio | — | cobertos por foto e pelos robôs |
| Troca de renderizador exige reiniciar | `src/core/settings.gd` | aviso na tela |
| Triângulos demais para um celular fraco: chão sem nível de detalhe, carros parados ao longe, barracas inteiras | [de onde vêm](../.claude/skills/optimization/references/onde-vai-o-tempo.md) | cinco dos sete lugares do teste passam do teto da classe Android mínimo; resolve-se na versão Unity |

## 11. Ferramentas de geração

O que é gerado se refaz com o programa, nunca à mão:

| Resultado | Quem gera |
|---|---|
| sons em `assets/audio/` | `tools/audio/gen_audio.py` |
| adesivos e placas em `assets/vehicles/` | `tools/vehicles/gen_liveries.py` |
| IDs, números, inventário e trechos marcados com `gerado:` nos documentos | `python3 tools/studio/ucs.py gerar` |
| executáveis em `build/` | predefinições de `export_presets.cfg` |
