# Montar trânsito e multidão num teste

O que se aprendeu montando os testes de rua. O modelo de arquivo está no
[Guia de testes](../../../../Documentation/TESTING_GUIDE.md#3-escrever-um-teste); testes de rua herdam de
`tests/road_test.gd`, que já traz o plantão, as faixas e o `_run_cases`.

## Trânsito

| Quero | Como |
|---|---|
| o trânsito parado, só com quem eu puser | `traffic.enabled = false` e `traffic.set_physics_process(false)` |
| avançar o relógio à mão | `traffic.advance(STEP, hora)` em laço |
| pôr um carro | `traffic.spawn("hatch", faixa, metros, viagem)`. Volta `null` se houver outro a menos de uns 21 m |
| dar um destino | `traffic.assign(carro, viagem)`; tirar: `traffic.end_trip(carro)` |
| mover na faixa | `traffic.shift(carro, metros)` |
| tirar de cena | `traffic.drop(carro)` |
| recomeçar limpo | `traffic.restart()` |

- Com `enabled = false`, o que está longe do jogador **é retirado**. Antes de usar um carro guardado, pergunte se
  `traffic.cars.has(carro)`.
- Espere uns 0,1 s depois de `spawn` antes de acordar o carro (transformá-lo em `Vehicle`), ou ele sai sem motorista.
- Carro estacionado, dormindo, **não** é `RoadMover`: ninguém o vê em `RoadMover.all` nem em `traffic.others`.
- Sirene só conta com **som e alguém ao volante**.
- Vermelho dura até 21,2 s numa avenida e 28,2 s numa rua: o limite de espera do teste precisa ser maior que isso. Para
  não depender da sorte, escolha a hora em que a luz está como você quer; de meia-noite às 5h ela pisca.

### Ônibus no ponto

Traga o ônibus a uns 12 m do ponto com a linha certa, marque que ele foi pedido e que para, e encoste com a porta no
totem. `tests/bus_test.gd` tem a função pronta (`_bring`): use-a em vez de refazer.

O quanto ele fica longe do meio-fio depende de quanto vai para o lado, da rua que sobra depois da esquina e da velocidade
em que chega. Quem cuida disso são `LEAD` e `LATE`, em `BusTrip`: mexeu neles, rode `bus _volta`, as quatro linhas.

### Moto

- Cai por **impacto**, nunca por freada: batida forte, empurrão de lado, ou qualquer toque quando ninguém a segura.
- `bank` maior que 0 deita para a esquerda; `steer_input` maior que 0 vira para a direita.
- No trânsito, `side` maior que 0 quer dizer à direita do meio da faixa.

## Gente

- **A multidão reaproveita corpos.** O mesmo nó vira outra pessoa. Guarde `person_seed` e use `_is_gone(n, quem)` antes
  de concluir que "ela ainda está ali".
- Alguém com `busy_by` é de outro sistema: não anda, não vira para conversar e não volta sozinho.
- Quem veio de `crowd.borrow` volta com `crowd.dismiss`. Teste que esquece deixa gente a mais no caso seguinte.
- Mover Ventura: `player.global_position = ...`. `player.teleport()` avisa o mundo, e isso **encerra** cena policial e
  perseguição.
- Partida aberta de um salvamento sorteia sempre igual: bom para repetir, ruim para achar caso raro. Varie a semente.

## Confronto

- `Opponent.nerve` e `Parley.temper` podem ser fixados: teste a regra, não a sorte do sorteio.
- `CoverFinder` precisa de `WalkGrid` pronta: espere por ela antes de dar o primeiro passo.

## Esperar

Espere **condição**, com limite: `await _until(func() -> bool: return carro.speed < 0.2, 30.0)`, e confira em seguida.
`_until` não devolve nada: `_check(await _until(...))` está errado.

## Medir

Só vale com `--fixed-fps 60`, com a máquina sozinha. `ucs medir` cuida disso.
