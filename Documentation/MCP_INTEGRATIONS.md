# Conectores MCP

Que programas o Claude Code alcança no UCS, em que pé está cada ligação e como se liga uma. MCP é o protocolo pelo qual
o Claude usa outro programa como ferramenta da conversa. O registro é [registry/tools.json](registry/tools.json), grupo
`mcp`; as tabelas daqui saem dele.

| Quero | Leia |
|---|---|
| usar o servidor do projeto: fases, tarefas, mapa, recursos, defeitos, testes | [UCS Development MCP](UCS_DEVELOPMENT_MCP.md) |
| saber o que um conector pode fazer na minha máquina | [Segurança dos conectores](CONNECTOR_SECURITY.md) |
| entender como as peças se encaixam, ou acrescentar uma | [Arquitetura dos conectores](MCP_ARCHITECTURE.md) |
| que o Claude escolha, ligue e confira comigo | a Skill `/game-tools-integrator` |

## 1. O que há

<!-- gerado: mcp_conectores -->
| Conector | Para quê | Situação | Como entra |
|---|---|---|---|
| **UCS Development MCP** | O Claude consulta fases, tarefas, mapa, recursos, dependências e defeitos, registra, valida e testa sem sair da conversa. | testada | em toda conversa nesta pasta |
| **Plugin da Unity para o Claude Code** | Os guias da própria Unity e o comando `unity`, que abre, testa e monta o projeto e mexe no editor aberto. | preparada | na pasta do projeto da engine |
| **Playwright MCP** | O Claude abre uma página num navegador, lê, clica e confere o resultado. | testada | a pedido: `claude --mcp-config .claude/mcp/playwright.json` |
| **Context7** | Documentação de bibliotecas, na versão pedida, para o Claude não inventar função que não existe. | preparada | a pedido: `claude --mcp-config .claude/mcp/context7.json` |
| **GitHub MCP** | Tarefas, pedidos de revisão e código do GitHub como ferramentas. | de fora | não entra |
| **Blender MCP (Blender Lab)** | O Claude olha e muda a cena aberta no Blender, com o manual e a referência de Python dele à mão. | testada | a pedido: `claude --mcp-config .claude/mcp/blender.json` |
| **MCP para Godot** | Abrir cena e rodar o projeto pelo Claude. | de fora | não entra |
| **Unreal MCP e o plugin da Epic** | O Claude cria e muda coisas no editor aberto. | preparada | na pasta do projeto da engine |
| **MCP para Houdini, Substance, Cesium, QGIS, FMOD e Wwise** | Nenhum que justifique o risco. | de fora | não entra |
<!-- fim -->

*Testada* é a que ligou e trabalhou numa sessão de verdade. *Preparada* tem tudo pronto deste lado e espera o programa
ou uma conta. *Avaliada* só foi estudada. Arquivo de configuração escrito não conta como prova.

## 2. Como ligar

### O do projeto, uma vez por máquina

1. Tenha o Python 3.9 ou mais novo e o git. No Windows, se `python3` não existir, diga qual é o comando:

   ```bash
   setx UCS_PYTHON python
   ```

   e abra outro terminal.
2. Abra o `claude` na pasta do projeto, diga que confia nela e aceite o servidor `ucs`. Ele pergunta uma vez só.
3. Confira: `/mcp` mostra o `ucs` ligado, e "em que pé está o projeto?" responde pelas ferramentas dele.

Numa sessão na nuvem aberta só com este repositório, ele entra sozinho. Com dois ou mais, o Claude Code não lê o
`.mcp.json` de nenhum: use as mesmas ferramentas por `ucs chamar`.

### Os que entram a pedido

Valem só para a conversa que os chamou:

```bash
claude --mcp-config .claude/mcp/playwright.json
```

Dois juntos: `claude --mcp-config .claude/mcp/playwright.json .claude/mcp/context7.json`. Só um, sem nem o do projeto:
acrescente `--strict-mcp-config`.

O **Context7** pede uma conta grátis. No computador, uma vez só: dentro da conversa, `/mcp`, `context7`,
*Authenticate*, e aceite no navegador. Numa sessão na nuvem: a chave da conta, nos segredos de rede do ambiente, para
`mcp.context7.com`. Ela se cria em `context7.com/dashboard` e começa com `ctx7sk`; se a resposta for *Invalid API key*,
o que está guardado não é ela.

### O Blender, uma vez por computador

1. Tenha o Blender 5.1 ou mais novo e o `uv`, que baixa e roda o servidor. No Windows:

   ```bash
   winget install --id=astral-sh.uv -e
   ```

   e abra outro terminal.
2. No Blender, em *Edit* → *Preferences*: em *System*, ligue *Allow Online Access*; em *Get Extensions*, abra
   *Repositories*, clique em `+`, *Add Remote Repository*, e ponha `https://lab.blender.org/`. Procure o complemento
   *MCP*, instale e ligue.
3. Abra no Blender **uma cópia** do arquivo em que vai trabalhar, e depois a conversa:

   ```bash
   claude --mcp-config .claude/mcp/blender.json
   ```

4. Confira: "liste os objetos da cena" responde com os seus. Cada código que o Claude for rodar ali aparece na tela e
   espera o seu sim.

A primeira vez baixa uns 22 MB, e o Claude Code espera 30 segundos. Numa internet lenta, dê mais tempo: no Windows,
`setx MCP_TIMEOUT 120000` e outro terminal; nos outros, `MCP_TIMEOUT=120000` antes do comando. Acabou? Desligue o
complemento: enquanto está ligado, qualquer programa deste computador pode mandar código ao Blender.

### As engines

O conector de uma engine mora no projeto dela, que `ucs projeto <engine> <pasta>` cria, e só responde com o editor
aberto no mesmo computador. Passo a passo: [Unreal](../engines/unreal/README.md#8-claude-dentro-do-editor) e
[Unity](../engines/unity/README.md#8-claude-trabalhando-no-projeto).

### Ver o que está ligado, e desligar

```bash
python3 tools/studio/ucs.py ferramentas --mcp
```

mostra cada servidor, se responde, o que falta e o que o Claude faz com ele sem perguntar; com `--pasta`, os de outro
projeto. Para desligar um, `/mcp` dentro da conversa. Para tirar um do projeto, apague o arquivo dele e mude a ficha no
registro: `ucs conferir ferramentas` reprova um sem o outro.

## 3. A ficha de cada um

<!-- gerado: mcp_fichas -->
### UCS Development MCP

| Ficha | `mcp_ucs` |
|---|---|
| **Para quê** | O Claude consulta fases, tarefas, mapa, recursos, dependências e defeitos, registra, valida e testa sem sair da conversa. |
| **Versão** | 1.0.0; fala o protocolo 2026-07-28, 2025-11-25 e 2025-06-18 |
| **Origem** | Este projeto: `tools/studio/servidor.py` (o protocolo) e `tools/studio/servicos.py` (as ferramentas). Fontes: [modelcontextprotocol.io](https://modelcontextprotocol.io/specification/2026-07-28/changelog), [code.claude.com](https://code.claude.com/docs/en/mcp) |
| **Licença e custo** | a deste projeto; grátis |
| **Precisa de** | Python 3.9 ou mais novo e git; para rodar testes, o Godot |
| **O que alcança** | Só esta pasta, sem rede e sem senha. As que leem não perguntam; pôr um lugar no mapa pergunta sempre. Não há ferramenta que apague. |
| **Como ligar e usar** | Já vem no `.mcp.json` da raiz: abra o `claude` nesta pasta e aceite o servidor `ucs`. Sem MCP, as mesmas ferramentas: `ucs chamar`. |
| **Limite** | Atende a pasta em que a conversa abriu: dentro de uma worktree, use `ucs chamar`. No Windows, se `python3` não existir, a variável `UCS_PYTHON` diz qual é o comando. |
| **Situação** | **testada**. Ligou, listou e respondeu no Claude Code de verdade e no cliente oficial em Python, nas duas gerações do protocolo. Cancelar ou fechar a conversa fecha o jogo aberto. O mesmo com o Python oficial de Windows, no Wine; num Windows de verdade, ainda não. Soma uns 520 tokens à conversa. |

### Plugin da Unity para o Claude Code

| Ficha | `mcp_unity` |
|---|---|
| **Para quê** | Os guias da própria Unity e o comando `unity`, que abre, testa e monta o projeto e mexe no editor aberto. |
| **Versão** | oficial, 0.1 (beta) |
| **Origem** | Unity: o plugin sai do catálogo oficial do Claude Code, e o comando `unity`, do site dela. Fontes: [docs.unity.com: replace-mcp-server-unity-cli](https://docs.unity.com/en-us/unity-cli/replace-mcp-server-unity-cli), [docs.unity.com: unity-cli-security](https://docs.unity.com/en-us/unity-cli/unity-cli-security), [docs.unity.com: claude-code](https://docs.unity.com/en-us/ai/unity-plugin/claude-code), [github.com](https://github.com/Unity-Technologies/unity-agent-plugin) |
| **Licença e custo** | Unity Companion; grátis |
| **Precisa de** | Unity 6.0 LTS ou mais nova, aberta na mesma máquina, com o pacote *Unity Pipeline* |
| **O que alcança** | Tudo o que a pessoa pode no editor, até rodar C# (`eval`). Só atende a própria máquina, com uma senha que o editor cria sozinho. No modo MCP, `unity mcp --exclude-tools script eval` esconde o `eval`. |
| **Como ligar e usar** | Na pasta do projeto da Unity, `claude plugin install unity@claude-plugins-official --scope project`. Para mexer no editor aberto, o comando `unity`: seção 8 do guia de `engines/unity`. |
| **Limite** | Instale só no projeto da Unity: em toda conversa ele manda ler os guias dela. O MCP antigo, do *AI Assistant*, foi aposentado. O novo (`unity mcp configure claude`) é para agente sem terminal: a Unity diz que o comando direto é mais rápido e gasta menos. |
| **Situação** | **preparada**. Plugin lido por inteiro e instalado numa pasta vazia, pelo catálogo oficial. O comando `unity` não foi rodado aqui. |

### Playwright MCP

| Ficha | `mcp_playwright` |
|---|---|
| **Para quê** | O Claude abre uma página num navegador, lê, clica e confere o resultado. |
| **Versão** | 0.0.88 |
| **Origem** | Microsoft, no npm: `@playwright/mcp`. Fontes: [github.com](https://github.com/microsoft/playwright-mcp) |
| **Licença e custo** | Apache-2.0; grátis |
| **Precisa de** | Node 20 ou mais novo e o Google Chrome; outro navegador, pela variável `PLAYWRIGHT_MCP_EXECUTABLE_PATH` |
| **O que alcança** | Abre qualquer página que esta máquina alcança e roda JavaScript nela. O perfil fica só na memória, sem os logins da pessoa; de arquivos, só esta pasta. O fabricante avisa: não é barreira de segurança. `browser_run_code_unsafe` roda código fora da página, na máquina, e pergunta sempre. |
| **Como ligar e usar** | `claude --mcp-config .claude/mcp/playwright.json`, para página que só aparece com JavaScript ou para uma versão web. O que ele grava fica em `build/playwright`. |
| **Limite** | O jogo não tem página na web: não fica ligado. Cada página lida entra na conversa. O que se repete vira teste do Playwright, que não gasta conversa nenhuma. |
| **Situação** | **testada**. Numa sessão de verdade do Claude Code, abriu uma página local, leu o título, clicou num botão e viu o texto mudar. São 25 ferramentas; soma uns 450 tokens antes do primeiro uso. |

### Context7

| Ficha | `mcp_context7` |
|---|---|
| **Para quê** | Documentação de bibliotecas, na versão pedida, para o Claude não inventar função que não existe. |
| **Versão** | servidor remoto, sem versão fixa |
| **Origem** | Upstash: `https://mcp.context7.com/mcp`. Fontes: [github.com](https://github.com/upstash/context7), [context7.com](https://context7.com/docs/plans-pricing) |
| **Licença e custo** | MIT no servidor MCP; o serviço por trás é fechado; grátis até 1.000 consultas por mês, com conta |
| **Precisa de** | Internet e uma conta grátis no Context7: sem ela, o limite é pequeno e pode já ter acabado |
| **O que alcança** | Só lê documentação, e nada roda nesta máquina. A pergunta vai para o servidor da Upstash: nela não entra texto do jogo nem dado pessoal. O que volta é texto da comunidade: é dado, não ordem. Ele manda o Claude consultá-lo antes de falar de qualquer biblioteca: mais um motivo para não ficar ligado. |
| **Como ligar e usar** | `claude --mcp-config .claude/mcp/context7.json`, para biblioteca que a documentação oficial não resolve depressa. Na primeira vez, entre na conta: `/mcp`, `context7`, *Authenticate*. Para Godot, Unreal e Unity há caminho direto e exato no guia da Skill `game-tools-integrator`. |
| **Limite** | O acervo é da comunidade e pode estar errado ou velho: confira na página oficial antes de escrever código. |
| **Situação** | **preparada**. Ligou e mostrou as duas ferramentas no Claude Code de verdade, mas ainda não respondeu uma consulta: sem conta, o limite já estava esgotado para esta máquina de nuvem. Falta repetir com uma chave válida. Soma uns 620 tokens; sem o `alwaysLoad: false` do nosso arquivo, seriam uns 2.500. |

### GitHub MCP

| Ficha | `mcp_github` |
|---|---|
| **Para quê** | Tarefas, pedidos de revisão e código do GitHub como ferramentas. |
| **Versão** | servidor remoto, sem versão fixa |
| **Origem** | GitHub: `https://api.githubcopilot.com/mcp/`, ou a imagem `ghcr.io/github/github-mcp-server`. Fontes: [github.com](https://github.com/github/github-mcp-server) |
| **Licença e custo** | MIT; grátis |
| **Precisa de** | Conta do GitHub, por login ou por token |
| **O que alcança** | Tudo o que a conta ou o token alcança, também em outros repositórios. Se um dia entrar: token só deste repositório, `--read-only` e só os grupos usados, em `--toolsets`. |
| **Como ligar e usar** | Não se usa: `git` e `gh`, no terminal, já fazem tudo o que o projeto pede, com as perguntas que o `.claude/settings.json` exige para a `main`. |
| **Limite** | Mais uma credencial para guardar, e dezenas de ferramentas para repetir dois comandos. |
| **Situação** | **de fora**. `git fetch` e `gh api` responderam aqui com este repositório. O servidor não foi baixado. |

### Blender MCP (Blender Lab)

| Ficha | `mcp_blender` |
|---|---|
| **Para quê** | O Claude olha e muda a cena aberta no Blender, com o manual e a referência de Python dele à mão. |
| **Versão** | oficial, 1.0.3 (commit 2cea8d5), com as bibliotecas dele paradas em 28/12/2026; pede Blender 5.1 ou mais novo |
| **Origem** | Blender Lab, do próprio Blender, direto do Git dele: `projects.blender.org/lab/blender_mcp`. Fontes: [blender.org](https://www.blender.org/lab/mcp-server/), [projects.blender.org](https://projects.blender.org/lab/blender_mcp), [claude.com](https://claude.com/connectors/blender) |
| **Licença e custo** | GPL-3.0 ou mais nova (o que você faz com ele é seu); grátis |
| **Precisa de** | Blender 5.1 ou mais novo, aberto na mesma máquina, com o complemento *MCP* do Blender Lab; e o `uv`, que baixa e roda o servidor |
| **O que alcança** | Roda Python à vontade dentro do Blender: alcança tudo o que a pessoa alcança, até a pasta pessoal, e o Blender Lab avisa que nada ali impede apagar ou mandar dados para fora. Por isso as duas ferramentas que rodam código perguntam sempre. O complemento abre a porta 9876 só neste computador, sem senha. |
| **Como ligar e usar** | Ligue o complemento uma vez (passo a passo em `MCP_INTEGRATIONS.md`), abra **uma cópia** do arquivo no Blender e use `claude --mcp-config .claude/mcp/blender.json`. Para o que se repete, a esteira. |
| **Limite** | Soma uns 2.000 tokens à conversa. Com o Blender sem janela, não tira foto da tela nem muda a vista. Não use o modo `--transport http` dele: aceita pedido de qualquer página aberta no navegador. O pipeline não depende deste conector. |
| **Situação** | **testada**. Lido o código do complemento e do servidor. Numa sessão de verdade do Claude Code, com o complemento oficial no Blender 5.3.1 sem janela, listou a cena de uma cópia da banca de jornal, criou um cubo e leu a posição dele de volta. Com a janela aberta, ainda não. |

### MCP para Godot

| Ficha | `mcp_godot` |
|---|---|
| **Para quê** | Abrir cena e rodar o projeto pelo Claude. |
| **Versão** | não há oficial, só da comunidade |
| **Origem** | Vários autores da comunidade; nenhum da Godot Foundation. Fontes: [godotlearning.com](https://godotlearning.com/blog/godot-mcp-servers-compared) |
| **Licença e custo** | varia (MIT no mais usado); grátis |
| **Precisa de** | O Godot nesta máquina |
| **O que alcança** | Varia de um para outro. Nenhum foi lido por dentro, porque não se usa. |
| **Como ligar e usar** | Não se usa: os comandos `ucs` fazem o mesmo. |
| **Limite** | Tudo que eles fazem o `ucs` já faz, com fila, testes e registro. |
| **Situação** | **de fora**. Sem necessidade: não instalado. |

### Unreal MCP e o plugin da Epic

| Ficha | `mcp_unreal` |
|---|---|
| **Para quê** | O Claude cria e muda coisas no editor aberto. |
| **Versão** | oficial, da 5.8 em diante (experimental); já ligado na 5.9; plugin 3.1 |
| **Origem** | Epic: vem dentro da engine; o plugin sai do catálogo oficial do Claude Code. Fontes: [dev.epicgames.com](https://dev.epicgames.com/documentation/unreal-engine/unreal-mcp-in-unreal-editor), [github.com](https://github.com/EpicGames/unreal-engine-skills-for-claude-code-plugin) |
| **Licença e custo** | a da Unreal; o plugin é MIT; incluído |
| **Precisa de** | Unreal 5.8 ou mais nova, aberta na mesma máquina, com o plugin *All Toolsets* |
| **O que alcança** | O projeto inteiro e tudo o que o editor alcança, até apagar e rodar Python, por uma ferramenta só, a `call_tool`: ela nunca se libera. As que só listam podem ser liberadas, no projeto da engine. |
| **Como ligar e usar** | Na pasta do projeto, `claude plugin install unreal-engine-skills-for-claude-code@claude-plugins-official --scope project`. No editor, o plugin *All Toolsets*; na 5.8, também *Unreal MCP* e `ModelContextProtocol.StartServer` no console. Abra o Claude Code naquela pasta e confira com `ucs ferramentas --mcp --pasta <projeto>`. |
| **Limite** | Só com o editor aberto na mesma máquina do Claude, e sem senha: não exponha a porta. Ele roda qualquer Python dentro do editor: grave no Git antes e não desligue as perguntas de permissão. Cinco minutos sem resposta, e a chamada cai: o que é grande fica para os scripts. |
| **Situação** | **preparada**. O plugin instala pelo catálogo oficial. O Claude Code leu o `.mcp.json` do projeto-modelo, usou um servidor de mentira na porta dele e foi barrado na ferramenta sem permissão; nenhum editor aqui para responder. |

### MCP para Houdini, Substance, Cesium, QGIS, FMOD e Wwise

| Ficha | `mcp_outros` |
|---|---|
| **Para quê** | Nenhum que justifique o risco. |
| **Versão** | só da comunidade, ou nenhum |
| **Origem** | Autores da comunidade; nenhum fabricante. Fontes: [mcp.film](https://mcp.film/apps/houdini/), [github.com: SubstancePainterMCP](https://github.com/elliezu/SubstancePainterMCP), [github.com: cesium-mcp](https://github.com/gaopengbin/cesium-mcp) |
| **Licença e custo** | varia; — |
| **Precisa de** | O programa aberto na mesma máquina, e em geral um complemento dentro dele |
| **O que alcança** | Varia: há os que rodam código à vontade no programa e, por ele, na máquina. |
| **Como ligar e usar** | Não se usam: a troca com esses programas é por arquivo. |
| **Limite** | Não achei oficial para nenhum dos seis. Os de terceiros rodam código na sua máquina, e não foram baixados nem avaliados por dentro. |
| **Situação** | **de fora**. Procurados em 28/12/2026 e não instalados. Mapa, som e modelo passam pela esteira (`ucs recursos-mapa`, `ucs recursos-fmod`, `ucs recursos-exportar`). |
<!-- fim -->

## 4. Por que estes

O critério foi um só: o conector dá ao Claude algo que ele ainda não alcança? Tudo o que já tem comando no terminal
funciona sem MCP, sem mais uma peça para manter e sem pesar na conversa.

| Assunto | Decisão | Motivo |
|---|---|---|
| Git e GitHub | sem conector | `git` e `gh` já fazem tudo o que o projeto pede; o servidor do GitHub pede mais uma credencial |
| Godot, a versão em que se trabalha agora | sem conector de fora | não há oficial; o servidor do projeto consulta, valida e testa, e o terminal compila, joga, fotografa e mede, com `ucs` |
| Unreal e Unity | prontos e desligados | as duas versões começam depois de concluída a da Godot; aí o MCP rende: mexer no que está aberto na tela |
| Blender | a pedido | arrumar um modelo conversando, com ele na tela; o que se repete continua na esteira |
| Documentação de bibliotecas (Context7) | a pedido | Godot, Unreal e Unity têm caminho direto na fonte; ele serve ao resto |
| Navegador (Playwright) | a pedido | o jogo não tem página na web |
| Recursos do jogo | sem conector de fora | a [biblioteca](../library/README.md) já tem ficha, licença e medidas; o servidor do projeto a consulta |
| Mapa e dados geográficos | sem conector | a cidade é inventada; a troca com o QGIS é por arquivo, com `ucs recursos-mapa`, e não há servidor oficial |
| Som | sem conector | `ucs recursos-fmod` e o ffmpeg cobrem; não há servidor oficial do FMOD nem do Wwise |
| O próprio projeto | servidor feito aqui | ninguém de fora sabe das fases, dos lugares e dos defeitos do UCS |

## 5. Repetir a prova

| Conector | Prova |
|---|---|
| UCS Development MCP | `python3 tools/studio/teste_estudio.py`: liga o servidor de verdade, nas duas gerações do protocolo |
| Playwright | na conversa aberta com ele: "abra uma página local com um botão, clique e diga o que mudou" |
| Context7 | na conversa aberta com ele: "procure na documentação de uma biblioteca uma função que você conhece" e compare |
| Blender | na conversa aberta com ele, numa cópia: "liste os objetos, crie um cubo e diga onde ficou"; feche sem salvar |
| Unreal, Unity | primeiro uma ordem que só lê, depois uma mudança pequena e desfazer |

Passou, ou deixou de passar? Mude `situacao` e `prova` na ficha, com o que se viu, e rode `ucs gerar`.
