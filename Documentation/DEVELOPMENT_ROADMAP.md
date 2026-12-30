# Roteiro de desenvolvimento

O que falta, em que ordem e quando cada coisa conta como pronta. Quem mantém é o **UCS Director**. O que já foi feito,
com detalhe, está em [docs/PROGRESSO.md](../docs/PROGRESSO.md).

**Pergunta do dia:** `python3 tools/studio/ucs.py situacao` mostra a próxima tarefa livre;
`python3 tools/studio/ucs.py tarefa F4.6c` junta tudo sobre ela.

## 1. Onde estamos

| Fase do pedido | Versão | Estado |
|---|---|---|
| 1. Fundação | 0.1.0 | feita |
| 2. Primeiro bairro | 0.2.0 | feita |
| 3. Gameplay policial | 0.3.0 | feita |
| 4. Mundo aberto | 0.4.0-dev | viatura, trânsito, trabalho de viatura, Porto Novo, Capítulo 1 completo, motos, garagem e economia prontos; faltam as atividades e o fechamento |
| 5. Modo história | — | Prólogo e Capítulo 1 prontos; faltam os Capítulos 2, 3 e 4 |
| 6. Polimento | — | por fazer, dividido entre a base e as versões finais |

**Mudança de rumo, decidida por quem dirige o projeto:** a versão Godot é a **base**. As finais são a Unreal (PC) e a
Unity (celular). Por isso, daqui em diante a base prioriza regras, missões e mapa, e o acabamento visual vai para as
finais.

**A ordem das versões, decidida por quem dirige o projeto em dezembro de 2026:** primeiro se conclui a versão Godot. A da
Unity (celular) e a da Unreal (PC) vêm depois, lendo o banco de dados que nasce aqui: os JSON de `data/`, os IDs e as
fichas de `library/`. O pacote que leva tudo isso a elas (CP-01) é parte desta versão.

## 2. Como ler a tabela

- **A ordem das linhas é a prioridade.** A primeira tarefa livre é a próxima.
- **Estado:** `feito`; `em andamento`; `a fazer` (já aprovada, com seção própria e critérios); `aguarda decisão`
  (depende de quem dirige o projeto); `adiado` (depende de algo de fora, como um aparelho).
- **Requisitos** são os do [GDD](GDD.md#12-requisitos); **sistemas**, os de
  [registry/systems.json](registry/systems.json).
- Todo requisito que não está pronto precisa aparecer em alguma tarefa aberta. `ucs.py conferir planejamento` cobra.

## 3. Tarefas

| ID | Tarefa | Estado | Depende de | Sistemas | Requisitos | Responsável |
|---|---|---|---|---|---|---|
| F1 | Fundação: projeto, personagem, câmera, interação, salvamento | feito | — | nucleo.partida, jogo.movimento | — | ucs-architect |
| F2 | Primeiro bairro: Princesa, Centro, Arcos e Sabiá, NPCs, clima | feito | — | mundo.mapa, ia.multidao | — | ucs-level |
| F3 | Gameplay policial e Capítulo 1, parte 1 | feito | — | jogo.abordagem, jogo.confronto | — | ucs-gameplay |
| F4.1 | Viatura dirigível | feito | — | jogo.direcao | — | ucs-gameplay |
| F4.2 | Trânsito com IA e ônibus | feito | — | ia.transito, ia.onibus | — | ucs-npc |
| F4.3 | Trabalho policial de viatura | feito | — | jogo.encostar, jogo.parceiro | — | ucs-gameplay |
| F4.4 | Porto Novo | feito | — | mundo.mapa | — | ucs-level |
| F4.5 | Capítulo 1, parte 2: "Dois Pesos" | feito | — | historia.missoes | — | ucs-missions |
| F4.6a | Motos | feito | — | jogo.motos | — | ucs-gameplay |
| IA-01 | Estúdio com IA: documentação, Skills, agentes e conferências | feito | — | qa.estudio | — | ucs-director |
| IA-02 | Ecossistema de ferramentas: matriz, biblioteca de recursos, pipeline, avaliação de desempenho e preparo das outras engines | feito | IA-01 | qa.estudio, entrega.recursos | ARQ-05 | ucs-architect, ucs-art, ucs-performance |
| IA-03 | Conectores MCP: servidor do projeto, conectores a pedido, segurança e registro de defeitos | feito | IA-02 | qa.estudio | — | ucs-architect, ucs-qa |
| F4.6b | Garagem e escolha de veículo | feito | — | jogo.garagem, nucleo.carreira | VEI-07, POL-09 | ucs-gameplay |
| F4.6c | Economia | feito | F4.6b | jogo.economia, nucleo.carreira | ECO-01, ECO-02, MAP-08, POL-09 | ucs-gameplay |
| F4.6d | Atividades secundárias | aguarda decisão | F4.6c | jogo.atividades | ATV-01, HIS-05 | ucs-gameplay |
| F4.7 | Fechar a 0.4.0 | a fazer | F4.6b, F4.6c, F4.6d | qa.bateria, entrega.windows, entrega.android | — | ucs-qa |
| CP-02 | Modelos e mapa em arquivo de intercâmbio | feito | — | entrega.recursos | — | ucs-art |
| CP-01 | Exportador do pacote de conteúdo | aguarda decisão | F4.7, CP-02 | entrega.conteudo | ARQ-05, PLA-12, PLA-13 | ucs-architect |
| F5.1 | Zona Oeste no mapa | aguarda decisão | F4.7 | mundo.regioes | MAP-06, MAP-08 | ucs-level |
| F5.2 | Capítulo 2: A Firma | aguarda decisão | F5.1 | historia.campanha | HIS-01, HIS-15 | ucs-missions |
| F5.3 | Segunda comunidade, na beira da baía | aguarda decisão | F5.2 | mundo.regioes | MAP-09 | ucs-level |
| F5.4 | Capítulo 3: Maré Cheia | aguarda decisão | F5.3 | historia.campanha | HIS-01, HIS-15 | ucs-missions |
| F5.5 | Alto do Sabiá: mata, trilha e mirante | aguarda decisão | F4.7 | mundo.regioes | MAP-07 | ucs-level |
| F5.6 | Capítulo 4: Asfalto e Morro | aguarda decisão | F5.4, F5.5 | historia.campanha | HIS-01, HIS-15 | ucs-missions |
| F5.7 | Ipaúna, Alto Leblon e Lagoa Serena | aguarda decisão | F4.7 | mundo.regioes | MAP-02, MAP-04 | ucs-level |
| F5.8 | Zona Norte, Barra Nova e Floresta da Serra | aguarda decisão | F5.7 | mundo.regioes | MAP-04, MAP-06, MAP-07, MAP-09 | ucs-level |
| AC-01 | Trocar comandos, daltonismo e textos em outros idiomas | aguarda decisão | — | ui.menus, ui.base, nucleo.entrada | FIN-04 | ucs-gameplay |
| AP-01 | Provar num PC com Windows de verdade | adiado | — | entrega.windows | PLA-01, FIN-01, FIN-05 | ucs-qa |
| AP-02 | Provar num celular Android de verdade | adiado | — | entrega.android, ui.toque | PLA-06, PLA-08, PLA-09, PLA-11, FIN-01, FIN-05 | ucs-qa |
| VOZ-01 | Gravação das vozes e trilha final | adiado | F5.6 | historia.dublagem | FIN-03 | ucs-missions |
| UE-01 | Unreal: projeto, leitura do pacote e um quarteirão andável | adiado | CP-01, F5.6, F5.8 | entrega.unreal, entrega.recursos | PLA-12 | ucs-architect |
| UN-01 | Unity: projeto, leitura do pacote e um quarteirão andável no celular | adiado | CP-01, F5.6, F5.8 | entrega.unity, entrega.recursos | PLA-13 | ucs-architect |
| UE-02 | Unreal: arte final, sistemas e campanha completa | adiado | UE-01 | entrega.unreal | PLA-12, FIN-02 | ucs-architect |
| UN-02 | Unity: arte final, sistemas e campanha completa no celular | adiado | UN-01 | entrega.unity, entrega.ios | PLA-13, PLA-07, FIN-02 | ucs-architect |
| FR-01 | Franquia: provar a base com outro protagonista ou outra cidade | adiado | F5.6 | mundo.mapa, historia.missoes | EXP-01 | ucs-architect |

## 4. Tarefas aprovadas

### IA-02 — Ecossistema de ferramentas

- **Pedido:** ampliar a infraestrutura com ferramentas profissionais para as três engines, uma de cada vez, sem
  substituir o que já funciona. Primeiro a matriz e a classificação; depois as essenciais, cada uma testada antes da
  próxima.
- **Documento:** [TOOLS_ECOSYSTEM](TOOLS_ECOSYSTEM.md).
- **Não muda:** o jogo. Nada disto entra no pacote, e nenhum plugin é ligado no projeto da Godot.

| Parte | O que entrega | Estado |
|---|---|---|
| 1. Matriz | ferramentas avaliadas, com custo, licença, vantagem, limite e classe | feita |
| 2. Pipeline e biblioteca | modelos, animações, texturas, sons, relevo e cidade montada saem do jogo para arquivo, com ficha e versão por engine | feita |
| 3. Desempenho | teste que o próprio jogo faz, relatório e metas por classe de PC e de Android | feita; falta medir em aparelho (AP-01, AP-02) |
| 4. Laboratório da Godot | os seis plugins avaliados, cada um num projeto separado que se refaz por comando | feita |
| 5. Unreal e Unity | projetos-modelo com o que foi escolhido, prontos para abrir numa máquina com o editor | feita; falta abrir nos dois editores (UE-01, UN-01) |
| 6. Skill `game-tools-integrator` | como reconhecer, escolher, ligar e testar uma ferramenta; `ucs ferramentas --mcp` diz o estado e a permissão de cada servidor | feita |

**Pronto quando:** cada ferramenta essencial que roda aqui foi testada com um recurso do UCS, o que não roda está
marcado assim, a documentação diz como usar cada uma, e a bateria inteira continua passando.

### IA-03 — Conectores MCP

- **Pedido:** ligar o Claude Code às ferramentas do UCS por conectores MCP, com segurança e sem pesar na conversa, e um
  servidor próprio que consulte, registre, valide e relate usando os documentos e dados que já existem.
- **Documentos:** [MCP_INTEGRATIONS](MCP_INTEGRATIONS.md), [UCS_DEVELOPMENT_MCP](UCS_DEVELOPMENT_MCP.md),
  [MCP_ARCHITECTURE](MCP_ARCHITECTURE.md) e [CONNECTOR_SECURITY](CONNECTOR_SECURITY.md).
- **Não muda:** o jogo, os dados dele e os comandos `ucs`, que continuam fazendo tudo sem MCP.

| Parte | O que entrega | Estado |
|---|---|---|
| 1. Auditoria e escolha | o que há na máquina e na documentação oficial; um motivo escrito para cada conector que entra ou fica de fora | feita |
| 2. Servidor do projeto | 13 ferramentas sobre os comandos que já existiam, testadas com o Claude Code de verdade | feita |
| 3. Conectores a pedido | navegador (Playwright), Blender e documentação (Context7), cada um num arquivo | feita: Playwright e Blender testados. O Context7 liga, e a consulta espera uma chave válida, que é grátis |
| 4. Segurança | permissão por ferramenta, trava por área, versão fixa, nenhuma senha no Git, cópia antes de escrever; tudo cobrado pela conferência | feita |
| 5. Editores | Unreal, Unity e Blender com ficha, configuração e passo a passo | feita deste lado; falta usar com a janela do programa aberta (UE-01, UN-01) |

**Pronto quando:** cada conector dito *testado* ligou, respondeu e fez uma operação de verdade; o que não deu para
provar está escrito com o motivo; e a conferência reprova conector sem ficha, sem versão fixa ou com senha no arquivo.

### F4.6b — Garagem e escolha de veículo

- **Pedido:** "Garagens e seleção de veículos" · "Carros, motos, viaturas e veículos civis".
- **Especificação:** [GAMEPLAY_SYSTEMS](GAMEPLAY_SYSTEMS.md#10-garagem).
- **Não muda:** os veículos do pátio e do meio-fio continuam livres como hoje; conserto de graça no pátio do Carcará;
  partida antiga abre com a viatura.
- **Decidido por quem dirige o projeto, em dezembro de 2026:** a descaracterizada é liberada no Cabo (400 XP); a
  picape, no 3º Sargento (1.000 XP); e a base do Porto também conserta e repõe munição, como a do Carcará.

| Parte | O que entrega | Estado |
|---|---|---|
| 0. Partida guardada | uma partida da 0.4.0-dev de antes da garagem, que a bateria abre a cada vez | feita |
| 1. Dados e estado salvo | a frota em `data/vehicles/garagem.json`; a escolha vai com a carreira na partida salva | feita |
| 2. Veículos | a descaracterizada e a picape com adesivo, em todos os níveis de detalhe | feita |
| 3. Bases | quadro de chaves e vaga de saída nas duas; a do Porto passa a consertar e a repor munição | feita |
| 4. Tela | a lista, o veículo girando e a ficha, por teclado, controle e toque | feita |
| 5. Uso | pegar as chaves, começar o plantão com o escolhido, e ninguém reconhecer a descaracterizada sem as luzes | feita |
| 6. Prova | `garage_test`, o trabalho de rua com cada veículo novo, telas, fotos e documentação | feita |

**Como ficou:**

- A viatura do plantão (`viatura_plantao`) é a mesma da missão "Dois Pesos", que a põe, tranca e espera em lugares
  certos. O quadro não a troca enquanto uma missão cuida dela.
- "Reconhecer a polícia" é uma pergunta só, `Vehicle.is_recognized()`. O que for reagir à viatura pergunta ali.
- O plantão livre traz de volta apenas a carreira: a escolha do veículo mora em `GameState`, com ela, e é uma só para as
  duas bases.
- **Uma ideia que ficou de fora, por mudar o trânsito:** hoje quem dirige errado não muda de conduta ao ver uma viatura,
  com ou sem adesivo. Se passasse a se comportar perto dela, a descaracterizada serviria também para flagrar.

**Pronto quando:**

- das duas bases, a pé, com teclado, controle e toque, se escolhe um veículo e ele está na vaga de saída;
- a patente libera a descaracterizada e a picape, e nada que hoje é livre ficou preso;
- quem erra ou foge só reconhece a descaracterizada depois das luzes;
- parceiro, custódia, encostar e chamados funcionam com cada veículo novo;
- partida da 0.3.0 e da 0.4.0-dev abre, e a escolha volta no carregamento;
- `garage_test`, `ui_test` nas seis telas, `save_test` e a bateria inteira passam, com fotos conferidas.

### F4.6c — Economia

- **Especificação:** [GAMEPLAY_SYSTEMS](GAMEPLAY_SYSTEMS.md#11-economia).
- **Decidido por quem dirige o projeto, em dezembro de 2026:** soldo por turno, conforme a patente, e nunca por prisão,
  multa ou disparo; o dinheiro serve para comércio, oficina de carro civil, roupa e barbearia, e na base o conserto
  continua de graça; aceitar propina passa a ter valor e também custo na história; melhorias de bairro ficam para depois.
- **Não muda:** o que já era de graça continua de graça, e ninguém passa a tratar Ventura de outro jeito pelo que ele
  veste.

| Parte | O que entrega | Estado |
|---|---|---|
| 1. Soldo e carteira | o tempo de serviço, o soldo de cada patente, o aviso da Central, a carteira na tela, no caderno e na partida salva | feita |
| 2. Comércio | comprar de quem já trabalha ali: padaria, botequim, farmácia, trailers, feira, bancas e biroscas | feita |
| 3. Propina | quanto vale aceitar, o soldo retido, Pacheco que larga a patrulha, a devolução na Distrital e o que Aguiar e a Major dizem | feita |
| 4. Folga, roupa e barbearia | trocar a farda pela roupa de Ventura, e onde comprar roupa e cortar o cabelo | feita |
| 5. O carro de Ventura e a oficina | o carro que ele usa na folga, a batida paga do bolso, o conserto e a lavagem na oficina do Pilha | feita |
| 6. Prova | um teste por compra, o robô que joga a folga, telas, fotos, bateria inteira e documentação | feita |

**Como ficou.** As regras são de quem dirige o projeto; o que segue foi escolhido na execução, e tudo pode ser vetado:

- **Folga.** Roupa comprada pede uma hora de usar: no vestiário das bases, Ventura troca a farda pela roupa dele, e até
  voltar fica sem chamado, arma, viatura nem soldo.
- **Um carro dele.** "Oficina de carro civil" pede um carro civil: um hatch usado, que ele dirige só de folga. Na batida
  por culpa dele, o conserto do outro sai da carteira, com o valor dito antes.
- **O preço da propina.** Vista ou repetida, segura um soldo inteiro, mais do que a maior oferta. Na segunda, Pacheco
  larga a patrulha até o turno fechar. Contar à Telma e devolver fecha a conta, e a reputação volta em parte.
- **Lojas novas.** Cinquenta fachadas com letreiro de barbearia, brechó, loja de surf ou alfaiataria ganharam interior.
  Os 222 moradores que vieram com elas entram no fim da lista, para nenhuma partida salva trocar de gente.
- **A oficina** fica no Porto Novo, no canto em que havia um gramado com duas árvores, e quem a toca é o rapaz do rádio
  de pilha, da história do joelho de Pacheco.
- **Nada disso obriga.** Comer ajuda no disparo, e ninguém passa fome; a reputação muda a recepção, nunca o preço.

**Pronto quando:** o dinheiro entra e sai por caminhos honestos, nenhum prêmio cresce com prisão ou multa, partida
antiga abre com saldo definido, e há teste de cada compra.

### F4.7 — Fechar a 0.4.0

**Especificação:** [TESTING_GUIDE](TESTING_GUIDE.md) e [CROSS_PLATFORM](CROSS_PLATFORM.md#8-pacotes-da-versão-godot).

- Bateria completa no código final, medição nos quatro perfis comparada com a tabela, fotos novas no README.
- Versão 0.4.0 no projeto e nas predefinições de exportação (a do Android ainda diz 0.3.0).
- Pacotes de Windows e Linux abertos e jogados pelo robô, com somas SHA-256.
- Guia de migração para as versões finais e decisão sobre o pacote de conteúdo.

**Pronto quando:** tudo acima feito, `ucs.py conferir` sem erro, documentação e [PROGRESSO](../docs/PROGRESSO.md)
atualizados, e quem dirige o projeto autorizou juntar na `main`.

## 5. Tarefas à espera de decisão

Nenhuma começa sem um "sim" de quem dirige o projeto. O que se precisa decidir em cada uma:

### F4.6d — Atividades secundárias

Escolher quais das cinco [atividades propostas](GAMEPLAY_SYSTEMS.md#13-planejado-atividades-fora-do-serviço) entram na
0.4.0 (recomendação: corrida na orla, porrinha e cartão-postal). **Pronto quando:** um motor só serve a todas, cada uma
se joga com teclado, controle e toque, se larga no meio e tem teste.

### CP-01 — Exportador do pacote de conteúdo

É o banco de dados que as duas versões finais vão ler: por isso se faz aqui, antes de elas começarem. Modelos, sons,
terreno e cidade montada já saem pela [esteira de recursos](ASSET_PIPELINE.md) (CP-02, feita na IA-02). Falta juntar os
dados de história, polícia e mundo, e gravar o que hoje nasce no código: agenda dos moradores, postos de trabalho,
calçadas, faixas e semáforos. Aprovar a [estratégia](CROSS_PLATFORM.md#4-o-pacote-de-conteúdo) e decidir se a Unreal e a
Unity ficam em repositórios próprios (recomendação: sim). **Pronto quando:** um comando gera o pacote com versão e
somas; ele sai igual duas vezes; e um leitor independente, sem Godot, confere IDs, posições e números.

### F5.1 a F5.8 — Regiões e capítulos

Aprovar o [plano mestre](MAP_DESIGN.md#5-plano-mestre) e o [esqueleto dos Capítulos 2 a
4](STORY_BIBLE.md#7-o-que-falta-contar), que é proposta. Cada região entra com o capítulo que a usa. **Prontas quando:**
passam no roteiro de [região nova](MAP_DESIGN.md#6-como-acrescentar-uma-região) ou, no caso de capítulo, quando o robô o
termina por todos os desfechos.

### AC-01 — Acesso

Decidir quais idiomas e se isso entra na base ou só nas versões finais (recomendação: preparar os textos para tradução
na base, porque vale para as três). **Pronto quando:** todo comando pode ser trocado, nada depende só de cor, e nenhum
texto do jogo mora no código.

## 6. Tarefas adiadas

| ID | Espera o quê | O que fazer enquanto isso |
|---|---|---|
| AP-01 | um PC com Windows 10 ou 11 e placa de vídeo | abrir a prévia mais nova e fazer o [teste de desempenho](TESTING_GUIDE.md#o-teste-de-desempenho-em-qualquer-aparelho); mandar o relatório e os problemas vistos |
| AP-02 | Android SDK, chave de assinatura e um aparelho | manter o perfil Baixo dentro do orçamento e as seis telas em dia; no aparelho, o mesmo teste de desempenho |
| VOZ-01 | roteiro fechado e elenco | não mudar ID de fala; ver [Vozes](ASSET_DATABASE.md#5-vozes) |
| UE-01, UN-01 | a versão Godot concluída, com o pacote de conteúdo, e uma máquina com a engine | manter especificação, IDs e fichas em dia; os projetos de partida já estão em `engines/` |
| UE-02, UN-02 | o primeiro quarteirão aprovado em cada engine | manter especificação e IDs em dia |
| FR-01 | campanha principal completa | não escrever nome de cidade nem de protagonista no código |

**UE-01 e UN-01, o primeiro quarteirão nas versões finais.** Prontas quando Ventura anda pelo mesmo quarteirão, com as
medidas e velocidades da [especificação](GAMEPLAY_SYSTEMS.md), lendo o pacote sem digitar nenhum número à mão. A Unity,
rodando num celular.

## 7. Decisões pendentes

| Quando | Decisão | Recomendação |
|---|---|---|
| já | levar este ambiente de trabalho para a `main` | sim: sessões novas começam por lá e só então enxergam as Skills e os agentes |
| antes de CP-01 | repositórios separados para Unreal e Unity | sim |
| antes de F5.2 | esqueleto dos Capítulos 2 a 4 | discutir o final de Aguiar e o destino de Caio antes de escrever |

## 8. Como se mantém este documento

1. Tarefa começa: `em andamento`. Só uma por área ao mesmo tempo.
2. Tarefa termina: passa pelo [portão de qualidade](TESTING_GUIDE.md#8-pronto-quer-dizer), vira `feito`, os sistemas
   mudam em `systems.json`, os requisitos mudam no GDD e entra um parágrafo em `docs/PROGRESSO.md`.
3. Tarefa nova: ID novo, linha na posição da prioridade dela e, se já aprovada, seção com **Pronto quando**.
4. Antes de criar, procure: `python3 tools/studio/ucs.py buscar <palavras>`. Funcionalidade que já existe não vira
   tarefa.
5. `python3 tools/studio/ucs.py conferir planejamento` sem erro.
