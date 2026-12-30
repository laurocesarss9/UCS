# UCS: Rio Underworld — Progresso

## Fase 4 (Mundo aberto): em andamento

Meta da fase: *expansão do mapa, novos bairros, novos veículos, mais NPCs, atividades secundárias, economia e
estabelecimentos.* O trabalho está no ramo `fase-4`, e o jogo se identifica como 0.4.0-dev até a fase fechar.

| Etapa | Situação |
|---|---|
| F4.1 Viatura dirigível | **pronta** |
| F4.2 Trânsito com IA | **pronta** |
| F4.3 Trabalho policial de viatura: parceiro ao lado, mandar encostar, perseguição de carro, levar o detido até a delegacia, chamados de viatura | **pronta** |
| F4.4 Porto Novo: o segundo pedaço do mapa, com túnel, elevado, cais, armazéns, hospital e base | **pronta** |
| F4.5 Capítulo 1, parte 2: o desmanche do Galego | **pronta** |
| F4.6a Motos: Ventura pilota, a rua ganha motociclistas, quem cai é socorrido | **pronta** |
| Estúdio com IA: documentação central, registro, Skills, agentes e o UCS Director | **pronto** |
| Ecossistema de ferramentas: matriz, biblioteca de recursos, esteira para as três engines, teste de desempenho, laboratório de plugins e projetos de partida da Unreal e da Unity | **pronto** |
| Conectores MCP: o servidor que dá ao Claude Code as ferramentas do projeto, os que entram a pedido, segurança e registro de defeitos | **pronto** |
| F4.6b Garagem: o quadro de chaves das bases, e a patente que libera veículos | **pronta** |
| F4.6c Economia: soldo por turno e patente, e onde gastar | **pronta** |
| F4.6d Atividades secundárias | espera uma decisão |
| F4.7 Fechamento: medição, builds e versão 0.4.0 | não iniciada |

### F4.1 Viatura dirigível

- Entrar pela porta, dirigir com teclado, controle ou toque, e descer num lugar livre. Três câmeras, uma delas de
  dentro, com volante, mostradores e retrovisor.
- Física própria: suspensão por roda, pneus que perdem aderência na terra, na areia e na chuva, câmbio automático,
  freio de mão. O meio-fio se sobe sem tranco.
- Sirene, farol, buzina e giroflex; motor em duas camadas de som; fumaça e marcas de pneu.
- Batida amassa onde bateu e pesa no motor. A oficina da base conserta.
- Quem está na frente pula para o lado. Atropelar derruba, nunca mata, e pede uma decisão: ficar até o socorro
  estar a caminho ou ir embora e responder por isso.
- Nove modelos de veículo, todos inventados, esculpidos por código em quatro níveis de detalhe. Os mil carros
  estacionados da cidade usam os mesmos, e acordam para a física quando alguém bate neles.

### F4.2 Trânsito com IA

- Motoristas que respeitam mão, sinal, distância e faixa de pedestres, mudam de faixa e contornam o que está na
  pista. O movimento muda com a hora, e o limite, com o perfil de qualidade.
- 27 cruzamentos com sinal e onda verde nas avenidas; de madrugada, amarelo piscando.
- Reações: abrem caminho para a sirene (ou saem na primeira esquina, onde a rua é estreita demais para encostar),
  fogem de tiro, param e discutem quando a viatura bate neles.
- Quatro linhas de ônibus, com 23 pontos, letreiro, portas que abrem e gente que sobe e desce.
- Rota até o ponto marcado, o chamado ou a missão, no mapa, no minimapa e no painel.
- Luz dos postes e dos faróis refeita, igual nos três renderizadores, inclusive no perfil para celular.

### F4.3 Trabalho policial de viatura

- **Parceiro**: o Sgt. Pacheco patrulha com Ventura no plantão livre. Anda ao lado, senta no banco do carona, toma
  posição em cada ocorrência, corta caminho numa perseguição e ajuda num confronto. Esquecido na rua, espera e depois
  arranja carona. Tem perto de 400 falas, com 14 conversas de viatura; nenhuma se repete antes de todas serem ouvidas.
- **Mandar encostar**: ao volante, o carro da frente ganha um contorno com modelo, cor e placa. Quem recebe a ordem
  procura vaga, para, e a conversa é pela janela: documentos, consulta à Central, multa, orientação, reter o carro, uma
  oferta de dinheiro que alguém pode fazer. Cada carro tem ficha própria, e a irregularidade sai só da identidade dele.
- **Perseguição de carro**: há quem não pare. Ficar perto aperta o cerco; sumindo de vista, a pessoa se esconde com
  tudo apagado, e a sirene a espanta. O fim pode ser ela encostar, largar o carro e correr, ou sumir. Fugir não prova
  culpa: o motivo só aparece na conversa. Desligar a sirene, com gente na rua, pode ser a decisão certa.
- **Da rua à Delegacia Distrital**: o detido entra pela porta de trás, viaja e é entregue no balcão, numa delegacia com
  interior. Telma, a escrivã, pergunta, e a resposta vale: dá para dizer a verdade sobre uma revista sem motivo. Dias
  depois, ela conta no que deu. Sem viatura por perto, o apoio vem buscar.
- **Chamados de viatura**: dois tipos novos, e todos mais longe para quem está de carro.
  - *Carro com queixa de furto*: achar pela placa, no meio do trânsito, um carro igual a outros. Quem dirige pode ter
    levado, comprado sem saber, pegado emprestado ou ser quem deu a queixa.
  - *Batida entre dois carros*: cada motorista tem a sua versão, e os carros têm a deles. Ouvir, procurar as pistas e
    dizer quem errou, ou deixar para a perícia; notar que alguém se machucou. O trânsito dá a volta enquanto isso.
- **Viatura de apoio e ambulância** atravessam o trânsito de verdade até o lugar, em vez de surgirem na esquina.
- **A cidade a pé**: as escadarias do Sabiá estavam quase todas enterradas no relevo desde a 0.1.0, em até 2,5 m, e
  agora aparecem; calçadas dão a volta em bancas, pilares e filas; quem se cruza a pé desvia um do outro.

O pedido original fala em levar o detido *até a base*. No jogo ele vai para a Delegacia Distrital, porque é nela que uma
prisão é registrada e é o destino que todas as falas da história já citavam. As duas ficam na mesma avenida.

### F4.4 Porto Novo

O primeiro bairro novo desde a 0.1.0. A cidade foi de 1,2 km × 1,0 km para 1,6 km × 1,1 km, e se passa de um lado para o
outro sem tela de carregamento.

- **Túnel e elevado**: o Túnel da Pedra atravessa o morro por dentro e sai no alto do Elevado Mestre Quirino, que desce em
  curva até o cais. Trânsito, ônibus, pedestres, chuva, som e as duas luzes (a do dia e a dos postes) sabem em que andar
  estão. O parceiro, a ordem de encostar e a batida de trânsito funcionam lá em cima e lá dentro.
- **Treze quadras com planta própria**: armazéns e guindastes no cais, terminal de contêineres com um navio atracado, feira,
  quadra e pista de skate debaixo do elevado, largo com casario e coreto, barracão de escola de samba, ferro-velho, pátio da
  ferrovia, hospital e base da polícia. Cada uma é um arquivo de dados, não código.
- **Lugares que funcionam**: a base recebe quem é detido no bairro; o hospital atende detido ferido e faz curativo; quem cai
  acorda no atendimento mais perto. Quem cai na baía, a pé ou com a viatura, volta à terra firme.
- **Gente que trabalha**: 37 postos em 13 ofícios (estivador, conferente, feirante, soldador, aderecista, pescador…), cada um
  com turno, roupa de serviço e assunto. Carregam a carga de um ponto a outro, param com a chuva e são rendidos no fim do
  turno. Com o bairro, a cidade foi de 1.080 para 1.493 pessoas com rotina própria.
- **Linha 409**, da Rua da Batucada ao Terminal do Porto, pelo túnel: 5,6 km e 16 pontos.
- **Som de cada lugar**: guindaste e água no cais, gaivota, apito de navio, burburinho na feira, solda no barracão, eco no
  túnel.
- **Chamados do lugar**: oito casos que só acontecem ali e na hora deles, do furto da furadeira no barracão à fila de caminhões
  que não anda. Os outros tipos também chegam ao bairro, e as pessoas falam do que há por perto: "pros trilhos", "pro cais".

### F4.5 Capítulo 1, parte 2: *Dois Pesos*

A primeira missão que usa a cidade inteira: começa no pátio da base, atravessa o túnel e acaba no cais. São 16 objetivos,
10 cinemáticas, 203 falas e de 25 a 35 minutos de jogo. O enredo e as escolhas estão em [`03_HISTORIA.md`](03_HISTORIA.md).

- **A viatura e o parceiro entram na campanha**: Pacheco no banco do carona, com uma conversa de viagem que cala quando a
  rua pede atenção e continua de onde parou.
- **Vigiar um portão**: da mesa de uma barraca de feira, manter o olhar no que interessa enquanto acontece. São cinco
  fatos, e o que passou se perdeu. Quem chega perto demais é notado, e o portão se fecha antes da hora.
- **Uma operação contra o tempo**: a prensa do ferro-velho come um carro a cada quatorze segundos, e há um rapaz no
  porta-malas do último. Três planos: se anunciar e dizer a verdade a quem opera a máquina, dar a volta e chegar ao botão, ou
  entrar enquanto a mãe dele distrai dois homens com café. Ninguém morre em nenhum deles.
- **Cinco provas novas para examinar e cinco perguntas para ligar**, e a conversa com o Galego muda com o que foi
  respondido.
- **Perseguir alguém de casa**: alcançar, perder de vista ou desistir por causa de quem está na rua. As três levam ao
  mesmo cais, por caminhos diferentes.
- **As decisões se cruzam**: a Major compara como Ventura trouxe um rapaz do morro, no Prólogo, com como trouxe um
  colega de farda.
- **A base ganhou depósito de apreensões**, e a feira, uma barraca de pastel com quem vende.

### F4.6a Motos

- **Dois modelos inventados**, esculpidos por código com o mesmo cuidado dos carros: a Siriema 300 do Grupamento
  Carcará, com sirene, giroflex e bauleto, e a Maritaca 160 da rua.
- **Física própria**: deita para fazer a curva, afunda a frente na freada, para no descanso, cai e raspa no asfalto. Na
  chuva e na terra, deita menos.
- **Ventura pilota**: monta pelos dois lados, põe o capacete, apoia o pé quando para. Se cai, rola para o lado, se
  machuca conforme a velocidade e levanta a moto do chão. Há duas no pátio de cada base. Pacheco tem o joelho ruim:
  avisa, e segue de viatura. Detido não vai na garupa.
- **Motos no trânsito**: 8% dos veículos de madrugada, 17% no almoço e 22% à noite. Na fila parada, passam pelo
  corredor, com um toque de buzina no aperto, esperam o verde na frente e saem primeiro.
- **Mandar encostar uma moto** é outra conversa: a pessoa desce para a calçada, deixa o capacete no banco e fala frente
  a frente, e os documentos passam de mão em mão. As falas que citam porta, janela ou volante têm versão própria.
- **Quem cai é socorrido.** A queda tem uma causa, e Ventura responde por ela quando é dele: bateu na moto, ou empurrou
  o carro que a derrubou. Também cai quem foge e escorrega. Quem só levou um susto levanta a moto e segue.
- **Motos paradas**: 279, em 85 grupos, perto das portas mais movimentadas do comércio. Se alguém bate nelas, vão ao
  chão; depois, longe da vista, voltam para a vaga.

### F4.6b Garagem

- **Quadro de chaves** na parede das duas bases, que se usa a pé. A tela mostra cada veículo girando num prato e a ficha
  dele: velocidade, arranque, freio, lugares, se leva detido, se passa no corredor, o estado e onde está. Quem pega as
  chaves encontra o veículo na vaga de saída do pátio, consertado.
- **A patente libera veículos**, pela primeira vez: o sedã descaracterizado no Cabo e a picape com adesivo no 3º
  Sargento. A viatura, a moto e tudo o que fica no pátio continuam livres para qualquer patente.
- **Descaracterizada**: pintura comum, sem barra no teto, com a sirene escondida na grade. Num assalto, quem está armado
  corre ao ver uma viatura chegar; dela, só depois que as luzes acendem. Em troca, anda e arranca menos.
- **Picape**: tração nas quatro rodas e mais peso. Perde menos velocidade numa batida e empurra mais longe o que está na
  frente. Em troca, pede mais rua para virar e para parar.
- **Uma escolha só**, que vale para as duas bases, vai na partida salva e volta no carregamento. O plantão seguinte
  começa com o escolhido no meio-fio. Partida antiga abre com a viatura.
- **A base do Porto** também conserta e repõe munição.
- Enquanto uma missão cuida da viatura, o quadro não a troca, e diz por quê.

### F4.6c Economia

- **Soldo por turno**, conforme a patente: cada doze minutos de serviço fecham um turno, e a Central avisa pelo rádio.
  Nenhuma prisão, multa ou disparo põe dinheiro na carteira, e há teste para isso.
- **Comércio**: compra-se conversando com quem já trabalha ali, em mais de cem balcões de padaria, botequim e farmácia,
  nos trailers, na feira e na banca do Porto Novo, nas biroscas do Sabiá e com Seu Nonato, Cida e Marlene.
- **O que se come** deixa o disparo mais leve por alguns minutos. O kit da farmácia vai no bolso, além dos que a base
  entrega. O jornal traz a manchete que a reputação de Ventura merece.
- A reputação muda a recepção no balcão, nunca o preço. Ninguém vende fiado, e ninguém passa fome.
- **Propina**: aceitar põe dinheiro na carteira e abre uma conta. Visto ou repetido, custa um soldo inteiro; da segunda
  vez, Pacheco larga a patrulha; no Capítulo 1, Aguiar e a Major cobram. Dá para contar à Telma, na Distrital, e devolver.
- **Folga**: no vestiário das bases, Ventura troca a farda pela roupa dele. De folga não há chamado, arma nem viatura, o
  tempo não conta para o soldo, e Pacheco espera na base. Uma missão o chama de farda.
- **O carro de Ventura**: um hatch usado que só ele dirige, e só de folga. Espera na vaga do pátio da base em que ele
  trocou de roupa. Suja andando, amassa, e a base não conserta: isso vai com a carreira.
- **Oficina do Pilha**, na descida do elevado, no Porto Novo: o rapaz do rádio de pilha, que custou o joelho de Pacheco,
  conserta e lava o carro de Ventura. O orçamento sai do estrago, vem antes da escolha, e o serviço toma horas do
  relógio da cidade. De farda, ele manda procurar a base, que não cobra.
- **Batida de folga sai do bolso**: assumir a culpa é pagar o conserto do outro, pela força da batida, com o preço à vista
  antes da escolha. Quem ouve Ventura na folga não ouve falar de viatura, e a Central atende pelo celular. Quem larga
  alguém ferido fica sem o carro até a folga seguinte.
- **Roupa, corte e barba**: cinquenta fachadas da cidade abriram a porta, 16 barbearias e 34 lojas de roupa (brechó, surf
  e alfaiataria), com quem atende e com freguesia. A tela mostra Ventura com cada coisa antes de ele pagar, e Pacheco
  repara no corte novo.
- **Ninguém perdeu o número**: a partida salva guarda quem Ventura tratou bem pelo número do morador. Os 222 que vieram com
  as lojas entram no fim da lista, e os 1.493 de antes continuam onde estavam. Carregar a cidade e encher a rua custam o
  mesmo que antes.

### Estúdio com IA

Não é uma funcionalidade do jogo: é o jeito de desenvolvê-lo daqui para a frente. Nenhum arquivo do jogo mudou.

- **Documentação central** ([`Documentation/`](../Documentation/README.md)): dez documentos e um índice, escritos a
  partir do que está implementado. Dizem o que o jogo é, as regras com seus números, o que falta, em que ordem e quais
  decisões ainda são de quem dirige o projeto.
- **Registro**: 77 sistemas com estado, dono, arquivos, testes e dependências. IDs, números das mecânicas, recursos e
  arquivos de dados ficam em tabelas que a ferramenta refaz e confere.
- **Oito Skills** com procedimento, padrão de qualidade, limitações e critério de conclusão próprios deste projeto, e 11
  arquivos de referência com receitas, formatos e armadilhas já pagas.
- **UCS Director e oito especialistas.** O Diretor sabe o que falta, planeja, distribui, confere contra o GDD e mantém o
  roteiro. Cada especialista só escreve na própria área: uma trava recusa o resto até alguém autorizar.
- **`ucs`** (`python3 tools/studio/ucs.py`): uma ferramenta só para planejar, achar o que já existe, saber o que uma
  mudança pode quebrar, rodar o teste certo e passar pelos sete critérios de qualidade. Usa só o Python.
- **Três versões**: o que atravessa para Unreal e Unity são dados, IDs, números, textos, sons e modelos. Código, não. O
  pacote de conteúdo e o guia de migração estão no roteiro (CP-01 e CP-02).

### Ecossistema de ferramentas

Também não é do jogo: é o que leva o UCS para a Unreal, a Unity e os programas de arte. Nenhum plugin entrou no projeto
da Godot, e nada disto vai no pacote do jogo.

- **Matriz** ([TOOLS_ECOSYSTEM](../Documentation/TOOLS_ECOSYSTEM.md)): 52 ferramentas com versão, custo, licença, ganho e
  limite, em quatro classes. `ucs ferramentas` diz o que há na máquina e qual usar para cada trabalho.
- **Biblioteca** ([library/](../library/README.md)): uma ficha para cada coisa que o jogo mostra ou toca, com origem,
  licença, dependências e engines. Licença que não permite o uso é reprovada pela conferência.
- **Esteira** ([ASSET_PIPELINE](../Documentation/ASSET_PIPELINE.md)): modelos, movimentos, texturas e sons saem para
  cada engine com um comando, e outro programa confere medida, eixo, osso e colisão. Arquivo de artista entra pela mesma
  porta.
- **Terreno e cidade montada**: o relevo vira Landscape e Terrain, cada quadrado do mapa vira uma malha com colisão, e
  uma lista diz onde vai cada poste, árvore e carro. O mapa também abre no QGIS e, por pedaços, no Blender.
- **Teste de desempenho**: em Configurações → Vídeo, a partir do menu principal, o jogo passeia por sete lugares e mostra
  quadros por segundo, processador, placa, memória e tamanho da cena, com o relatório para copiar. Há metas para três
  classes de Android e três de PC, ainda sem medida em aparelho. Aqui, sem placa de vídeo, só as contagens valem: o PC
  fica dentro das metas; o Android mínimo passa do teto de triângulos em cinco dos sete lugares, por causa do chão, dos
  carros parados e das barracas, não da gente.
- **Laboratório da Godot** ([engines/](../engines/README.md)): Terrain3D, LimboAI, Phantom Camera, Dialogue Manager, Sky3D
  e FMOD, cada um num projeto separado que `ucs laboratorio` baixa, confere e testa com conteúdo do UCS. O relevo do
  jogo abre no Terrain3D com a altura certa. Numa cópia do jogo, cinco não atrapalham a compilação; o Sky3D a quebra, e
  o Dialogue Manager não pode ser ligado, porque usa um nome nosso.
- **Projeto de partida da Unreal** ([engines/unreal](../engines/unreal/README.md)): `ucs projeto` cria o projeto e leva o
  pacote; lá, um script importa e confere cada recurso e outro monta a cidade no lugar, com placas, câmeras e tudo o que
  a missão chama pelo nome. Ensaiado por inteiro num editor simulado, e com cada nome conferido na referência da Epic, da
  5.8 e da 5.9; falta abrir na Unreal de verdade.
- **Projeto de partida da Unity** ([engines/unity](../engines/unity/README.md)): o mesmo, e já com o que roda no celular:
  a cidade que carrega por quadrados em volta de quem joga, os quatro níveis de qualidade, as ações e a tela de toque
  iguais às da base e o teste de desempenho nos mesmos sete lugares. Compila com o C# da Unity e foi ensaiado por inteiro
  numa engine simulada; falta abrir na Unity e num aparelho.
- **Skill `game-tools-integrator`**: escolhe, liga, testa e registra uma ferramenta, com uma tabela que vai da mensagem de
  erro ao conserto. `ucs ferramentas --mcp` diz se cada servidor MCP responde, o que falta para usar e o que ele pode
  fazer sem perguntar. Só Unreal, Unity e Blender têm ligação oficial com o Claude Code, e nenhuma foi usada ainda com o
  programa de verdade. Os plugins da Epic e da Unity foram instalados numa pasta vazia, pelo catálogo oficial.
- **Achados no caminho**, corrigidos no jogo: um poste do guarda-corpo do mirante nascia numa posição inválida e não
  aparecia; o painel F3 mostrava 0 MB de memória em toda versão exportada; no celular, o jogo pedia um tipo de ampliação
  de imagem que aquele renderizador não tem; e as fotos que o robô deixava em `build/` iam junto no pacote.
- **Achado na documentação da Epic**: duas opções que o importador da Unreal usava saíram depois da 5.6, e os dez veículos
  e a torre comercial, que têm o vidro à parte, não entrariam. O editor simulado aceitava os nomes antigos; agora ele é
  conferido com a referência oficial, e `ucs projeto-ensaiar unreal --documentacao <versão>` refaz a pergunta.
- **Ambiente de nuvem UCS**: sessão nova que o escolher já começa com a Godot oficial, o Blender e o .NET instalados.

### Conectores MCP

É o que deixa o Claude Code usar as ferramentas do UCS direto da conversa. Nenhum arquivo do jogo mudou, e o servidor
não traz dependência: usa só o Python que o estúdio já pede.

- **Servidor do projeto** ([UCS_DEVELOPMENT_MCP](../Documentation/UCS_DEVELOPMENT_MCP.md)): 13 ferramentas para
  consultar estado, fases, tarefas, mapa, recursos e dependências, pôr um lugar no mapa, registrar defeito, validar,
  testar no jogo e gerar relatório. Lê os documentos e dados que já existiam, na hora, e serve também pelo terminal,
  com `ucs chamar`.
- **A pedido** ([MCP_INTEGRATIONS](../Documentation/MCP_INTEGRATIONS.md)): o navegador (Playwright), o Blender e a
  documentação de bibliotecas (Context7), cada um num arquivo, ligados só na conversa que precisar. O Context7 liga, mas
  a consulta pede uma conta grátis.
- **De fora, com motivo**: o do GitHub, porque `git` e `gh` já fazem tudo; os de Godot, QGIS, FMOD, Wwise e outros,
  porque só há de terceiros, e o caminho por arquivo já funciona. Unreal e Unity estão preparados e esperam um
  computador com o editor.
- **Segurança** ([CONNECTOR_SECURITY](../Documentation/CONNECTOR_SECURITY.md)): nenhuma ferramenta do projeto apaga; pôr
  um lugar no mapa e rodar código no Blender perguntam sempre; a trava das áreas vale aqui também; antes de escrever,
  uma cópia. `ucs conferir` reprova conector sem ficha, sem versão fixa, com senha no arquivo ou exposto na rede.
- **Defeitos com número** ([registry/bugs.json](../Documentation/registry/bugs.json)): o que se acha fica registrado
  com o modo de repetir, a gravidade, a causa e o teste que o segura.
- **Peso na conversa**: cerca de 520 tokens com o servidor ligado e sem uso. A descrição de cada ferramenta só entra
  quando ela é usada, e a resposta vem curta.

### Desempenho

Custo de scripts e física por quadro, medido com `tools/traffic_bench`, sem janela, numa CPU de 4 núcleos. O desenho
não entra: o ambiente não tem placa de vídeo. A 60 quadros por segundo, cada quadro tem 16,7 ms.

| Perfil (carros na rua) | Avenida sem trânsito | Hora do pico | Patrulha de viatura | Seis carros soltos de uma vez | Feira do Porto Novo, de manhã | Patrulha no Porto Novo |
|---|---|---|---|---|---|---|
| Baixo (18) | 2,3 ms | 3,0 ms | 3,9 ms | 3,8 ms | 2,8 ms | 3,7 ms |
| Médio (34) | 2,9 ms | 3,9 ms | 4,7 ms | 4,5 ms | 3,7 ms | 4,7 ms |
| Alto (56) | 3,7 ms | 5,4 ms | 6,4 ms | 6,0 ms | 4,7 ms | 5,6 ms |
| Ultra (80) | 4,1 ms | 7,0 ms | 8,0 ms | 6,6 ms | 5,3 ms | 6,7 ms |

Medida lado a lado, no mesmo instante, com a versão de antes das motos na rua, esta custa até 0,3 ms a mais por quadro
(0,7 ms na patrulha do Ultra), e em várias cenas nada. O Porto Novo pesa o mesmo que o resto. Cada carro do trânsito vale
uns 0,05 ms. O pior quadro isolado foi de 39 ms, quando seis carros acordaram para a física no mesmo instante; com um ou
dois, o normal numa batida, são uns 7 ms por carro. Quando alguém cai de uma moto, o boneco que vai ao chão já foi montado
em segundo plano: o quadro da queda, que perdia de 12 a 25 ms, perde 3.

Carregar a cidade leva 6,2 s nesta máquina. Com 40% mais mapa que na prévia 2 (5,7 s), eram 9,4 s, até as contas do
relevo e do desenho do mapa deixarem de consultar todos os morros em cada ponto e passarem a correr em paralelo; o
resultado é o mesmo, ponto a ponto. A ideia de carregar também ruas e prédios por células ficou de fora: medidos, eles
ocupam 26 MB na cidade inteira, menos que os 33 MB do detalhe em volta do jogador, e o jogo todo, sem as imagens, fica
em 430 MB.

Pista de testes (`tools/vehicle_bench.tscn`), pé no fundo e freada em linha reta no seco:

| Veículo | Peso | 0 a 50 | 0 a 100 | Máxima | Freada de 50 |
|---|---|---|---|---|---|
| Viatura (Cerrado 4x4) | 1.680 kg | 2,9 s | 8,7 s | 167 km/h | 10,2 m |
| Hatch (Tiê 1.0) | 1.040 kg | 4,3 s | 15,1 s | 122 km/h | 11,2 m |
| Sedã (Marola 1.6) | 1.190 kg | 4,0 s | 12,4 s | 139 km/h | 11,0 m |
| Táxi (Marola Táxi) | 1.210 kg | 4,0 s | 12,7 s | 138 km/h | 11,1 m |
| Furgão (Carreto Furgão) | 1.900 kg | 3,9 s | 16,5 s | 126 km/h | 11,5 m |
| Ambulância (Carreto Resgate) | 2.450 kg | 3,8 s | 14,9 s | 136 km/h | 11,3 m |
| Picape (Boiadeiro CD) | 1.780 kg | 3,2 s | 10,2 s | 149 km/h | 10,7 m |
| SUV (Jandaia 1.6) | 1.290 kg | 4,0 s | 11,8 s | 142 km/h | 11,0 m |
| Ônibus (Três Morros 1722) | 11.800 kg | 9,0 s | não chega | 94 km/h | 13,0 m |
| Moto da polícia (Siriema 300) | 212 kg | 2,5 s | 8,5 s | 130 km/h | 9,2 m |
| Moto (Maritaca 160) | 128 kg | 2,6 s | 10,2 s | 114 km/h | 9,4 m |
| Descaracterizada (Marola 1.6) | 1.190 kg | 4,0 s | 12,4 s | 139 km/h | 11,0 m |
| Picape da polícia (Boiadeiro 4x4) | 2.120 kg | 2,9 s | 9,1 s | 161 km/h | 10,5 m |

### Testes desta etapa

| Teste | Resultado |
|---|---|
| Compilação dos 400 scripts | 0 erros |
| Validação de dados (`validate_data`) | 21.617 verificações, 0 falhas |
| Viatura: física, entrar e descer, batidas, atropelamento, socorro e rota (`vehicle_test`) | 59.083 verificações, 0 falhas |
| Moto: deitar, descanso, montar, pilotar, cair e levantar (`moto_test`) | 509 verificações, 0 falhas |
| Garagem: quadro de chaves, vaga de saída, patente, oficina nas duas bases e o carro que ninguém reconhece (`garage_test`) | 255 verificações, 0 falhas |
| Economia: soldo por turno e patente, comércio, propina, Corregedoria e partida antiga (`economy_test`) | 1.250 verificações, 0 falhas |
| Folga: vestiário, roupa, barbearia, conversa sem farda e o que não acontece até voltar (`wardrobe_test`) | 111 verificações, 0 falhas |
| O carro de Ventura: vaga, volante, estragos, batida paga do bolso, socorro e a oficina do Pilha (`workshop_test`) | 232 verificações, 0 falhas |
| Motociclista que cai: causa, socorro e quem está em volta (`fall_test`) | 686 verificações, 0 falhas |
| Trânsito: fluxo de um dia, sinais, travessias, reações e motos no corredor (`traffic_test`) | 8.031 verificações, 0 falhas |
| Ônibus: linhas inteiras, pontos e embarque (`bus_test`) | 1.267 verificações, 0 falhas |
| Viatura de apoio e ambulância pela malha das ruas (`support_test`) | 114 verificações, 0 falhas |
| Mandar encostar, de carro e de moto: ordem, conversa e desfechos (`stop_test`) | 3.088 verificações, 0 falhas |
| Perseguição de carro e de moto (`chase_test`) | 6.407 verificações, 0 falhas |
| Parceiro de patrulha (`partner_test`) | 271 verificações, 0 falhas |
| Do banco de trás ao balcão da delegacia (`custody_test`) | 778 verificações, 0 falhas |
| Chamados de viatura: carro furtado e batida (`road_calls_test`) | 1.321 verificações, 0 falhas |
| Tudo o que se anda a pé, percorrido (`paths_test`), e quem se cruza na calçada (`manners_test`) | 228.536 verificações, 0 falhas |
| Quem trabalha no porto: turnos, carga, chuva, ficha (`workers_test`) | 520 verificações, 0 falhas |
| Pronto-socorro, curativo e quem cai na água (`places_test`) | 69 verificações, 0 falhas |
| O som de cada lugar (`sounds_test`) | 30 verificações, 0 falhas |
| Partidas da 0.1.0, da 0.2.0, da 0.3.0 e da 0.4.0 antes da garagem, arquivo cortado (`save_test`) | 2.173 verificações, 0 falhas |
| Telas, HUD e toque em seis tamanhos (`ui_test`) | 13.996 verificações, 0 falhas |
| Teste de desempenho: passeio, contas, metas e relatório (`benchmark_test`) | 69 verificações, 0 falhas |
| Trabalho policial (`police_test`) | 83 verificações, 0 falhas |
| Chamados, por todos os caminhos (`calls_test`) | 1.317 verificações, 0 falhas |
| Perseguição a pé (`pursuit_test`) | 200 verificações, 0 falhas |
| Confronto (`combat_test`) | 388 verificações, 0 falhas |
| Capítulo 1 (`chapter_test`) | 269 verificações, 0 falhas |
| A campanha na rua: viagem, vigia, prensa e perseguição (`story_test`) | 161 verificações, 0 falhas |
| Evidências (`evidence_test`) | 631 verificações, 0 falhas |
| Rostos vivos (`faces_test`) | 187 verificações, 0 falhas |
| Gerador de personagens (`characters_test`) | 2.231 verificações, 0 falhas |
| Comércio, rotina, multidão e mapa por células (`shops_test`, `routine_test`, `crowd_test`, `streaming_test`) | 2.505 verificações, 0 falhas |
| Fechar com trabalho em segundo plano (`exit_test`) | o programa encerra |
| Ferramentas do estúdio e servidor MCP (`tools/studio/teste_estudio.py`) | 93 testes, 0 falhas |
| Servidor MCP com o Claude Code de verdade e com o cliente oficial, nas duas gerações do protocolo | sucesso em todos |
| Servidor MCP no Python de Windows, pelo Wine 9.0: responder, cancelar, fechar a conversa e matar o servidor com um programa aberto | sucesso em todos |
| Playwright MCP com o Claude Code de verdade: abrir uma página, clicar e ler o resultado | sucesso |
| Esteira de recursos, com arquivos de verdade (`tools/pipeline/teste_esteira.py`) | 17 testes, 0 falhas |
| Plugins da Godot, cada um no seu projeto (`ucs laboratorio testar`) | 6 de 6 passam |
| Projeto da Unreal num editor simulado (`ucs projeto-ensaiar unreal`) | 2.996 verificações, 0 falhas |
| Nomes da Unreal que o projeto usa, na referência da Epic (`ucs projeto-ensaiar unreal --documentacao`) | 399 nomes, todos certos na 5.8 e na 5.9 |
| Projeto da Unity numa engine simulada (`ucs projeto-ensaiar unity`) | 83.882 verificações, 0 falhas |
| Estúdio numa cópia nova do projeto: importar, compilar, portão de qualidade, fotos, medição, robô e a bateria, pelo `ucs` | sucesso em todos |
| Diretor e especialistas em sessões de verdade do Claude Code: planejar, distribuir, executar, conferir, e a trava de áreas | sucesso, depois dos consertos abaixo |
| Bot: Prólogo nos três desfechos, partida da 0.1.0 continuada, as duas partes do Capítulo 1 nos três planos de cada uma, plantão com a viatura e a moto e um dia de folga até a oficina | sucesso em 13 de 13, 0 erros de engine |
| Prévia 6 exportada para Linux: Prólogo, as duas partes do Capítulo 1 e plantão com a viatura e a moto, jogados pelo bot, e o teste de desempenho com a tela desenhada | sucesso em todos |
| Prévia 6 exportada para Windows: Prólogo, a parte 2 do Capítulo 1, plantão com a viatura e a moto e o teste de desempenho, no Wine 9.0, sem janela | sucesso em todos; a cópia de teste recebeu o mesmo ajuste da 0.1.0 que contorna uma falha do Wine, o arquivo entregue é o original |

O jogo e a esteira rodam com `tests/run_all.sh`: 102 etapas em cerca de 50 minutos, sem janela. O robô também dirige: no
`vehicle_test`, leva a viatura da base ao Centro Velho e de lá à orla com as ruas vazias. No plantão, faz uma ocorrência
inteira: atravessa o trânsito da tarde de sirene ligada, acha um carro com queixa de furto, manda encostar, conversa,
detém, leva no banco de trás e entrega na delegacia, só com os comandos de quem joga; depois pega as chaves da moto no
quadro da base, põe o capacete, vai até a orla parando nos sinais e desce. De folga, troca de roupa no vestiário, sai no
carro de Ventura, espera nas filas como qualquer motorista e paga o conserto e a lavagem na oficina do Pilha. As cenas
foram conferidas em imagens feitas com `tools/drive_shots`, `tools/traffic_shots`, `tools/call_shots`,
`tools/custody_shots`, `tools/garage_shots`, `tools/economy_shots`, `tools/wardrobe_shots` e `tools/workshop_shots`.

### Problemas encontrados e corrigidos

- Carro que mudava de faixa passava, uma vez a cada muitas horas simuladas, por dentro da ponta de outro.
- Quem estava no vermelho podia segurar quem estava no verde do outro lado.
- Ônibus de linha circular repetia a mesma parada quando o ponto seguinte ficava a mais de meia volta, e desistia
  do ponto que vem logo depois da esquina.
- No renderizador de Compatibilidade (celular sem Vulkan), as cores saíam escuras e saturadas demais, e a pintura dos
  carros distantes mudava a cada quadro.
- A luz dos postes sumia perto da câmera e, no perfil Baixo, cobria a rua com um véu claro.
- De dentro da viatura, a coluna dianteira tapava quase um quarto da tela.
- Numa rua de uma faixa só, o carro da frente parava para a sirene sem deixar largura, e a viatura ficava presa atrás
  dele. Quem achou foi o robô, ao atravessar a cidade no meio do trânsito. Quem encostava também parava atravessado, com
  a traseira tomando 40 cm do corredor.
- Num chamado de som alto, uma vez em milhares, um convidado aparecia dentro do prédio vizinho (já acontecia na 0.3.0).
- O relevo do morro cobria as escadarias (desde a 0.1.0): quem subia pisava em degraus que não se viam. O terreno agora é
  cavado por baixo delas, com patamares onde os becos se cruzam.
- Pessoas passavam por dentro umas das outras na calçada. No Centro cheio, isso tomava 5,5% do tempo de caminhada; agora,
  menos de 0,4%.
- Quem é alto atravessava o teto do carro com a cabeça. A folga agora é medida na lataria de cada modelo, e os mais
  altos escorregam um pouco no banco.
- Num confronto, quem começava fora da malha de caminhada ficava parado, e a cena não acabava.
- Quem fugia a pé atravessava abrigo de ônibus, banco e árvore. Um carro que se soltava depois de uma batida podia ficar
  preso atrás da viatura encostada nele.
- Quem parava em cima de uma batida de trânsito não tinha como sair dali e prendia a fila por até um minuto. Agora recua,
  com a luz de ré acesa, vira tudo e sai; se a outra faixa está cheia, alguém o deixa entrar.
- O cabelo comprido dos moradores era uma tábua solta atrás da orelha, e escapava pelo capuz. Agora tem volume, nasce
  junto do crânio e cai em mechas.
- Com uma pessoa ferida junto da parede, o parceiro escolhia um lugar dentro do prédio para socorrê-la e dava a volta na
  quadra para chegar lá.
- O céu de tempestade tinha buracos azuis, e o amanhecer era laranja em todas as direções. Agora a nuvem fecha o céu, e a
  cor quente fica do lado do sol. O asfalto, que de perto parecia quadriculado, ganhou grão de brita.
- **Quem atravessava a avenida olhava o sinal da rua errada** (desde o começo do trânsito, também na prévia 1): nas 79
  faixas de esquina com semáforo, o pedestre descia para a pista na hora em que o sinal ia abrir para os carros, e eram
  eles que freavam. O teste não via porque perguntava a cor à própria faixa; agora pergunta a quem passa por cima dela.
- Quem recebia ordem de encostar parado no vermelho, na faixa da esquerda, parava ali mesmo se alguém atravessasse na
  frente. Agora espera, e avança com cuidado se a ordem for repetida ou se a sirene tocar atrás dele.
- Quem encostava longe da viatura ia embora um segundo e meio depois, como se Ventura o tivesse largado ali, e o bairro
  perdia confiança nele. Agora só conta como abandono quem se afasta; quem vem chegando encontra o motorista esperando.
- À noite, o vermelho das lanternas riscava a roda do carro de trás.
- O nome "Arcos", no mapa da cidade, ficava em cima da pedra, longe do bairro.

Com o Porto Novo:

- Um socorro, uma vez em cada doze, não acontecia: o parceiro escolhia, ao lado da pessoa ferida, um lugar onde cabia,
  mas do outro lado de uma parede. Agora só serve o lugar a que se chega em linha reta.
- A viatura de apoio chamada de um trecho sem entrada para carros (a ponta da avenida da praia, o começo da avenida do
  cais) rodava à toa. Agora para no ponto mais perto a que se chega por dentro da mão das ruas.
- Quem fugia a pé podia se entregar por engano, achando que não havia saída; agora olha uma segunda vez antes.
- Uma batida ou um carro encostado dentro do túnel usava o chão da rua de baixo, e o rádio dava o nome da rua errada.
- Atalhos de pedestre atravessavam muro e grade nas quadras com pátio, e gente saía da loja andando contra a parede.
- No renderizador de Compatibilidade, o sol riscava de sombra as encostas voltadas para ele.
- Quem chegava à feira de repente encontrava gente demais: 48 pessoas completas onde o perfil pede 30. Quem só está de
  passagem agora sai mais cedo, sempre fora da vista.
- No mapa da cidade, os nomes dos lugares caíam uns em cima dos outros e do nome do bairro.
- A Central dizia "um motorista ligou de na Avenida Central". Eram quatro falas assim, e agora a validação dos dados
  recusa preposição em dobro.

Com a parte 2 do Capítulo 1 (quase tudo achado pelo robô que joga a missão):

- **Uma fila podia ficar presa num cruzamento por mais de um minuto e meio.** Um ônibus esperava espaço para entrar numa
  rua, e os carros menores da faixa ao lado, que cabem antes, passavam na frente dele sem parar. Agora quem chegou antes
  tem a vez; com a mesma rua e os mesmos carros, a maior espera caiu de 103 s para 33 s, que é um sinal vermelho.
- Dois dos três planos da operação mandavam entrar por uma porta que a missão deixava trancada. A validação dos dados agora
  acusa isso em qualquer operação.
- No plano do café, os dois homens que a Dona Marlene distrai ficavam virados para a rua, e viam Ventura antes de ele
  sair da mesa.
- Pulando a cinemática, o carro que foge às vezes não achava lugar na rua, e a perseguição não começava.
- Na vigia, o cartão de quem passava e o convite para falar com Pacheco apareciam em cima do portão. Com o olhar no alvo, a
  tela agora só mostra a vigia.
- Com todas as conclusões prontas, o mural de ligações cortava a última ficha. Agora ele se ajusta à quantidade.
- Em tela 4:3, duas anotações do livro de pesagem ficavam na beirada e mal se deixavam clicar.

Com as motos (só os três últimos são delas; os outros já existiam e apareceram agora):

- Um carro estacionado que levava uma batida e parava no meio da rua voltava a ser só desenho ali mesmo, e o trânsito
  passava por dentro dele. Agora ele conta como obstáculo enquanto está fora do lugar e volta para a vaga quando ninguém
  está olhando.
- Quem trocava de faixa logo depois de um cruzamento não contava com quem ainda estava saindo dele.
- Sentada no chão, ajoelhada ou ferida, a pessoa entrava com os pés até 43 cm no piso.
- A câmera de uma conversa podia cair dentro de quem estava em volta.
- O número da placa saía como ruído em parte dos carros.
- Quem recebia ordem de encostar na ponta de uma rua que sai do mapa parava atrás do muro invisível, onde Ventura não
  chega.
- Quem andava até um lugar encostado num veículo ficava rondando sem chegar.
- O documento entregue numa parada de trânsito ficava deitado na palma da mão, e de lado só se via um fio.
- A viatura de apoio desistia da vaga ao lado do meio-fio por causa de um veículo que estava depois dela.
- O ônibus fechava as portas e saía do ponto em cima da viatura que passava ao lado: antes de sair, só olhava os outros
  carros do trânsito. Agora quem está encostado espera a viatura passar.
- Com a viatura bloqueada pela Corregedoria, a missão continuava mandando Ventura entrar nela. Agora aponta o destino.
- Duas motos que esperavam o verde uma de cada lado da fila saíam juntas e se cruzavam na curva. Agora uma dá a vez à
  outra.
- Moto empurrada no descanso deslizava em pé por até nove metros; agora cai.
- Quem descia da moto antes de ela parar de todo a deixava cair.

Com a garagem:

- **No controle, os botões de confirmar e de voltar não faziam nada** nos menus nem nas escolhas de um diálogo (desde a
  0.1.0): só as direções. Agora A confirma e B volta, como o README já dizia.
- **Um muro fechava o pé do Beco da Pipa** (desde a 0.1.0): os moradores e quem foge o atravessavam, e Ventura ficava
  para trás. Agora há uma passagem, com uma rampa curta. Achado por um teste de perseguição que falhava uma vez em vinte
  ([BUG-002](../Documentation/registry/bugs.json)); dos trechos por onde se anda a pé, era o único em que isso acontecia.

Com a economia:

- **A sombra dos prédios clareava em volta da câmera** (desde a 0.1.0): num horário ruim, até 40% da imagem ficava ao sol
  onde devia estar à sombra e, no renderizador de compatibilidade, ruas e encostas inteiras. Agora os três renderizadores
  mostram a mesma sombra, do nascer ao pôr do sol ([BUG-003](../Documentation/registry/bugs.json)).
- **Pacheco às vezes ia embora sem se despedir**, comentando a rua em vez disso. A despedida agora passa na frente.
- Na farmácia mais estreita, quem comprava atravessava a gôndola. O teste das lojas agora percorre o caminho de cada um, da
  porta ao lugar.
- **O apoio pedido na ponta oeste do calçadão parava a 72 metros**, porque desistia da avenida que nasce na beira do mapa.
  E, com Ventura atrás de um muro, parava do outro lado dele, longe do portão. Agora encosta no lugar certo, conferido nos
  9.353 pontos por onde se anda a pé na cidade.
- **O ônibus parava torto em alguns pontos**, com a traseira a até 76 cm do meio-fio quando chegava depressa, e o teste
  das linhas passava ou não conforme a sorte. O motorista agora começa a virar antes e segura mais se falta rua: o pior
  ponto ficou em 64 cm, e o resultado não muda mais com a velocidade de quem chega.
- **Com alguém ferido ao lado do carro, o botão dizia "Dirigir"**, e não "Socorrer". Quem se feriu agora vem primeiro.
- Cinco testes dependiam do acaso ou da ordem dos lugares e falhavam de vez em quando. Um deles era o robô que anda por
  Ventura: entre duas pessoas paradas, ele achava que estava andando.

Com o estúdio (nos ensaios com o Claude Code):

- Nas sessões na nuvem, um agente não abre outro, e o Diretor ficava sem equipe. Agora ele devolve ordens de serviço
  prontas, a conversa principal abre os especialistas e leva os relatórios de volta a ele.
- A conversa principal respondia no lugar do Diretor, e parte dos pedidos ia direto ao código, sem abrir a Skill do
  assunto. O `CLAUDE.md` e as descrições agora dizem isso, e cada assunto abre a sua.
- O robô com fotos rodava sem desenhar, e a medição da multidão ignorava o perfil pedido.
- Os guias diziam que o Claude Code perdia a resposta de um conector depois de dois minutos. A documentação de hoje diz
  outra coisa: a chamada vai para segundo plano, e o resultado chega depois. Corrigido no guia da Skill e no da Unreal.
- No Windows, o texto que os comandos `ucs` passam a outro programa saía sem os acentos certos, e a trava das áreas lia
  torto um caminho com acento. Achado ao rodar o servidor MCP num Python de Windows.
- O Diretor achou cinco contradições no plano da garagem, já corrigidas, e uma falta: só o pátio da base do Carcará
  consertava e repunha munição. Hoje a do Porto também faz isso.

### Limitações conhecidas desta etapa

- Na campanha, a viatura e o parceiro só aparecem na parte 2 do Capítulo 1; o Prólogo e a parte 1 continuam a pé.
- Uma placa ou uma copa de árvore ainda pode ficar entre a câmera e quem fala.
- Ventura ainda não anda de ônibus.
- Quem dirige errado não muda de conduta ao ver uma viatura, com ou sem adesivo.
- Os quiosques da praia têm freguês, mas ainda não têm quem atenda: não vendem.
- As faixas pintadas nas vagas do hospital do Porto e do estacionamento do Elevado não aparecem: ficam sob o asfalto
  ([BUG-001](../Documentation/registry/bugs.json)).
- No renderizador do celular, o letreiro de dentro das lojas sai escuro ([BUG-004](../Documentation/registry/bugs.json)).
- Uma sessão nova do Claude Code só enxerga as Skills e os agentes no ramo `fase-4`, até ele ir para a `main`.
- Uma vez em centenas de execuções aceleradas e sem janela, a engine fechou sozinha na sua própria mistura de áudio. Não
  se repetiu, e nunca aconteceu em velocidade normal.
- Continua sem medição em placa de vídeo e em celular reais, sem APK gerado e sem teste em Windows de verdade.
- Os conectores da Unreal e da Unity não foram usados com o editor aberto, nem o do Blender com a janela dele: falta um
  computador que os tenha.

## Versão 0.3.0 — Fase 3 (Gameplay policial): concluída

Meta da fase: *abordagem e rendição, algemas e condução, rádio e chamados aleatórios, perseguição a pé,
combate cinematográfico não operacional, ferimentos e socorro, evidências com análise.*

| Item do plano | Situação |
|---|---|
| Abordagem e rendição | pronto: pedir para parar, conversar, revistar, liberar ou conduzir. Cada pessoa tem nome, ocupação, temperamento e rotina, e responde com ela. Aparência e endereço nunca contam, e um teste cobra isso |
| Algemas e condução | pronto: algema encenada, disputa de ritmo e de calma com quem resiste, condução a pé e entrega à viatura de apoio, com plateia que olha, comenta e filma |
| Rádio e chamados aleatórios | pronto: a Central oferece oito tipos de ocorrência perto do jogador, conforme a hora e o lugar, cada um com mais de um fim; o que Ventura promete tem hora marcada para cumprir |
| Perseguição a pé | pronto: ruas, praia, Centro e morro, com fôlego dos dois lados, multidão abrindo caminho, busca por testemunhas e descrição da roupa |
| Combate cinematográfico não operacional | pronto: chegada silenciosa, impasse conversado, tiroteio com cobertura, precisão, recarga e nervo, equipamento fictício, parceiro e suspeitos com IA. Dá para resolver sem disparar |
| Ferimentos e socorro | pronto: quem cai fica ferido e piora sem socorro; ambulância e viatura vêm sozinhas; ninguém morre |
| Evidências com análise | pronto: exame de perto, 21 anotações, 8 perguntas em dois casos, e conversas que mudam para quem investigou |
| Rostos vivos (pedido no fim da Fase 2) | pronto: piscada, olhar, expressão e boca acompanhando cada fala, em todos os personagens, com planos fechados nas falas que decidem a cena |
| Medir em computador e celular reais | **não feito**: o ambiente de desenvolvimento não tem placa de vídeo nem aparelho. Passa para a Fase 4 |
| Gerar e testar o APK Android | **não feito**: faltam o SDK, a chave de assinatura e um aparelho. Passa para a Fase 4 |

Além do pedido, a etapa entrega:

- **Capítulo 1, *Ferro-Velho*, parte 1 (*Boa Maré*)**, jogável do começo ao fim: 113 falas, 4 cinemáticas, 5 evidências e uma
  operação com três planos no Pátio da Boa Maré, cenário novo do Centro. As decisões do Prólogo mudam a
  conversa com a Major; se Ventura cai, há nova tentativa.
- **Plantão livre** no menu: patrulhar, abordar e atender chamados fora da campanha, com carreira à parte.
- **Campanha** com capítulos rejogáveis a partir do fim que se teve no anterior.
- Folha de serviço, 24 poses e 25 sons e músicas novos (rádio, algema, impasse, confronto, perseguição).

### Desempenho

Medido com `tools/police_bench` e `tools/crowd_bench`, sem janela, numa CPU de 4 núcleos: é o custo dos
scripts e da física por quadro. O desenho não entra, porque o ambiente não tem placa de vídeo. A 60 quadros
por segundo, cada quadro tem 16,7 ms.

| Cena no plantão | Perfil Alto (30 NPCs, 220 figurantes) | Perfil Baixo (15 NPCs, 50 figurantes) |
|---|---|---|
| rua movimentada | 2,5 ms | 1,7 ms |
| abordagem, com plateia | 2,6 ms | 1,7 ms |
| conversa, rostos de perto | 2,4 ms | 1,3 ms |
| perseguição | 3,2 ms | 1,9 ms |
| tiroteio, quatro suspeitos e o parceiro | 3,3 ms | 2,7 ms |

- O pior quadro isolado foi de 13 ms, no começo de uma perseguição.
- A multidão completa sozinha custa 1,66 ms (era 1,55 na 0.2.0), agora com rostos vivos e gente que desvia uma
  da outra.
- O mundo é montado em 4,4 s, dos quais 0,6 s são os catorze personagens da história.

| Personagem | Vértices | Triângulos | | Personagem | Vértices | Triângulos |
|---|---|---|---|---|---|---|
| Ventura | 17.653 | 24.914 | | Bira | 20.700 | 26.102 |
| Sgt. Pacheco | 20.501 | 21.976 | | Nando | 15.528 | 22.494 |
| Major Duarte | 15.287 | 21.708 | | Tito | 16.149 | 19.890 |
| Dona Rosa | 15.994 | 23.334 | | Léo | 15.740 | 22.646 |
| Seu Nonato | 17.428 | 25.394 | | Wesley | 15.774 | 22.962 |
| Dona Conceição | 16.137 | 23.678 | | Jô | 15.768 | 22.902 |
| Diego | 21.235 | 28.568 | | Dona Cida | 15.532 | 22.550 |

O aumento em relação à 0.2.0 está no rosto (pálpebras, boca e sobrancelhas que se mexem). Um pedestre tem no
máximo cerca de 5 mil vértices.

### Como executar

```bash
godot --path .
```

Para ir direto ao que esta fase trouxe:

```bash
godot --path . -- --plantao
```

```bash
godot --path . -- --missao=m01_boa_mare
```

Detalhes, opções de linha de comando, controles e builds: [`README.md`](../README.md).

### Testes desta etapa

| Teste | Resultado |
|---|---|
| Compilação dos 208 scripts | 0 erros |
| Validação de dados (`validate_data`) | 4.806 verificações, 0 falhas |
| Partidas da 0.1.0 e da 0.2.0, arquivo cortado (`save_test`) | 746 verificações, 0 falhas |
| Telas, HUD e toque em seis tamanhos (`ui_test`) | 6.325 verificações, 0 falhas |
| Trabalho policial (`police_test`) | 83 verificações, 0 falhas |
| Chamados, por todos os caminhos (`calls_test`) | 872 verificações, 0 falhas |
| Perseguição a pé (`pursuit_test`) | 200 verificações, 0 falhas |
| Confronto (`combat_test`) | 388 verificações, 0 falhas |
| Capítulo 1 (`chapter_test`) | 260 verificações, 0 falhas |
| Evidências (`evidence_test`) | 386 verificações, 0 falhas |
| Rostos vivos (`faces_test`) | 145 verificações, 0 falhas |
| Gerador de personagens (`characters_test`) | 856 verificações, 0 falhas |
| Comércio, rotina, multidão e mapa por células (`shops_test`, `routine_test`, `crowd_test`, `streaming_test`) | 587 verificações, 0 falhas |
| Fechar com trabalho em segundo plano (`exit_test`) | o programa encerra |
| Bot: Prólogo nos três desfechos, partida da 0.1.0 continuada e Capítulo 1 nos três planos | sucesso em 7 de 7, 0 erros de engine |
| Build Linux exportado: Prólogo, Capítulo 1 e partida da 0.1.0, jogados pelo bot | sucesso nos três |
| Build Windows exportado: Prólogo e Capítulo 1 jogados pelo bot no Wine 9.0, sem janela | sucesso nos dois; a cópia de teste recebeu o mesmo ajuste da 0.1.0 que contorna uma falha do Wine, o arquivo publicado é o original |

Tudo roda com `tests/run_all.sh` (34 etapas em cerca de 6 minutos, sem janela). A bateria e a repetição dos
testes com sorteio (de 3 a 9 vezes seguidas) acusaram três falhas raras, já corrigidas e listadas abaixo. As
telas e cenas foram conferidas em capturas feitas com as ferramentas `*_shots`.

### Problemas encontrados e corrigidos nesta etapa

Onze deles já existiam nas versões publicadas (0.1.0 e 0.2.0):

- **O letreiro de título, já invisível, continuava segurando os cliques** numa faixa no meio da tela, por
  cima dos menus.
- **Porta aberta barrava a passagem**: a colisão da folha ficava no vão. Andando de verdade, não dava para
  atravessar a porta aberta da casa do Diego.
- **Ventura prendia no canto entre um carro encostado e o meio-fio** ao correr para a calçada.
- **Vitrines, sacadas e janelas com pontilhado**: o sorteio feito no shader da fachada variava de um pixel
  para o outro.
- **Salvamento interrompido no meio podia perder a partida** (o celular encerra jogos em segundo plano): agora
  o arquivo novo só substitui o antigo depois de pronto, e há uma cópia de segurança.
- **Fechar o jogo podia travar a janela para sempre**, se ainda houvesse shaders em montagem: é uma falha da
  Godot 4.8 com tarefas de segundo plano na fila. Agora o jogo espera a fila esvaziar antes de sair.
- **O HUD e os botões de toque continuavam à mostra atrás dos menus**, e o título do mapa ficava escrito por
  cima da cidade.
- **No celular, os botões de pausa e de mapa ficavam em cima do minimapa**: agora formam uma coluna ao lado.
- **No celular, o mapa abria e não tinha botão para fechar**, nem zoom. Ganhou os dois, há um botão para o
  caderno, e o gesto de "voltar" do Android fecha a tela aberta em vez de encerrar o jogo.
- **Com a escala da interface no alto (até 130%), o caderno e as configurações passavam da tela**, e o botão
  VOLTAR ficava de fora: agora cada tela encolhe o bastante para caber.
- **Relógio, patente e nome do bairro sumiam sobre calçada ao sol**: ganharam contorno.

Do que entrou nesta fase:

- Multidão atravessando quem estava parado: agora contorna, ou pede licença quando não há por onde.
- Marcos da campanha mudavam junto com o jogo em andamento, e rejogar um capítulo podia misturar decisões.
- Conversa interrompida deixava a caixa de diálogo aberta.
- Gente da rua parada no meio do enquadramento: a cada corte de câmera, quem só está passando reaparece
  adiante no próprio caminho.
- Rostos escuros na sombra: a luz de rosto dos diálogos agora mede a pele de cada um.
- Viatura de apoio que parava na rua mais perto em linha reta, às vezes do outro lado do quarteirão (até 227 m
  de caminhada): agora compara a caminhada até cada rua em volta, nos dois sentidos, usa a avenida da orla, e no
  morro o policial sobe para buscar.
- Viatura de apoio que segurava a rua: longe da vista, o embarque termina na hora; presa atrás de alguém,
  ela pede passagem.
- Na disputa da algema, a legenda da fala cobria os botões.
- No celular, o botão ABORDAR saía da tela pela direita, e os painéis de munição e de custódia e uma pilha de
  avisos ficavam debaixo dos botões. A munição agora vai escrita neles, e o HUD recua do recorte da câmera.
- No meio de uma perseguição, o jogo oferecia cumprimentar quem passava.
- Num impasse, quem respondia pelo grupo podia se proteger longe demais para ouvir, e a conversa não abria.
- Cada pessoa percorria a lista das trinta poses a cada quadro, mesmo usando uma: a multidão ficou 17% mais leve.
- Quem se soltava da algema podia ser segurado de novo antes do primeiro passo: agora Ventura perde o equilíbrio
  por um instante, e quem foge ganha uns passos.
- Num furto, quem levou podia estar a poucos metros da vítima, quando o caminho dava a volta no quarteirão.
- Quem caía do mapa por uma fresta ficava caindo: agora volta para onde pisou firme por último.
- Linha do cabelo em degraus nos pedestres e barra serrilhada de lenços e capuzes.

### Limitações conhecidas

- **Hardware**: continua sem medição em placa de vídeo e celular reais; os testes visuais usaram
  renderização por software.
- **Android**: o APK ainda não foi gerado nem testado em aparelho; os botões de toque do trabalho
  policial só foram conferidos em simulação de tela.
- **Windows real**: o executável só foi testado no Wine, sem janela.
- **Voz**: as falas aparecem como texto e a boca acompanha as sílabas, mas não há dublagem gravada.
- **Personagens**: cabelo e roupa sem textura (cor por vértice).
- **Cidade**: não há veículos dirigíveis nem trânsito (é da Fase 4); a viatura e a ambulância andam em linha
  reta pela via.
- **História**: o Capítulo 1 para na metade; a parte 2 depende do Porto Novo, que é da Fase 4.
- **Arte**: prédios e objetos continuam procedurais e estilizados.

## Versão 0.2.0 — Fase 2 (Primeiro bairro): concluída

Meta da fase: *carregamento do mapa por células (streaming), interiores extras, rotinas de NPC
(trabalho, casa, comércio), trânsito de pedestres mais denso e arte final dos personagens principais.*

| Item do plano | Situação |
|---|---|
| Carregamento do mapa por células | pronto: a camada de detalhe (postes, árvores, objetos, carros parados, fios, letreiros, mobília) em células de 128 m, montada em segundo plano em volta do jogador e da câmera, com orçamento de 3 ms por quadro |
| Interiores extras | pronto: 86 lojas com interior (padaria, botequim, farmácia), com porta de enrolar, horário e luz; fecham em operação policial |
| Rotinas de NPC | pronto: cerca de 1.080 moradores com casa, trabalho e agenda de 24 h, funcionários das lojas em turnos, chuva e operação policial mudando a rua |
| Trânsito de pedestres mais denso | pronto: multidão com nível de detalhe. No perfil Alto, até 30 NPCs completos perto e 220 figurantes até 170 m; no Baixo, 11 e 50 até 110 m. Os dois tipos se trocam sem emenda |
| Arte final dos personagens principais | pronto: os sete personagens da história têm rosto esculpido (olhos com íris e pálpebras, nariz, lábios, orelhas, sobrancelhas), traços próprios de cada um em `characters.json`, mãos com dedos, cabelo com linha de cabelo, boné, boina, capuz e turbante, e roupa com gola, cinto, bolsos, solado e emblema |

Além do pedido, a etapa entrega: ombros novos para todos os personagens, vitrines que mostram
prateleiras quando a loja está aberta, sirene que faz as pessoas pararem e olharem, painel de
desempenho (F3) com células, agendas e figurantes, cinco baterias de teste novas e cinco
ferramentas de captura e medição.

A montagem do mundo leva cerca de 4 s sem janela nesta máquina (3,1 s na 0.1.0): o streaming
economizou uns 0,4 s, e as agendas dos moradores e os personagens principais acrescentaram cerca de
0,3 s e 0,5 s.

### Desempenho da multidão

Medido sem janela nesta máquina (4 núcleos, sem placa de vídeo), com `tools/crowd_bench`: tempo de
CPU por quadro com o mundo montado e o jogador no calçadão ao meio-dia. O desenho não entra na
conta; na placa de vídeo, todos os figurantes são uma chamada de desenho só.

| Configuração | NPCs completos | Figurantes | Quadro |
|---|---|---|---|
| sem multidão | 0 | 0 | 0,39 ms |
| perfil Alto sem figuração | 30 | 0 | 0,98 ms |
| só figuração (perfil Alto) | 3 | 220 | 0,92 ms |
| perfil Alto completo | 30 | 221 | 1,54 ms |
| perfil Baixo completo | 13 | 50 | 0,86 ms |

Cada figurante custa cerca de 2–3 µs por quadro; cada NPC completo, cerca de 20 µs. Os 220
figurantes custam como uns 25 NPCs, e enchem a rua até 170 m.

### Personagens principais

| Personagem | Vértices | Triângulos |
|---|---|---|
| Ventura | 11.488 | 16.696 |
| Sgt. Pacheco | 12.805 | 14.272 |
| Major Duarte | 9.862 | 14.428 |
| Dona Rosa | 10.541 | 15.998 |
| Seu Nonato | 11.354 | 17.106 |
| Dona Conceição | 10.040 | 15.830 |
| Diego | 13.445 | 18.868 |

Um pedestre tem no máximo 2.809 vértices. Os sete são montados na tela de carregamento, em cerca de
0,5 s no total, e ficam guardados para não travar o jogo quando entram em cena.

### Como executar

```bash
godot --path .
```

Detalhes, opções de linha de comando, controles e builds: [`README.md`](../README.md).

### Testes desta etapa

| Teste | Resultado |
|---|---|
| Compilação dos 107 scripts | 0 erros |
| Validação de dados (`tests/validate_data.tscn`) | 949 verificações, 0 erros |
| Streaming por células (`tests/streaming_test.tscn`) | 17 verificações, 0 falhas |
| Comércio com interior (`tests/shops_test.tscn`) | 361 verificações, 0 falhas |
| Rotina da cidade (`tests/routine_test.tscn`) | 162 verificações, 0 falhas |
| Multidão com nível de detalhe (`tests/crowd_test.tscn`) | 64 verificações, 0 falhas |
| Gerador de personagens (`tests/characters_test.tscn`) | 558 verificações, 0 falhas |
| Bot, desfechos "conduzido", "algemado" e "liberado" | sucesso nos três, 0 erros de engine |
| Build Linux exportado jogando o Prólogo pelo bot | sucesso |
| Build Windows exportado jogando o Prólogo pelo bot no Wine 9.0, sem janela | sucesso; a cópia de teste recebeu o mesmo ajuste da 0.1.0 que contorna uma falha do Wine, o arquivo publicado é o original |

Tudo roda com `tests/run_all.sh` (cerca de 4 minutos, sem janela). Capturas de conferência foram
geradas e revisadas com as ferramentas `shop_shots`, `routine_shots`, `crowd_shots` e
`character_shots`.

### Problemas encontrados e corrigidos nesta etapa

- Árvores, lixeiras e orelhões na frente das portas das lojas: o comércio agora limpa a entrada.
- Vitrines acesas eram painéis brancos: passaram a mostrar prateleiras e produtos.
- Os pisos das lojas e da casa do Diego ficavam molhados na chuva e azulados pela luz do céu.
- A porta de enrolar podia fechar com o jogador dentro: agora espera ele sair.
- Os NPCs perto do jogador demoravam a aparecer: os sorteios de lugar perdiam tentativas em pontos
  longe demais, e uma falha num tipo de lugar cancelava a vez inteira.
- Depois de um teleporte ou de uma cena cortada, a rua ficava vazia na frente da câmera por vários
  segundos: agora ela é preenchida na hora.
- Rostos: boca borrada e larga demais, sombra do nariz parecendo bigode, mandíbula em V, linha do
  cabelo em degraus (com blocos brancos sob a boina do Seu Nonato), boné e capuz parecendo
  capacete e o turbante com listras que pareciam chamas.
- Corpos: ombros como "ombreiras", mãos de luva sem dedos, solado sobrando atrás do calcanhar e
  pulso de pele aparecendo entre a manga e a luva tática.

### Limitações conhecidas

- **Hardware**: continua sem medição em placa de vídeo e celular reais; os testes visuais usaram
  renderização por software.
- **Android**: o APK ainda não foi gerado nem testado em aparelho.
- **Personagens**: rosto sem expressões nem boca mexendo na fala, e cabelo e roupa sem textura
  (cor por vértice). Pedestres continuam com o modelo simples.
- **Cidade**: além dos lugares da missão, só padarias, botequins e farmácias têm interior; os
  moradores somem ao entrar em casa e voltam ao sair. Não há trânsito de veículos (é da Fase 4).
- **Arte**: prédios e objetos continuam procedurais e estilizados.

## Versão 0.1.0 — Fase 1 (Fundação): concluída

Meta da etapa: *um personagem controlável em terceira pessoa, um ambiente urbano 3D inspirado no Rio de
Janeiro, uma câmera funcional, movimentação, interação básica e uma primeira missão demonstrativa.*

| Item pedido | Situação |
|---|---|
| Personagem controlável em 3ª pessoa | pronto: andar, correr, andar devagar, agachar, pular, degraus, fôlego, vida, dano de queda |
| Ambiente urbano 3D inspirado no Rio | pronto: 5 bairros em ~1,2 × 1,0 km (orla, Zona Sul, Centro, Arcos, comunidade) |
| Câmera funcional | pronto: sobre o ombro, desvia de paredes, zoom, controle por mouse/analógico/toque, planos de cinema e de diálogo |
| Movimentação | pronto, com teclado e mouse, controle e toque |
| Interação básica | pronto: conversar, examinar, coletar evidência, bater, abrir porta |
| Primeira missão demonstrativa | pronto: Prólogo com 18 objetivos (15 ou 16 por partida, conforme as escolhas), 8 diálogos (73 falas), 5 cinemáticas, 3 pistas e 3 desfechos |

Além do pedido, a etapa já entrega: ciclo de 24 h, seis climas, ambiente sonoro, música, menu principal,
pausa, mapa, minimapa, caderno, configurações, controles de toque, salvamento, resumo da missão,
reputação, XP e patente.

### Como executar

```bash
godot --path .
```

Detalhes, opções de linha de comando, controles e builds: [`README.md`](../README.md).

### Testes desta etapa

| Teste | Resultado |
|---|---|
| Compilação dos 83 scripts | 0 erros |
| Validação de dados (`tests/validate_data.tscn`) | 949 verificações, 0 erros, 0 avisos |
| Teste de mutação do validador (3 erros injetados nos dados) | os 3 detectados |
| Bot, desfecho "conduzido" (associação, carona, Conceição junto) | sucesso, 0 erros de engine |
| Bot, desfecho "algemado" (abordagem direta, a pé, sem Conceição) | sucesso, 0 erros de engine |
| Bot, desfecho "liberado" (carona, sem Conceição) | sucesso, 0 erros de engine |
| Salvar → voltar ao menu → continuar | posição, flags e evidências restauradas |
| Partida renderizada com capturas (Vulkan por software) | sucesso; 30 capturas geradas, as de cada tipo de tela revisadas |
| Build Linux exportado jogando o Prólogo pelo bot | sucesso |
| Build Windows exportado | gerado (executável PE de 64 bits); não executado, não há Windows no ambiente |

Tudo roda com `tests/run_all.sh` (cerca de 3 minutos, sem janela).

### Problemas encontrados e corrigidos nesta etapa

- Câmera ficava dentro da cabeça do personagem (o braço era zerado a cada quadro), deixando Ventura
  invisível: a câmera foi reescrita com varreduras de colisão próprias.
- Câmera "atrasava" atravessando o mapa depois de teletransportes: o seguimento agora detecta saltos.
- Caixa de diálogo fora da tela e cartela de título que não sumia ao pular a cinemática: a interface
  passou a usar âncoras (`UITheme.anchor`) e o pulo limpa título e legenda.
- Escolhas de diálogo cobertas pela faixa de cinema: a caixa agora fica sempre acima dela.
- Em cômodos apertados o ombro de Ventura tapava quem falava: os planos de diálogo agora testam vários
  ângulos e escolhem o primeiro com visão livre.
- Condição de flag comparando texto com verdadeiro/falso fazia a cinemática da carona ser pulada.
- A sirene da viatura gerava um erro por quadro (quase 2 mil por partida) ao ler um parâmetro global do shader.
- O cartão de "nova pista" aparecia por cima das cenas; agora espera a cena acabar e é descartado
  quando a missão termina (não aparece mais atrás do resumo).
- Avisos de progresso duplicados empilhavam na tela; agora são no máximo três, sem repetir o objetivo.
- A configuração "Escala da interface" existia no arquivo mas não fazia nada: agora funciona.
- No celular, o toque não funcionaria nos menus (faltava a emulação de mouse por toque); ligado, com
  cuidado para não pular a fala duas vezes nem arrastar o mapa em dobro.

### Limitações conhecidas

- **Hardware**: o ambiente de desenvolvimento não tem placa de vídeo. Os testes visuais usaram
  renderização Vulkan por software; o desempenho em PC e celular reais ainda não foi medido.
- **Android**: o perfil de exportação existe, mas o APK não foi gerado (exige SDK, JDK e chave) e os
  controles de toque não foram testados em aparelho.
- **Arte**: personagens, prédios e objetos são procedurais e estilizados (low-poly). Servem para
  jogar e testar, não são a arte final.
- **Áudio**: sons e músicas sintetizados; não há dublagem gravada (as falas aparecem como texto).
- Ao fechar o jogo, a engine imprime "resources still in use at exit": inofensivo, vem de caches estáticos.

## O que ainda falta (por fase do plano)

| Fase | Conteúdo | Situação |
|---|---|---|
| F1 Fundação | personagem, câmera, mapa inicial, interação, missão demonstrativa, UI base | **concluída** |
| F2 Primeiro bairro | carregamento do mapa por células (streaming), interiores extras, rotinas de NPC (trabalho, casa, comércio), trânsito de pedestres mais denso, arte final dos personagens principais | **concluída** (versão 0.2.0) |
| F3 Gameplay policial | abordagem e rendição, algemas e condução, rádio e chamados aleatórios, perseguição a pé, combate cinematográfico não operacional, ferimentos e socorro, evidências com análise | **concluída** (versão 0.3.0) |
| F4 Mundo aberto | veículos dirigíveis, viatura, trânsito com IA, túneis e avenidas, Porto Novo, Zona Oeste, mata, hospitais e bases, atividades secundárias, economia | **em andamento**: viatura, motos, garagem, economia, trânsito, trabalho policial de viatura, Porto Novo e a parte 2 do Capítulo 1 prontos |
| F5 Modo história | Capítulos 1 a 4, cinemáticas, escolhas com efeito entre capítulos, imprensa, dublagem | Prólogo e Capítulo 1 completo (duas partes) prontos; o resto só como sinopse |
| F6 Polimento | otimização medida em aparelhos, acessibilidade, localização, arte e áudio finais, lojas | não iniciada |

## Próximos passos (Fase 4 — Mundo aberto)

A ordem, o que cada tarefa pede e o que ainda depende de decisão ficam no
[roteiro de desenvolvimento](../Documentation/DEVELOPMENT_ROADMAP.md). Em resumo:

1. **Atividades secundárias** (F4.6d), que esperam a aprovação do desenho.
2. **Fechar a versão 0.4.0** (F4.7).
3. **Medir desempenho em hardware real** (PC médio e um Android intermediário) com o painel F3 e ajustar os
   perfis de qualidade, agora também com trânsito.
4. **Gerar e testar o APK Android** e ajustar os controles de toque em aparelho.
