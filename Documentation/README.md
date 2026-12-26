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
| pôr um som, uma textura, um modelo | [Inventário de recursos](ASSET_DATABASE.md) |
| levar algo para a Unreal ou a Unity | [As três versões](CROSS_PLATFORM.md) |
| testar e entregar | [Guia de testes](TESTING_GUIDE.md) |
| saber o que já foi feito | [docs/PROGRESSO](../docs/PROGRESSO.md) |

## O registro

Em [`registry/`](registry/systems.json) está o que as ferramentas leem. É a memória do projeto em forma de tabela.

| Arquivo | O que é | Quem escreve |
|---|---|---|
| `systems.json` | 77 sistemas: estado, dono, código, dados, testes, o que falta | à mão, quando um sistema muda de estado |
| `areas.json` | de que agente é cada arquivo | à mão, com aprovação |
| `ids.csv` | todos os IDs do jogo | `ucs.py gerar`; nunca apague uma linha |
| `gameplay_values.csv` | os números das mecânicas, lidos do código | `ucs.py gerar`; à mão, só para acrescentar uma linha com a fonte |
| `assets.csv` | sons, imagens, fontes e sombreadores | `ucs.py gerar`; origem e licença, à mão |
| `content_files.csv` | cada arquivo de `data/` e o que vale nas outras engines | à mão, quando nasce um arquivo de dados |

```bash
python3 tools/studio/ucs.py situacao
```

mostra o painel do projeto. `ucs.py --help` lista o resto.

## Regras para escrever aqui

1. Português do Brasil, direto, com o porquê das decisões. Linha de até 120 colunas.
2. O que ainda não existe é dito como **planejado**. O que é ideia, como **proposta**.
3. Arquivo que ainda vai ser criado leva `(novo)` depois do nome. A conferência avisa quando ele passar a existir.
4. Número vem de tabela gerada (`<!-- gerado: ... -->`), nunca copiado à mão. Não edite dentro das marcas.
5. Terminou? `python3 tools/studio/ucs.py gerar` e `python3 tools/studio/ucs.py conferir`.
6. Decisão técnica nova entra em [Decisões registradas](TECHNICAL_DESIGN.md#9-decisões-registradas).
7. Esta pasta tem um `.gdignore`: nada daqui entra no jogo. Não o apague.
