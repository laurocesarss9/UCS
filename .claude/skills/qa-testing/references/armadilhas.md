# Armadilhas dos testes, com o porquê

Todas aconteceram neste projeto. As da linguagem e da engine estão em
[gameplay-programmer](../../gameplay-programmer/references/armadilhas.md).

## Parece que passou, e não passou

| Armadilha | Por quê | O que fazer |
|---|---|---|
| erro de script e a cena fica parada até o limite | a engine não encerra o jogo quando um script não compila | `ucs teste` lê o registro e encerra no primeiro erro; à mão, compile antes |
| `ucs compilar` passou e o jogo quebra | ele não vê método ou chave inexistente em valor sem tipo | ponha tipo; rode o caso que passa por ali |
| sombreador com erro não reprova nada | sem janela, ele nem é lido | tire uma foto e procure `SHADER ERROR` |
| "0 verificações, 0 falhas" | nome de caso errado não roda nada | `ucs teste` recusa; à mão, leia o total |
| registro sem a linha final do total | acabou o tempo no meio | é falha, não sucesso |
| `_check(await _until(...))` | `_until` não devolve nada | espere, depois confira a condição |
| medição ótima, sem `--fixed-fps 60` | o jogo corre atrás do relógio e o número é ruído | use `ucs medir` |
| a entrada passa no teste, e quem joga não chega por ali | o caso pôs o carro na rua à mão, na contramão, e chamou `driving.enter` sem olhar o botão | um robô com `BotHands` que faz a cena inteira, como o `LeaveBot` |
| o teste novo passa e ninguém o roda | ficou fora de `tests/run_all.sh` | o validador reprova: ponha na lista, com todos os casos |

## Falha, e o jogo está certo

| Armadilha | Por quê | O que fazer |
|---|---|---|
| "a pessoa ainda está ali" | a multidão reaproveita o corpo: o nó já é outra pessoa | guarde `person_seed`; `_is_gone(n, quem)` |
| `player.teleport()` acabou com a ocorrência | ele avisa o mundo, e quem está numa cena policial ou perseguição encerra | mova com `global_position` |
| leu a posição logo depois de `physics_frame` | o `await` volta **antes** do `_physics_process` dos nós daquele quadro | espere a condição, ou mais um quadro |
| a porta não abre | `Door.set_open(true)` não faz nada enquanto ela está trancada | destranque antes, como a história faz |
| a pessoa não se vira na conversa | quem tem `busy_by` é de outro sistema | teste a conversa pelo sistema que a tem |
| gente a mais no caso seguinte | quem veio de `crowd.borrow` não volta sozinho | `crowd.dismiss` no fim do caso |
| o carro posto em cena sumiu | com `traffic.enabled = false`, quem está longe é retirado | pergunte `traffic.cars.has(c)` antes de usar |
| o carro acordou sem motorista | foi acordado no mesmo quadro em que nasceu | espere uns 0,1 s |
| ficou preso no vermelho | espera de até 21 s na avenida e 28 s na rua | limite maior, ou escolha a hora do sinal |
| só falha com a máquina cheia | o limite é em segundos de jogo, mas o carregamento é em tempo real | espere pela condição, não pela carga |
| o sorteio é sempre o mesmo depois de abrir um salvamento | a semente vem com a partida | para variar, passe `semente=` |
| o veículo do teste nasce empurrado ou debaixo do asfalto | o do plantão já está no mesmo meio-fio | `car.set_present(false)` no do plantão antes |
| "a pessoa solta não andou" | ela espera a vez de atravessar a rua | `n.is_waiting_to_cross()`, e dê o tempo do sinal |
| o robô empaca atrás de alguém | quem vai devagar na mesma direção não o deixa parado de todo, e o desvio de `BotStick` não dispara | olhe a gente à frente e passe ao lado, como em `ChaseBot` |
| `player.velocity` diz que ele anda, e ele não sai do lugar | encostado em duas pessoas, treme e volta | meça quanto ele saiu do lugar numa janela de tempo, como `BotStick` |
| falhou num lugar que ninguém mudou | a amostra era pela ordem dos lugares, e uma loja nova troca a amostra inteira | escolha pela posição (`hash` do ponto); antes de fechar, passe uma vez por todos eles |
| de madrugada ainda há gente na praça | o sorteio da rua deixa até oito pessoas por perto | para um lugar vazio, `session.crowd.enabled = false` |
| a perseguição a pé nunca acaba, com os dois colados | quem saiu de vista anda no meio dos outros, e segurar é decisão de quem joga | aperte o botão de ordem quando `verb()` for "Segurar" |
| o robô ao volante se enfia na fila e se prende | a paciência dele é de quem tem sirene, e no trânsito é normal ficar parado até dois ciclos de sinal | sem sirene, `hands.wheel.patience`, como no `LeaveBot` |
| o robô para diante da tela aberta | ela pausa o jogo, e o relógio dele para junto | `create_timer(t, true, true)`, como em `BotHands` |

## Falha uma vez em vinte

Rodar de novo não diz nada. Uma sonda `zz_` que herda do teste e repete **só o trecho que falha**, com semente diferente a
cada volta, em três jogos ao mesmo tempo, dá umas vinte tentativas em sete minutos. Ela guarda, a cada segundo, onde o
robô está, quanto andou e no que encosta, e só escreve quando dá errado. A primeira suspeita costuma estar errada: aqui
parecia a largada, e era um muro que os moradores atravessavam (BUG-002). Achada a causa, procure **todos** os lugares em
que ela existe, e o teste que devia tê-la visto passa a vê-la.

## Confunde

- **`null == <objeto liberado>` é verdadeiro.** Use `is_instance_valid`.
- **Dois testes juntos** não brigam pelo salvamento: a base dá uma pasta a cada processo. Teste que não herda dela
  precisa fazer o mesmo.
- **Registro com caractere estranho**: o `grep` acha que é binário e se cala. Use `grep -a`.
- **Foto de gente andando** precisa de ritmo fixo, ou o passo sai travado; `ucs foto` já lê o ritmo de cada cena.
- **Classe, som ou cena nova** exige importar: `ucs teste` faz sozinho; à mão, `ucs importar`.
- **Mensagens sem importância**: ALSA, `resources still in use at exit`, `Condition "status < 0"`.
