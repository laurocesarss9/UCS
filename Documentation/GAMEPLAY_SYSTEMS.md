# Especificação das mecânicas

O que cada mecânica faz, com que regra e com que número, sem depender de engine. É o contrato entre as três versões: a
Unreal e a Unity implementam **isto**, cada uma do seu jeito, e não o código do Godot.

**Os números são lidos do jogo.** As tabelas entre marcas `gerado:` saem do código e dos dados por
`python3 tools/studio/ucs.py gerar`, e a conferência reprova se ficarem velhas. Mudou o valor no código? Rode o comando.
Quer mudar uma mecânica? Isso é decisão de quem dirige o projeto: peça antes.

**Como ler:** `a; b` numa faixa quer dizer "de a até b".

## 1. Ventura a pé

O jogador controla Ventura em relação à câmera: empurrar para cima é ir para longe dela.

- **Quatro ritmos:** correr (o normal), andar devagar (analógico pela metade ou uma tecla), disparar (gasta fôlego) e
  agachado.
- **Fôlego:** acaba disparando e volta depois de um instante sem disparar. Sem fôlego, corre no ritmo normal.
- **Degrau:** sobe andando até a altura da tabela; acima disso, é pulo ou obstáculo.
- **Queda:** acima de uma velocidade de impacto, machuca. Nunca mata: ver [vida](#3-vida-ferimento-e-socorro).
- **Tropeço:** quem é empurrado ou perde a disputa da algema fica um instante sem correr.
- **Câmera:** por cima do ombro direito; encurta na hora ao encostar numa parede e volta devagar. Nunca atravessa nada.
  Segurar "olhar" aproxima. Perto demais do corpo, ele some da imagem.

<!-- gerado: valores jogador. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Andar | 1.9 m/s | `jogador.andar` | `src/player/player.gd:WALK` |
| Correr | 4.3 m/s | `jogador.correr` | `src/player/player.gd:RUN` |
| Disparar (gasta fôlego) | 6.9 m/s | `jogador.disparar` | `src/player/player.gd:SPRINT` |
| Andar agachado | 1.7 m/s | `jogador.agachado` | `src/player/player.gd:CROUCH` |
| Impulso do pulo | 4.6 m/s | `jogador.pulo` | `src/player/player.gd:JUMP_VELOCITY` |
| Gravidade de Ventura | 15 m/s² | `jogador.gravidade` | `src/player/player.gd:GRAVITY` |
| Degrau que sobe sem pular | 0.42 m | `jogador.degrau` | `src/player/player.gd:STEP_HEIGHT` |
| Velocidade de queda a partir da qual se machuca | 11 m/s | `jogador.queda_machuca` | `src/player/player.gd:FALL_DAMAGE_SPEED` |
| Vida cheia | 100 | `jogador.vida` | `src/player/player.gd:MAX_HEALTH` |
| Fôlego cheio | 100 | `jogador.folego` | `src/player/player.gd:MAX_STAMINA` |
| O que Ventura perde ao ser atropelado | 3.4 de vida por m/s | `jogador.atropelado` | `src/npc/road_sense.gd:RUN_OVER` |
<!-- fim -->

## 2. Interação

Um botão só. O jogo escolhe o melhor alvo por perto (prioridade, ângulo do olhar, distância) e escreve **o que vai
acontecer** com verbo e nome: "Conversar com Dona Rosa", "Examinar o DVR", "Assumir a viatura".

- Nada interativo aparece sem dizer o que é. Nada aparece se não puder ser usado agora.
- Enquanto se dirige, se conversa ou se está sob cuidado, o aviso some.
- Objeto de história tem prioridade sobre objeto comum.

<!-- gerado: valores interacao. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Alcance do botão de interagir | 2.4 m | `interacao.alcance` | `src/interaction/interactor.gd:RADIUS` |
<!-- fim -->

## 3. Vida, ferimento e socorro

- Vida de 0 a 100, com recuperação lenta fora de perigo.
- **Ventura não morre.** Zerada a vida, a tela escurece e ele acorda no atendimento mais perto (UPA ou hospital do
  Porto), com o relógio adiantado. Numa operação, o parceiro o levanta uma vez; na segunda queda, a operação recomeça.
- **Kit de curativos:** leva um tempo, com Ventura mais lento e sem poder atirar; interrompido, não gasta o item.
- **Atendimento:** quem está na porta trata Ventura e também quem está sob custódia. Esconder a causa de um ferimento
  pesa depois.
- **Água funda:** a pé, nada até a escada mais perto; de carro, a viatura volta ao último chão firme, mais gasta.
- **Qualquer outra pessoa** que cai fica ferida, consciente ou não, e melhora com socorro. Ficar com ela até a
  ambulância chegar é jogável.

<!-- gerado: valores saude. kit. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| A que distância de quem atende precisa estar quem está sob custódia | 5.5 m | `saude.balcao` | `src/gameplay/health_care.gd:RANGE` |
| Abaixo disto, Ventura tem o que tratar | 0.96 da vida | `saude.atende_abaixo_de` | `src/gameplay/health_care.gd:HURT` |
| Quanto o relógio anda no atendimento | 0.4 h de jogo | `saude.tempo_do_curativo` | `src/gameplay/health_care.gd:HOURS` |
| Kits de primeiros socorros no cinto | 2 | `kit.quantidade` | `data/police/equipamentos.json:kit.quantidade` |
| Quanto um kit cura | 45 de vida | `kit.cura` | `data/police/equipamentos.json:kit.cura` |
| Tempo para usar um kit | 2.8 s | `kit.tempo` | `data/police/equipamentos.json:kit.tempo` |
<!-- fim -->

## 4. Veículos

### Dirigir

- Física de verdade, simples de controlar: acelerador, freio que vira ré, volante que endurece com a velocidade, freio
  de mão, marchas automáticas. O piso muda a aderência: asfalto, molhado, calçada, terra, areia.
- **Entrar e sair** são gestos: a pessoa anda até a porta, abre, senta. Só sai quase parado, e por um lado livre.
- **Três câmeras:** perto, longe e de dentro.
- **Avaria:** amassa onde bateu e baixa o estado (de 100 a 0). Com pouco estado, perde força, solta vapor e para. **Nada
  explode.** O pátio de qualquer uma das duas bases conserta.
- **Sirene e luzes** abrem caminho no trânsito e fazem gente olhar.
- **De serviço, só se dirige o que é da polícia:** os veículos do pátio e os do quadro de chaves
  ([garagem](#10-garagem)). De folga, só o [carro de Ventura](#o-carro-de-ventura). Carro de morador não se pega.

<!-- gerado: valores veiculo. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Estado de um veículo inteiro | 100 | `veiculo.estado` | `src/vehicles/vehicle.gd:MAX_CONDITION` |
| Tranco que já conta como batida | 2.4 m/s | `veiculo.batida` | `src/vehicles/vehicle.gd:CRASH_MIN` |
| Rodas viradas até o fim | 35 graus | `veiculo.volante` | `src/vehicles/vehicle.gd:MAX_STEER` |
| Tempo na água funda até voltar para terra | 1.3 s | `veiculo.afunda` | `src/vehicles/vehicle.gd:SINK` |
| O que o mergulho estraga | 34 de estado | `veiculo.mergulho` | `src/vehicles/vehicle.gd:DUNKED` |
| Mais rápido que isto, primeiro freia e depois sai | 1.2 m/s | `veiculo.sair` | `src/vehicles/driving.gd:EXIT_SPEED` |
<!-- fim -->

### Motos

- A curva sai da inclinação: primeiro deita, depois vira; devagar, manda o guidão. Parada, fica no descanso.
- **Cai** com tranco forte, ou com um empurrão leve se está no descanso. Freada nunca derruba. Levanta-se com um gesto.
- O tombo machuca conforme a velocidade, com um teto. Capacete sempre: ao montar, vai na cabeça.
- Não leva parceiro nem detido. Pacheco segue de viatura e se junta depois.

<!-- gerado: valores moto. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Até onde deita, no seco | 42 graus | `moto.inclina` | `src/vehicles/motorcycle.gd:MOST` |
| Guidão no batente | 32 graus | `moto.guidao` | `src/vehicles/motorcycle.gd:LOCK` |
| Tranco que derruba quem está nela | 5.5 m/s | `moto.derruba` | `src/vehicles/motorcycle.gd:THROWN` |
| Tranco de lado que derruba | 3.4 m/s | `moto.derruba_de_lado` | `src/vehicles/motorcycle.gd:SHOVED` |
| Empurrão que a tomba no descanso, sem ninguém | 0.7 m/s | `moto.derruba_parada` | `src/vehicles/motorcycle.gd:NUDGED` |
| Tempo para levantar do chão | 1.6 s | `moto.levantar` | `src/vehicles/motorcycle.gd:LIFT.0` |
| De ré, empurrada com os pés | 1.1 m/s | `moto.de_re` | `src/vehicles/motorcycle.gd:WALK_BACK` |
| Tombo sem machucar até esta velocidade | 3 m/s | `moto.tombo_sem_dano` | `src/vehicles/driving.gd:HURT.0` |
| Dano acima disso | 1.9 de vida por m/s | `moto.tombo_dano` | `src/vehicles/driving.gd:HURT.1` |
| O máximo que um tombo tira | 48 de vida | `moto.tombo_maximo` | `src/vehicles/driving.gd:HURT.2` |
<!-- fim -->

### Catálogo

Treze modelos inventados em `data/vehicles/modelos.json`. A ficha de cada um (`tested`) é o que ele faz na pista de
provas (`python3 tools/studio/ucs.py medir vehicle`): a tela da garagem a mostra, a bateria a confere
(`veiculos_pista`) e ela serve de alvo para as outras engines, com tolerância de 10%.

<!-- gerado: catalogo_veiculos -->
| Modelo | ID | Massa (kg) | 0–50 km/h (s) | 0–100 km/h (s) | Máxima (km/h) | Freada de 50 (m) |
|---|---|---|---|---|---|---|
| Cerrado 4x4 (viatura) | `viatura` | 1.680 | 2,9 | 8,7 | 167 | 10,2 |
| Tiê 1.0 (hatch) | `hatch` | 1.040 | 4,3 | 15,1 | 122 | 11,2 |
| Marola 1.6 (sedã) | `sedan` | 1.190 | 4,0 | 12,4 | 139 | 11,0 |
| Marola Táxi (táxi) | `taxi` | 1.210 | 4,0 | 12,7 | 138 | 11,1 |
| Carreto Furgão (furgão) | `van` | 1.900 | 3,9 | 16,5 | 126 | 11,5 |
| Carreto Resgate (ambulância) | `ambulancia` | 2.450 | 3,8 | 14,9 | 136 | 11,3 |
| Boiadeiro CD (picape) | `picape` | 1.780 | 3,2 | 10,2 | 149 | 10,7 |
| Jandaia 1.6 (SUV) | `suv` | 1.290 | 4,0 | 11,8 | 142 | 11,0 |
| Três Morros 1722 (ônibus) | `onibus` | 11.800 | 9,0 | — | 94 | 13,0 |
| Siriema 300 (moto) | `moto_policia` | 212 | 2,5 | 8,5 | 130 | 9,2 |
| Maritaca 160 (moto) | `moto` | 128 | 2,6 | 10,2 | 114 | 9,4 |
| Marola 1.6 (descaracterizada) | `descaracterizada` | 1.190 | 4,0 | 12,4 | 139 | 11,0 |
| Boiadeiro 4x4 (picape) | `picape_policia` | 2.120 | 2,9 | 9,1 | 161 | 10,5 |
<!-- fim -->

<!-- gerado: valores frota. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Carros estacionados soltos na física ao mesmo tempo | 6 | `frota.soltos` | `src/vehicles/fleet.gd:MAX_AWAKE` |
| ... e até quantos, para não apagar um que está à vista | 12 | `frota.soltos_maximo` | `src/vehicles/fleet.gd:MOST_AWAKE` |
<!-- fim -->

### Batida, atropelamento e queda

- Bater num carro do trânsito faz o motorista descer. O jogador assume, chama a perícia, empurra a culpa ou vai embora,
  e cada caminho tem preço. Três batidas em pouco tempo contam como imprudência.
- Pedestre pula para fora do caminho e reclama. Atropelado, cai consciente: parar e socorrer é uma coisa, ir embora é
  outra.
- Vale o mesmo para o motociclista que cai, com a responsabilidade medida pela **causa**: quem bateu, quem empurrou,
  quem fugia. O socorro é igual para todos.
- **De folga, no carro dele,** assumir a culpa é pagar na hora o conserto do outro. O preço sai da força da batida e
  aparece antes da escolha. Com menos que isso na carteira, vai o que houver; sem nada, fica o telefone. Jogar a culpa
  no outro não custa dinheiro: é usar o cargo contra alguém, e a rua cobra. A corporação não paga nem perde nada.

<!-- gerado: valores acidente. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Tempo do primeiro socorro | 3.4 s | `acidente.socorro` | `src/police/accident.gd:HELP_TIME` |
| Batida em alta velocidade | 11 m/s | `acidente.grave` | `src/police/accident.gd:GRAVE` |
| Longe assim por mais de dois segundos, Ventura foi embora | 70 m | `acidente.fugiu` | `src/police/accident.gd:FLEE_DIST` |
| Sem Ventura por perto, a rua se vira sozinha | 50 s | `acidente.espera` | `src/police/accident.gd:PATIENCE` |
| De folga, o que Ventura paga pelo conserto do outro, pela força da batida | 18 R$ por m/s | `acidente.conserto` | `src/police/car_crash.gd:REPAIR` |
<!-- fim -->

## 5. Trabalho policial

**Regras que valem para tudo nesta seção**, cobradas por teste:

1. Ninguém é suspeito pela aparência ou pelo endereço. A reação sai do temperamento, do tom, da distância, da pressa, da
   reputação e do que a pessoa carrega na consciência.
2. Correr não prova nada.
3. Nada de procedimento real: tudo é encenado.
4. Uma ocorrência por vez. O botão de ordem muda de verbo conforme a situação.

### Abordagem

`ordem → parada → conversa → fim`

- Ventura manda ou pede. A pessoa para, reclama, congela ou corre. A conversa tem opções que mudam com o que já se fez.
- **Revista** pede motivo; sem motivo, custa reputação e o que se achar vale menos. **Algema** pode virar disputa de
  ritmo.
- Fim: liberar, apreender o que se achou ou conduzir. Condução sem motivo custa caro com a comunidade e com a
  corporação.
- Quem está em volta para, comenta e filma: a plateia multiplica o que foi feito, para o bem e para o mal.

<!-- gerado: valores abordagem. disputa. plateia. promessa. consequencia. base. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Até onde uma ordem é ouvida | 20 m | `abordagem.ordem` | `src/police/police_director.gd:ORDER_RANGE` |
| Alcance do olhar de perto | 26 m | `abordagem.olhar` | `src/police/police_director.gd:LOOK_RANGE` |
| Sem observar, só quem está perto e à frente | 8 m | `abordagem.sem_olhar` | `src/police/police_director.gd:NEAR_RANGE` |
| Arma na mão sem motivo assusta quem está a esta distância | 11 m | `abordagem.arma_assusta` | `src/police/police_director.gd:SCARE_RANGE` |
| Disparos sem motivo até a arma ser recolhida | 2 | `abordagem.disparos_tolerados` | `src/police/police_director.gd:SHOTS_ALLOWED` |
| Passar a pé pelo pátio de uma base repõe munição e curativos | 14 m | `base.repor` | `src/police/police_director.gd:BASE_RANGE` |
| Viaturas a esta distância do meio do pátio são consertadas | 45 m | `base.oficina` | `src/police/police_director.gd:WORKSHOP` |
| Tempo de uma revista | 3.6 s | `abordagem.revista` | `src/police/encounter.gd:SEARCH_TIME` |
| Tempo para algemar | 3 s | `abordagem.algema` | `src/police/encounter.gd:CUFF_TIME` |
| Ventura se afastou: a pessoa também vai embora | 17 m | `abordagem.abandono` | `src/police/encounter.gd:LEAVE_RANGE` |
| Quanto cada um espera | coopera 24; duvida 7; reclama 15; congela 28 s | `abordagem.paciencia` | `src/police/encounter.gd:PATIENCE` |
| Quem tem alguma pendência de verdade | 0.045 das pessoas | `abordagem.pendencia` | `data/police/pessoas.json:chance_pendencia` |
| Acertos para algemar quem resiste | 3 | `disputa.acertos` | `src/police/struggle.gd:NEED` |
| Erros até a pessoa se soltar | 2 | `disputa.erros` | `src/police/struggle.gd:MISSES` |
| Chance de resistir com o parceiro ao lado | 0.55 × | `disputa.parceiro` | `src/police/struggle.gd:HELPED` |
| Quem está a esta distância pode parar para olhar | 15 m | `plateia.raio` | `src/police/witnesses.gd:RADIUS` |
| Plateia ao mesmo tempo | 9 pessoas | `plateia.maximo` | `src/police/witnesses.gd:MAX_WATCHERS` |
| Promessa a comerciante: a partir de | 16.5 h | `promessa.de` | `src/police/promises.gd:FROM` |
| ... até | 19.5 h | `promessa.ate` | `src/police/promises.gd:UNTIL` |
| Conversa e liberação com educação (reputação) | nada | `consequencia.conversa_gentil` | `data/police/abordagem.json:consequencias.conversa_gentil.rep` |
| Revista sem motivo (reputação) | comunidade -3 | `consequencia.revista_seca` | `data/police/abordagem.json:consequencias.revista_seca.rep` |
| Revista com motivo, explicada (reputação) | comunidade 1 | `consequencia.revista_motivo_gentil` | `data/police/abordagem.json:consequencias.revista_motivo_gentil.rep` |
| Condução com motivo (reputação) | corporacao 4 | `consequencia.conducao_justa` | `data/police/abordagem.json:consequencias.conducao_justa.rep` |
| Condução sem motivo (reputação) | comunidade -8; corporacao -6 | `consequencia.conducao_abusiva` | `data/police/abordagem.json:consequencias.conducao_abusiva.rep` |
| Promessa cumprida (reputação) | comunidade 3 | `consequencia.promessa_cumprida` | `data/police/abordagem.json:consequencias.promessa_cumprida.rep` |
| Promessa não cumprida (reputação) | comunidade -3 | `consequencia.promessa_quebrada` | `data/police/abordagem.json:consequencias.promessa_quebrada.rep` |
<!-- fim -->

### Perseguição a pé

`corrida ⇄ busca → captura`

- Quem foge escolhe caminho, corta esquina, cansa. Fora da vista, diminui e se mistura na multidão: aí valem a descrição
  da roupa e quem viu passar.
- Perto o bastante, segura. O parceiro corta caminho e aparece na frente.

<!-- gerado: valores fuga_pe. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Quem foge, com fôlego | 6.2 m/s | `fuga_pe.com_folego` | `src/police/runner.gd:FAST` |
| ... sem fôlego | 4.1 m/s | `fuga_pe.sem_folego` | `src/police/runner.gd:SLOW` |
| ... insistindo muito tempo | 2.8 m/s | `fuga_pe.no_fim` | `src/police/runner.gd:WORN` |
| Tempo correndo até esgotar (de, até) | 16; 29 s | `fuga_pe.folego` | `src/police/runner.gd:BREATH_TIME` |
| Até onde Ventura enxerga quem foge | 80 m | `fuga_pe.ve` | `src/police/pursuit.gd:SIGHT` |
| Sem ver por tanto tempo, vira busca | 6.5 s | `fuga_pe.perde` | `src/police/pursuit.gd:LOSE_TIME` |
| Duração da busca | 80 s | `fuga_pe.busca` | `src/police/pursuit.gd:SEARCH_TIME` |
| Dá para segurar com o botão | 2.5 m | `fuga_pe.segura` | `src/police/pursuit.gd:GRAB` |
| Encostou: segura sozinho | 1.1 m | `fuga_pe.encosta` | `src/police/pursuit.gd:TOUCH` |
| Numa perseguição, o disparo de Ventura gasta menos | 0.72 × | `fuga_pe.folego_de_ventura` | `src/police/pursuit.gd:EFFORT` |
<!-- fim -->

### Custódia e delegacia

- O detido anda na frente, senta atrás com a mão de Ventura na cabeça, conversa na viagem e é entregue no balcão. A
  escrivã pergunta; **dizer a verdade é uma escolha**. Dias depois vem a notícia do caso.
- Largar a pessoa sozinha, bater com ela dentro ou soltá-la no caminho muda o registro.
- Sem viatura, chama-se o apoio. No Porto Novo, a base recebe.

<!-- gerado: valores custodia. apoio. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Passo de quem vai algemado | 2.7 m/s | `custodia.passo` | `src/police/custody.gd:ESCORT_SPEED` |
| Além disto a pessoa para e espera | 9 m | `custodia.espera` | `src/police/custody.gd:WAIT_RANGE` |
| Sozinha, some além disto | 38 m | `custodia.some` | `src/police/custody.gd:LOST_RANGE` |
| Com a viatura até aqui, vai nela; mais longe, pede apoio | 90 m | `custodia.viatura` | `src/police/custody.gd:CAR_RANGE` |
| Deixada na viatura, reclama | 22 s | `custodia.reclama` | `src/police/custody.gd:COMPLAIN` |
| ... e depois disto conta contra Ventura | 75 s | `custodia.descuido` | `src/police/custody.gd:NEGLECT` |
| Batida que machuca quem vai no banco de trás | 8 m/s | `custodia.machuca` | `src/police/custody.gd:HURT` |
| Do pedido até a viatura sair | 5 s | `apoio.demora` | `src/police/support_unit.gd:DELAY` |
| Presa há tanto tempo: vem outra | 75 s | `apoio.trocou` | `src/police/support_unit.gd:LATE` |
<!-- fim -->

### Mandar encostar

- Ao volante, Ventura vê quem anda fora da regra; a infração só conta depois de um tempo à vista. A ordem sai com sirene
  ou sinal de luz, e o motorista **procura um lugar** para parar.
- Na janela (ou frente a frente, se for moto): papéis, consulta à Central, orientar, multar, recolher o carro, liberar.
- Queixa de furto pode ser furto, compra de boa-fé, parente que pegou sem avisar ou queixa velha que ninguém baixou.
- Antes da multa, alguém pode oferecer dinheiro: dá para recusar, registrar a oferta ou aceitar ([Propina](#propina)).

<!-- gerado: valores encostar. motorista. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Farol apagado à noite | 30 por mil | `motorista.sem_farol` | `src/vehicles/motorist.gd:PER_THOUSAND.NO_LIGHTS` |
| Lanterna queimada | 35 por mil | `motorista.lanterna` | `src/vehicles/motorist.gd:PER_THOUSAND.DEAD_LAMP` |
| Corre acima do limite | 40 por mil | `motorista.corre` | `src/vehicles/motorist.gd:PER_THOUSAND.SPEEDING` |
| Avança o sinal | 30 por mil | `motorista.fura_sinal` | `src/vehicles/motorist.gd:PER_THOUSAND.RED_LIGHT` |
| Dirige olhando o celular | 30 por mil | `motorista.celular` | `src/vehicles/motorist.gd:PER_THOUSAND.PHONE` |
| Até onde percebe uma infração | 46 m | `encostar.ve` | `src/police/road_watch.gd:SIGHT` |
| À vista por tanto tempo até ter certeza | 0.8 s | `encostar.certeza` | `src/police/road_watch.gd:NOTICE` |
| Quanto tempo guarda que viu | 40 s | `encostar.lembra` | `src/police/road_watch.gd:MEMORY` |
| Distância máxima do carro que recebe a ordem | 38 m | `encostar.ordem` | `src/police/road_watch.gd:FAR` |
| Dá para repetir a ordem depois disto | 6 s | `encostar.insiste` | `src/police/traffic_stop.gd:INSIST` |
| Quanto o motorista espera por Ventura | 75 s | `encostar.espera` | `src/police/traffic_stop.gd:PATIENCE` |
<!-- fim -->

### Perseguição de carro

- Ficar perto aperta o cerco até a pessoa desistir; ficar longe alivia. Rua fechada, tranco forte ou carro quebrado
  também acabam com ela. Fora da vista, o carro se esconde com tudo apagado: sirene ligada o espanta.
- O motivo só aparece no fim: furto, mandado, carteira vencida, medo de falsa blitz.

<!-- gerado: valores fuga_carro. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Enxerga o carro até aqui | 160 m | `fuga_carro.ve` | `src/police/car_chase.gd:SIGHT` |
| Sem ver por tanto tempo, vira busca | 6 s | `fuga_carro.perde` | `src/police/car_chase.gd:LOSE_TIME` |
| Colado: aperta o máximo | 8 m | `fuga_carro.colado` | `src/police/car_chase.gd:NEAR` |
| Daqui em diante já não aperta | 46 m | `fuga_carro.longe` | `src/police/car_chase.gd:FAR` |
| O que a pressão sobe colado (1 = desiste) | 0.02 por s | `fuga_carro.pressao` | `src/police/car_chase.gd:PRESS` |
| ... e o que desce longe | 0.0167 por s | `fuga_carro.alivio` | `src/police/car_chase.gd:EASE` |
| Com a sirene tocando | 1.25 × | `fuga_carro.sirene` | `src/police/car_chase.gd:SIREN` |
| O que rende cada ordem pelo alto-falante | 0.07 | `fuga_carro.alto_falante` | `src/police/car_chase.gd:SHOUT` |
| ... e cada tranco | 0.08 | `fuga_carro.tranco` | `src/police/car_chase.gd:HIT` |
| Parado com a viatura em cima por tanto tempo: acabou | 2.2 s | `fuga_carro.cercado` | `src/police/car_chase.gd:BOXED` |
| Duração da busca | 90 s | `fuga_carro.busca` | `src/police/car_chase.gd:SEARCH_TIME` |
<!-- fim -->

### Parceiro

- Pacheco vai no banco do lado, desce junto, se posiciona fora do quadro e nunca na pista, corre atrás quando dá e fala
  quando o rádio está quieto. **Nunca decide** no lugar do jogador.
- Repara em como Ventura dirige e no que ele faz, e às vezes discorda do que rendeu ponto.

<!-- gerado: valores parceiro. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Corre até isto para acompanhar | 6.6 m/s | `parceiro.passo` | `src/police/partner.gd:PACE` |
| Ventura longe assim, há tanto tempo: vem de carona | 110; 25 m; s | `parceiro.pega_carona` | `src/police/partner.gd:GIVE_UP` |
| Perto assim, ajuda a segurar | 5 m | `parceiro.ajuda` | `src/police/partner.gd:COVERS` |
| Correndo atrás de alguém (com fôlego, sem) | 5.7; 4 m/s | `parceiro.corre` | `src/police/partner_chase.gd:SPRINT` |
| Fôlego de Pacheco | 24 s | `parceiro.folego` | `src/police/partner_chase.gd:BREATH` |
<!-- fim -->

### Chamados da Central

- De tempos em tempos a Central oferece uma ocorrência que faça sentido para a hora, o lugar e se há viatura. Não
  atender só fica anotado; desistir depois de aceitar custa um pouco da confiança da corporação.
- Dez tipos: som alto, discussão, furto, pessoa perdida, mal súbito, ronda, denúncia anônima, assalto, carro furtado e
  batida. Cada caso tem mais de uma verdade possível, e a primeira impressão nunca basta.
- As pessoas saem da multidão e voltam para ela.

<!-- gerado: valores chamado. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Do começo do plantão ao primeiro chamado | 20 s | `chamado.primeiro` | `src/police/calls/call_director.gd:FIRST` |
| Entre um chamado e outro (de, até) | 40; 85 s | `chamado.intervalo` | `src/police/calls/call_director.gd:GAP` |
| Quanto a Central espera a resposta | 22 s | `chamado.oferta` | `src/police/calls/call_director.gd:OFFER_TIME` |
| Sem ninguém no local, passa para outra equipe | 210 s | `chamado.sem_ninguem` | `src/police/calls/call_director.gd:ARRIVE_LIMIT` |
| De quão longe chamam quem está a pé (de, até) | 60; 230 m | `chamado.a_pe` | `src/police/calls/call_scene.gd:ON_FOOT` |
| ... e quem tem a viatura à mão | 150; 480 m | `chamado.de_carro` | `src/police/calls/call_scene.gd:BY_CAR` |
| Vantagem de quem levou | 46 m | `chamado.furto_vantagem` | `src/police/calls/call_theft.gd:HEAD_START` |
| Gente parecida com a descrição, sem culpa | 3 pessoas | `chamado.furto_parecidos` | `src/police/calls/call_theft.gd:LOOKALIKES` |
| Tempo até sumir | 230 s | `chamado.furto_tempo` | `src/police/calls/call_theft.gd:LIMIT_TIME` |
| Reconhece o carro: da viatura e a pé | 52; 32 m | `chamado.carro_acha` | `src/police/calls/call_stolen_car.gd:SPOT` |
| Quantos iguais, com outra placa | 2 carros | `chamado.carro_iguais` | `src/police/calls/call_stolen_car.gd:TWINS` |
| Tempo até outra equipe achar | 300 s | `chamado.carro_tempo` | `src/police/calls/call_stolen_car.gd:LIMIT` |
<!-- fim -->

## 6. Confronto

`espreita → impasse → tiros → depois`

- **Espreita:** ninguém viu. Agachado e pelas costas, dá para render em silêncio.
- **Impasse:** armas apontadas, ninguém atirou. A tensão sobe sozinha; a conversa baixa. Cada pessoa tem um temperamento
  (medo, orgulho, cabeça fria) que aparece nos gestos, e cada argumento funciona diferente com cada uma.
- **Tiros:** proteção, mira por cima ou pelo lado, recarga, troca, kit. Quem perde a coragem larga a arma: dá para
  vencer sem acertar ninguém.
- **Depois:** algemar, socorrer, esperar o apoio e a ambulância.
- A arma **abaixa sozinha** com morador, rendido ou ferido na mira. Bala só acerta quem está no confronto.
- Equipamento fictício: pistola Arara 9, arma de choque Enguia, kit. Dano, alcance e recarga são números de jogo.

<!-- gerado: valores confronto. cobertura. arara9. enguia. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Alcance da ordem de largar a arma | 26 m | `confronto.ordem` | `src/combat/confrontation.gd:ORDER_RANGE` |
| Até onde dá para conversar | 30 m | `confronto.conversa` | `src/combat/confrontation.gd:TALK_RANGE` |
| Longe assim, Ventura foi embora | 75 m | `confronto.abandono` | `src/combat/confrontation.gd:LEFT_RANGE` |
| Até onde um suspeito enxerga | 24 m | `confronto.vista` | `src/combat/opponent.gd:SIGHT` |
| ... com Ventura agachado | 12 m | `confronto.vista_agachado` | `src/combat/opponent.gd:SIGHT_LOW` |
| Distância para encostar numa cobertura | 1.3 m | `cobertura.alcance` | `src/combat/player_cover.gd:REACH` |
| Daqui para cima é cobertura alta | 1.42 m | `cobertura.alta` | `src/combat/player_cover.gd:HIGH_Y` |
| Andar encostado | 2.1 m/s | `cobertura.deslizar` | `src/combat/player_cover.gd:SLIDE` |
| Algemar quem se rendeu | 2 s | `confronto.algemar` | `src/combat/confront_hands.gd:TIME.algemar` |
| Socorrer um ferido | 2.8 s | `confronto.socorrer` | `src/combat/confront_hands.gd:TIME.socorrer` |
| Arara 9: carregador | 12 disparos | `arara9.carregador` | `data/police/equipamentos.json:equipamentos.arara9.carregador` |
| Arara 9: reserva | 36 disparos | `arara9.reserva` | `data/police/equipamentos.json:equipamentos.arara9.reserva` |
| Arara 9: dano de perto | 36 de vida | `arara9.dano` | `data/police/equipamentos.json:equipamentos.arara9.dano` |
| Arara 9: alcance | 55 m | `arara9.alcance` | `data/police/equipamentos.json:equipamentos.arara9.alcance` |
| Arara 9: recarga | 1.7 s | `arara9.recarga` | `data/police/equipamentos.json:equipamentos.arara9.recarga` |
| Enguia: por vez | 1 carga | `enguia.carga` | `data/police/equipamentos.json:equipamentos.enguia.carregador` |
| Enguia: reserva | 5 cargas | `enguia.reserva` | `data/police/equipamentos.json:equipamentos.enguia.reserva` |
| Enguia: alcance | 9 m | `enguia.alcance` | `data/police/equipamentos.json:equipamentos.enguia.alcance` |
| Enguia: quanto atordoa | 5 s | `enguia.atordoa` | `data/police/equipamentos.json:equipamentos.enguia.atordoa` |
<!-- fim -->

## 7. Investigação

- Prova recolhida vai para o caderno. Cada uma pode ser **examinada** (objeto que gira, gravação, depoimento): o que se
  nota vira **anotação**.
- Duas anotações que se respondem viram **conclusão**. Errar a ligação não custa nada e rende um comentário.
- Conclusão nunca é obrigatória: muda com que cabeça Ventura chega à conversa seguinte, e o que ouve nela.
- **Vigia:** de longe, manter o olhar em quem interessa, na hora em que a coisa acontece. O que passou, passou.

<!-- gerado: valores vigia. fuga. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Quanto a atenção de quem é vigiado baixa | 0.08 por s | `vigia.acalma` | `src/gameplay/story_watch.gd:CALM` |
| Atenção em que o parceiro avisa (1 = foram vistos) | 0.4 | `vigia.aviso` | `src/gameplay/story_watch.gd:WHISPER` |
| Passo do relógio quando não há nada para ver | 2.4 × | `vigia.relogio` | `src/gameplay/story_watch.gd:HURRY` |
| Calma de Aguiar ao volante (0 a 1) | 0.35 | `fuga.aguiar_calma` | `data/police/fugas.json:aguiar.calma` |
| Fôlego de Aguiar (0 a 1) | 1.7 | `fuga.aguiar_folego` | `data/police/fugas.json:aguiar.folego` |
<!-- fim -->

## 8. Cidade viva

### Gente

- Perto, pessoas completas; longe, figurantes. A troca não pode ser notada. A lotação muda com a hora, o clima e o
  perfil de qualidade.
- Cada morador tem casa, trabalho e agenda de 24 horas; quem trabalha na rua tem posto, turno e roupa de serviço.
- Quem se cruza na calçada desvia. Quem está na frente de um carro sai. Ninguém passa por dentro de ninguém.
- Chuva, sirene, tiro e operação policial mudam o que as pessoas fazem.

<!-- gerado: valores multidao. figurante. rotina. calcada. pedestre. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Antecedência com que um carro assusta | 1.5 s | `pedestre.susto` | `src/npc/road_sense.gd:HORIZON` |
| ... com buzina ou sirene | 3.2 s | `pedestre.susto_sirene` | `src/npc/road_sense.gd:LOUD_HORIZON` |
| Tempo até sair do lugar (de, até) | 0.12; 0.42 s | `pedestre.reacao` | `src/npc/road_sense.gd:REACT` |
| Batida mais lenta que isto só empurra | 2.4 m/s | `pedestre.machuca` | `src/npc/road_sense.gd:HARM` |
| O mais depressa que foge de um carro | 4.6 m/s | `pedestre.corre` | `src/npc/road_sense.gd:MAX_PACE` |
| Quanto olha à frente para desviar | 3.2 m | `calcada.olha` | `src/npc/sidewalk_sense.gd:AHEAD` |
| Entre uma pessoa e outra, de meio a meio | 0.62 m | `calcada.folga` | `src/npc/sidewalk_sense.gd:SPACE` |
| Pedestres completos na densidade 1,0 | 30 pessoas | `multidao.base` | `src/npc/crowd.gd:BASE_POPULATION` |
| Até onde surgem | 85 m | `multidao.nasce` | `src/npc/crowd.gd:SPAWN_MAX` |
| Daqui em diante somem | 105 m | `multidao.some` | `src/npc/crowd.gd:DESPAWN` |
| Mais perto que isto, o figurante vira pedestre completo | 30 m | `figurante.troca` | `src/npc/far_crowd.gd:NEAR` |
| Figurantes ao mesmo tempo | 320 pessoas | `figurante.maximo` | `src/npc/far_crowd.gd:MAX` |
| Passo na chuva ou numa operação policial | 1.4 × | `rotina.pressa` | `src/npc/city_routine.gd:HURRY` |
<!-- fim -->

### Trânsito

- Motorista respeita sinal, faixa, distância, preferência e gente na pista. **Nunca bate por conta própria**, nunca fura
  o vermelho sem motivo escrito, nunca fica preso para sempre.
- Sirene atrás: encosta e abre caminho; em rua estreita, apressa e sai na primeira esquina.
- Moto usa o corredor entre as filas paradas e vai para a frente no sinal.
- De madrugada, o sinal pisca em amarelo.
- Ônibus tem linha, ponto, porta que abre e gente que sobe e desce.

<!-- gerado: valores transito. sinal. corredor. onibus. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Verde da avenida | 22 s | `sinal.verde_avenida` | `src/traffic/signal_plan.gd:GREEN.0` |
| Verde da rua | 15 s | `sinal.verde_rua` | `src/traffic/signal_plan.gd:GREEN.1` |
| Amarelo | 3 s | `sinal.amarelo` | `src/traffic/signal_plan.gd:YELLOW` |
| Todos no vermelho entre uma vez e outra | 1.6 s | `sinal.limpeza` | `src/traffic/signal_plan.gd:CLEAR` |
| Ciclo inteiro | 46.2 s | `sinal.ciclo` | `src/traffic/signal_plan.gd:CYCLE` |
| Velocidade da onda verde | 12.5 m/s | `sinal.onda` | `src/traffic/signal_plan.gd:WAVE` |
| Horas em que o sinal só pisca | 0; 5 h | `sinal.pisca` | `src/traffic/signal_plan.gd:ASLEEP` |
| Freada tranquila | 2.3 m/s² | `transito.freada` | `src/traffic/traffic_car.gd:BRAKE` |
| A mais forte | 7.5 m/s² | `transito.freada_forte` | `src/traffic/traffic_car.gd:HARD` |
| Espaço parado atrás de alguém | 2 m | `transito.distancia` | `src/traffic/traffic_car.gd:GAP` |
| De quão longe ouve a sirene que vem atrás | 55 m | `transito.ouve_sirene` | `src/traffic/traffic_car.gd:HEARD` |
| Quanto do limite faz quem corre | 1.42 × o limite | `transito.quem_corre` | `src/traffic/traffic_car.gd:HASTE` |
| Quanto da velocidade de um carro o ônibus faz nas conversões | 0.78 × um carro | `transito.pressa_da_conversao` | `src/traffic/traffic_car.gd:LONG_TURN` |
| Nenhum carro surge mais perto que isto | 70 m | `transito.surge_perto` | `src/traffic/traffic.gd:NEAR_SPAWN` |
| Daqui em diante sai de cena | 300 m | `transito.some` | `src/traffic/traffic.gd:GONE` |
| Preso há tanto tempo, a mais de tantos metros e fora da vista: some | 40; 40 s; m | `transito.presos` | `src/traffic/traffic.gd:JAM` |
| A moto anda isto a mais que a fila | 5 m/s | `corredor.passa` | `src/traffic/corridor.gd:PASS` |
| ... e isto com uma sirene atrás | 8 m/s | `corredor.sirene` | `src/traffic/corridor.gd:RUN` |
| Parte dos motociclistas que prefere esperar na fila | 0.2 | `corredor.sem_pressa` | `src/traffic/corridor.gd:PATIENT` |
| Portas abertas, no mínimo (de, até) | 4.5; 8.5 s | `onibus.porta_aberta` | `src/traffic/bus_trip.gd:STAY` |
| ... e no máximo | 28 s | `onibus.porta_maximo` | `src/traffic/bus_trip.gd:LONGEST` |
| No ponto final, fora do mapa | 12; 35 s | `onibus.descanso` | `src/traffic/bus_trip.gd:REST` |
| Sobem numa parada, no máximo | 6 pessoas | `onibus.sobem` | `src/traffic/bus_boarding.gd:MOST_UP` |
| Descem numa parada, no máximo | 4 pessoas | `onibus.descem` | `src/traffic/bus_boarding.gd:MOST_DOWN` |
<!-- fim -->

### Rota no mapa

O caminho até o destino segue as ruas e a mão para quem dirige; calçadas, becos e escadarias para quem anda.

<!-- gerado: valores rota. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Refaz o caminho no máximo a cada tanto | 1.4 s | `rota.refaz` | `src/gameplay/route_guide.gd:REPLAN` |
| Chegou, de carro | 16 m | `rota.chegou_carro` | `src/gameplay/route_guide.gd:ARRIVE_CAR` |
| ... e a pé | 7 m | `rota.chegou_a_pe` | `src/gameplay/route_guide.gd:ARRIVE_FOOT` |
<!-- fim -->

## 9. Progressão e carreira

- **XP** vem de serviço feito e de conduta. Ação abusiva não dá XP nenhum. **Patente** é um limite de XP.
- **Reputação** de −100 a 100 com comunidade, corporação e imprensa. Muda como Ventura é recebido.
- **Folha de serviço:** guarda os últimos registros, e promessas têm hora marcada.
- **A patente libera veículos** no quadro de chaves da [garagem](#10-garagem), e nada do que era livre passou a depender
  dela. Também é ela que diz quanto vale o [soldo](#11-economia).

<!-- gerado: valores patente. carreira. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Cabo | 400 XP | `patente.cabo` | `src/core/game_state.gd:RANKS.1.xp` |
| 3º Sargento | 1000 XP | `patente.sargento3` | `src/core/game_state.gd:RANKS.2.xp` |
| 2º Sargento | 2000 XP | `patente.sargento2` | `src/core/game_state.gd:RANKS.3.xp` |
| 1º Sargento | 3500 XP | `patente.sargento1` | `src/core/game_state.gd:RANKS.4.xp` |
| Subtenente | 5500 XP | `patente.subtenente` | `src/core/game_state.gd:RANKS.5.xp` |
| Registros guardados na folha de serviço | 40 | `carreira.registros` | `src/core/game_state.gd:SERVICE_LOG_MAX` |
<!-- fim -->

## 10. Garagem

*Requisito VEI-07.* Na parede de cada base há um quadro de chaves, com quatro veículos. As viaturas e as motos do pátio
não passam por ele: seguem livres para quem chegar nelas, com qualquer patente.

- **Quadro de chaves:** um objeto de verdade, que se usa a pé e fora de ocorrência.
- **Tela:** a lista de veículos, o escolhido girando num prato e a ficha dele: velocidade, arranque, freio, lugares, se
  leva detido, se passa no corredor, estado e onde está.
- **Pegar as chaves** põe o veículo na vaga de saída do pátio, consertado, e recolhe o que estava escolhido antes. Fica
  fora um por vez.
- **Viatura e moto** são livres desde o começo. **Descaracterizada**, a partir de Cabo; **picape**, a partir de 3º
  Sargento. O quadro mostra as quatro e diz que patente falta; a promoção avisa o que liberou.
- **O plantão começa** com o último escolhido no meio-fio. É uma escolha só, que vale para as duas bases e vai na
  partida salva. Quem nunca escolheu, ou abre uma partida antiga, sai de viatura.
- **Não há troca** enquanto a missão em andamento cuida da viatura, nem com outro veículo atravessado na vaga de saída
  (um do pátio volta sozinho para o lugar dele).
- **Descaracterizada:** sedã sem adesivo, com a sirene escondida na grade. Quem corre ao ver uma viatura chegar, como
  num assalto, só a reconhece quando as luzes acendem; mandar encostar as acende.

| Veículo | Para que serve | Em troca |
|---|---|---|
| Viatura | quatro rodas motrizes, parceiro e detido | todo mundo a reconhece |
| Moto | passa entre os carros parados | leva só Ventura; o parceiro segue de viatura |
| Descaracterizada | chega sem que ninguém saiba quem é | anda e arranca menos |
| Picape | sente menos as batidas e empurra mais | pede mais rua para virar e parar |

O desempenho de cada uma está no [catálogo](#catálogo). **Fora do escopo:** pintura, peças, compra de veículo. O carro
de Ventura é um só, desde o começo, e não passa pelo quadro.

## 11. Economia

*Requisitos ECO-01 e ECO-02 · tarefa F4.6c · pronta.*

As regras, aprovadas por quem dirige o projeto:

- **Soldo por turno, conforme a patente, e nunca por prisão, multa ou disparo.** É a regra mais importante desta seção,
  e há teste que aplica todos os desfechos do trabalho policial e confere que a carteira não se mexe.
- **O dinheiro serve** para comércio, oficina de carro civil, roupa e barbearia. Na base, o conserto continua de graça.
- **Aceitar propina** tem valor, e também custo na história.
- **Melhorias no bairro ficam para depois.** A ideia: ajudar o Projeto Sabiá Social ou uma obra da Associação muda o
  lugar à vista, aos poucos.

### Soldo e carteira

- O **tempo de serviço** conta sempre que se joga, com missão ou sem ela, e para na pausa e nos menus. Fechado o turno,
  a Central avisa pelo rádio e entra o soldo da patente de agora. O turno seguinte começa sozinho.
- O pagamento **espera Ventura estar livre**: sem missão, conversa, ocorrência nem chamado. Os turnos fechados durante
  uma missão entram juntos, no fim dela.
- A **carteira** vai com a carreira: a do plantão livre é uma, a da campanha é outra, e rejogar um capítulo volta à de
  antes dele. Partida de antes do dinheiro abre com o saldo inicial.
- Quanto há aparece ao lado da patente, na tela; quanto falta para o próximo soldo, no caderno. **Ninguém fica devendo:**
  o que não dá para pagar não se compra.

<!-- gerado: valores dinheiro. soldo. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Soldo de um turno, Soldado | 320 R$ | `soldo.soldado` | `src/core/game_state.gd:RANKS.0.pay` |
| ... Cabo | 360 R$ | `soldo.cabo` | `src/core/game_state.gd:RANKS.1.pay` |
| ... 3º Sargento | 420 R$ | `soldo.sargento3` | `src/core/game_state.gd:RANKS.2.pay` |
| ... 2º Sargento | 480 R$ | `soldo.sargento2` | `src/core/game_state.gd:RANKS.3.pay` |
| ... 1º Sargento | 550 R$ | `soldo.sargento1` | `src/core/game_state.gd:RANKS.4.pay` |
| ... Subtenente | 640 R$ | `soldo.subtenente` | `src/core/game_state.gd:RANKS.5.pay` |
| Tempo de serviço de um turno | 720 s | `soldo.turno` | `src/gameplay/payroll.gd:SHIFT` |
| Na carteira de quem começa ou abre uma partida de antes do dinheiro | 320 R$ | `dinheiro.inicial` | `src/core/game_state.gd:OPENING_MONEY` |
<!-- fim -->

### Comércio

- **Compra-se conversando com quem já trabalha ali:** no balcão de toda padaria, botequim e farmácia, nos trailers, na
  feira, na banca e no cafezinho do Porto Novo, nas biroscas do Sabiá, e com Seu Nonato, Cida e Marlene. Loja fechada ou
  sem ninguém no posto não vende: quem atende é gente da rotina, no turno dela.
- A conversa mostra o preço, o que cada coisa faz e quanto há na carteira. A última escolha é só dar um alô.
- **Comida e bebida** deixam o disparo mais leve por alguns minutos a pé, e um lanche soma com o outro até o limite. O
  tempo não corre ao volante, em conversa nem em cena. Ninguém passa fome: comer é vantagem, não obrigação.
- **Prato feito** rende mais e toma meia hora do relógio da cidade: não se senta para almoçar numa missão nem com
  chamado na linha.
- **Farmácia:** o kit de curativos vai no bolso, além dos que a base entrega de graça, e só é usado depois deles.
- **Jornal:** uma manchete da cidade, que muda com a reputação de Ventura na imprensa.
- **A reputação na comunidade** muda a recepção no balcão, e nada mais: preço e o que se vende são os mesmos para todos.
- Os preços seguem o que a história já dizia: o café da Cida custa dois reais, e depois do Capítulo 1 o pastel da Marlene
  é por conta da casa.
- **Ocupado, não se compra:** em abordagem, perseguição, confronto, de arma na mão ou comendo.
- Os quiosques da praia têm freguês, mas ainda não têm quem atenda, e por isso não vendem.

<!-- gerado: valores comercio. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| De barriga cheia, o disparo gasta menos | 0.7 × | `comercio.folego` | `src/gameplay/shopping.gd:FED_EFFORT` |
| O máximo que o que se comeu rende a pé | 1200 s | `comercio.maximo` | `src/gameplay/shopping.gd:FED_MAX` |
| Curativos da farmácia que cabem no bolso | 2 | `comercio.bolso` | `src/gameplay/shopping.gd:POCKET` |
| Reputação, para mais ou para menos, que muda a recepção no balcão e a manchete | 25 | `comercio.recepcao` | `src/gameplay/shopping.gd:NOTICED` |
| Quanto o relógio da cidade anda num prato feito | 0.5 h | `comercio.refeicao` | `data/economy/comercio.json:itens.prato_feito.pausa` |
| Kit de curativos na farmácia | 45 R$ | `comercio.kit` | `data/economy/comercio.json:balcoes.farmacia.itens.2.preco` |
| Prato feito no botequim | 28 R$ | `comercio.prato` | `data/economy/comercio.json:balcoes.botequim.itens.3.preco` |
<!-- fim -->

### Propina

Quem está para levar multa pode oferecer dinheiro ([Mandar encostar](#mandar-encostar)). Recusar e registrar continuam
valendo o que valiam. Aceitar põe o valor na carteira, na hora, e abre uma conta:

- **O valor** é dito na oferta e está escrito na escolha. É da pessoa, e não do bairro, da aparência nem do carro.
- **Se alguém viu, ou se não é a primeira vez**, a Corregedoria segura o pagamento de um turno, e a Central avisa pelo
  rádio pouco depois. O soldo de um turno é sempre maior do que a maior propina: visto, sai caro.
- **Pacheco vê.** Da primeira vez, diz o que pensa. Da segunda, larga a patrulha até o fim do turno, a pé, e na base não
  atende. Numa missão ele fica: a história precisa dele.
- **Dá para voltar atrás:** contar à escrivã Telma, no balcão da Delegacia Distrital, e devolver. O que já foi gasto sai
  do próximo soldo, a conta fecha e Pacheco volta a atender. Parte da reputação volta, e nunca toda.
- **A história cobra** de quem não contou: no Capítulo 1, Aguiar sabe e usa isso, e a Major pergunta. Quem já devolveu
  ouve outra conversa.
- O caderno mostra quanto se deve, quantos soldos estão retidos e onde contar.

<!-- gerado: valores propina. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| O menos que um motorista oferece | 120 R$ | `propina.de` | `data/economy/propina.json:valor.de` |
| O máximo | 250 R$ | `propina.ate` | `data/economy/propina.json:valor.ate` |
| Com tanta gente olhando a parada, a Corregedoria fica sabendo | 3 pessoas | `propina.plateia` | `src/police/witnesses.gd:AUDIENCE` |
| Quanto demora até a Central avisar do soldo retido | 40 s | `propina.demora` | `src/gameplay/internal_affairs.gd:WORD_GETS_OUT` |
<!-- fim -->

### Folga, roupa e barbearia

- **Vestiário:** uma porta em cada base, que se usa a pé e fora de ocorrência. A tela mostra Ventura girando num prato
  com cada roupa do armário. Trocar leva uns minutos do relógio da cidade.
- **À paisana, Ventura está de folga.** Não há chamado, ordem, arma, viatura nem chaves; a base não repõe munição, e o
  tempo não conta para o soldo. Andar, conversar, comprar e cuidar da saúde continuam, e há o
  [carro dele](#o-carro-de-ventura).
- **De farda outra vez, tudo volta.** Quem patrulhava com ele fica na base durante a folga e volta junto, a não ser que
  tenha sido dispensado antes ou largado a patrulha.
- **Ninguém o trata pior nem melhor pela roupa.** Só some da boca de quem passa o "policial" de quem não o conhece.
- Com um chamado em andamento não se sai de folga. **Uma missão chama Ventura de farda**, esteja como estiver, e o
  plantão livre começa sempre de farda.
- Cabelo e barba valem com qualquer roupa, inclusive a farda e as cenas da história.
- **Roupa se compra em três lojas**, cada uma com a sua faixa de preço: o brechó, a loja de surf e a alfaiataria. **Corte
  e barba, na barbearia.** Quem atende diz de quanto a quanto custa, e a tela mostra Ventura com cada coisa antes de ele
  pagar. A do vestiário diz em que bairro fica cada loja.
- De farda, a roupa comprada vai para o armário das bases; de folga, ele já sai com ela no corpo. Compra-se uma vez só. O
  corte e a barba valem na hora e tomam meia hora do relógio da cidade.
- **Pacheco repara** no corte e na barba, uma vez, quando os dois estão sossegados. Mais ninguém muda o jeito de tratá-lo.
- Em missão ou com um chamado aberto, quem atende nessas lojas é só mais alguém para cumprimentar.

<!-- gerado: valores roupa. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Quanto o relógio da cidade anda numa troca de roupa | 0.1 h | `roupa.troca` | `src/gameplay/wardrobe.gd:CHANGE` |
| ... e na cadeira da barbearia | 0.5 h | `roupa.cadeira` | `src/gameplay/wardrobe.gd:CHAIR` |
<!-- fim -->

### O carro de Ventura

- **Um hatch usado, vinho,** que só ele dirige, e só de folga. De serviço, ele roda de viatura.
- **Onde está:** quando a folga começa, na vaga pintada do pátio em que ele trocou de roupa (ocupada, ao lado dela). Se o
  carro já estava por perto, não sai do lugar. Dali em diante fica onde for deixado, com a marca "Seu carro" no mapa.
- **Suja andando,** e mais depressa no molhado e fora do asfalto. Sem lavar, fica coberto de poeira.
- **Amassa e perde força** como os outros, e a base não conserta carro de ninguém. Por pior que esteja, ainda anda,
  devagar: dá sempre para chegar à [oficina](#oficina).
- Sujeira, amassados e estado vão com a carreira. Partida antiga abre com ele inteiro. A folga recomeça sempre com o
  carro na vaga, do jeito que ele ficou.
- Sem sirene, sem rádio e sem parceiro: com a Central, ele fala pelo celular. Uma missão chama Ventura de farda, e o
  carro espera onde está.
- **Foi embora de quem se feriu?** Ninguém desliga um carro particular à distância, e Ventura segue dirigindo. Mas,
  quando descer, o carro fica retido para a perícia até a folga seguinte.

<!-- gerado: valores carro. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| Pior que isto o carro de Ventura não fica: anda, devagar | 12 de estado | `carro.limite` | `src/gameplay/own_car.gd:LIMP` |
| Quanto suja no asfalto seco (0, lavado; 1, coberto de poeira) | 0.2 por km | `carro.sujeira` | `src/gameplay/own_car.gd:PER_KM` |
| ... e no molhado ou fora do asfalto | 3 × | `carro.lama` | `src/gameplay/own_car.gd:MUD` |
| Mais perto que isto do vestiário, o carro não muda de lugar | 60 m | `carro.perto` | `src/gameplay/own_car.gd:HERE` |
<!-- fim -->

### Oficina

- **Oficina do Pilha,** no Porto Novo, na esquina da Baixada do Elevado com a avenida. Tem ícone próprio no mapa, abre
  todo dia e, fora da hora, não tem ninguém. Pilha é o rapaz do rádio de pilha, da história do joelho de Pacheco.
- **Só carro de Ventura, e só de folga.** Ele para o carro no pátio ou no vão do meio, desce e fala com Pilha. De farda,
  ouve que viatura se conserta na base, de graça.
- **O orçamento vem antes da escolha:** quanto custa e quanto demora. O conserto cobra por ponto de estado que o carro
  perdeu, com um mínimo, em valor redondo; o pior carro possível custa pouco mais que um soldo de Soldado. Amassado sem
  perda de força paga o mínimo. A lavagem tem preço fixo.
- **Só se oferece o que o carro precisa.** Em ordem, Pilha diz que não há o que fazer; longe, retido ou no meio de um
  chamado, também não há serviço.
- A tela escurece, o relógio da cidade anda, e o carro volta inteiro, sem amassado e com a força toda. A partida é salva
  na hora de pagar. Ninguém conserta fiado.
- Com o carro mancando, a tela lembra, **uma vez por folga**, onde se conserta.

<!-- gerado: valores oficina. -->
| O quê | Valor | ID | Fonte |
|---|---|---|---|
| O conserto mais barato | 40 R$ | `oficina.minimo` | `data/economy/comercio.json:balcoes.oficina.itens.0.preco` |
| Cada ponto de estado (de 100) que o carro perdeu | 4 R$ | `oficina.ponto` | `data/economy/comercio.json:balcoes.oficina.itens.0.por_ponto` |
| A lavagem | 35 R$ | `oficina.lavagem` | `data/economy/comercio.json:balcoes.oficina.itens.1.preco` |
| Quanto o relógio da cidade anda no conserto mais simples | 0.5 h | `oficina.tempo_menor` | `data/economy/comercio.json:itens.conserto.pausa.0` |
| ... e no carro no pior estado (de meia em meia hora) | 3 h | `oficina.tempo_maior` | `data/economy/comercio.json:itens.conserto.pausa.1` |
| Mais longe que isto do mecânico, o carro não está na oficina | 18 m | `oficina.patio` | `src/gameplay/own_car.gd:BAY` |
| Pior que isto, a tela lembra onde se conserta | 60 de estado | `oficina.lembrete` | `src/gameplay/own_car.gd:WORN` |
<!-- fim -->

### Ficou para depois

- **Melhorias no bairro** e **quiosques da praia que vendem**. Pintura, peças e compra de carro estão
  fora do escopo.

## 12. Interface e controles

- **HUD:** só o que ajuda a decidir, e só quando ajuda. O fôlego se apaga quando está cheio; o painel de direção aparece
  ao volante; tensão e munição, no confronto.
- **Conversa e cinemática** tiram o HUD da tela e deixam a legenda.
- **Tudo se faz com teclado e mouse, com controle e com toque.** No toque, botão aparece quando serve, o rótulo diz o
  que faz, e o HUD desvia do recorte da câmera.
- **Seis telas** são conferidas por teste, de 4:3 a celular comprido (20:9), com a escala da interface no alto.
- Salvar: automático ao concluir objetivo, manual na pausa e ao ir para segundo plano no celular.

A tabela de comandos está no [README](../README.md#controles).

## 13. Planejado: atividades fora do serviço

*Requisito ATV-01 · tarefa F4.6d · nada implementado, e o desenho ainda precisa de aprovação.*

Um motor só, com atividades descritas em dados: onde, quando, com quem, o que se faz, o que se ganha.

| Atividade | O que se faz | Onde |
|---|---|---|
| Corrida na orla | percurso a pé contra o próprio tempo | Praia da Princesa |
| Altinha | manter a bola no ar, no ritmo | areia |
| Pesca | esperar, sentir e puxar | Praça do Cais |
| Porrinha | blefe com palitos | botequim |
| Cartão-postal | achar o ângulo de uma foto antiga | mirantes e marcos |

Regras: cabem em cinco minutos, dão para largar no meio, não travam a campanha e rendem conversa, não poder.
