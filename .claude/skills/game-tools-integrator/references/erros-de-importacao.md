# Erros de importação

Procure o texto da mensagem. O conserto é sempre na origem; depois, `ucs recursos-exportar <id>`, `ucs projeto` para
levar o pacote e o importador só com esse ID.

**Primeiro de tudo:** a peça de calibração. Se ela entra torta, pequena, grande ou com os dois quadrados de cores
diferentes, o problema é do caminho e vale para tudo.

## 1. Na biblioteca e na esteira (`ucs conferir biblioteca`, `ucs recursos-exportar`)

| Mensagem | Quer dizer | Conserto |
|---|---|---|
| `nomes fora do padrão` | objeto do Blender com nome livre | `<id>_<peça>_LOD0`, `<id>_col_0`; a mensagem lista quais |
| `falta o nível completo` | não há `_LOD0` | renomeie a malha principal |
| `não tem colisão` | receita que promete colisão, arquivo sem `_col_` | faça a caixa ou o casco e dê o nome |
| `não tem material` · `material sem dono` | malha sem material, ou com `Material.002` | um material por superfície, com nome da biblioteca ou começado pelo ID |
| `não tem coordenadas de textura (UV)` | faltou abrir a malha | *UV > Smart UV Project* já serve para começar |
| `há giro, escala ou deslocamento solto` | transformação não aplicada | no Blender, Ctrl+A, *All Transforms* |
| `falta o esqueleto do jogo` · `faltam ossos` | gente feita em outro esqueleto | comece de `ucs recursos-blend manequim` |
| `tem vértice com N ossos` | pintura de peso acima de 4 | *Weights > Limit Total*, 4 |
| `o repouso do arquivo não é a pose T` | movimento baixado sem o corpo | no Mixamo, *With Skin* |
| `o esqueleto ... não tem ...` | osso com outro nome | confira a coluna em `tools/pipeline/ossos.json` |
| `ainda está no Git LFS` | veio o ponteiro, não o arquivo | `git lfs pull` |
| `a licença ... não permite` | engine ou uso fora do contrato | tire a engine da ficha ou troque o recurso |
| `e o modelo usa [...]` | o campo `depende` da ficha não bate com o arquivo | corrija-o com o que a mensagem lista |

## 2. Na Unreal (`Saved/UCS/importacao.txt`)

| Mensagem | Quer dizer | Conserto |
|---|---|---|
| `não achei ... Na pasta da base do jogo` | o pacote não foi levado | `ucs projeto unreal <pasta>` |
| `não o da Unreal` | foi levado o pacote de outra engine | `ucs projeto unreal <pasta>` de novo |
| `depois de importar não existe ...` | o formato não passou pelo Interchange | seção 9 do guia: `Interchange.FeatureFlags.Import.FBX 1` |
| `esta versão da engine recusou a opção` | a opção mudou de nome | veja se o recurso ficou certo; se não, ajuste `ucs_importar.py` na base |
| `a medida não bate` | unidade ou eixo | a calibração está certa? Então é do arquivo desse recurso |
| `a colisão do arquivo não entrou` | a engine calculou outra | *Show > Simple Collision*, e compare com a peça |
| `o lugar ... ficou sem material` | nome de material que o pacote não tem | exporte de novo; `py ucs_importar.py materiais` |
| `o esqueleto chegou sem estes ossos` | gente importada antes do `manequim` | importe `personagens` inteiro |
| `a célula não foi importada` | cidade montada antes da importação | `py ucs_importar.py mapa` |

## 3. Na Unity (`Logs/UCS/importacao.txt`)

| Mensagem | Quer dizer | Conserto |
|---|---|---|
| `não virou modelo` · `a Unity não reconheceu o arquivo` | o Console tem o motivo | quase sempre arquivo cortado na cópia: leve o pacote de novo |
| `mede de ... a ... m, e devia ir de ...` | unidade ou eixo | a calibração está certa? Então é do arquivo desse recurso |
| `nível(is) de detalhe, e devia ter` | alguém mudou o modelo na aba *Model* | apague o recurso em `Assets/UCS` e importe de novo |
| `colisor(es), e devia ter` | idem | idem |
| `material que não entrou` · `material que não é do pacote` | material apagado, ou trocado à mão | importe `materiais`; o seu material de propósito some quando a base muda o modelo |
| `ossos trocados no esqueleto` | o avatar automático errou | o importador já tenta de novo com a lista de `ossos`; se ficar, confira `ossos.json` |
| `não é Humanoid` · `não se repete` · `dura ... s` | ajuste de animação mudado à mão | apague o clipe e importe de novo |
| `não achei o sombreador UCS/Surface` | falta o pacote em `Packages/` | `ucs projeto unity <pasta>` |
| `modelos do mapa ainda não entraram` | cidade montada antes da importação | passo 3 do menu, depois o 4 |

## 4. Ninguém reclamou, e está errado

| O que se vê | Olhe primeiro |
|---|---|
| torto, deitado ou de costas | entrou arrastado para dentro da engine, sem o importador? O nosso acerta o eixo; o padrão da engine, não |
| cem vezes maior ou menor | a mesma pergunta: unidade do FBX lida pelo padrão da engine |
| cor lavada, ou metal onde não há | textura de números (`acabamento`, `mascara`) lida como cor: sem sRGB |
| relevo da superfície ao contrário | o verde do mapa de normais: para baixo na Unreal, para cima nas outras |
| cor-de-rosa na Unity | sem URP, ou o sombreador não compilou |
| pessoa ou carro atravessa a peça | a colisão existe? É convexa por cima de um vão? |
| some de longe, ou troca de forma na cara | as distâncias do nível de detalhe, e o `detalhe` do perfil |
| o pé escorrega | a velocidade de quem anda é a do campo `velocidade` do movimento? |
| o som estala na volta | importado do OGG à mão; o WAV do pacote emenda |
| placa sem letra | na Unity, os recursos do TextMeshPro; nas duas, `letreiros` do recurso |
| uma peça a mais no mesmo lugar | está na célula e na lista: defeito da base, em `tools/export/map_source.gd` |

Erro que não está aqui: ache a causa com um recurso só, conserte e acrescente a linha.
