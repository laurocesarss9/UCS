# Documentação do UCS: Rio Underworld

Duas pastas, com papéis diferentes:

- **`Documentation/`** (esta): o que o jogo **é**, as regras, o plano e como se prova que está certo. Vale para as três
  versões, Godot, Unreal e Unity.
- **[`docs/`](../docs/01_ARQUITETURA.md)**: a referência da versão Godot. Arquitetura cena a cena, roteiro completo,
  mapa rua por rua e o diário do que foi feito.

Quem repete, desatualiza: cada assunto mora em um lugar, e os outros apontam para ele.

## Por onde começar

| Quero | Leia |
|---|---|
| entender o jogo | [GDD](GDD.md) |
| saber o que fazer agora | [Roteiro de desenvolvimento](DEVELOPMENT_ROADMAP.md) |
| saber como uma mecânica funciona e com que números | [Especificação das mecânicas](GAMEPLAY_SYSTEMS.md) |
| escrever código no lugar certo | [Desenho técnico](TECHNICAL_DESIGN.md) e [docs/01](../docs/01_ARQUITETURA.md) |
| escrever uma cena ou missão | [Bíblia da história](STORY_BIBLE.md) e [docs/03](../docs/03_HISTORIA.md) |
| construir um lugar | [Bíblia do mundo](WORLD_BIBLE.md), [Planejamento do mapa](MAP_DESIGN.md) e [docs/02](../docs/02_MAPA_RIO.md) |
| pôr um som, uma textura, um modelo | [Inventário de recursos](ASSET_DATABASE.md) e a [biblioteca](../library/README.md) |
| exportar para outra engine, trazer do Blender, do Substance ou do Mixamo | [Esteira de recursos](ASSET_PIPELINE.md) |
| levar algo para a Unreal ou a Unity | [As três versões](CROSS_PLATFORM.md) |
| escolher um programa, um plugin ou um serviço | [Ecossistema de ferramentas](TOOLS_ECOSYSTEM.md) |
| consultar, registrar e testar conversando com o Claude | [UCS Development MCP](UCS_DEVELOPMENT_MCP.md) |
| ligar o Claude a um editor, ao navegador ou a outro serviço | [Conectores MCP](MCP_INTEGRATIONS.md), a [arquitetura](MCP_ARCHITECTURE.md) e a [segurança](CONNECTOR_SECURITY.md) deles |
| provar uma ideia com um plugin, fora do jogo | [Laboratório da Godot](TOOLS_ECOSYSTEM.md#o-laboratório-da-godot) |
| testar e entregar | [Guia de testes](TESTING_GUIDE.md) |
| saber o que já foi feito | [docs/PROGRESSO](../docs/PROGRESSO.md) |

## O registro

Em [`registry/`](registry/systems.json) está o que as ferramentas leem. É a memória do projeto em forma de tabela.

| Arquivo | O que é | Quem escreve |
|---|---|---|
| `systems.json` | os sistemas: estado, dono, código, dados, testes, o que falta | à mão, quando um sistema muda de estado |
| `areas.json` | de que agente é cada arquivo | à mão, com aprovação |
| `ids.csv` | todos os IDs do jogo | `ucs.py gerar`; nunca apague uma linha |
| `gameplay_values.csv` | os números das mecânicas, lidos do código | `ucs.py gerar`; à mão, só para acrescentar uma linha com a fonte |
| `assets.csv` | sons, imagens, fontes e sombreadores | `ucs.py gerar`; origem e licença, à mão |
| `library.csv` | a biblioteca de recursos em planilha, uma linha por recurso | `ucs.py gerar`, a partir de `library/` |
| `content_files.csv` | cada arquivo de `data/` e o que vale nas outras engines | à mão, quando nasce um arquivo de dados |
| `tools.json` | as ferramentas de fora e os conectores MCP: classe, custo, licença, o que alcançam, o que foi provado | à mão, depois de provar ou conferir uma |
| `bugs.json` | os defeitos do jogo: como se repetem, gravidade, causa, o teste que os segura | `ucs.py chamar registrar_defeito`, ou o Claude; nunca apague um |

```bash
python3 tools/studio/ucs.py situacao
```

mostra o painel do projeto. `ucs.py --help` lista o resto.

## A equipe

Quem planeja é o Diretor; quem executa são os especialistas, cada um com a sua Skill. O modo de trabalho está no
[CLAUDE.md](../CLAUDE.md). Uma Skill se chama pelo nome, com o pedido em seguida, e também entra sozinha quando o
assunto é o dela.

| Preciso de | Peça assim | Agente |
|---|---|---|
| saber o que falta, escolher a próxima tarefa, repartir, conferir | "Diretor, qual é a próxima tarefa?" | `ucs-director` |
| encaixar um sistema novo, guardar algo na partida, preparar para Unreal e Unity | `/game-architect onde a economia entra?` | `ucs-architect` |
| bairro, praça, rua, loja, lugar de uma missão | `/level-designer uma praça com feira no Porto Novo` | `ucs-level` |
| mecânica, comando, tela, veículo que se dirige | `/gameplay-programmer a moto demora a frear na chuva` | `ucs-gameplay` |
| pedestre, motorista, ônibus, parceiro, suspeito | `/npc-ai o ônibus não sai do ponto` | `ucs-npc` |
| missão, diálogo, escolha, prova | `/mission-designer uma missão curta com a Dona Marlene` | `ucs-missions` |
| prédio, personagem, roupa, carro, luz, som | `/environment-artist a fachada da padaria está chapada` | `ucs-art` |
| engasgo, demora, medir antes e depois | `/optimization o jogo engasga na praça cheia` | `ucs-performance` |
| defeito, teste, conferir se está pronto | `/qa-testing a moto some depois de carregar o jogo` | `ucs-qa` |
| programa, plugin, MCP, recurso que entrou torto numa engine | `/game-tools-integrator a viatura chegou sem colisão na Unity` | todos usam |

## Regras para escrever aqui

1. Português do Brasil, direto, com o porquê das decisões. Linha de até 120 colunas.
2. O que ainda não existe é dito como **planejado**. O que é ideia, como **proposta**.
3. Arquivo que ainda vai ser criado leva `(novo)` depois do nome. A conferência avisa quando ele passar a existir.
4. Número vem de tabela gerada (`<!-- gerado: ... -->`), nunca copiado à mão. Não edite dentro das marcas.
5. Terminou? `python3 tools/studio/ucs.py gerar` e `python3 tools/studio/ucs.py conferir`.
6. Decisão técnica nova entra em [Decisões registradas](TECHNICAL_DESIGN.md#9-decisões-registradas).
7. Esta pasta tem um `.gdignore`: nada daqui entra no jogo. Não o apague.
