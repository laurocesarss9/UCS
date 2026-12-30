# UCS: Rio Underworld — O mapa

O Rio de Janeiro do jogo é **fictício e comprimido**: nomes inventados, geografia rearranjada para caber
em distâncias de jogo, mas com a identidade que qualquer carioca reconhece — o morro colado no asfalto,
a orla com o calçadão de ondas, o casario do Centro, os Arcos, a pedra de granito brotando da mata.

Fonte única do mapa: [`data/world/rio_fase1.json`](../data/world/rio_fase1.json), que chama um arquivo por região nova
([`porto_novo.json`](../data/world/porto_novo.json)); esta, por sua vez, um por quadra com planta própria
(`data/world/porto/*.json`). Tudo abaixo é gerado a partir deles de forma determinística (mesma semente, mesma cidade).
Como os arquivos viram geometria está em [`01_ARQUITETURA.md`](01_ARQUITETURA.md#6-mundo).

## 1. Dimensões e orientação

- Área jogável: x de −600 a 1010 m e z de −640 a 470 m (cerca de **1,6 km × 1,1 km**). A cidade velha vai até x = 620; o Porto
  Novo fica a nordeste dela, do outro lado do morro.
- **Norte para −z; o mar fica ao sul** (z positivo); a **baía, a leste** (o cais do Porto Novo, em x = 1000). O sol nasce a
  leste (+x).
- Nível do mar: −1 m. O Morro do Sabiá chega a 85 m e a Pedra do Sabiá a 165 m.
- No horizonte, silhuetas de morros e pedras inspiradas no relevo da baía fecham a paisagem.

## 2. Bairros

| Bairro (no jogo) | Subtítulo | Inspiração | O que tem |
|---|---|---|---|
| **Princesa** | Zona Sul | bairros residenciais da orla | grade de ruas com prédios de 3 a 13 andares (10 a 16 de frente para o mar), amendoeiras, comércio no térreo, UPA 24h |
| **Praia da Princesa** | Orla · Zona Sul | a grande praia urbana | Avenida Oceânica com canteiro central, calçadão de ondas em pedra portuguesa, postos 4, 5 e 6, quiosques, coqueiros, guarda-sóis |
| **Centro Velho** | Centro Histórico | o centro colonial | sobrados de 2 a 4 andares, muitos com telhado de barro, algumas torres de escritório, Largo do Rosário com igreja e chafariz, Delegacia Distrital (com interior), base do Grupamento Carcará |
| **Arcos** | Lapa Velha | a boemia em volta do aqueduto | aqueduto caiado em dois níveis (17,5 m de altura), ruas de casario, ladeira para o morro |
| **Morro do Sabiá** | Comunidade | as comunidades nas encostas da Zona Sul | 912 casas pela encosta, escadarias com patamares, becos, lajes, fiação, comércio local, Associação de Moradores, mirante |
| **Porto Novo** | Zona Portuária | o cais antigo que mistura carga, casario e cultura | 13 quadras com planta própria: armazéns de tijolo e guindastes, pátio de contêineres com navio no cais, feira debaixo do elevado, largo com casario, barracão de escola de samba, ferro-velho, hospital e base da polícia |

### Ruas

- Princesa: Avenida Central, Rua Barata Mendes, **Rua das Amendoeiras** (onde fica a loja do furto),
  Rua Nossa Senhora do Mar; transversais Rua Ipaúna, Rua do Ipê, Rua Jequitibá, Rua Djanira,
  Rua das Bromélias, Rua Guanabara, Rua do Sabiá, Rua Tupinambás, Rua Prudente Leal, Rua Anita Prado,
  Rua do Leme Velho.
- Centro Velho e Arcos: Rua da Alfândega Nova, Rua do Senado Velho, Rua dos Arcos, Rua Visconde do Rio,
  Rua do Comércio; transversais Rua da Quitanda Velha, Rua do Rosário, Rua dos Ourives, Rua do Teatro,
  Rua da Carioca Velha, Rua do Aqueduto, Rua Joaquim Nova, Ladeira do Sabiá, Rua do Mirante.
- Porto Novo: Avenida do Cais Novo, Rua dos Armazéns, Rua da Alfândega Nova, Rua do Senado Velho, Rua do Trapiche, Rua do
  Estaleiro, Rua da Estiva; transversais Rua do Mirante, Rua do Guindaste, Rua da Cordoaria, Rua do Carvoeiro, Rua da
  Batucada, Rua do Café, Rua do Farol; e a ligação com a cidade, Túnel da Pedra e Elevado Mestre Quirino.
- Orla: Avenida Oceânica.
- Morro do Sabiá: Escadaria do Sabiá (principal), Escadaria do Valão, Escadaria da Laje, Beco da Pipa,
  Beco do Varal e cinco ramais.

### Escadarias e calçadas

- Becos e escadarias são cavados no relevo, com um patamar onde dois se cruzam. Até a 0.3.0, o morro cobria quase todos os
  degraus: dava para subir, mas não para vê-los.
- As calçadas dão a volta em bancas, quiosques, postos de salva-vidas, pilares dos Arcos e filas de ônibus, e nenhum
  poste, tronco ou lixeira fica na linha de quem anda. O `paths_test` percorre tudo a pé e reprova o que atrapalhar.

### Mão, sinais e ônibus

As avenidas (Central, Oceânica, do Cais Novo e a Rua dos Arcos) e a via do túnel têm duas faixas por sentido. As outras ruas
têm uma faixa e mão única, com carros parados dos dois lados. A mão se alterna de uma para a seguinte:

| Mão | Princesa | Centro Velho e Arcos | Porto Novo |
|---|---|---|---|
| para o leste | Barata Mendes, Nossa Senhora do Mar | Senado Velho, Visconde do Rio | Armazéns, Senado Velho, do Estaleiro |
| para o oeste | Amendoeiras | Alfândega Nova, Comércio | Alfândega Nova, do Trapiche, da Estiva |
| para o norte | do Ipê, Djanira, Guanabara, Tupinambás, Anita Prado | Rosário, Teatro, Aqueduto, Joaquim Nova, do Mirante | do Mirante, da Cordoaria, da Batucada, do Farol |
| para o sul | Ipaúna, Jequitibá, Bromélias, do Sabiá, Prudente Leal, do Leme Velho | Quitanda Velha, Ourives, Carioca Velha, Ladeira do Sabiá | do Guindaste, do Carvoeiro, do Café |

Dos 127 cruzamentos, 33 têm sinal. De madrugada (da meia-noite às 5h), eles piscam em amarelo. Onde uma rua chega à
avenida sem sinal, quem vem por ela espera a brecha (`unsigned`, no arquivo da região).

A Viação Três Morros, também inventada, tem quatro linhas e 30 abrigos:

| Linha | Percurso | Pontos | Carros (dia / noite) |
|---|---|---|---|
| 112 Princesa × Centro Velho | circular: Avenida Central, Aqueduto, Arcos, Quitanda Velha | 7 | 3 / 1 |
| 208 Orla × Princesa | Avenida Oceânica, Guanabara, Avenida Central, Ipaúna, Avenida Oceânica | 10 | 4 / 1 |
| 331 Lapa Velha × Centro Velho | circular: Arcos, Joaquim Nova, Alfândega Nova, Quitanda Velha | 3 | 2 / 1 |
| 409 Orla × Porto Novo | Avenida Oceânica, Anita Prado, Túnel da Pedra, Cais Novo, Trapiche, Terminal do Porto (Rua da Batucada), Armazéns e volta pelo túnel | 16 | 6 / 2 |

A 409 é a única que troca de bairro por dentro do morro: 5,6 km e cerca de 20 minutos de volta, com seis pontos no Porto
Novo e dois perto da boca do túnel. O caminho de cada linha é só uma lista de passagens (`data/world/onibus.json`); a malha
das ruas acha o resto, e nas esquinas em que o ônibus vira não fica carro estacionado no raio dele.

## 3. Pontos de interesse

| Ponto | Bairro | Função na Fase 1 |
|---|---|---|
| Base do Grupamento Carcará | Centro Velho | início do jogo: muro, portão, guarita, mastros e pátio com viaturas, quadro de chaves, vestiário e vaga de saída; ao lado do prédio, o Depósito de Bens Apreendidos |
| Conecta Cell | Princesa | loja com interior, cena do furto, DVR da câmera |
| Área da ocorrência | Princesa | investigação: mochila, depoimento do jornaleiro |
| Entrada do Morro do Sabiá | Princesa / Sabiá | chegada de viatura, pé da escadaria |
| Associação de Moradores | Morro do Sabiá | conversa com Dona Conceição |
| Casa de porta azul | Morro do Sabiá | casa do Diego, com interior |
| Mirante do Sabiá | Morro do Sabiá | vista da orla (exploração livre) |
| UPA 24h Princesa | Princesa | onde Ventura acorda se cair ou se machucar demais |
| Delegacia Distrital | Centro Velho | para onde vai quem é detido: vaga de viatura na porta, sala de espera, balcão, mesas e o corredor da custódia |
| Largo do Rosário | Centro Velho | praça com igreja |
| Posto 5 | Praia | marco da orla |
| Barbearias | Princesa, Porto Novo | 16 salões em que se corta o cabelo e se faz a barba |
| Lojas de roupa | Princesa (surf), Centro Velho, Arcos e Porto Novo (alfaiataria), Porto Novo (brechó) | 34 lojas: a roupa de Ventura para o dia de folga |
| Arcos | Arcos | marco histórico |
| Pátio da Boa Maré | Centro Velho | a operação do Capítulo 1 (só aparece no mapa pela missão) |
| Hospital Municipal do Porto | Porto Novo | pronto-socorro: atende detido ferido e quem precisa de curativo; é onde Ventura acorda se cair por ali |
| Base Avançada do Porto | Porto Novo | recebe quem é detido no bairro, com vaga de viatura; três viaturas e duas motos no pátio, oficina, quadro de chaves e vestiário |
| Terminal do Porto | Porto Novo | o ponto final da linha 409 |
| Feira do Elevado, Pista do Elevado | Porto Novo | barracas e trailers, entre elas a de pastel da Dona Marlene (das 6h às 20h), de frente para o ferro-velho; quadra, pista de skate e academia, debaixo da via |
| Oficina do Pilha | Porto Novo | no fim da descida do elevado, esquina com a avenida do cais: conserta e lava o carro de Ventura, das 8h às 19h |
| Largo da Estiva, Mirante da Estiva | Porto Novo | praça com casario, coreto e roda de samba; vista do porto |
| Praça do Cais, Armazéns do Cais | Porto Novo | o passeio da beira da baía, com guindastes, galpões e pescadores |
| Barracão da Unidos do Sabiá | Porto Novo | escola de samba o ano inteiro: solda, adereço e ensaio de ala |
| Ferro-velho do Galego | Porto Novo | o desmanche do Capítulo 1, parte 2 (só aparece no mapa pela missão): balança, prensa com esteira, pilhas de carros, escritório no fundo; portão na Rua da Alfândega Nova, em frente à feira, e porta na Rua do Farol |

O mapa da cidade (tecla M) mostra todos com ícones e legenda; o minimapa gira com a câmera.

### Pátio da Alfândega (a Boa Maré)

Um quarteirão murado do Centro Velho, entre a Rua do Senado Velho e a Rua do Rosário, com 76 × 46 m por
dentro. Feito para três jeitos de entrar e para não haver um caminho só:

- **portão de correr** ao sul, na Rua do Senado Velho, largo o bastante para um caminhão;
- **porta lateral** a leste, na Rua do Rosário, atrás das filas de contêineres;
- **galpão** aberto de um lado, com as bancadas de desmonte, e o **escritório** (com interior) no meio;
- contêineres, paletes, tambores e uma empilhadeira na altura certa para servir de proteção.

Fora da história, o portão e a porta lateral ficam trancados. O arquivo do mapa descreve o pátio em
`yards`; `YardLayout` dá as coordenadas próprias dele (u para leste, v para o sul, a partir do centro), que
as operações usam.

### Porto Novo

Chega-se pelo **Túnel da Pedra**, por baixo do morro, que sai já no alto do **Elevado Mestre Quirino**: 727 m de via em curva,
a 7,6 m do chão, com os dois sentidos separados pela faixa amarela. Ela desce até a Avenida do Cais Novo. Na via não se
estaciona, não há ponto de ônibus nem acontece chamado; se um carro é mandado encostar ali, para na beirada da faixa da
direita. Dentro do túnel não chove, o farol acende e o som faz eco.

- **Trabalho com hora marcada.** Estivadores, conferentes, feirantes, soldador, pescador: 37 postos (`posts`), cada um com seus
  turnos. Um cuida da carga, outro da portaria; com a chuva, quem está a céu aberto sai.
- **Chamados do lugar.** A fila de caminhões nos armazéns, a descarga na feira, a vez na quadra, a furadeira que some do
  barracão, o ensaio que passa da hora: só acontecem ali e no horário deles. No terminal de contêineres, na base, no pátio da
  ferrovia e no ferro-velho só entra quem trabalha lá (`"closed": true`), e chamado comum não acontece dentro.
- **A água é funda.** Quem cai na baía volta pela escada de marinheiro mais perto; a viatura volta ao último chão firme.

Cada quadra tem um arquivo, em metros a partir do centro dela (u para leste, v para o sul): piso, muros e portões, galpões e
casas (`warehouses`, `lots`), peças (`pieces`: contêiner, barraca, guindaste, carro alegórico…), árvores, bancos, carros, os
caminhos de quem anda (`walks`), quem fica parado (`spots`) e quem trabalha (`posts`). O validador reprova peça sobre peça,
porta tapada, posto sem caminho e palavra que o jogo não conhece.

## 4. Comércio e letreiros

Mais de 1.400 letreiros e placas em português: quiosques da orla (Quiosque do Mar, Coco Gelado, Quiosque
Princesa, Bar da Orla, Sucos do Leme), comércio do morro (Bar do Tião, Mercadinho Sabiá, Salão da Kel,
Lan House, Açougue do Nenê, Depósito, Borracharia, Lanche da Tia), casario, armazéns e feira do Porto Novo, placas
de rua, de postos e de pontos de ônibus. Todas as marcas são inventadas.

## 5. Diretrizes de representação

O jogo trata de crime e polícia, mas **a cidade não é cenário de estereótipo**. Regras que valem para o
mapa, a população e a história:

1. **A comunidade é bairro, não ameaça.** O Morro do Sabiá tem comércio, associação, crianças, festa,
   gente indo trabalhar. Moradores têm nome, voz e opinião (Dona Conceição, Seu Nonato, Diego).
2. **Ninguém é suspeito pela aparência ou pelo endereço.** A investigação do Prólogo depende de
   evidência (gravação, objeto, testemunho), e procurar a Associação antes de subir o morro é
   recompensado com reputação na comunidade.
3. **Diversidade sem caricatura.** A multidão sorteia tom de pele, cabelo, altura e porte da mesma forma
   em todos os bairros. O que muda é só o contexto: roupa de praia na orla, roupa social no Centro,
   guarda-chuva quando chove. O morro e o asfalto usam exatamente a mesma distribuição.
4. **Nada de facções, milícias, unidades, brasões ou pessoas reais.** Grupos criminosos e a própria
   polícia do jogo são fictícios, com nomes e símbolos próprios.
5. **Violência sem manual.** Abordagens, rendição e prisão aparecem de forma cinematográfica; o jogo não
   reproduz procedimentos operacionais reais.
6. **Consequências para os dois lados.** As escolhas mexem com a reputação na comunidade, na corporação
   e na imprensa; não existe um caminho "certo" sem custo.

## 6. Próximas regiões (planejadas)

| Fase | Região | Ligação com a história |
|---|---|---|
| 4 | expansão do Sabiá (topo do morro, mata, trilha até a pedra) | exploração |
| 4 | Zona Oeste (vias expressas, conjuntos, comércio de bairro) | Capítulo 2 — A Firma |
| 4 | segunda comunidade na beira da baía, mais bases | Capítulos 3 e 4 |

O Porto Novo já segue o formato das próximas: um arquivo JSON por região, com relevo, malhas de ruas, a via que a liga à
cidade, quadras e pontos de interesse, e as palavras do bairro (`rumos`: para que lado alguém "fugiu"). Desde a Fase 2, a camada de
detalhe do mapa (postes, árvores, objetos, fios, letreiros, mobília das lojas) é carregada e
descarregada em células de 128 m conforme o jogador anda (streaming, ver
[`01_ARQUITETURA.md`](01_ARQUITETURA.md)). A camada base (relevo, ruas e prédios) é montada inteira no
carregamento. O plano era passá-la também para células, para poupar a memória do celular; medida com o Porto
Novo pronto, ela pesa 26 MB na cidade toda (`tools/build_world`), menos que o detalhe em volta do jogador.
Cada região nova custa tempo de carregamento, não memória, e foi o tempo que se cortou.

## 7. Ferramentas

```bash
xvfb-run -a godot --path . res://tools/screenshot.tscn -- /pasta/de/saida 18.5 chuva
```

Gera capturas dos pontos de vista fixos (base, orla, morro, escadaria, arcos, praça, loja, mirante,
aérea) na hora e no clima pedidos. `tools/map_image.tscn` gera uma imagem do layout visto de cima.
