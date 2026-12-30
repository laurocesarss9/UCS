# UCS: Rio Underworld

Jogo de ação e mundo aberto em terceira pessoa, num Rio de Janeiro fictício. Ventura, policial do Grupamento Carcará,
patrulha, dirige, investiga e decide. Realista e maduro, sem estereótipo de comunidade nem de morador, sem ensinar
procedimento policial de verdade, sem copiar outro jogo.

- **Esta pasta é a versão Godot 4.8**, a base jogável: aqui regra, missão e mapa nascem e são provados.
- **Primeiro se conclui esta versão.** As finais, **Unity (celular)** e **Unreal (PC)**, vêm depois, em repositórios
  próprios, lendo os dados que nascem aqui. A prioridade é regra, missão e mapa; o acabamento visual é das outras duas.
- Texto do jogo, documento, comentário e commit em português do Brasil. Nome no código, em inglês.

`ucs` neste arquivo quer dizer `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Regras de preservação

Valem sempre, para todo agente. Vieram de quem dirige o projeto.

1. Nunca comece do zero, não reconstrua nem substitua o que já foi desenvolvido.
2. Nunca troque um arquivo inteiro quando uma alteração pontual basta.
3. Não remova funcionalidade. Não mexa no que não tem relação com o pedido.
4. **Mudar uma mecânica do jogo ou a estrutura do projeto pede autorização de quem dirige o projeto, antes.** Explique o
   motivo. Autorização entre agentes (`ucs autorizar`) não serve para isso.
5. Nada de dependência nova sem necessidade: hoje o jogo não tem nenhuma.
6. Passos pequenos. Teste cada um antes do próximo e conserte a regressão antes de avançar.
7. Use os commits como pontos de volta.

Antes de mudar um arquivo que existe: leia a parte que importa, rode `ucs impacto <arquivo>`, mude só o necessário, no
estilo que já está lá, e não reformate o resto.

## Fluxo de uma tarefa

**Antes de procurar no código, abra a Skill do assunto** (tabela em [Equipe](#equipe)), mesmo que seja só para responder
uma pergunta. Ela diz onde olhar, o que já deu errado ali e como se prova que ficou certo.

1. **Analisar.** `ucs situacao` (o que falta, o que está livre) e `ucs tarefa <ID>` (ordem de serviço com arquivos,
   donos, testes e critérios).
2. **Consultar a documentação.** `ucs sistema <id>` aponta a seção certa. Leia a seção, não a pasta.
3. **Verificar o que existe.** `ucs buscar <palavras>` antes de criar qualquer coisa; `ucs impacto <arquivo>` antes de
   mexer. Lugar do mapa, recurso e defeito: as ferramentas do servidor MCP `ucs` ou, sem ele, `ucs chamar`.
4. **Implementar**, em passos pequenos, na área certa (`ucs dono <arquivo>`).
5. **Testar**, do menor para o maior, como em [Testes](#testes).
6. **Corrigir** e voltar ao 5. Teste que falha nunca fica para depois.
7. **Documentar** pela tabela abaixo. `ucs gerar` e `ucs conferir` sem erro.
8. **Registrar.** `ucs portao`, commit, estado novo no roadmap e uma linha em `docs/PROGRESSO.md`.

**Pronto** quer dizer: testado, com os sete critérios do `ucs portao` passando e o que é de olhar, olhado (foto ou
jogo). Código escrito e não testado é "em andamento", e assim deve ser dito.

## Estrutura

```
src/             código por assunto: core missions dialogue cinematics gameplay player interaction combat police
                 investigation npc traffic vehicles characters world ui audio debug
data/            conteúdo em JSON: missions dialogues cinematics narrative police vehicles world, items.json
shaders/ assets/ sombreadores; áudio, fontes e artes
scenes/          main.tscn: o resto do jogo é montado por código
tests/           validate_data, *_test, saves de versões antigas, run_all.sh (a bateria)
tools/           *_shots (fotos), *_bench (medição), mapa, geradores de som e arte; studio/ é o `ucs`; export/ e pipeline/
                 levam modelos, texturas e sons para as três engines (`ucs recursos-exportar`)
library/         a ficha de cada recurso: origem, licença, medidas (`ucs recursos <id>`)
engines/         o que é de uma engine só, fora do jogo: laboratório dos plugins da Godot (`ucs laboratorio`) e os
                 projetos de partida da Unreal e da Unity (`ucs projeto`)
Documentation/   o que o jogo é e como se trabalha: os documentos e registry/ (README.md é o índice)
docs/            referência da versão Godot: 01_ARQUITETURA, mapa, roteiro e PROGRESSO
.claude/         Skills, agentes, trava de áreas e conectores MCP a pedido; .mcp.json liga o servidor do projeto
```

`build/` é saída local, fora do Git. `Documentation/`, `docs/`, `library/` e `engines/` têm `.gdignore`: não os apague.

## Arquitetura em cinco linhas

- `Main` monta o mundo (`World`), a sessão (`GameSession`) e a interface (`UIRoot`). A interface não conhece o mundo.
- Nove autoloads guardam o estado e falam por sinais no `EventBus`. Módulo novo escuta sinal, não chama vizinho.
- Conteúdo é dado: missão, diálogo, lugar, veículo e chamado são JSON lidos por sistemas que não conhecem nenhum em
  particular. Nunca escreva o nome de uma missão num script de sistema.
- O mapa sai de `CityLayout`, sempre igual para a mesma semente. Mudar a ordem dos sorteios muda a cidade inteira.
- Quem anda, dirige ou aparece é barato de longe: agenda → figurante → pessoa completa; linha da frota → carro → física.

Camadas, contratos e onde encaixar o que é novo: [Desenho técnico](Documentation/TECHNICAL_DESIGN.md).

## Código

- GDScript com tipo em tudo, tabulação, `##` com o porquê no alto de cada script e função que não se explica sozinha.
- Script até 1.200 linhas. Passou de 1.000, a próxima responsabilidade vai para outra classe.
- Teste objeto com `is_instance_valid(x)`: em Godot, `null == <objeto liberado>` é verdadeiro.
- Nada de nó, física ou placa de vídeo fora da linha principal. Trabalho pesado: `Util.in_parallel`.
- Sombreador grava cor só por `paint_out`, `light_out` e `added_out` (`shaders/common.gdshaderinc`): três
  renderizadores.
- Número de mecânica é constante com nome e unidade no comentário, ou dado em `data/`. Nunca solto no meio da conta.
- Arquivo novo ou movido: `ucs importar`, e o `.uid` ou `.import` que nascer vai no mesmo commit.
- As armadilhas da linguagem e da engine estão na Skill `gameplay-programmer`; as dos testes, na `qa-testing`.

**Eixos:** x leste, z sul, y para cima, em metros. A frente de tudo é −Z local. `yaw` em JSON é em graus: 0 norte,
90 oeste, 180 sul, −90 leste.

## Testes

- Máquina ou cópia nova: `ucs instalar-godot` (Linux), `ucs importar` e `ucs compilar`, antes de tudo
  ([Preparar a máquina](Documentation/TESTING_GUIDE.md#10-preparar-a-máquina)).
- Código: `ucs compilar` → `ucs teste <nome> _caso` → `ucs testes --rodar` (as etapas ligadas ao que mudou) →
  `ucs portao`. Antes de fechar uma etapa ou juntar ramos, `ucs bateria` inteira, cerca de 50 minutos.
- Dado: `ucs teste dados`. Aparência: `ucs foto <nome>`, e abra as imagens. Rua cheia, mapa ou personagem: `ucs medir`
  antes e depois. Missão: `ucs robo --missao=<id>` em todos os desfechos.
- Mecânica nova nasce com teste. Conserto começa pelo teste que falha por causa do defeito.
- Teste que falha às vezes é defeito, do jogo ou do teste. Ache qual; não afrouxe o limite para ele passar.
- Não testou, diga. Como escrever, armadilhas e critérios: [Guia de testes](Documentation/TESTING_GUIDE.md).

## Nomes e IDs

ID é permanente: não se renomeia nem se reaproveita, porque salvamento e as outras engines dependem dele.

| O quê | Forma | Exemplo |
|---|---|---|
| missão, diálogo, cinemática, prova | `m<nn>_`, `dlg_`, `cin_`, `ev_` + nome | `m02_dois_pesos` |
| fala | `m<nn>_<personagem>_<número>` | `m00_pac_001` |
| resto (personagem, lugar, veículo, marca) | minúsculas com `_`, sem acento, em português | `terminal_porto` |
| classe, função, arquivo | `PascalCase`, `snake_case`, arquivo com o nome da classe | `TrafficStop`, `traffic_stop.gd` |

## Sem código repetido

- `ucs buscar` procura em sistemas, classes, IDs, GDD, roadmap e documentos. Achou parecido: estenda.
- `ucs conferir codigo` reprova trecho copiado, script grande demais e camada que chama quem não devia.
- O comum já mora em: `Util`, `MeshBuilder`, `MenuScreen`, `CallScene`, `RoadTrip`, `Interactable`,
  `tests/game_test.gd`.

## Três versões, um jogo

- Atravessa: JSON de `data/`, IDs, números das mecânicas, textos, sons, modelos em glTF. **Não atravessa: código.**
- Em `data/` não entra nome de classe, de nó, de sombreador nem caminho `res://` novo.
- Conversão de eixo, unidade e cor acontece uma vez, na entrada de cada engine. O dado não muda.
- Ação nova do jogador tem de ter teclado, controle e toque. Tela nova passa nos seis tamanhos de `ui_test`.
- Salvamento antigo continua abrindo: campo novo é opcional e tem valor padrão.
- Detalhes: [As três versões](Documentation/CROSS_PLATFORM.md).

## Mudou, atualize

| Mudou | Atualize |
|---|---|
| estado de um sistema | `Documentation/registry/systems.json` |
| regra ou número de mecânica | `Documentation/GAMEPLAY_SYSTEMS.md` |
| classe, sinal, fluxo entre módulos | `docs/01_ARQUITETURA.md` (decisão: `TECHNICAL_DESIGN.md`) |
| mapa, rua, bairro | `docs/02_MAPA_RIO.md`, `Documentation/MAP_DESIGN.md` |
| história, personagem | `docs/03_HISTORIA.md`, `Documentation/STORY_BIBLE.md` |
| arquivo novo em `data/` ou `assets/` | `registry/content_files.csv`, `registry/assets.csv` |
| modelo, textura, som ou efeito novo ou mudado | a ficha em `library/`, e `ucs recursos-exportar <id>` |
| comando, tecla, como executar | `README.md` |
| tarefa que andou | `Documentation/DEVELOPMENT_ROADMAP.md`, `docs/PROGRESSO.md` |

Trecho entre `<!-- gerado: ... -->` é escrito por `ucs gerar`: não edite à mão. Não copie número para o texto: aponte.

## Equipe

O **UCS Director** (`ucs-director`) planeja, distribui e confere. Peça "Diretor, qual é a próxima tarefa?" ou use
`claude --agent ucs-director`. Cada especialista tem uma área e uma Skill; mexer na área de outro é recusado pela trava
(`tools/studio/guarda.py`) até alguém autorizar. A conversa principal não tem trava.

**Conversa principal e Diretor.** "Diretor, ..." é com o agente `ucs-director`, não com você: abra-o e passe a mensagem
inteira, mesmo que a resposta pareça fácil. Pergunta de rumo, plano e conferência também são dele. No computador, ele
mesmo abre os especialistas. Nas sessões na nuvem é normal um agente não abrir outro: ele devolve ordens de serviço.
Abra cada especialista com o texto exato da ordem, na sequência e com a cópia própria que ela pedir, e leve os
relatórios de volta a ele (`SendMessage`) antes de dar algo por pronto. Repasse a resposta dele inteira, sem resumir.

<!-- gerado: agentes -->
| Agente | Skill | Responsabilidade |
|---|---|---|
| `ucs-director` | — | Coordena: sabe o que falta, planeja a próxima tarefa, distribui, confere contra o GDD e mantém o roadmap. |
| `ucs-architect` | `game-architect` | Núcleo, contratos entre módulos, salvamento, compatibilidade entre engines e as ferramentas do estúdio. |
| `ucs-level` | `level-designer` | Mapa, bairros, ruas, caminhos a pé, lojas e lugares da história. |
| `ucs-gameplay` | `gameplay-programmer` | Mecânicas: Ventura, veículos, trabalho policial, confronto e interface. |
| `ucs-npc` | `npc-ai` | Quem não é jogador: multidão, rotina, trânsito, parceiro, apoio, suspeitos e aliados. |
| `ucs-missions` | `mission-designer` | Missões, diálogos, cinemáticas, investigação e os textos da história. |
| `ucs-art` | `environment-artist` | Direção de arte: cenário, personagens, carrocerias, luz, clima, sombreadores e som. |
| `ucs-performance` | `optimization` | Perfis de qualidade, carregamento por células, medição e orçamento de cada quadro. |
| `ucs-qa` | `qa-testing` | Testes, robôs, validador de dados, caça e registro de defeitos. |
<!-- fim -->

**Relatório de quem executa** (é só isto que volta a quem pediu):

1. O que mudou para quem joga ou para quem desenvolve, em uma ou duas frases.
2. Arquivos criados e modificados.
3. Testes, fotos e medidas: o comando e o resultado, inclusive o que falhou.
4. O que falta ou não foi testado, e por quê.
5. Pedidos a outra área: arquivo, mudança, motivo. Decisões que são de quem dirige o projeto.

**Modo de usar**

- Sem agente, use a Skill direto: `/level-designer`, `/npc-ai`. Programa, plugin, MCP ou importação numa engine é
  `/game-tools-integrator`, com ou sem agente. Aprendeu algo que a Skill não dizia? Corrija-a no mesmo trabalho.
- Dois agentes escrevendo código ao mesmo tempo: cada um na própria cópia (`isolation: worktree`), juntados um por vez.
- Consulta vai sozinha na chamada: `ucs situacao`, `tarefa`, `buscar`, `sistema`, `dono`, `impacto` e `conferir` passam
  sem pedir permissão; em laço ou emendadas (`; echo $?`), pedem. A última linha já diz se passou.
- No máximo três jogos abertos ao mesmo tempo. Os comandos `ucs` controlam a vaga; abrir o Godot à mão fura a fila.

## Git

- Trabalhe no ramo da fase. Levar para a `main` só com autorização explícita, a cada vez. Nunca reescreva o que foi
  enviado.
- Commit: título e tópicos curtos, em português, dizendo o que mudou para quem joga ou desenvolve.
- Sonda e rascunho têm nome começado por `zz_` e não entram em commit.
