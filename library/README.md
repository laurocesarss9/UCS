# Biblioteca de recursos

Uma ficha para cada coisa que o UCS mostra ou toca: 11 categorias, uma pasta para cada uma. A ficha diz de onde o
recurso vem, com que licença, do que depende e em que engines pode entrar. O arquivo pronto para cada engine não fica
aqui: ele é gerado, em `build/recursos/`.

`ucs` quer dizer `python3 tools/studio/ucs.py`, rodado da raiz do projeto.

| Quero | Comando |
|---|---|
| ver o que existe | `ucs recursos` · `ucs buscar <palavras>` |
| a ficha, as medidas e os arquivos de um recurso | `ucs recursos viatura` |
| gerar as versões das três engines | `ucs recursos-exportar viatura` · `--categorias veiculos` · `--engines unity` |
| melhorar um recurso no Blender | `ucs recursos-blend banca_jornal` |
| registrar um arquivo de fora | `ucs recursos-novo objetos_urbanos placa_rua --fonte https://… --licenca cc0` |
| conferir as fichas | `ucs conferir biblioteca` |

O caminho completo, com o padrão de cada tipo e de cada ferramenta de fora, está em
[ASSET_PIPELINE](../Documentation/ASSET_PIPELINE.md).

## As pastas

| Caminho | O que é |
|---|---|
| `<categoria>/catalogo.json` | as fichas, uma por linha |
| `<categoria>/fontes/` | arquivo-fonte de artista (`.blend`, `.fbx`, `.glb`); as texturas dele em `fontes/texturas/` |
| `licencas.json` | o que cada licença permite. Licença que não está aqui não entra |
| `medidas.json` | tamanho, triângulos e materiais de cada modelo; quem escreve é a exportação |
| `privado/` | fora do Git: arquivo que a licença não deixa guardar no repositório (Fab, Mixamo) |

A mesma lista, em planilha: [library.csv](../Documentation/registry/library.csv).

## A ficha

```json
{"id": "banca_jornal", "nome": "Banca de jornal", "descricao": "Banca de chapa com revistas e toldo.",
 "origem": "codigo", "fonte": "src/world/builders/prop_builder.gd", "licenca": "projeto", "formato": "glb",
 "depende": ["materiais/cenario_opaco"], "engines": ["godot", "unreal", "unity"], "estado": "final",
 "receita": {"de": "objeto", "type": "banca"}}
```

Campo igual em toda a categoria fica em `padrao`, no alto do catálogo, e a ficha só repete o que tem de diferente.

| Campo | O que vai nele |
|---|---|
| `id` | permanente, `snake_case`, sem acento. Não se renomeia nem se reaproveita |
| `origem` | `codigo` (o jogo constrói), `autoral` (feito para o UCS, com fonte ou gerador no projeto), `externo` (de fora) |
| `fonte` | o arquivo do projeto que o faz; se veio de fora, o endereço de onde veio |
| `licenca` | uma das chaves de `licencas.json`; se ela pede crédito, preencha `credito` |
| `depende` | outros recursos, como `categoria/id` |
| `engines` | onde pode entrar. A licença manda: item "só Unreal" da Fab não vai para a Unity |
| `estado` | `final`, `provisorio` (funciona e será trocado) ou `planejado` (ainda não existe) |
| `receita` | de onde o arquivo sai: uma receita do jogo ou `{"de": "arquivo", "arquivo": "library/…"}` |

`ucs conferir biblioteca` reprova ficha incompleta, licença que não permite o uso, dependência que não existe, recurso
do jogo sem ficha e modelo que usa material diferente do que a ficha diz.
