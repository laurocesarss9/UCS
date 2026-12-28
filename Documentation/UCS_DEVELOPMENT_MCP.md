# UCS Development MCP

O servidor do projeto: deixa o Claude Code consultar fases, tarefas, mapa, recursos, dependências e defeitos, registrar
um lugar ou um defeito, validar, testar no jogo e gerar relatório, sem sair da conversa. Não tem dado próprio: cada
resposta sai dos documentos, do registro e dos arquivos do jogo, na hora.

## 1. Ligar

Ele já vem no `.mcp.json` da raiz. Abra o `claude` nesta pasta e aceite o servidor `ucs`; o passo a passo, com o caso do
Windows e o da nuvem, está em [Conectores MCP](MCP_INTEGRATIONS.md#2-como-ligar). Depois, é só conversar: "o que falta
na fase 4?", "tem hospital perto do porto?", "registra este defeito".

Sem MCP, num agente ou num script, as mesmas ferramentas pelo terminal:

```bash
python3 tools/studio/ucs.py chamar
```

lista todas, e `chamar <nome> campo=valor` usa uma. A resposta é igual.

## 2. As ferramentas

<!-- gerado: mcp_ferramentas -->
| Ferramenta | O que faz | Campos | Muda | Pergunta antes |
|---|---|---|---|---|
| `estado` | Onde o projeto está, em dez linhas: versão, ramo, o que falta, a próxima tarefa, defeitos abertos e conferência. | — | nada | não |
| `fases` | As fases do roteiro: versão, situação e quantas tarefas cada uma já fechou. Com `fase`, as tarefas dela. | `fase` | nada | não |
| `tarefas` | Tarefas do roadmap, na ordem de prioridade. Com `id`, a ordem de serviço inteira: arquivos, donos, testes e critérios. | `id`, `estado`, `responsavel`, `texto` | nada | não |
| `buscar_lugar` | Procura lugares do mapa e lojas das fachadas por nome, tipo, bairro ou distância de um ponto. Diz ID, bairro e posição em metros. | `texto`, `tipo`, `bairro`, `x`, `z`, `raio` | nada | não |
| `conferir_lugar` | Diz se um lugar novo cabe no mapa e mostra a linha que entraria, sem gravar. Use antes de registrar_lugar. | `id`, `nome`, `x`, `z`, `tipo`, `no_mapa` | nada | não |
| `registrar_lugar` | Grava no mapa do jogo um lugar novo, já visto com conferir_lugar, e guarda antes uma cópia do arquivo. Não muda nem apaga lugar que existe. | `id`, `nome`, `x`, `z`, `tipo`, `no_mapa` | o projeto | sempre |
| `recursos` | Modelos, texturas, materiais, sons e animações. Com `id`, a ficha: origem, licença, medidas, do que precisa e quem usa. | `id`, `texto`, `categoria`, `estado` | nada | não |
| `dependencias` | De quem um sistema, tarefa, recurso ou arquivo depende, quem depende dele e que testes rodar. Sem `alvo`, confere todas e diz o que quebrou. | `alvo` | nada | não |
| `defeitos` | Os defeitos do jogo, do mais grave para o menos. Com `id`, o registro inteiro. | `id`, `estado`, `sistema`, `gravidade` | nada | não |
| `registrar_defeito` | Registra um defeito do jogo ou, com `id`, completa ou muda o estado de um que já existe. Um novo precisa de o_que, repetir, esperado, gravidade e sistema. | `o_que`, `repetir`, `esperado`, `gravidade`, `sistema`, `desde`, `causa`, `teste`, `id`, `estado` | o projeto | sim |
| `validar` | Confere registro, IDs, números, recursos, documentos, comandos e estrutura do código, em segundos, sem abrir o jogo. | `assuntos`, `avisos` | nada | não |
| `testar` | Abre o Godot sem janela e roda uma prova: `compilar` (todos os scripts), `dados` (o validador), um teste de tests/ ou uma etapa da bateria. Leva de segundos a minutos. | `nome`, `casos`, `limite` | só `build/` | sim |
| `relatorio` | Escreve um relatório em build/estudio/ e devolve só o resumo e o caminho. `projeto`: tudo o que se sabe. `mudancas`: o que mudou, de quem é e o que testar. | `tipo`, `desde` | só `build/` | não |
<!-- fim -->

*Pergunta antes* é a regra que está em `.claude/settings.json`, e só vale depois que você diz ao Claude Code que confia
na pasta; antes disso, ele pergunta em todas. Só lê e não pergunta: pode chamar à vontade, e várias juntas.

## 3. De onde vem cada resposta

| O que se pediu ao servidor | Ferramenta | De onde sai |
|---|---|---|
| estado do projeto | `estado` | [sistemas](registry/systems.json), [GDD](GDD.md), [roteiro](DEVELOPMENT_ROADMAP.md), Git e a conferência |
| progresso das fases | `fases` | [roteiro](DEVELOPMENT_ROADMAP.md) |
| estabelecimentos e pontos de interesse | `buscar_lugar` | `pois` de `data/world/*.json`; as lojas, das camadas de `ucs recursos-mapa camadas` |
| novos locais no mapa | `conferir_lugar`, `registrar_lugar` | escreve em `pois`, no arquivo da região |
| recursos | `recursos` | [biblioteca](../library/README.md) |
| dependências | `dependencias` | registro de sistemas, código, roteiro, biblioteca e [ferramentas](registry/tools.json) |
| tarefas | `tarefas` | [roteiro](DEVELOPMENT_ROADMAP.md) e as ordens de serviço de `ucs tarefa` |
| defeitos | `defeitos`, `registrar_defeito` | [registry/bugs.json](registry/bugs.json) |
| validações | `validar`, `testar` | `ucs conferir` e os testes do jogo |
| relatórios | `relatorio` | tudo acima; escreve em `build/estudio/` |

O registro de defeitos é o único arquivo que nasceu com o servidor: antes eles ficavam só na conversa e no commit.

## 4. Na prática

**Pôr um lugar no mapa.** Primeiro, o que já há em volta; depois a prévia; só então a gravação:

```bash
python3 tools/studio/ucs.py chamar buscar_lugar x=128 z=-268 raio=120
```

```bash
python3 tools/studio/ucs.py chamar conferir_lugar id=padaria_princesa nome="Padaria Princesa" x=128 z=-268 tipo=shop
```

```
nada foi gravado. Entraria em data/world/rio_fase1.json, no fim de `pois`:
  {"id": "padaria_princesa", "name": "Padaria Princesa", "pos": [128, -268], "icon": "shop"}
bairro: sabia
```

`registrar_lugar`, com os mesmos campos, grava essa linha e mais nada, guarda antes uma cópia do arquivo e refaz a lista
de IDs. Recusa ID que já existiu, nome repetido e ponto fora do mapa; avisa quando cai na água, dentro de um prédio ou a
menos de 8 m de outro lugar. Ele põe o **ponto no mapa**; prédio, loja e rua são trabalho da Skill `/level-designer`.

**Registrar um defeito.** Cinco campos: o que acontece, como repetir, o que se esperava, a gravidade e o sistema.

```bash
python3 tools/studio/ucs.py chamar registrar_defeito sistema=jogo.parceiro gravidade=feio \
  o_que="o carona atravessa a porta na ladeira" \
  repetir="plantão, Rua da Bica, descer com Pacheco (3 de 3)" \
  esperado="Pacheco abre a porta e desce"
```

Ganha um número, `BUG-001`. Consertou: `registrar_defeito id=BUG-001 estado=consertado teste="partner_test _ladeira"`.
Sem o teste que o segura, o conserto não é aceito. Defeito não se apaga: o que não era defeito vira *descartado*, com o
motivo.

**Antes de mexer num arquivo.** `dependencias alvo=src/core/util.gd` diz de quem ele é, que sistemas sentem e que testes
rodar; `testar nome=dados` e `validar` conferem depois.

## 5. Como ele se comporta

- **Curto.** Até 15 linhas de lista e 6.000 letras. Passou, ele diz quanto faltou: use um filtro ou o `id`.
- **Erro ensina.** Campo errado volta com os nomes e valores certos. *Reprovou* não é erro: `validar` e `testar`
  respondem o que falhou.
- **Quatro chamadas ao mesmo tempo**; jogos abertos, no máximo três, na mesma fila dos comandos `ucs`.
- **Teste demorado.** Um teste para depois de 10 minutos, ou de até 25 com `limite`. A bateria inteira é pelo terminal:
  `ucs bateria`. Depois de dois minutos o Claude Code segue a conversa e traz o resultado quando ele chegar.
- **Desistir fecha tudo.** `Esc`, fechar a conversa ou o programa cair: o jogo que ele abriu fecha junto.
- **Cópia antes de escrever**, em `build/estudio/copias/`. A resposta diz o nome dela.

## 6. Agentes e worktrees

- A trava das áreas vale aqui: um agente só registra lugar ou defeito se o arquivo é da área dele, ou com autorização.
- Dentro de uma worktree o servidor é recusado: ele atende a pasta em que a conversa abriu. Lá, `ucs chamar`.

## 7. Acrescentar uma ferramenta

1. O dado já tem módulo em `tools/studio/`? Use-o. Não tem? Ele nasce no módulo, com teste; aqui só entra a porta.
2. Em `tools/studio/servicos.py`, uma função com `@ferramenta(título, descrição, campos)`. O que ela imprime é a
   resposta.

   ```python
   @ferramenta("Donos dos arquivos", "De que agente é cada arquivo.", {"arquivo": texto("caminho", pede=True)})
   def dono(arquivo):
       print(areas.atuais().dono(arquivo))
   ```

3. Descrição para quem vai escolher: o que responde e quando usar, com as palavras que alguém diria. Até 1.500 letras
   com os campos.
4. Escreve no projeto? `so_le=False` e `muda=<função que diz o arquivo>`: é por ela que a trava decide. Mostrar antes e
   gravar são duas ferramentas, para que liberar uma não libere a outra. A escrita passa por `base.trocar`, que guarda a
   cópia.
5. Só lê e é barata? Ponha `mcp__ucs__<nome>` em `allow`, no `.claude/settings.json`. Escreve? Nunca: a conferência
   reprova.
6. Um caso em `tools/studio/teste_estudio.py`, classe `Servicos`, e `ucs gerar`, que refaz a tabela da seção 2.

## 8. Se der errado

| Sintoma | Veja |
|---|---|
| o `ucs` não aparece em `/mcp` | o `claude` abriu em outra pasta, ou numa sessão na nuvem com mais de um repositório |
| *pending approval* | falta aceitar: abra o `claude` nesta pasta. Recusou sem querer? `claude mcp reset-project-choices` |
| *failed to connect* | o comando do Python: `python3 --version`. No Windows, a variável `UCS_PYTHON` |
| "não achei o Godot", ou o teste não abre | `ucs instalar-godot` e `ucs importar`: [Preparar a máquina](TESTING_GUIDE.md#10-preparar-a-máquina) |
| responde coisa velha | não responde: lê na hora. Confira se é a pasta certa, com `estado`: ele diz o ramo e o último commit |
| `[cortado: ...]` no fim | a resposta passou do tamanho: peça com `id` ou com filtro |
| "defeito na ferramenta" | é nosso: a mesma chamada por `ucs chamar` mostra o erro inteiro |

## 9. Os testes

```bash
python3 tools/studio/teste_estudio.py Lugares Defeitos Servicos ServidorMcp
```

leva segundos. Liga o servidor de verdade e conversa com ele nas duas gerações do protocolo; manda pedido torto; desiste
no meio e confere que nada ficou aberto; registra lugar e defeito numa cópia, nunca no projeto. O que foi provado fora
daí, com o Claude Code e com o cliente oficial, está na [ficha](MCP_INTEGRATIONS.md#ucs-development-mcp).
