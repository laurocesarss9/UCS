# Armadilhas de GDScript e do Godot 4.8 neste projeto

Todas já custaram tempo aqui. Procure pelo sintoma.

## A cena trava ou some sem dizer nada

| Sintoma | Causa | O que fazer |
|---|---|---|
| teste fica parado até o limite | erro de sintaxe num script: a cena não carrega e ninguém encerra | `ucs compilar` antes de abrir qualquer cena |
| "não encontrou a classe" logo depois de criar um arquivo | classe nova ou movida ainda não está no índice | `ucs importar` (cria também o `.uid`, que vai no commit) |
| compilou, mas falha ao rodar | a conferência não vê método, propriedade ou chave que não existe em valor **sem tipo** | dê tipo à variável; rode o caso |
| `SHADER ERROR` só na foto | sombreador não é compilado sem janela | `ucs foto` e procurar por `SHADER ERROR` no registro |
| ferramenta não enxerga `GameState` | script rodado com `--script` não tem autoload | faça uma cena `.tscn` e rode a cena |

## Valor que não é o que parece

- **`null == <objeto liberado>` é verdadeiro**, e usar o objeto dá erro a cada volta do laço. Sempre
  `is_instance_valid(x)`.
- `Vector2`, `Vector3` e `Vector4` guardam 32 bits. Comparar com um `float` de 64 falha: use `is_equal_approx`.
- Todo número lido de JSON é `float`: `int(x)` em índice, `match` e chave. Chave repetida num JSON: vale a última,
  calada.
- `String(x)` falha ao rodar se `x` for lista, cor, número, booleano ou dicionário. Use `str(x)`.
- `(lista[i] as PackedInt32Array).append(x)` mexe numa cópia. Tire, altere e devolva.
- `:=` não funciona com o que sai de `Dictionary`, de ternário ou de `Variant`: escreva o tipo.
- Percorrer uma lista sem tipo pede variável com tipo: `for it: Dictionary in lista:`.
- Um `var` dentro do laço não pode ter o nome da variável do laço. Parâmetro não pode se chamar `range`.
- `const X := OutraClasse` pode falhar; `const` não se redefine na classe filha.
- Dois nós com o mesmo nome: o segundo vira `@RigidBody3D@2`. Ache por grupo ou referência, não por nome.
- `smoothstep` com começo maior que o fim funciona em GDScript e **não** funciona em sombreador.

## Esperas

- `await` numa função que deu erro devolve dicionário vazio, não o erro.
- Função `void` não aceita `return await f()`.
- `await get_tree().physics_frame` volta **antes** do `_physics_process` dos nós: espere a condição, não um número de
  quadros.
- Função anônima que guardou um nó já liberado imprime erro quando roda.
- `Callable(objeto, "metodo")` não segura um `RefCounted` vivo: guarde o objeto.
- Função anônima de uma linha, dentro de uma chamada, não pode quebrar o `return a and b` em duas linhas.

## Herança e nós

- Redefinir `_ready`, `_process` ou `_physics_process` substitui o da classe mãe: chame `super()`.
- Classe interna precisa do nome de fora: `RoadNetwork.Lane`, `Traffic.Box`.
- `MeshInstance3D.skeleton` precisa ser apontado (`NodePath("..")`) na 4.8.

## Física

- Camadas, por valor: 1 cenário, 2 Ventura, 4 gente, 8 veículo, 16 interação, 32 objeto, 64 trânsito andando. 128 está
  livre.
- Raio que bate no cenário traz `collider == null`: o cenário mora no servidor de física, sem nó.
- O mobiliário de uma célula inteira é **um corpo só**. Excluir pelo `RID` dele tira a rua toda da consulta.
- `cast_motion` ignora o que já estava encostado no começo: pergunte antes com `intersect_shape`.
- `StaticColliders` precisa estar na árvore antes de `add_body`.

## Comando e menu

- A engine liga só as **direções** do controle às ações `ui_*`. Confirmar (A) e voltar (B) são postos em `InputConfig`;
  sem isso, nenhum botão de menu responde ao controle.
- O botão que fecha um menu ainda conta como `just_pressed` no passo de física seguinte: o B que voltava também
  agachava Ventura. Ação de um toque em `Player` passa por `_tapped()`.
- Menu aberto pausa a árvore. Espera que precisa andar assim mesmo: `create_timer(t, true, true)`.

## Desenho

- Câmera ou modelo mexido em `_process`, dentro de um `SubViewport`: sem `physics_interpolation_mode = OFF` no ramo, ele
  treme ou aparece no lugar de antes. `ModelStudio` já faz isso.
- Cor: grave `ALBEDO` e `EMISSION` só por `paint_out`, `light_out` ou `added_out`. `to_linear()` direto sai errado no
  renderizador de compatibilidade.
- `MultiMesh` com dado próprio **e** cor, no de compatibilidade, precisa de `use_colors` ligado, com branco.
- `multimesh_set_buffer` exige o tamanho exato, e a caixa (`custom_aabb`) é por sua conta.
- Número de peça passado do vértice ao pixel precisa ser arredondado: `floor(v + 0.5)` ou `flat`.
- No renderizador de celular, no máximo 8 luzes por objeto.

## Fora da linha principal

- `Util.in_parallel`: só ler dado pronto e escrever no que é da tarefa. Nó, física e vídeo, nunca.
- `propagate_notification()` seguido de `signal 11` no registro quer dizer: alguém tocou num nó de outra linha.

## Barulho que não é erro

ALSA, `Condition "status < 0"`, `resources still in use at exit` e `Dangling function` aparecem sem placa de som ou ao
fechar. Com `gl_compatibility`, também `set_use_vsync` e `viewport_set_screen_space_aa`. Leia registros com `grep -a`.

Para achar quem chamou uma função, sem janela: `print(Engine.capture_script_backtraces(false)[0].format())`.
