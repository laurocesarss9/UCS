# UCS: Rio Underworld

Jogo de ação e aventura policial em mundo aberto da franquia fictícia **Urban Crime Stories (UCS)**,
num Rio de Janeiro fictício mas reconhecível: becos e escadarias do morro, calçadão de ondas da orla,
casarões do Centro Velho, os Arcos, avenidas e a mata atlântica nas encostas.

O jogador é **Davi Ventura**, soldado recém-chegado ao Grupamento Tático Carcará, que cresceu no
Morro do Sabiá. A história é original, com tom dramático, decisões que mudam o desfecho e confrontos
resolvidos com abordagem, rendição e prisão, sem conteúdo operacional real.

> **Estado atual: versão 0.2.0, fim da Fase 2 (Primeiro bairro).** Dá para jogar o Prólogo,
> *Primeiro Plantão*, do começo ao fim, com três desfechos, numa cidade que agora tem lojas com
> interior, moradores com rotina, calçadas cheias e personagens principais detalhados.
> Detalhes em [`docs/PROGRESSO.md`](docs/PROGRESSO.md).

## Capturas

| | |
|---|---|
| ![Menu principal sobre a cidade](docs/capturas/01_menu_principal.jpg) | ![Início do Prólogo na base do Carcará](docs/capturas/02_jogo_base.jpg) |
| ![Conversa com Dona Rosa](docs/capturas/03_dialogo_rosa.jpg) | ![Escolha decisiva com Diego](docs/capturas/04_dialogo_diego.jpg) |
| ![Orla à noite](docs/capturas/05_orla_noite.jpg) | ![Tempestade no Morro do Sabiá](docs/capturas/06_morro_tempestade.jpg) |
| ![Mapa da cidade](docs/capturas/07_mapa.jpg) | ![Resumo da missão](docs/capturas/08_resumo_missao.jpg) |
| ![Padaria de manhã, com funcionário e cliente da rotina](docs/capturas/09_padaria_manha.jpg) | ![Botequim à noite](docs/capturas/10_botequim_noite.jpg) |
| ![Calçadão com NPCs perto e figurantes ao fundo](docs/capturas/11_orla_multidao.jpg) | ![Os sete personagens principais no ponto de partida](docs/capturas/12_personagens_mundo.jpg) |

![Rostos dos personagens principais: Ventura, Pacheco, Duarte, Rosa, Nonato, Conceição e Diego](docs/capturas/13_rostos.jpg)

Capturas feitas com renderização por software (sem placa de vídeo), no perfil de qualidade padrão.

## O que já funciona

- Personagem em terceira pessoa (andar, correr, andar devagar, agachar, pular, fôlego e vida) com câmera
  sobre o ombro que desvia de paredes e esconde o personagem quando chega perto demais.
- Primeiro trecho do mapa (cerca de 1,2 km × 1 km) gerado a partir de `data/world/rio_fase1.json`:
  Princesa (Zona Sul), Praia da Princesa com calçadão de ondas e postos de salva-vidas, Centro Velho
  colonial, Arcos, e o Morro do Sabiá, com 914 casas, escadarias, becos e fiação.
- Ciclo de 24 horas, clima tropical (céu limpo, nublado, garoa, chuva, tempestade com raios, neblina),
  chão molhado e ambiente sonoro que muda com o lugar, a hora e a chuva.
- Interação (conversar, examinar, bater, abrir portas), evidências, caderno de ocorrências, reputação
  com três grupos (comunidade, corporação, imprensa), XP e patente.
- Missão demonstrativa com cinemáticas, diálogos em PT-BR prontos para dublagem (chave `vo` em cada fala),
  investigação com três pistas, escolhas morais e três desfechos.
- Interface completa da fase: menu principal sobre a cidade viva, novo jogo/continuar, capítulos,
  pausa, mapa interativo, minimapa, caderno, notificações, legendas, resumo da missão, configurações
  de vídeo/áudio/controles/jogo e controles de toque.
- Salvamento automático por objetivo e salvamento manual na pausa.
- Perfis de qualidade (Baixo/celular, Médio, Alto, Ultra) com escala de renderização e limite de quadros.
- Fase 2 (concluída na versão 0.2.0): detalhe do mapa carregado por células em segundo plano; 86 lojas com
  interior (padaria, botequim, farmácia) que abrem e fecham no horário; cerca de 1.080 moradores com
  casa, trabalho e agenda diária; multidão com nível de detalhe: NPCs completos perto e figurantes
  de fundo longe (até 220 no perfil Alto e 50 no Baixo) trocando de um para o outro sem emenda; e
  arte nova dos sete personagens principais: rosto esculpido com olhos, pálpebras, nariz, lábios e
  orelhas, traços próprios de cada um, mãos com dedos, cabelo com linha de cabelo, boné, boina,
  capuz e turbante, e roupa com gola, cinto, bolsos, solado e emblema.

## Como executar

Requer o **Godot 4.8** (versão estável). O projeto não usa nenhum plugin nem asset de terceiros
além da fonte Barlow (licença OFL, incluída).

```bash
godot --path .
```

Para abrir no editor:

```bash
godot --path . -e
```

Opções de linha de comando (depois de `--`):

| Opção | O que faz |
|---|---|
| `--novo-jogo` | começa o Prólogo direto, sem passar pelo menu |
| `--continuar` | carrega o último salvamento |
| `--missao=m01_boa_mare` | começa direto num capítulo |
| `--plantao` | começa um plantão livre (patrulha, sem missão) |
| `--pular-intro` | pula a cinemática de abertura |
| `--qualidade=baixo` | usa este perfil só desta vez (`baixo`, `medio`, `alto` ou `ultra`) |
| `--bot` | joga um capítulo sozinho e confere tudo (teste automatizado, ver abaixo) |

Exemplo:

```bash
godot --path . -- --novo-jogo --pular-intro
```

### Builds

Os perfis de exportação estão em `export_presets.cfg` (Windows, Linux e Android). Os executáveis vão
para `build/`, que não entra no controle de versão.

```bash
godot --headless --path . --export-release "Windows Desktop" build/windows/UCS_RioUnderworld.exe
```

```bash
godot --headless --path . --export-release "Linux" build/linux/UCS_RioUnderworld.x86_64
```

O perfil Android (arm64, renderizador Mobile, tela cheia imersiva) precisa do Android SDK, do JDK e de
uma chave de assinatura configurados no editor; ainda não foi gerado nem testado em aparelho.

## Controles

| Ação | Teclado e mouse | Controle | Toque |
|---|---|---|---|
| Mover | W A S D / setas | analógico esquerdo | joystick virtual (lado esquerdo) |
| Câmera | mouse | analógico direito | arrastar no lado direito |
| Correr | Shift | L3 / LB | botão CORRER (liga/desliga) |
| Andar devagar | Alt | — | joystick pela metade |
| Agachar | C / Ctrl | B | botão AGACHAR |
| Pular | Espaço | A | botão PULAR |
| Interagir | E / F | X | botão AGIR |
| Dar uma ordem (pedir para parar, mandar parar, segurar, se anunciar, largar a arma) | Q | RB | botão ABORDAR |
| Observar de longe / mirar | botão direito do mouse | LT | botão OLHAR |
| Rádio: atender ou pedir um chamado (segurar desiste) | T | direcional ↑ | botão RÁDIO |
| Sacar e guardar o equipamento | X | direcional ↓ | botão ARMA |
| Trocar de equipamento | Z | direcional → | botão TROCAR |
| Disparar | botão esquerdo do mouse | RT | botão FOGO |
| Recarregar | R | X | botão RECARGA |
| Usar um curativo | H | direcional ← | botão KIT |
| Avançar fala | Espaço / Enter / E / clique | A | tocar na tela |
| Escolhas | 1, 2, 3 ou clique | direcional + A | tocar na opção |
| Pular cinemática | segurar Esc / Espaço / Enter | segurar Start / A | segurar o dedo na tela |
| Mapa | M | Back | botão MAPA |
| Caderno de ocorrências | J / Tab | Y | pela pausa |
| Pausa | Esc / P | Start | botão II |
| Zoom da câmera | roda do mouse | R3 | — |
| Zoom do mapa | roda do mouse, + e − | gatilhos | movimento de pinça |
| Painel de desempenho | F3 | — | — |
| Esconder a interface | F1 | — | — |

## Testes

```bash
tests/run_all.sh
```

A bateria roda sem janela (serve para servidor de integração contínua) e leva uns 4 minutos:

1. importa o projeto;
2. compila todos os scripts (`tools/check_scripts.tscn`);
3. valida a integridade dos dados (`tests/validate_data.tscn`): cerca de 950 verificações entre
   missões, diálogos, cinemáticas, itens, personagens, capítulos e o mapa, incluindo se todo alvo
   citado existe no mundo montado e se toda fala é alcançável;
4. testa o streaming por células (`tests/streaming_test.tscn`): montagem igual em qualquer ordem e
   em segundo plano, partição, teleporte, descarga e totais;
5. testa o comércio com interior (`tests/shops_test.tscn`): salas dentro dos lotes, horários
   (inclusive virando a meia-noite), passagem livre com a porta aberta e bloqueada com ela fechada,
   abrir e fechar no horário sem trancar o jogador e mobília vindo com a célula de detalhe;
6. testa a rotina da cidade (`tests/routine_test.tscn`): rede de pedestres ligada e trajetos sem
   voltas grandes, agendas contínuas e sem cadeira dupla, balconista no balcão em todo horário
   aberto, gente na padaria de manhã e no bar à noite, chuva e operação policial esvaziando a rua,
   e uma rua de verdade com os NPCs da rotina e da multidão;
7. testa a multidão com nível de detalhe (`tests/crowd_test.tscn`): malha e paleta do figurante,
   orla cheia no perfil Alto com todos na calçada, troca figurante → NPC e NPC → figurante com a
   mesma aparência, rota e passo, operação policial, madrugada, chuva com guarda-chuvas e troca de
   perfil (Baixo e sem figuração);
8. testa o gerador de personagens (`tests/characters_test.tscn`): os sete personagens principais e 30
   pedestres aleatórios com malha válida (sem NaN, pesos somando 1 em ossos que existem), orçamento
   de vértices, olhos na órbita, nariz e boca no lugar, cabelo cobrindo a cabeça, montagem
   determinística e cache por aparência;
9. joga o Prólogo inteiro três vezes com o bot (`src/debug/playthrough_bot.gd`), um para cada
   desfecho e com escolhas diferentes no caminho, testando também movimento, menus, resumo da missão
   e salvar/continuar. Qualquer erro de engine ou de script durante a partida reprova o teste.

Com renderização real (gera capturas de tela de cada etapa):

```bash
xvfb-run -a godot --path . -- --bot --capturas=/caminho/absoluto/da/pasta
```

## Ferramentas

| Ferramenta | Uso |
|---|---|
| `tools/audio/gen_audio.py` | gera todos os sons e músicas por síntese (numpy + ffmpeg/libvorbis) |
| `tools/screenshot.tscn` | capturas de pontos fixos do mapa em qualquer hora e clima |
| `tools/build_world.tscn` | monta o mundo e imprime estatísticas (teste de fumaça do gerador) |
| `tools/check_scripts.tscn` | compila todos os scripts e falha se algum tiver erro |
| `tools/diag_player.tscn`, `tools/diag_mesh.tscn` | diagnóstico dos personagens procedurais |
| `tools/inspect_layout.tscn`, `tools/render_layout.gd` | dados e imagem de cima do layout do mapa |
| `tools/shop_shots.tscn` | capturas das lojas por dentro e por fora, abertas e fechadas |
| `tools/routine_shots.tscn` | capturas da rotina: padaria de manhã, botequim à noite, calçada no fim da tarde |
| `tools/crowd_shots.tscn` | capturas da multidão (orla e avenida de dia, no fim da tarde, à noite e na chuva); com `comparar`, NPC completo e figurante lado a lado a 9, 25 e 50 m |
| `tools/crowd_bench.tscn` | mede sem janela o custo por quadro da multidão (NPCs completos × figurantes) |
| `tools/character_shots.tscn` | estúdio dos personagens principais: pranchas com corpo inteiro e rosto de frente e de três-quartos; com `mundo [hora] [clima]`, a fila dos sete no ponto de partida do jogo |

## Estrutura

```
project.godot          configuração do projeto (autoloads, renderização, física, entrada)
export_presets.cfg     exportação para Windows, Linux e Android
assets/                fontes (Barlow, OFL) e áudio gerado
data/                  conteúdo em JSON: mapa, missões, diálogos, cinemáticas, personagens, itens
docs/                  análise técnica, arquitetura, mapa, história e progresso
scenes/                cena principal
shaders/               céu, água, terreno, fachadas, vegetação, personagens, luzes
src/                   código (GDScript), organizado por sistema
tests/                 validação de dados e bateria de testes
tools/                 ferramentas de geração, diagnóstico e captura
```

## Documentação

- [`docs/00_ANALISE_TECNICA.md`](docs/00_ANALISE_TECNICA.md): escolha da engine, arquitetura planejada, mapa, PC × celular, riscos
- [`docs/01_ARQUITETURA.md`](docs/01_ARQUITETURA.md): como o código está organizado e como criar conteúdo
- [`docs/02_MAPA_RIO.md`](docs/02_MAPA_RIO.md): o Rio fictício do jogo, bairros, marcos e diretrizes de representação
- [`docs/03_HISTORIA.md`](docs/03_HISTORIA.md): premissa, personagens, o Prólogo e os capítulos planejados
- [`docs/PROGRESSO.md`](docs/PROGRESSO.md): o que está pronto, o que falta e os próximos passos

## Créditos e licenças

- Engine: [Godot Engine](https://godotengine.org) 4.8 (licença MIT).
- Fonte: Barlow e Barlow Condensed, de Jeremy Tribby (SIL Open Font License 1.1).
- Todo o resto (geometria do mapa, personagens, texturas por shader, sons e músicas) é gerado por código
  feito para este projeto.

Todos os nomes de pessoas, lugares, unidades e organizações são fictícios. O jogo não retrata
pessoas ou fatos reais e não ensina táticas reais.
