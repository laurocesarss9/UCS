# As engines

O que é de uma engine só e não faz parte do jogo. O `.gdignore` daqui impede a Godot de importar esta pasta: não o
apague.

| Pasta | O que é |
|---|---|
| `godot/` | o laboratório: um teste de uso para cada plugin da Godot avaliado, sempre num projeto separado do jogo |
| `unreal/` | o projeto de partida da versão de PC: configuração, importador e montador da cidade ([guia](unreal/README.md)) |
| `unity/` | o projeto de partida da versão de celular: o mesmo, mais o que roda no jogo ([guia](unity/README.md)) |

## Projetos da Unreal e da Unity

```bash
python3 tools/studio/ucs.py projeto unreal D:/UCS_PC
```

```bash
python3 tools/studio/ucs.py projeto unity D:/UCS_Celular
```

criam o projeto naquela pasta, fora daqui, e levam o pacote de recursos. De novo, atualizam só os scripts e o pacote.

```bash
python3 tools/studio/ucs.py projeto-ensaiar
```

roda os scripts das duas com o pacote de verdade, numa engine simulada (`unreal/ensaio/`, `unity/ensaio/`). Rode depois
de mudar um deles. Os da Unity precisam do SDK do .NET 8. O `leitores.py` lê os modelos de volta para os dois ensaios.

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
