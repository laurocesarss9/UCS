# Ligar cada ferramenta

O passo a passo mora num lugar só, e a coluna do meio diz onde. Aqui ficam o que é preciso antes, a prova de que ligou e
como se desfaz. Classe, preço e licença: `ucs ferramentas <id>`.

## As engines

| Ferramenta | Precisa de | Passo a passo | Ligou quando | Para desfazer |
|---|---|---|---|---|
| Unreal | Windows com placa dedicada, conta da Epic, Git LFS | [engines/unreal](../../../../engines/unreal/README.md) | a calibração bate com a tabela da seção 2 e `py ucs_importar.py` termina com 0 erros | apagar a pasta do projeto: nada dela está na base |
| Unity | Unity Hub, 6.7 LTS com *Android Build Support*, Git LFS | [engines/unity](../../../../engines/unity/README.md) | a calibração bate com a tabela da seção 2 e o passo 3 do menu termina com 0 erros | idem |
| Android | o projeto da Unity, cabo, depuração USB, `adb` | seção 5 do guia da Unity | o relatório do aparelho abre em `ucs desempenho` | desinstalar o jogo do aparelho |
| Plugin da Godot | Linux, Windows ou macOS com o Godot da versão certa | [laboratório](../../../../engines/README.md#laboratório-da-godot) | `ucs laboratorio <id>` passa | apagar `build/laboratorio/<id>` |

Dentro da Unreal e da Unity, a tabela "Cada tecnologia e os nossos dados" (seção 7 dos dois guias) diz, por tecnologia,
o que já está ligado e o que falta fazer.

## Arte, som e mapa

Tudo entra e sai por arquivo, na [esteira](../../../../Documentation/ASSET_PIPELINE.md#5-o-que-vem-de-fora).

| Ferramenta | Precisa de | Ligou quando |
|---|---|---|
| Blender | `ucs instalar-pipeline`, ou o programa com a variável `BLENDER` apontando para ele | `ucs recursos-exportar banca_jornal` termina com 0 erros |
| FFmpeg | estar no PATH | `ucs ferramentas ffmpeg` mostra a versão |
| Git LFS | `git lfs install`, uma vez por máquina | depois do `git add`, `git lfs status` mostra o arquivo como LFS |
| Substance 3D Painter | licença | as três texturas em `fontes/texturas/` aparecem no recurso exportado |
| Houdini | licença *Indie* ou maior | o FBX ou glTF que ele grava passa em `ucs recursos-exportar <id>` |
| Gaea | edição *Indie* ou maior | `ucs recursos-mapa relevo` diz que parte do mapa é do seu relevo |
| QGIS | o programa | o relevo e as ruas abrem um em cima do outro, e `ucs recursos-mapa --ler` devolve o que você desenhou |
| FMOD Studio | conta grátis | um banco gerado com os nomes da coluna `evento` de `ucs recursos-fmod` |
| Mixamo | conta da Adobe | o movimento passa por `ucs recursos-exportar <id>` e, na foto, o pé não atravessa o chão |
| Fab | conta da Epic, licença *Standard* | `ucs conferir biblioteca` aceita a ficha |
| MetaHuman | a Unreal funcionando | o personagem aparece no projeto da Unreal com a altura do campo `escala` |
| OpenStreetMap | nada | não se liga: é só para olhar. Nem traçado nem dado entram |
| Cesium | — | não se liga: a cidade é inventada e o jogo roda sem internet |

## Atualizar uma versão

1. Leia o que mudou, na página do fabricante, e se o projeto antigo abre na nova. Na Unreal,
   `ucs projeto-ensaiar unreal --documentacao <versão>` pergunta à referência da Epic o que mudou de nome.
2. Troque a versão no registro **e** onde ela está fixada. `ucs conferir ferramentas` reprova se um lado ficar para
   trás:

   | Ferramenta | Onde a versão está fixada |
   |---|---|
   | Unreal | `engines/unreal/UCS.uproject` |
   | Unity | `engines/unity/ProjectSettings/ProjectVersion.txt` |
   | URP, Input System, Cinemachine, AI Navigation, Addressables | `engines/unity/Packages/manifest.json` |
   | plugins da Godot | `engines/godot/plugins.json`, com a soma do código |

3. Repita a prova da tabela de cima e escreva no registro o que rodou.
4. Projeto que já está em produção: atualize num ramo ou numa cópia, com tudo gravado antes.

## O que não se faz

- Instalar pelo caminho mais curto (script baixado e rodado direto, executável de fórum). Só da página do fabricante, da
  loja da engine ou do gerenciador de pacotes.
- Pôr plugin no projeto da base "só para testar": é para isso que existe o laboratório.
- Copiar arquivo de uma loja para o repositório sem a ficha e a licença conferidas.
