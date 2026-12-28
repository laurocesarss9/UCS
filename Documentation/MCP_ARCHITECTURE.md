# Arquitetura dos conectores

Como o Claude Code, os conectores MCP e as ferramentas do projeto se encaixam, o que cada peça sabe, quanto custa na
conversa e como se acrescenta uma. O que há hoje e como se liga está em [Conectores MCP](MCP_INTEGRATIONS.md).

## 1. O desenho

```
quem desenvolve
   │
Claude Code ── o que passa e o que pergunta: .claude/settings.json ── quem mexe em quê: tools/studio/guarda.py
   │
   ├─ em toda conversa ........ .mcp.json ─────────── ucs: processo local, sem porta de rede
   │                                                   └─ servidor.py → ucs.py chamar → servicos.py
   │                                                        └─ registry/ · data/ · library/ · documentos · Godot
   ├─ a pedido ................ .claude/mcp/*.json ── Playwright: processo local  ·  Context7: https
   │                                                   Blender: processo local → o Blender aberto, em 127.0.0.1
   │
   ├─ no projeto da engine .... o .mcp.json de lá ─── o editor aberto, em 127.0.0.1
   │
   └─ no terminal ............. sem conector ──────── git, gh, ucs, Blender sem janela, ffmpeg, GDAL
```

Os agentes do estúdio (`ucs-*`) entram pelo terminal: a lista de ferramentas deles não tem MCP. `ucs chamar` lhes dá as
mesmas respostas, com a mesma trava.

## 2. Três lugares, e por quê

| Lugar | Entra | O que vai ali | Motivo |
|---|---|---|---|
| `.mcp.json`, na raiz | em toda conversa | só o `ucs` | é o único útil em qualquer assunto do projeto, e pesa pouco |
| `.claude/mcp/<nome>.json` | com `claude --mcp-config` | o que serve a um trabalho por vez | cada conector ligado ocupa a conversa inteira, use-se ou não |
| `.mcp.json` do projeto da engine | ao abrir o Claude lá | o do editor daquela engine | só responde com o editor aberto, que não está na base |

O terminal vem antes dos três. Se um comando já faz, conector não entra.

## 3. O servidor do projeto por dentro

São duas camadas em cima do que já existia. Nenhuma guarda dado: cada resposta sai dos arquivos como estão na hora.

| Peça | Sabe | Não sabe |
|---|---|---|
| `tools/studio/servidor.py` | o protocolo: abrir, listar, chamar, cancelar | o que as ferramentas fazem |
| `tools/studio/servicos.py` | o que cada ferramenta pede, responde e pode mudar | que existe um protocolo |
| `registro`, `lugares`, `defeitos`, `recursos`, `portao`, `conferencia`, `godot`, em `tools/studio/` | ler e escrever cada parte do projeto | quem está perguntando |

**A vida de uma chamada**

1. O Claude Code confere a permissão e chama a trava, que olha que arquivo a ferramenta vai mudar.
2. O servidor recebe o pedido e abre um processo novo: `ucs.py chamar <nome> --json`, com os campos pela entrada.
3. `servicos.py` confere os campos. Errado, volta a frase que ensina a corrigir; certo, chama o módulo de sempre.
4. O que a função imprime é a resposta, cortada no tamanho máximo. O código de saída diz se deu certo.
5. O servidor devolve o texto ao Claude. Enquanto isso, outras chamadas correm ao lado; as que abrem o jogo esperam a
   vaga comum a todos os comandos `ucs`.

A entrada do processo fica aberta até o fim, e fechá-la é a ordem de parar. Por isso desistir, fechar a conversa ou o
servidor morrer dão no mesmo: a ferramenta para como num Ctrl+C e fecha o jogo que tiver aberto.

**O protocolo.** Fala as duas gerações do MCP. A nova (2026-07-28) manda a versão em cada pedido; a anterior abre a
conversa com `initialize`. Cada resposta sai na geração do pedido, e o mesmo servidor serve a programas novos e antigos.

## 4. Economia

O que pesa numa conversa não é o conector configurado, é o que ele põe nela. O Claude Code carrega no começo só o nome
das ferramentas e a apresentação do servidor; a descrição de uma vem quando ele precisa dela.

Medido em 28/12/2026, com o Claude Code 2.1.358, abrindo uma conversa nesta pasta:

| O quê | Tokens |
|---|---|
| `ucs` ligado, sem uso | cerca de 520 |
| Playwright ligado junto, sem uso | mais 450 |
| Context7 ligado junto, sem uso | mais 620 |
| Blender ligado junto, sem uso | mais 2.000 |
| carregar a descrição de uma ferramenta do `ucs` | cerca de 200 |
| a resposta de `estado` | cerca de 430 |
| carregar três ferramentas do Playwright | cerca de 900 |

O que mantém a conta baixa, e quem cobra:

- A apresentação do servidor tem até 900 letras, e a declaração de cada ferramenta, até 1.500: `teste_estudio.py`.
- Resposta curta: lista de até 15 linhas e 6.000 letras no total. Passou, a resposta diz o que falta e que filtro usar.
- Documento comprido vai para arquivo: `relatorio` escreve em `build/estudio/` e devolve o resumo e o caminho.
- Um fluxo de trabalho se ensina na Skill, que só entra quando o assunto é o dela, e não na descrição da ferramenta.
- Há servidor que pede para entrar inteiro, como o Context7: seriam uns 2.500 tokens. O `alwaysLoad: false` no arquivo
  dele deixa as ferramentas para a hora do uso.
- Conector que não está em uso não fica ligado. Para medir o peso de um: `/context`, com ele e sem ele.

## 5. Onde mora cada coisa

| O quê | Onde |
|---|---|
| que conectores existem, com ficha | `Documentation/registry/tools.json`, grupo `mcp` |
| como cada um liga | `.mcp.json`, `.claude/mcp/`, `engines/unreal/.mcp.json` |
| o que passa sem perguntar, o que sempre pergunta, a trava | `.claude/settings.json` |
| estado dos servidores e conferência dos arquivos | `tools/studio/mcps.py`: `ucs ferramentas --mcp`, `ucs conferir ferramentas` |
| os fluxos de trabalho | a Skill `game-tools-integrator`, em [references/mcp.md](../.claude/skills/game-tools-integrator/references/mcp.md) |
| os defeitos do jogo | [registry/bugs.json](registry/bugs.json) |

## 6. Acrescentar um conector

1. Passe pelas oito perguntas de [Antes de aceitar um conector](CONNECTOR_SECURITY.md#5-antes-de-aceitar-um-conector).
2. Escreva a ficha em `tools.json`, com `situacao` *avaliada*: origem, versão, licença, o que precisa, o que alcança.
3. Crie `.claude/mcp/<nome>.json`, com a versão fixa e sem senha, e aponte para ele em `config`, na ficha. Ferramenta
   que roda qualquer código na máquina vai em `roda_codigo`, na ficha, e em `ask`, em `.claude/settings.json`.
4. `ucs conferir ferramentas` até passar.
5. Ligue numa conversa à parte (`claude --mcp-config`), dê uma ordem que só lê e depois uma que faz. Meça o peso.
6. Só agora `situacao` vira *testada*, com o que se viu em `prova`. `ucs gerar` refaz as tabelas.
7. O fluxo de trabalho entra na Skill. Não funcionou? A ficha fica, com o motivo: poupa a próxima tentativa.

Ferramenta nova no servidor do projeto é outro caminho: [UCS Development
MCP](UCS_DEVELOPMENT_MCP.md#7-acrescentar-uma-ferramenta).

## 7. Escolhas

As decisões estão em [Decisões registradas](TECHNICAL_DESIGN.md#9-decisões-registradas), D-19 a D-21. O que foi pensado
e ficou de fora:

| Alternativa | Por que não |
|---|---|
| usar o SDK oficial em Python | seria a primeira dependência do estúdio, para trocar 260 linhas; a compatibilidade se prova com o próprio SDK |
| guardar as respostas na memória do servidor | o projeto muda durante a conversa; ler de novo custa um segundo e nunca mente |
| deixar todos ligados e confiar no carregamento sob demanda | nome e apresentação entram sempre, e mais nomes confundem a escolha |
| um servidor na rede, para várias pessoas | pediria senha, porta e cuidado; o Git já leva o projeto a cada um |
| uma ferramenta que roda qualquer comando `ucs` | liberar uma leitura liberaria tudo; separadas, cada uma tem a sua permissão |
