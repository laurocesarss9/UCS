# UCS: Rio Underworld — O mapa

O Rio de Janeiro do jogo é **fictício e comprimido**: nomes inventados, geografia rearranjada para caber
em distâncias de jogo, mas com a identidade que qualquer carioca reconhece — o morro colado no asfalto,
a orla com o calçadão de ondas, o casario do Centro, os Arcos, a pedra de granito brotando da mata.

Fonte única do mapa: [`data/world/rio_fase1.json`](../data/world/rio_fase1.json). Tudo abaixo é gerado a
partir dele de forma determinística (mesma semente, mesma cidade). Como o arquivo vira geometria está em
[`01_ARQUITETURA.md`](01_ARQUITETURA.md#6-mundo).

## 1. Dimensões e orientação

- Área jogável: x de −600 a 620 m e z de −560 a 470 m (cerca de **1,2 km × 1,0 km**).
- **Norte para −z; o mar fica ao sul** (z positivo). O sol nasce a leste (+x).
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

### Ruas

- Princesa: Avenida Central, Rua Barata Mendes, **Rua das Amendoeiras** (onde fica a loja do furto),
  Rua Nossa Senhora do Mar; transversais Rua Ipaúna, Rua do Ipê, Rua Jequitibá, Rua Djanira,
  Rua das Bromélias, Rua Guanabara, Rua do Sabiá, Rua Tupinambás, Rua Prudente Leal, Rua Anita Prado,
  Rua do Leme Velho.
- Centro Velho e Arcos: Rua da Alfândega Nova, Rua do Senado Velho, Rua dos Arcos, Rua Visconde do Rio,
  Rua do Comércio; transversais Rua da Quitanda Velha, Rua do Rosário, Rua dos Ourives, Rua do Teatro,
  Rua da Carioca Velha, Rua do Aqueduto, Rua Joaquim Nova, Ladeira do Sabiá, Rua do Mirante.
- Orla: Avenida Oceânica.
- Morro do Sabiá: Escadaria do Sabiá (principal), Escadaria do Valão, Escadaria da Laje, Beco da Pipa,
  Beco do Varal e cinco ramais.

### Escadarias e calçadas

- Becos e escadarias são cavados no relevo, com um patamar onde dois se cruzam. Até a 0.3.0, o morro cobria quase todos os
  degraus: dava para subir, mas não para vê-los.
- As calçadas dão a volta em bancas, quiosques, postos de salva-vidas, pilares dos Arcos e filas de ônibus, e nenhum
  poste, tronco ou lixeira fica na linha de quem anda. O `paths_test` percorre tudo a pé e reprova o que atrapalhar.

### Mão, sinais e ônibus

As avenidas (Central, Oceânica e a Rua dos Arcos) têm duas faixas por sentido. As outras ruas têm uma faixa e mão
única, com carros parados dos dois lados. A mão se alterna de uma para a seguinte:

| Mão | Princesa | Centro Velho e Arcos |
|---|---|---|
| para o leste | Barata Mendes, Nossa Senhora do Mar | Senado Velho, Visconde do Rio |
| para o oeste | Amendoeiras | Alfândega Nova, Comércio |
| para o norte | do Ipê, Djanira, Guanabara, Tupinambás, Anita Prado | Rosário, Teatro, Aqueduto, Joaquim Nova, do Mirante |
| para o sul | Ipaúna, Jequitibá, Bromélias, do Sabiá, Prudente Leal, do Leme Velho | Quitanda Velha, Ourives, Carioca Velha, Ladeira do Sabiá |

Dos 91 cruzamentos, os 27 com avenida têm sinal. De madrugada (da meia-noite às 5h), eles piscam em amarelo.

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
| Base do Grupamento Carcará | Centro Velho | início do jogo: muro, portão, guarita, mastros e pátio com viaturas |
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
| Arcos | Arcos | marco histórico |
| Pátio da Boa Maré | Centro Velho | a operação do Capítulo 1 (só aparece no mapa pela missão) |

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

## 4. Comércio e letreiros

Mais de 770 letreiros e placas em português: quiosques da orla (Quiosque do Mar, Coco Gelado, Quiosque
Princesa, Bar da Orla, Sucos do Leme), comércio do morro (Bar do Tião, Mercadinho Sabiá, Salão da Kel,
Lan House, Açougue do Nenê, Depósito, Borracharia, Lanche da Tia), placas de rua e de postos. Todas as
marcas são inventadas.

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
| 4 | túnel e viaduto para o Porto Novo; Porto Novo (galpões, pátio de contêineres, desmanche, hospital e base) | Capítulo 1 — Ferro-Velho, parte 2 |
| 4 | expansão do Sabiá (topo do morro, mata, trilha até a pedra) | exploração |
| 4 | Zona Oeste (vias expressas, conjuntos, comércio de bairro) | Capítulo 2 — A Firma |
| 4 | segunda comunidade na beira da baía, hospital, mais bases | Capítulos 3 e 4 |

A expansão vai seguir o mesmo formato (um arquivo JSON por região). Desde a Fase 2, a camada de
detalhe do mapa (postes, árvores, objetos, fios, letreiros, mobília das lojas) é carregada e
descarregada em células de 128 m conforme o jogador anda (streaming, ver
[`01_ARQUITETURA.md`](01_ARQUITETURA.md)). A camada base (relevo, ruas e prédios) ainda é montada
inteira no carregamento: para o mapa crescer sem estourar a memória do celular, ela também vai
precisar entrar no streaming (Fase 4).

## 7. Ferramentas

```bash
xvfb-run -a godot --path . res://tools/screenshot.tscn -- /pasta/de/saida 18.5 chuva
```

Gera capturas dos pontos de vista fixos (base, orla, morro, escadaria, arcos, praça, loja, mirante,
aérea) na hora e no clima pedidos. `tools/map_image.tscn` gera uma imagem do layout visto de cima.
