# As engines

O que é de uma engine só e não faz parte do jogo. O `.gdignore` daqui impede a Godot de importar esta pasta: não o
apague.

| Pasta | O que é |
|---|---|
| `godot/` | o laboratório: um teste de uso para cada plugin da Godot avaliado, sempre num projeto separado do jogo |
| `unreal/` | o projeto de partida da versão de PC: configuração, importador e montador da cidade ([guia](unreal/README.md)) |

## Projeto da Unreal

```bash
python3 tools/studio/ucs.py projeto unreal D:/UCS_PC
```

cria o projeto naquela pasta, fora daqui, e leva o pacote de recursos. De novo, atualiza só os scripts e o pacote.

```bash
python3 tools/studio/ucs.py projeto-ensaiar unreal
```

roda os scripts com o pacote de verdade num editor simulado (`unreal/ensaio/`). Rode depois de mudar um deles.

## Laboratório da Godot

```bash
python3 tools/studio/ucs.py laboratorio
```

lista os plugins. Com o nome de um (ou `todos`), baixa a versão avaliada, confere que é o mesmo código, monta o projeto em
`build/laboratorio/<id>` e roda o teste.

| Arquivo | Papel |
|---|---|
| `godot/plugins.json` | o que baixar, a soma que prova que é o código avaliado e como cada plugin se liga |
| `godot/lab.gd` | a base dos testes: conta verificações, diz os nomes que o plugin traz, fotografa |
| `godot/<id>/teste.gd` | o teste de uso, com conteúdo do UCS |

Como usar, plugin por plugin: [Ecossistema de ferramentas](../Documentation/TOOLS_ECOSYSTEM.md#o-laboratório-da-godot).
