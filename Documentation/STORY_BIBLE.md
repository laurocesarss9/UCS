# Bíblia da história

Quem são as pessoas, o que já aconteceu, o que cada escolha deixou e o que falta contar. O roteiro cena a cena do que
está pronto fica em [docs/03_HISTORIA.md](../docs/03_HISTORIA.md); o texto que vale é o de `data/dialogues/` e
`data/cinematics/`. Se este documento e as falas discordarem, valem as falas, e o documento se corrige.

**Quem pode mudar o rumo da história é quem dirige o projeto.** Aqui, o que está escrito como **Proposta** ainda não foi
aprovado e não pode virar missão antes disso.

## 1. Premissa

**Davi Ventura** cresceu no Morro do Sabiá, foi o primeiro da turma no curso de formação e volta de farda para patrulhar
a cidade onde todo mundo sabe o seu nome. A campanha pergunta uma coisa só, de quatro jeitos: **a mesma medida vale para
todo mundo?** Para o menino que furtou, para o colega que assinou, para o chefe que mandou, para o próprio irmão.

Frase que define o tom, de Pacheco: *"Tático é quem resolve sem precisar dar um tiro."*

## 2. Linha do tempo

| Quando | O que aconteceu | Fonte |
|---|---|---|
| há 38 anos | Seu Nonato abre a banca na Rua das Amendoeiras | personagem |
| há 23 anos | Pacheco entra na polícia; mais tarde perde o joelho na Ladeira do Sabiá, atrás de um rapaz que hoje conserta o carro dele (`pilha`) | conversa de viatura, oficina |
| há 22 anos | Dona Rosa abre a Conecta Cell | personagem |
| há 15 anos | Aguiar assina a primeira saída irregular do depósito: trinta ventiladores para a creche da rua dele. O Galego guarda o papel | `dlg_m02_cais` |
| antes do jogo | Caio deve ao Galego; a dívida, "trezentos e quarenta quilos", é passada à Firma. Ninguém na história sabe onde ele está | `dlg_m02_galego` |
| **dia 1**, 7 h | **Prólogo**: furto na Conecta Cell, subida ao Sabiá, Diego | `m00_primeiro_plantao` |
| **dia 3**, fim da tarde | **Capítulo 1, parte 1**: pátio da Boa Maré, o carimbo do depósito | `m01_boa_mare` |
| **uma semana depois**, manhã | **Capítulo 1, parte 2**: ferro-velho, a prensa, Aguiar, a página do Caio | `m02_dois_pesos` |

O plantão livre acontece fora dessa linha: nada do que se faz nele muda a campanha.

## 3. Personagens

Ficha para escrever, dirigir voz e modelar. A coluna **ID** é a que aparece nos dados; a aparência está em
`data/narrative/characters.json`. Frase entre aspas é fala do jogo.

### Os três da viatura

| ID | Quem é | Quer | Esconde ou teme | Como fala |
|---|---|---|---|---|
| `ventura` | Soldado **Davi Ventura**, protagonista, cria do Sabiá, primeiro da turma | ser um policial que a mãe não estranhe | que o irmão apareça num papel da polícia, e que ele mesmo dobre esse papel | pouco e direto; muda de assunto quando dói |
| `pacheco` | Sargento **Edson Pacheco**, 23 anos de rua, joelho ruim, filha que passou para enfermagem | chegar à reforma sem ter vergonha de nada | ter sido amigo de alguém que ele deveria ter visto | irônico, econômico; carinho disfarçado de bronca |
| `duarte` | Major **Helena Duarte**, comandante do Carcará | limpar a casa sem derrubar o teto | não saber até onde vai | frases curtas, pergunta que já sabe a resposta |

### Quem mora e trabalha na cidade

| ID | Quem é | O que move | Como fala |
|---|---|---|---|
| `rosa` | **Rosa Albuquerque**, dona da Conecta Cell | não quer prisão, quer a loja aberta | rápida, prática |
| `nonato` | **Raimundo Nonato**, jornaleiro | viu todo mundo crescer | manso, conta história para dizer uma coisa |
| `conceicao` | **Maria da Conceição Rocha**, presidente da Associação, professora aposentada | não perder mais nenhum aluno | firme, chama Ventura de "Davi" e de "menino" |
| `diego` | **Diego Santos**, 19 anos, ex-aluno do projeto; a mãe, Dona Lúcia, precisa de insulina | pagar uma dívida que não é só dele | defensivo, orgulhoso, inteligente |
| `cida` | **Aparecida Moreira**, café na esquina da Boa Maré há onze anos | vender e não se meter | vê tudo, diz metade |
| `marlene` | **Marlene Couto**, 47 anos, pastel na Feira do Elevado | o filho de volta | ocupada, afetuosa, sem medo de farda |
| `pilha` | **Wanderley Nunes**, 41 anos, mecânico, dono da oficina do Porto Novo. É o rapaz do rádio de pilha: dessa corrida, ele saiu com o apelido e Pacheco, com o joelho | serviço bem-feito e conta acertada | ouve o carro antes de falar em preço; brinca com o passado, sem se desculpar por ele |
| `caue` | **Cauê Couto**, 19 anos, aprendiz no ferro-velho | provar que sabe ler as coisas | brinca quando está assustado |
| `wesley` | **Wesley Andrade**, 24 anos, diarista e estudante à noite | não perder a prova | educado, ansioso |
| `jo` | **Joana Batista**, diarista, mãe de três | terminar o turno | seca, precisa, lembra de tudo |
| `rute`, `everaldo` | enfermeira-chefe do hospital do Porto e técnico da UPA | atender por gravidade | secos e engraçados |
| `telma`, `cassio`, `prates` | escrivã, inspetor e cabo de plantão na base do Porto | que o papel diga a verdade | perguntam o que está faltando |

### Quem está do outro lado

Ninguém aqui é vilão de história em quadrinhos. Cada um tem uma conta que fecha para ele.

| ID | Quem é | A conta que ele faz |
|---|---|---|
| `galego` | **Baltasar Nogueira**, 61 anos, dono do ferro-velho; cortês, serve café a quem vem prendê-lo | "Tudo tem peça, meu filho, e toda peça tem preço. Eu só anoto." Também é pesado: pela Firma |
| `aguiar` | Subtenente **Osvaldo Aguiar**, 54 anos, guarda do depósito, compadre de Pacheco e padrinho da filha dele, canhoto | começou por uma boa ação. "Depois eu já não assinava pra ele, filho. Eu assinava pro papel." |
| `bira` | **Ubirajara Monteiro**, encarregado da Boa Maré, pai da Lívia | é trabalho, e às cinco e meia ele busca a filha |
| `nilo` | **Nilo Fontes**, 48 anos, opera a prensa e gosta do Cauê | não pergunta o que vem dentro do carro |
| `nando`, `tito`, `leo`, `celio`, `italo`, `dirceu` | seguranças, olheiro e porteiro | ninguém ali é chefe de nada |

### Quem ainda não apareceu

| Quem | O que se sabe | Cuidado |
|---|---|---|
| **Caio Ventura** | irmão de Davi; jogava bola com Diego; "Caio V." na página da direita do livro | nunca apareceu nem falou. A primeira aparição é uma decisão grande: não gaste em cena pequena |
| **A mãe de Ventura** | mora no Sabiá, na mesma casa, e "não desce" | citada pela Major no fim do Capítulo 1: "liga pra sua mãe" |
| **A Firma** | no papel, empresa de segurança da Zona Oeste: nota fiscal, uniforme, adesivo na porta das lojas. "Quem tira o adesivo, fecha" | nome, símbolo e método inventados, sempre |

## 4. Organizações

- **Grupamento Tático Carcará**: gente boa e gente cansada na mesma sala. A Major sabe que o vazamento vem de dentro.
- **O depósito**: recebia o que a polícia apreendia e devolvia ao Galego, com termo de saída já assinado.
- **O caminho da carga**: loja furtada → Boa Maré (desmonta) → ferro-velho do Galego (pesa e some com o resto) → a
  Firma.
- **O livro da balança**: na coluna da esquerda, sucata; na da direita, gente, com a dívida em quilos.
- **Projeto Sabiá Social**: perdeu a verba. É de onde saíram Diego e a mochila.

## 5. Capítulos prontos

### Prólogo — Primeiro Plantão (`m00_primeiro_plantao`)

Seis celulares furtados, um moletom, uma mochila com crachá. No fim da escadaria, um menino que devia dinheiro.
**Decisão:** o que fazer com Diego. **Deixa:** o nome do Galego e a primeira ideia de qual é a regra de Ventura.

### Capítulo 1, parte 1 — Boa Maré (`m01_boa_mare`)

Um pátio que está sempre varrido quando a polícia chega. Três jeitos de entrar, um encarregado que tem hora para sair, e
um recibo com o carimbo do depósito da própria polícia. **Decisão:** a quem mostrar o carimbo. **Deixa:** o vazamento é
interno.

### Capítulo 1, parte 2 — Dois Pesos (`m02_dois_pesos`)

Três salas, três horários falsos e um telefone que toca às nove. Um rapaz no porta-malas de um carro na fila da prensa.
Um compadre com a mão no papel. **Decisões:** como levar Aguiar e o que fazer com a página do Caio. **Deixa:** a Firma.

## 6. Escolhas e o que elas carregam

A tabela diz onde cada decisão é cobrada hoje. **"Ainda não cobrada"** é matéria-prima para os próximos capítulos: use
antes de inventar outra.

| Flag | Valores | Já é cobrada em | Vale lembrar |
|---|---|---|---|
| `desfecho` | algemado, conduzido, liberado | Capítulo 1 inteiro; a Major compara Diego com Aguiar | é a régua da campanha |
| `abordagem` | associacao, direta | Prólogo | como Ventura entra no morro |
| `conceicao_acompanha` | sim, não | Prólogo | ela subiu com ele? |
| `postura` | humilde, confiante | ainda não cobrada | a primeira impressão de Pacheco |
| `rosa_empatia` | sim | ainda não cobrada | Dona Rosa tem motivo para confiar |
| `insulina` | base, ventura | ainda não cobrada | quem pagou o remédio de Dona Lúcia |
| `pista_galego` | sim | ainda não cobrada | Ventura soube do nome antes de todos |
| `contou_major` | contou, escondeu | parte 1 | quem soltou Diego disse ou não |
| `plano`, `plano_porto` | três planos cada | a própria operação e a cinemática | — |
| `patio_como`, `desmanche_como` | como a operação acabou, e como cada pessoa saiu dela | relatórios e conversas | há um valor por pessoa (`patio_como_bira`) |
| `prometeu_ligacao`, `ligou_filha` | prometeu, cumpriu | parte 1 | a Lívia ouviu a voz do pai? |
| `wesley_prova` | liberado, ficou | parte 1 | fez ou perdeu a prova |
| `carimbo` | relatorio, major, guardado | parte 2 inteira | o primeiro papel que ele dobrou |
| `carimbo_entregue`, `carimbo_negou` | — | parte 2 | mentiu para a Major de cara limpa? |
| `prometeu_marlene` | prometeu, não prometeu | parte 2 | — |
| `caue_como` | ileso ou de braço quebrado | parte 2 | dá para encontrar o Cauê depois |
| `fuga_aguiar`, `pasta_aguiar` | alcançou, perdeu, desistiu; inteira, metade | parte 2 | meia pasta: nomes que ninguém vai saber |
| `entrega_aguiar` | algemado, sem_algema, sozinho | parte 2 | a mesma medida para os dois? |
| `folha_caio` | contou, entregue, guardada | parte 2 | com que confiança a Major começa o Capítulo 2 |
| `major_sabe_dentro` | sim | ainda não cobrada | Ventura chegou sozinho à conclusão |
| `propina` | sim, enquanto não contar | parte 2: o cais e o relatório | aceitou dinheiro de motorista na rua, e alguém sabe |
| `propina_contou`, `propina_negou` | sim | parte 2 | devolveu, ou mentiu para a Major sobre isso |

As conclusões do caderno também viram fato: `deduziu_` mais o nome da pergunta (em `data/narrative/analise.json`). Quem
investigou chega à conversa sabendo; quem não investigou ouve de outra pessoa. **Nunca feche a história para quem não
ligou as provas.**

Todas as flags, com os valores que existem nos dados:

<!-- gerado: ids flag -->
| ID | Nome |
|---|---|
| `abordagem` | associacao; direta |
| `aguiar_conversa` | cuida; cuido |
| `cap1_parte1` | true |
| `cap1_parte2` | true |
| `carimbo` | guardado; major; relatorio |
| `carimbo_entregue` | true |
| `carimbo_negou` | true |
| `carona` | false; true |
| `conceicao_acompanha` | true |
| `contou_major` | false; true |
| `desfecho` | algemado; conduzido; liberado |
| `desmanche_como` |  |
| `desmanche_de_novo` | true |
| `dica_carimbo` | true |
| `entrega_aguiar` | algemado; sem_algema; sozinho |
| `falou_cida` | true |
| `falou_dirceu` | true |
| `falou_galego` | true |
| `falou_nilo` | true |
| `falou_wesley` | true |
| `folha_caio` | contou; entregue; guardada |
| `fuga_aguiar` |  |
| `insulina` | base; ventura |
| `ligou_filha` | false; true |
| `major_sabe_dentro` | true |
| `pasta_aguiar` | inteira; metade |
| `patio_como` |  |
| `pista_cobranca` | true |
| `pista_galego` | true |
| `plano` | cerco; frente; silencio |
| `plano_porto` | feira; lateral; portao |
| `postura` | confiante; humilde |
| `prologo_concluido` | true |
| `prometeu_ligacao` | false |
| `prometeu_marlene` | false; true |
| `propina_contou` | true |
| `propina_negou` | true |
| `rosa_empatia` | true |
| `sabe_bira` | true |
| `wesley_prova` | false; true |
<!-- fim -->

## 7. O que falta contar

### O que está decidido

Título e resumo dos três capítulos, publicados em `data/narrative/chapters.json`:

| Capítulo | Título | Resumo |
|---|---|---|
| 2 | A Firma | Uma milícia fictícia oferece "segurança" ao comércio da Zona Oeste. Alguém de dentro da corporação está do lado errado. |
| 3 | Maré Cheia | Uma operação mal planejada coloca civis em risco. Ventura escolhe entre a ordem e a própria consciência. |
| 4 | Asfalto e Morro | A imprensa expõe a unidade. Reputação, lealdade e a vida de quem Ventura ama entram em jogo. Fecha a campanha. |

### Pontas soltas que os capítulos precisam puxar

1. **Onde está Caio**, e por que a dívida dele valia trezentos e quarenta quilos para a Firma.
2. **Quem mais assinou.** A pasta de Aguiar tem quinze anos de nomes; inteira ou pela metade, alguém ficou com medo.
3. **Os papéis dobrados.** Quem guardou o carimbo e a página ouviu da Major: "Não vai ter um terceiro".
4. **O adesivo na porta.** As lojas da Zona Oeste pagam para ter paz de quem vende a paz.
5. **Pacheco sem o compadre.** Ele contou as prateleiras até de madrugada. A filha dele sabe quem pagou o jaleco?
6. **A mãe que não desce.** E o que ela já sabia sobre Caio.
7. **Diego, Cauê, Lívia, Wesley.** Gente que o jogador ajudou ou não, e que pode aparecer vivendo, sem ser prêmio.
8. **A imprensa.** Existe como reputação desde a 0.1.0 e ainda não tem rosto nem cena. O Capítulo 4 depende dela.

### Proposta de esqueleto, a aprovar

Cada capítulo com um lugar novo, uma mecânica já pronta usada de outro jeito e uma pergunta. Serve de ponto de partida
para a conversa, não de roteiro.

| Capítulo | Lugar | O que se joga | Pergunta |
|---|---|---|---|
| 2 · A Firma | Zona Oeste | ronda, vigia, encostar carro, comerciante que não quer denunciar | quem protege de quem protege? |
| 3 · Maré Cheia | segunda comunidade, à beira da baía | uma operação que dá errado e o resgate de quem ficou no meio | qual ordem se desobedece? |
| 4 · Asfalto e Morro | a cidade inteira, e o Sabiá de novo | escolhas de volta, gente de volta, o caso contra a própria casa | a regra vale para o meu irmão? |

## 8. Como escrever para o UCS

1. **Original sempre.** Sem personagem, fala, bordão, cena ou símbolo de outra obra, nem pessoa, grupo ou unidade real.
2. **Todo mundo tem uma conta que fecha para si.** Se um personagem só existe para estar errado, ele ainda não está
   pronto.
3. **Consequência no lugar de moral.** O jogo mostra o custo; quem conclui é o jogador.
4. **Sem manual.** Abordagem, algema e arma são encenadas. Nenhuma fala ensina procedimento.
5. **Ninguém morre em cena**, e quem só trabalha no lugar nunca é alvo.
6. **Medo não é culpa.** O rosto mostra o que a pessoa sente, não se ela deve.
7. **Frase curta, uma ideia por fala**, até 240 letras, com voz própria. Leia em voz alta: se dois personagens poderiam
   dizer a mesma frase, reescreva.
8. **Três opções no máximo**, todas defensáveis. Se uma delas é a certa óbvia, não é escolha.
9. **Falhar segue em frente.** Quem perde a perseguição encontra a pessoa por outro caminho, e alguém comenta.
10. **Plano fechado (`"shot": "close"`) é para a fala que muda a cena.** Poucas por conversa.
11. Cada fala tem um código de voz único (`vo`), no formato `m<missão>_<personagem>_<número>`. Fala que sai do jogo
    aposenta o código; ele nunca volta para outra frase.
12. Texto de rua (abordagem, chamado, trânsito) é escrito para qualquer pessoa: use os marcadores de gênero e de nome, e
    confira as versões de carro e de moto.

Formato dos arquivos, um exemplo e a lista de ações: [docs/01_ARQUITETURA.md](../docs/01_ARQUITETURA.md#4-diálogos) e a
Skill `mission-designer`.
