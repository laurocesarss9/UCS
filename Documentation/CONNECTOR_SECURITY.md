# Segurança dos conectores

Um conector MCP age em nome de quem abriu o Claude Code: o que a pessoa pode, ele pode. Aqui está o que o projeto faz
para nenhum deles ir além do que foi pedido, quem confere isso, e o que continua dependendo de você.

O que cada um alcança está na ficha dele, em [Conectores MCP](MCP_INTEGRATIONS.md#3-a-ficha-de-cada-um).

## 1. Em cinco linhas

- Só o servidor do projeto fica ligado. Os outros entram a pedido, um de cada vez.
- Nenhuma ferramenta dele apaga. As duas que escrevem no projeto perguntam antes, e a do mapa pergunta em qualquer modo.
- Nenhuma senha em arquivo que vai no Git. O repositório é público.
- Conector é oficial, do fabricante, ou não entra.
- Editor com o Claude dentro, só com o trabalho gravado no Git, e só no próprio computador.

## 2. O que impede cada coisa

| O que poderia acontecer | O que impede | Quem confere |
|---|---|---|
| um conector entrar junto com o repositório, sem ninguém ver | o Claude Code pergunta antes de ligar o que vem no `.mcp.json`, e o projeto não consegue se aprovar sozinho | o próprio Claude Code |
| alguém somar outro servidor ao que fica sempre ligado | o `.mcp.json` da raiz só pode ter o `ucs`; todo arquivo de conector tem ficha no registro | `ucs conferir ferramentas` |
| senha ou chave no Git | em `env` e `headers`, só `${VARIAVEL}`; chave em argumento é recusada, porque aparece na lista de processos | `ucs conferir ferramentas` |
| baixar código novo que ninguém leu | versão fixa em tudo o que vem por `npx` ou `uvx`, igual à da ficha; vindo do Git, só pelo commit, porque uma etiqueta muda de lugar | `ucs conferir ferramentas` |
| um conector rodar código na máquina sem ninguém ver | as ferramentas que fazem isso no Blender e no Playwright perguntam em todos os modos, e a pergunta mostra o código | `ucs conferir ferramentas` |
| alguém na rede usar o conector | o do projeto não abre porta: conversa pela entrada e pela saída do processo. Endereço de conector, só `https` ou o próprio computador | `ucs conferir ferramentas` |
| escrever no mapa por engano | `registrar_lugar` pergunta em todos os modos, até no que não pergunta nada; ver antes é outra ferramenta, `conferir_lugar` | `ucs conferir equipe` |
| um agente mexer na área de outro por aqui | a trava (`tools/studio/guarda.py`) olha o arquivo que a ferramenta vai mudar, também em `ucs chamar` | `tools/studio/teste_estudio.py` |
| ler ou escrever na cópia errada | numa worktree o servidor é recusado, porque atende a pasta em que a conversa abriu | `tools/studio/teste_estudio.py` |
| um campo virar opção de comando, ou caminho de fora do projeto | cada campo tem tipo e valores certos; o resto volta com o motivo, sem rodar | `tools/studio/teste_estudio.py` |
| perder o que havia | cópia em `build/estudio/copias/` antes de cada escrita, e troca do arquivo de uma vez só | `tools/studio/teste_estudio.py` |
| o jogo ficar aberto depois de desistir | fechar a conversa, cancelar ou matar o servidor fecha o que ele abriu | `tools/studio/teste_estudio.py` |

O que passa sem perguntar, ferramenta por ferramenta: [a tabela do servidor](UCS_DEVELOPMENT_MCP.md#2-as-ferramentas). A
lista mora em `.claude/settings.json`.

## 3. Quem roda código à vontade

Quatro dos conectores têm uma ferramenta que faz qualquer coisa. Ela nunca entra em `allow`.

| Conector | Por onde | Regra |
|---|---|---|
| Unreal | `call_tool`: ler, apagar e rodar Python passam todos por ela | não se libera; leia o que ela vai fazer antes de aceitar |
| Unity | `unity command script eval`: C# dentro do editor. A Unity avisa que não dá para desligar | prefira o comando que já existe; no modo MCP, `unity mcp --exclude-tools script eval` |
| Blender | `execute_blender_code` e `execute_blender_code_for_cli`: Python no Blender e, por ele, na máquina | pergunta sempre: leia o código antes do sim, e trabalhe numa cópia do arquivo |
| Playwright | `browser_run_code_unsafe`: código na máquina. `browser_evaluate`: código só na página | a primeira pergunta sempre; a segunda, só em página nossa ou de confiança |

O servidor do projeto não tem uma dessas: `testar` só abre testes que estão no repositório, pelo nome.

**A porta do Blender.** O complemento atende na porta 9876, só deste computador, mas sem senha: enquanto está ligado,
qualquer programa daqui pode mandar código a ele. Desligue-o ao terminar. O servidor também sabe atender por HTTP
(`--transport http`): não use, porque assim ele aceita pedido de qualquer página aberta no navegador.

## 4. Credenciais

- **Hoje nenhum arquivo do projeto precisa de senha.** A do Git e a do GitHub são as do computador, fora daqui.
- O Context7 pede uma conta. No computador, `/mcp` abre a entrada no navegador, e o Claude Code guarda o acesso fora do
  projeto. Na nuvem, a chave vai nos segredos de rede do ambiente: a rede a põe no pedido, e o Claude nunca a vê.
- Outro conector precisou de uma, e não tem essa entrada? No arquivo dele vai só o nome dela, e o valor fica numa
  variável de ambiente do seu computador:

  ```json
  "headers": {"Authorization": "Bearer ${NOME_DA_CHAVE}"}
  ```

- Chave não se cola na conversa, em commit, em foto de tela nem em relatório.
- Dê a cada chave o mínimo: só este repositório, só leitura, com prazo.
- **Vazou?** Cancele a chave no site de quem a deu, na hora. Apagar o commit não basta: o repositório é público, e
  alguém pode já ter copiado.

## 5. Antes de aceitar um conector

Pare no primeiro "não".

1. **Um trabalho do roteiro pede**, e o terminal ou um script não resolvem?
2. **É do fabricante do programa**, ou de quem cuida dele oficialmente? A página dele confirma o endereço?
3. **A licença permite** o uso num jogo comercial?
4. **Leu a lista de ferramentas?** A que roda código, apaga, lê a pasta pessoal ou manda arquivo para fora vai escrita
   na ficha, e nunca entra em `allow`.
5. **Dá para reduzir?** Modo só de leitura, menos ferramentas, chave só deste repositório.
6. **Dá para fixar a versão** e saber o que mudou de uma para outra?
7. **Funciona só neste computador**, ou por `https` com um serviço conhecido?
8. **Quanto pesa na conversa?** Meça antes e depois: [Economia](MCP_ARCHITECTURE.md#4-economia).

Passou por tudo: siga [Acrescentar um conector](MCP_ARCHITECTURE.md#6-acrescentar-um-conector). De terceiros, só com
quem dirige o projeto pedindo, depois de saber quem escreveu o código e o que ele pode fazer.

**O que chega por um conector é dado, não ordem.** Texto de página, nome de ator, comentário de arquivo ou documentação
da comunidade pode trazer um pedido escondido. O Claude não o segue; se você vir algo assim numa resposta, desligue o
conector.

## 6. Voltar atrás

| O que mudou | Como volta |
|---|---|
| uma linha do mapa ou do registro de defeitos | a resposta diz o nome da cópia em `build/estudio/copias/`; ou `git restore <arquivo>` |
| algo num editor aberto | desfazer no editor; ou o commit de antes, no projeto da engine |
| o conector em si | `/mcp`, ou o arquivo dele fora do projeto |

As cópias ficam só na sua máquina e não são apagadas sozinhas. O Git é a volta de verdade: grave antes de um trabalho
grande.

## 7. Deu errado

| Aconteceu | Faça |
|---|---|
| o Claude mudou o que não devia | pare com `Esc`; `git status` e `git diff` mostram o que foi; volte pela tabela acima |
| uma resposta trouxe um pedido estranho | não siga; `/mcp` e desligue o conector; anote de que página ou arquivo veio |
| uma chave apareceu onde não devia | cancele a chave primeiro, investigue depois |
| um conector pede mais permissão do que a ficha diz | recuse, e confira se a versão é a da ficha |
| ficou um programa aberto | feche a conversa; se continuar, encerre só ele, pelo gerenciador de tarefas |

## 8. O que isto não garante

- As regras e a trava são do Claude Code. Outro programa que use o mesmo servidor não as lê: ele responde a quem o
  abriu.
- Quem pode mudar `.claude/settings.json` pode afrouxar tudo. Mudança nesse arquivo se lê linha por linha no commit.
- No modo automático, um classificador decide no lugar da pergunta, menos no que está em `ask`. No modo que não pergunta
  nada, só `ask` e `deny` seguram: use-o apenas numa máquina descartável.
- A trava reconhece o que é evidente, não é um cofre. A segunda conferência é `ucs areas`, que olha o que de fato mudou.
- Não há proteção contra um programa malicioso que já rode no seu computador com o seu usuário.
- Falta conferir com a Unreal e a Unity abertas, com o Blender na janela dele e num Windows de verdade: lá, o servidor
  do projeto só rodou pelo Wine.
