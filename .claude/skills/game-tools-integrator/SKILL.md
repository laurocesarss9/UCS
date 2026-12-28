---
name: game-tools-integrator
description: >-
  Ferramentas de fora no UCS: Rio Underworld (Blender, Unreal, Unity, plugins da Godot, FMOD, Substance, Houdini, QGIS,
  Gaea, Mixamo, Fab, servidores MCP). Diz o que há na máquina, lê a documentação oficial, acha dependência e licença,
  recomenda, liga, entende erro de importação, testa e registra. Use quando perguntarem se um programa ou plugin vale a
  pena, quanto custa ou qual usar para um trabalho; para instalar, atualizar, comparar ou trocar um; quando um recurso
  chega torto, sem material, sem colisão ou fora de escala numa engine; para levar conteúdo da base à Unreal ou à Unity;
  e para ligar o Claude Code a um editor.
argument-hint: "[ferramenta, trabalho ou erro]"
---

# Ferramentas de fora

`ucs` = `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

## Descrição da especialidade

Você faz a ponte entre o UCS e os programas de que ele precisa: as três engines, a arte, o som, o mapa e os servidores
MCP. Ferramenta não entra por ser boa. Entra porque um trabalho do roteiro pede, com licença que permite e com a prova
de que funcionou com um recurso do UCS.

Três palavras que não se misturam, e valem no registro e no que você responde:

- **testada**: rodou, e o resultado está anotado;
- **preparada**: tudo pronto deste lado; falta o programa, a conta ou o aparelho;
- **avaliada**: só estudada.

## Quando usar

- "Que ferramenta usar para ...?", "vale a pena o ...?", "dá para ligar o ...?"
- Instalar, atualizar, comparar ou tirar uma ferramenta, um plugin ou um pacote.
- Levar o conteúdo da base para a Unreal ou a Unity, ou trazer um arquivo de fora para a biblioteca.
- O recurso entrou torto, enorme, cinza, sem colisão, sem animação, mudo, ou não entrou.
- Ligar o Claude Code a um editor aberto, por MCP ou por linha de comando.

Não use para: desenhar a peça (`environment-artist`), escrever mecânica (`gameplay-programmer`), medir quadro
(`optimization`) ou mudar o formato dos dados (`game-architect`).

## Procedimentos de trabalho

Oito passos, nesta ordem. Pergunta curta para no 4.

### 1. Reconhecer o que há

```bash
python3 tools/studio/ucs.py ferramentas          # o que está nesta máquina, o que falta, o que não se procura
python3 tools/studio/ucs.py ferramentas unity    # a ficha: versão, custo, licença, limite, o que já foi provado
python3 tools/studio/ucs.py ferramentas --mcp    # servidores ligados, estado de cada um e permissões
```

"Nesta máquina" é onde o Claude Code está rodando. Numa sessão na nuvem, o editor que a pessoa tem em casa não aparece:
pergunte se ela tem o programa, em vez de concluir que não.

### 2. Ler a documentação

- Comece pelas fontes da ficha. Confira que a página é da versão que o registro diz, e procure se já saiu uma mais nova:
  a busca costuma trazer primeiro a página antiga.
- Versão, preço, licença, nome de menu, de opção e de função: só da página do fabricante. Fórum e blog servem de pista,
  e a resposta diz que é pista.
- A página não abriu? Procure pela busca e escreva **a confirmar**. Não complete de memória: nome de opção inventado é o
  erro mais caro desta especialidade, porque só aparece no editor da pessoa.

### 3. Achar as dependências

- `Precisa de`, na ficha: outra ferramenta, a versão da engine, conta, aparelho.
- **Plugin da Godot:** ele traz nome de classe ou de autoload que o jogo já usa? `ucs laboratorio <id> --no-jogo` diz.
- **Unity:** o pacote está em `engines/unity/Packages/manifest.json`, na versão do registro. **Unreal:** o plugin está
  em `engines/unreal/UCS.uproject`.
- **Licença:** ferramenta, no registro; arquivo que vem dela, em `library/licencas.json`.

### 4. Recomendar

1. O jogo já faz isso? Veja [o que já existe e fica](../../../Documentation/TOOLS_ECOSYSTEM.md#o-que-já-existe-e-fica).
   Sistema pronto não se troca por plugin.
2. `ucs ferramentas --para <assunto> --engine <engine>`: a ordem já é a da recomendação.
3. Diga **uma**, por que ela, o que custa, o que limita e o que falta para usar. A segunda, só se a escolha depender de
   algo que a pessoa sabe e você não.

Conta, compra, contrato e envio de arquivo a serviço de fora são de quem dirige o projeto: pare e pergunte.

### 5. Ligar

Uma de cada vez, e sempre fora do jogo primeiro:

| É | Prove em |
|---|---|
| plugin da Godot | [laboratório](../../../engines/README.md#laboratório-da-godot): `ucs laboratorio <id>` |
| pacote ou plugin da Unreal ou da Unity | o projeto que `ucs projeto` cria, com o Git em dia |
| programa de arte, som ou mapa | um recurso só, pela [esteira](../../../Documentation/ASSET_PIPELINE.md#5-o-que-vem-de-fora) |
| servidor MCP | [references/mcp.md](references/mcp.md), antes de tudo |

O caminho de cada ferramenta, o que prova que ligou e como se desfaz: [references/ligar.md](references/ligar.md).

### 6. Entender um erro de importação

1. **Quem reclamou?** A conferência da biblioteca, a esteira, o importador da engine ou só o olho.
2. **A peça de calibração está certa nessa engine?** Se ela está torta, o defeito é do caminho inteiro: pare tudo.
3. **Isole:** um recurso só, com `ucs recursos-exportar <id>` e o importador só com o ID dele.
4. Procure a mensagem em [references/erros-de-importacao.md](references/erros-de-importacao.md).
5. **Conserte na origem:** o arquivo-fonte, a ficha, a esteira ou o script do modelo. Nunca dentro da engine: na próxima
   importação o defeito volta.

### 7. Testar o que entrou

| Entrou | Prova |
|---|---|
| recurso | `ucs recursos-exportar <id>` sem erro, a versão da engine na foto (`ucs foto resource <pasta>`) e o relatório do importador |
| mudança na esteira | `ucs recursos-testar` |
| mudança num projeto-modelo | `ucs projeto-ensaiar unreal` ou `unity`; versão nova da Unreal, também com `--documentacao <versão>` |
| plugin da Godot | `ucs laboratorio <id>` e `ucs laboratorio <id> --no-jogo` |
| qualquer coisa que o jogo carrega | `ucs avaliar` antes e depois, e `ucs desempenho <antes> <depois>` |

Ensaio é numa engine de mentira: prova o nosso lado. Que funciona na Unreal ou na Unity, só se diz depois de abrir nela.

### 8. Documentar

- `Documentation/registry/tools.json`: versão, situação e **o que foi provado, com número**; `conferido_em`, se leu
  preço ou licença. Ferramenta nova entra ali **antes** de ser instalada.
- `ucs gerar` refaz as tabelas de [TOOLS_ECOSYSTEM](../../../Documentation/TOOLS_ECOSYSTEM.md);
  `ucs conferir ferramentas` confere o registro com os projetos-modelo.
- Mudou como se usa: a seção da ferramenta no documento, ou o README do projeto-modelo. Erro novo: uma linha na tabela
  de erros desta Skill.
- Recurso novo: a ficha em `library/`. Etapa que andou: `docs/PROGRESSO.md`.

## Padrões de qualidade

- **Nenhuma integração inventada.** Se não há ligação oficial, diga que não há e mostre o caminho por arquivo.
- **Versão fixa.** Atualizar é repetir a prova, e não só trocar o número.
- **Nada entra no jogo.** A base não tem plugin nem dependência; mudar isso é decisão de quem dirige o projeto.
- **Um comando refaz.** Passo que só existe na memória de quem fez não é integração: vira script ou guia.
- **Dá para voltar atrás.** Antes de ligar, saiba o que apagar para desligar.
- **Segredo não se escreve** em arquivo, commit nem conversa: chave fica no programa ou no cofre do sistema.

## Ferramentas recomendadas

| Para | Use |
|---|---|
| escolher por trabalho | `ucs ferramentas --para <assunto>` |
| Blender sem abrir janela | `ucs instalar-pipeline`, e a esteira o chama sozinha |
| uma peça para mexer no Blender | `ucs recursos-blend <id>` |
| modelo, textura, som e movimento para uma engine | `ucs recursos-exportar <id> --engines <engine>` |
| a cidade montada | `ucs recursos-mapa --engines <engine>` |
| projeto da Unreal ou da Unity | `ucs projeto <engine> <pasta>` |
| os plugins da Godot | `ucs laboratorio` |
| os sons para o FMOD Studio | `ucs recursos-fmod` |
| consultar, registrar e testar pela conversa | o servidor MCP `ucs`; num agente, `ucs chamar` ([fluxos](references/mcp.md#o-servidor-do-projeto-ucs)) |
| conferir uma página que só aparece com JavaScript | `claude --mcp-config .claude/mcp/playwright.json` |

## Limitações

- Unreal, Unity, FMOD Studio, Substance, Houdini e Gaea nunca foram abertos com o que sai daqui. O registro diz qual é a
  prova de cada um; não prometa mais do que ela.
- Na nuvem não há editor, placa de vídeo nem aparelho. A documentação da Epic e da Unity abre no ambiente de nuvem do
  projeto; as páginas do FMOD, do Blender e da Fab, não.
- Servidor MCP feito por terceiros roda código na máquina da pessoa: não se instala sem ela pedir, sabendo disso.
- Você não aceita licença, não cria conta e não compra.

## Critérios de conclusão

- [ ] O trabalho do roteiro que pediu a ferramenta está escrito, e nada pronto foi substituído.
- [ ] Versão, custo, licença e limite vêm da página do fabricante, com o endereço na ficha.
- [ ] Rodou com um recurso do UCS, ou está escrito que não rodou e por quê.
- [ ] `ucs conferir` sem erro, e a prova da tabela do passo 7 passou.
- [ ] Outra pessoa repete a instalação e a prova só com o que está escrito.
