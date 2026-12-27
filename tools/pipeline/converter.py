"""Faz, no Blender, a versão de cada engine a partir do glTF base (`tools/export/`), e a base a partir de um arquivo de fora.

    python converter.py pedido.json                                      com o módulo bpy (ucs instalar-pipeline)
    blender -b --factory-startup -P converter.py -- pedido.json          com o Blender instalado

O pedido é uma lista de trabalhos, montada por tools/studio/recursos.py com o que está em perfis.json. Cada trabalho abre
um arquivo, prepara e grava uma saída. O resultado sai em JSON, uma linha por trabalho, com `@` na frente.

O que vale para todos: a peça se chama `<id>_<peça>_LOD<n>`, a colisão `<id>_col_<n>` (convexa) ou `<id>_col_malha_<n>`
(côncava), e a frente está em +z no glTF, que no Blender é −Y. Gente vem em pose T, com um movimento por arquivo, a 30
quadros por segundo. Daqui para fora quem manda é a engine.

O arquivo de fora (.blend, .fbx, .glb) entra por `adotar`, que arruma o que dá para arrumar sozinho e recusa o resto dizendo
o que falta; o movimento de fora (Mixamo, captura) entra por `movimento_de_fora`, que o passa para o esqueleto do jogo.
"""

import json
import math
import re
import sys
import traceback
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

NIVEL = re.compile(r"_LOD(\d)$")
COLISAO = re.compile(r"_col(_malha)?_\d+$")
VIDRO = "_vidro"
DOIS_LADOS = ("_folha", "_dois_lados")
FOLGA_DO_REPOUSO = 15.0      # graus que o braço e a perna de fora podem se afastar da pose T
OSSO = 0.2           # comprimento de um osso rígido (m): só aparece no editor
QUADROS = 30         # por segundo, em todo movimento


def limpar():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = QUADROS       # antes de abrir: é por ele que os tempos viram quadros


def abrir(caminho):
    ext = Path(caminho).suffix.lower()
    if ext in (".glb", ".gltf"):
        opcoes = bpy.ops.import_scene.gltf.get_rna_type().properties
        extra = {"disable_bone_shape": True} if "disable_bone_shape" in opcoes else {}
        bpy.ops.import_scene.gltf(filepath=str(caminho), import_scene_as_collection=False, **extra)
    elif ext == ".blend":
        bpy.ops.wm.open_mainfile(filepath=str(caminho))
    elif ext == ".fbx":
        bpy.ops.wm.fbx_import(filepath=str(caminho))
    else:
        raise ValueError(f"não sei abrir {ext}")


def malhas():
    return [o for o in bpy.data.objects if o.type == "MESH"]


def nivel(obj):
    achado = NIVEL.search(obj.name)
    return int(achado.group(1)) if achado else 0


def e_colisao(obj):
    return bool(COLISAO.search(obj.name))


def apagar(objetos):
    for o in list(objetos):
        bpy.data.objects.remove(o, do_unlink=True)


def curvas():
    """Todas as curvas de animação, na forma antiga (até a 4.3) e na de camadas."""
    for acao in bpy.data.actions:
        if hasattr(acao, "layers"):
            for camada in acao.layers:
                for faixa in camada.strips:
                    for grupo in faixa.channelbags:
                        yield from grupo.fcurves
        else:
            yield from acao.fcurves


def renomear(obj, nome):
    """Quem já usava o nome (o nó de cima do arquivo, por exemplo) cede a vez: senão o Blender poria um `.001` no fim."""
    for lista, alvo in ((bpy.data.objects, obj), (bpy.data.meshes, obj.data)):
        outro = lista.get(nome)
        if outro and outro != alvo:
            outro.name = nome + "_raiz"
        if alvo:
            alvo.name = nome


def girar_tudo(graus, escala=1.0):
    """Gira e escala a cena dentro das malhas e das posições: nenhum objeto fica com giro ou escala sobrando."""
    if graus == 0 and escala == 1.0:
        return
    giro = Matrix.Rotation(math.radians(graus), 4, "Z")
    tudo = giro @ Matrix.Scale(escala, 4)
    volta = giro.inverted()
    feitas = set()
    for o in bpy.data.objects:
        if o.type in ("MESH", "ARMATURE") and o.data.name not in feitas:
            o.data.transform(tudo)
            feitas.add(o.data.name)
        local = giro @ o.matrix_local @ volta
        local.translation = tudo @ o.matrix_local.translation
        o.matrix_local = local
    if escala != 1.0:                            # o giro não muda a curva, que é no espaço do osso; a escala muda
        for c in curvas():
            if c.data_path.endswith(".location"):
                for ponto in c.keyframe_points:
                    ponto.co.y *= escala
                c.update()
    bpy.context.view_layer.update()              # sem isto, matrix_world ainda é a de antes


def assentar(obj):
    """Leva a malha para o espaço da cena: o objeto fica na origem, sem giro."""
    mundo = obj.matrix_world.copy()
    if obj.data.users > 1:
        obj.data = obj.data.copy()
    obj.data.transform(mundo)
    obj.parent = None
    obj.matrix_world = Matrix.Identity(4)


def juntar(objetos, nome):
    alvo = objetos[0]
    if any(o.data.color_attributes for o in objetos):
        for o in objetos:                        # sem isto, a peça que não tem cor no vértice sairia preta
            if not o.data.color_attributes:
                novo = o.data.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
                novo.data.foreach_set("color", [1.0] * (4 * len(novo.data)))
    bpy.ops.object.select_all(action="DESELECT")
    for o in objetos:
        o.select_set(True)
    bpy.context.view_layer.objects.active = alvo
    if len(objetos) > 1:
        bpy.ops.object.join()
    renomear(alvo, nome)
    return alvo


def separar_vidro(obj, nome):
    """O vidro transparente sai para uma malha só dele: a Nanite não aceita transparência e largaria o carro inteiro."""
    indices = {i for i, s in enumerate(obj.material_slots) if s.material and s.material.name.endswith(VIDRO)}
    if not indices or len(indices) == len([s for s in obj.material_slots if s.material]):
        return None
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.context.tool_settings.mesh_select_mode = (False, False, True)
    for lista in (obj.data.vertices, obj.data.edges):
        lista.foreach_set("select", [False] * len(lista))
    obj.data.polygons.foreach_set("select", [p.material_index in indices for p in obj.data.polygons])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    novo = next(o for o in bpy.context.selected_objects if o != obj)
    for o in (obj, novo):
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.material_slot_remove_unused()
    renomear(novo, nome)
    return novo


# --- Preparos ---
def em_pecas(t):
    """As peças continuam separadas, cada uma presa no próprio ponto. Fica quem é dos níveis pedidos."""
    niveis = t.get("niveis")
    apagar(o for o in malhas() if not e_colisao(o) and niveis is not None and nivel(o) not in niveis)
    girar_tudo(t.get("giro", 0), t.get("escala", 1.0))
    if not t.get("nome_do_nivel", True):
        for o in malhas():
            renomear(o, NIVEL.sub("", o.name))
    batizar_colisao(t, t["id"])


def unido(t):
    """Uma malha só (e a do vidro, se houver), para o que não se mexe: carro estacionado, objeto de rua, prédio."""
    nome = t.get("prefixo", "") + t["id"]
    apagar(o for o in malhas() if not e_colisao(o) and nivel(o) != 0)
    girar_tudo(t.get("giro", 0), t.get("escala", 1.0))
    for o in malhas():
        assentar(o)
    corpo = juntar([o for o in malhas() if not e_colisao(o)], nome)
    if t.get("separar_vidro"):
        separar_vidro(corpo, nome + VIDRO)
    batizar_colisao(t, nome)
    apagar(o for o in bpy.data.objects if o.type == "EMPTY")


def so_colisao(t):
    """A malha de colisão sozinha, com nome de peça comum: a Unreal a usa no lugar da visível (Complex Collision Mesh)."""
    nome = t.get("prefixo", "") + t["id"]
    apagar(o for o in malhas() if not e_colisao(o))
    if not malhas():
        raise Recusado("não tem colisão")
    girar_tudo(t.get("giro", 0), t.get("escala", 1.0))
    for o in malhas():
        assentar(o)
    juntar(malhas(), nome)
    apagar(o for o in bpy.data.objects if o.type == "EMPTY")


def esqueleto_rigido(t):
    """Um osso para cada peça que se mexe e uma malha só: é como a Chaos Vehicles quer um carro."""
    nome = t.get("prefixo", "") + t["id"]
    apagar(o for o in malhas() if e_colisao(o) or nivel(o) != 0)
    girar_tudo(t.get("giro", 0), t.get("escala", 1.0))
    tamanho = OSSO * t.get("escala", 1.0)
    dados = bpy.data.armatures.new(nome + "_esqueleto")
    # com este nome a Unreal não cria um osso a mais para o próprio objeto
    armacao = bpy.data.objects.new("Armature", dados)
    bpy.context.scene.collection.objects.link(armacao)
    pecas = []
    for o in malhas():
        peca = NIVEL.sub("", o.name).removeprefix(t["id"] + "_")
        pecas.append((o, "root" if peca == "corpo" else peca, o.matrix_world.translation.copy()))
    bpy.context.view_layer.objects.active = armacao
    bpy.ops.object.mode_set(mode="EDIT")
    raiz = dados.edit_bones.new("root")
    raiz.head, raiz.tail = Vector((0, 0, 0)), Vector((0, tamanho, 0))
    for _, osso, onde in pecas:
        if osso != "root":
            b = dados.edit_bones.new(osso)
            b.head, b.tail, b.parent = onde, onde + Vector((0, tamanho, 0)), raiz
    bpy.ops.object.mode_set(mode="OBJECT")
    for o, osso, _ in pecas:
        assentar(o)
        o.vertex_groups.new(name=osso).add(range(len(o.data.vertices)), 1.0, "REPLACE")
    corpo = juntar([o for o, _, _ in pecas], nome)
    corpo.parent = armacao
    corpo.modifiers.new("Armature", "ARMATURE").object = armacao
    apagar(o for o in bpy.data.objects if o.type == "EMPTY")


def pessoa(t):
    """Gente continua presa ao esqueleto. Com `sem_malha` fica só o movimento, para quem já tem o corpo."""
    nome = t.get("prefixo", "") + t["id"]
    niveis = t.get("niveis")
    apagar(o for o in malhas() if t.get("sem_malha") or (niveis is not None and nivel(o) not in niveis))
    girar_tudo(t.get("giro", 0), t.get("escala", 1.0))
    for o in malhas():
        renomear(o, f"{nome}_LOD{nivel(o)}" if t.get("nome_do_nivel", True) else nome)
    armacao = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    renomear(armacao, "Armature" if t.get("osso_raiz") else "Esqueleto")
    if t.get("osso_raiz"):                       # a Unreal quer um osso no chão, acima do quadril
        bpy.context.view_layer.objects.active = armacao
        bpy.ops.object.mode_set(mode="EDIT")
        ossos = armacao.data.edit_bones
        raiz = ossos.new(t["osso_raiz"])
        raiz.head, raiz.tail = Vector((0, 0, 0)), Vector((0, 0, OSSO * t.get("escala", 1.0)))
        for b in ossos:
            if b != raiz and b.parent is None:
                b.parent = raiz
        bpy.ops.object.mode_set(mode="OBJECT")
    cena = bpy.context.scene
    cena.name = t["id"]                          # vira o nome do movimento no FBX
    for acao in bpy.data.actions:
        acao.name = t["id"]
        cena.frame_start, cena.frame_end = (round(x) for x in acao.frame_range)


def batizar_colisao(t, malha):
    """Dá à colisão o nome que a engine reconhece ({malha} e {n}); sem nome para ela, fica de fora."""
    for concava, chave in ((False, "colisao"), (True, "colisao_malha")):
        n = 0
        for o in sorted((o for o in malhas() if e_colisao(o)), key=lambda o: o.name):
            if ("_malha_" in o.name) != concava:
                continue
            if not t.get(chave):
                apagar([o])
                continue
            renomear(o, t[chave].format(malha=malha, id=t["id"], n=n))
            n += 1


# --- O que vem de fora ---
class Recusado(Exception):
    """O arquivo não segue o padrão: a mensagem diz o que corrigir nele."""


def adotar(t):
    """Arquivo de artista → base: modificadores aplicados, escala e giro dentro da malha, nomes conferidos, texturas ligadas."""
    ident = t["id"]
    bpy.ops.object.select_all(action="DESELECT")
    pecas = malhas()
    if not pecas:
        raise Recusado("o arquivo não tem nenhuma malha")
    for o in pecas:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = pecas[0]
    bpy.ops.object.convert(target="MESH")
    pecas = malhas()
    mundos = {o: o.matrix_world.copy() for o in pecas}
    for o, mundo in mundos.items():
        if o.data.users > 1:
            o.data = o.data.copy()
        ponto = Matrix.Translation(mundo.translation)
        o.data.transform(ponto.inverted() @ mundo)
        if mundo.determinant() < 0:              # espelhado por escala negativa: a face viraria do avesso
            o.data.flip_normals()
        o.parent = None
        o.matrix_world = ponto
    apagar(o for o in bpy.data.objects if o.type != "MESH")
    for o in pecas:                              # a colisão no costume da Unreal também serve
        achado = re.fullmatch(r"UCX_.*?_?(\d+)", o.name)
        if achado:
            renomear(o, f"{ident}_col_{int(achado.group(1))}")
    visiveis = [o for o in pecas if not e_colisao(o)]
    if len(visiveis) == 1 and not NIVEL.search(visiveis[0].name):
        renomear(visiveis[0], ident + "_LOD0")
    certo = re.compile(rf"{re.escape(ident)}(_[a-z0-9_]+)?_LOD\d|{re.escape(ident)}_col(_malha)?_\d+")
    fora = [o.name for o in pecas if not certo.fullmatch(o.name)]
    if fora:
        raise Recusado(f"nomes fora do padrão: {', '.join(fora[:6])}. Use {ident}_LOD0, {ident}_<peça>_LOD0 ou {ident}_col_0")
    if not any(nivel(o) == 0 for o in visiveis):
        raise Recusado(f"falta o nível completo ({ident}_LOD0)")
    for o in pecas:
        renomear(o, o.name)                      # a malha com o nome do objeto, e não o `Cube.003` de quando nasceu
    _conferir_materiais(t, visiveis)
    bpy.context.view_layer.update()


def adotar_pessoa(t):
    """Gente refeita por artista sobre o esqueleto do jogo: os ossos ficam, a malha e as roupas são dele."""
    corpo = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if not corpo:
        raise Recusado("falta o esqueleto do jogo (comece de `ucs recursos-blend manequim`)")
    faltam = [o["osso"] for o in t["ossos"] if o["osso"] not in corpo.data.bones]
    if faltam:
        raise Recusado(f"faltam ossos no esqueleto: {', '.join(faltam[:6])}")
    _conferir_repouso(corpo, {o["osso"]: o["osso"] for o in t["ossos"]})
    pecas = malhas()
    if any((o.matrix_world - Matrix.Identity(4)).median_scale > 1e-4 or o.matrix_world.to_scale() != Vector((1, 1, 1)) for o in (corpo, *pecas)):
        raise Recusado("há giro, escala ou deslocamento solto no objeto: aplique com Ctrl+A, All Transforms")
    certo = re.compile(rf"{re.escape(t['id'])}_[a-z0-9_]+_LOD\d")
    fora = [o.name for o in pecas if not certo.fullmatch(o.name)]
    if fora:
        raise Recusado(f"nomes fora do padrão: {', '.join(fora[:6])}. Use {t['id']}_corpo_LOD0 e {t['id']}_corpo_LOD1")
    for o in pecas:
        if not o.vertex_groups or not any(m.type == "ARMATURE" for m in o.modifiers):
            raise Recusado(f"{o.name} não está presa ao esqueleto")
        demais = max((sum(g.weight > 0.0 for g in v.groups) for v in o.data.vertices), default=0)
        if demais > 4:
            raise Recusado(f"{o.name} tem vértice com {demais} ossos; o limite é 4 (Weights, Limit Total)")
    corpo.animation_data_clear()
    renomear(corpo, "Esqueleto")
    _conferir_materiais(t, pecas)


def _conferir_materiais(t, pecas):
    """Todo material tem nome da biblioteca ou começa pelo ID, e recebe as texturas `<material>_<tipo>.png` que vieram junto."""
    vistos = {}
    for o in pecas:
        usados = [s.material for s in o.material_slots if s.material]
        if not usados:
            raise Recusado(f"{o.name} não tem material")
        for m in usados:
            vistos[m.name] = m
        if not o.data.uv_layers:
            raise Recusado(f"{o.name} não tem coordenadas de textura (UV)")
    ruins = [n for n in vistos if n not in t.get("materiais_da_biblioteca", ()) and not n.startswith(t["id"])]
    if ruins:
        raise Recusado(f"material sem dono: {', '.join(ruins)}. O nome é um da biblioteca ou começa por `{t['id']}`")
    for nome, m in vistos.items():
        # no Blender todo material nasce com os dois lados; aqui, só o que pede no nome (folha, tela, pano)
        m.use_backface_culling = not nome.endswith(DOIS_LADOS)
        achadas = {tipo: Path(t["texturas"]) / f"{nome}_{tipo}.png" for tipo in ("cor", "acabamento", "normal", "luz")} if t.get("texturas") else {}
        achadas = {tipo: p for tipo, p in achadas.items() if p.is_file()}
        if achadas:
            _ligar_texturas(m, achadas)


def _ligar_texturas(m, achadas):
    """Monta no Principled o que o glTF entende: cor, aspereza no verde, metal no azul, normal com o verde para cima, luz."""
    m.use_nodes = True
    arvore = m.node_tree
    principal = next((n for n in arvore.nodes if n.type == "BSDF_PRINCIPLED"), None) or arvore.nodes.new("ShaderNodeBsdfPrincipled")

    def imagem(tipo):
        no = arvore.nodes.new("ShaderNodeTexImage")
        no.image = bpy.data.images.load(str(achadas[tipo]))
        no.image.colorspace_settings.name = "sRGB" if tipo in ("cor", "luz") else "Non-Color"
        return no

    if "cor" in achadas:
        arvore.links.new(imagem("cor").outputs["Color"], principal.inputs["Base Color"])
    if "acabamento" in achadas:
        canais = arvore.nodes.new("ShaderNodeSeparateColor")
        arvore.links.new(imagem("acabamento").outputs["Color"], canais.inputs[0])
        arvore.links.new(canais.outputs[1], principal.inputs["Roughness"])
        arvore.links.new(canais.outputs[2], principal.inputs["Metallic"])
    if "normal" in achadas:
        relevo = arvore.nodes.new("ShaderNodeNormalMap")
        arvore.links.new(imagem("normal").outputs["Color"], relevo.inputs["Color"])
        arvore.links.new(relevo.outputs["Normal"], principal.inputs["Normal"])
    if "luz" in achadas:
        arvore.links.new(imagem("luz").outputs["Color"], principal.inputs["Emission Color"])
        principal.inputs["Emission Strength"].default_value = 1.0


def movimento_de_fora(t):
    """Passa um movimento de outro esqueleto para o do jogo, osso a osso.

    Os dois estão em pose T no repouso: o que um osso girou em relação ao próprio repouso, no espaço da cena, o nosso gira
    igual. O quadril leva também o deslocamento, na proporção da altura das pernas.
    """
    de_fora = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    acao = de_fora.animation_data.action if de_fora and de_fora.animation_data else None
    if not acao:
        raise Recusado("o arquivo não tem esqueleto com movimento")
    renomear(de_fora, "de_fora")
    antes = set(bpy.data.objects)
    abrir(t["manequim"])
    nosso = next(o for o in bpy.data.objects if o not in antes and o.type == "ARMATURE")
    pares = _pares_de_ossos(t, de_fora, nosso)
    _conferir_repouso(de_fora, pares)
    cena = bpy.context.scene
    inicio, fim = (round(x) for x in acao.frame_range)
    repouso = {n: (de_fora.matrix_world @ de_fora.data.bones[f].matrix_local).to_quaternion() for n, f in pares.items()}
    altura = lambda o, osso: (o.matrix_world @ o.data.bones[osso].head_local).z      # noqa: E731
    razao = altura(nosso, "Hips") / altura(de_fora, pares["Hips"])
    quadros = []
    for q in range(inicio, fim + 1):
        cena.frame_set(q)
        quadros.append({n: (de_fora.matrix_world @ de_fora.pose.bones[f].matrix).copy() for n, f in pares.items()})
    if nosso.animation_data:
        nosso.animation_data_clear()
    base_do_quadril = de_fora.matrix_world @ de_fora.data.bones[pares["Hips"]].head_local
    ordem = [b.name for b in nosso.data.bones if b.name in pares]          # o pai vem antes do filho
    for i, pose in enumerate(quadros):
        cena.frame_set(i)
        for n in ordem:
            osso = nosso.pose.bones[n]
            osso.rotation_mode = "QUATERNION"
            giro = pose[n].to_quaternion() @ repouso[n].inverted()
            certo = giro @ (nosso.matrix_world @ osso.bone.matrix_local).to_quaternion()
            onde = nosso.matrix_world @ osso.matrix.translation
            if n == "Hips":
                passo = pose[n].translation - base_do_quadril
                if t.get("no_lugar"):
                    passo.x = passo.y = 0.0
                onde = nosso.matrix_world @ osso.bone.head_local + passo * razao
            osso.matrix = nosso.matrix_world.inverted() @ Matrix.LocRotScale(onde, certo, None)
            bpy.context.view_layer.update()
            osso.keyframe_insert("rotation_quaternion", frame=i)
            if n == "Hips":
                osso.keyframe_insert("location", frame=i)
    feita = nosso.animation_data.action
    apagar(o for o in bpy.data.objects if o in antes)
    for outra in list(bpy.data.actions):
        if outra != feita:
            bpy.data.actions.remove(outra)
    corpo = next(o for o in malhas())
    renomear(corpo, f"{t['id']}_corpo_LOD0")
    renomear(nosso, "Esqueleto")
    feita.name = cena.name = t["id"]
    cena.frame_start, cena.frame_end = 0, len(quadros) - 1
    t["animacoes"] = True


def _pares_de_ossos(t, de_fora, nosso):
    """{osso nosso: osso de fora}, pelos nomes de ossos.json, com ou sem prefixo (`mixamorig:Hips`)."""
    tabela = {o["osso"]: o[t["esqueleto"]] if t["esqueleto"] != "nosso" else o["osso"] for o in t["ossos"]}
    sem_prefixo = {b.name.rsplit(":", 1)[-1]: b.name for b in de_fora.data.bones}
    pares = {n: sem_prefixo[f] for n, f in tabela.items() if f and f in sem_prefixo and n in nosso.data.bones}
    corpo = [n for n in tabela if n not in ("Jaw", "Eye_L", "Eye_R")]
    faltam = [tabela[n] for n in corpo if n not in pares]
    if faltam:
        raise Recusado(f"o esqueleto `{t['esqueleto']}` não tem {', '.join(faltam)}")
    return pares


def _conferir_repouso(de_fora, pares):
    """Sem o corpo, um FBX leva como repouso a pose do quadro em que foi salvo, e o movimento inteiro sairia torto."""
    onde = lambda osso: de_fora.matrix_world @ de_fora.data.bones[pares[osso]].head_local      # noqa: E731
    for de, ate, certo, parte in (("UpperArm_L", "LowerArm_L", (1, 0, 0), "o braço esquerdo"), ("UpperArm_R", "LowerArm_R", (-1, 0, 0), "o braço direito"),
                                  ("UpperLeg_L", "LowerLeg_L", (0, 0, -1), "a perna esquerda"), ("UpperLeg_R", "LowerLeg_R", (0, 0, -1), "a perna direita")):
        fora = math.degrees((onde(ate) - onde(de)).angle(Vector(certo)))
        if fora > FOLGA_DO_REPOUSO:
            raise Recusado(f"o repouso do arquivo não é a pose T de frente: {parte} está a {fora:.0f} graus dela. "
                           "Baixe de novo com o corpo (no Mixamo, With Skin) ou salve no quadro da pose T")


PREPAROS = {"pecas": em_pecas, "unido": unido, "so_colisao": so_colisao, "esqueleto_rigido": esqueleto_rigido, "pessoa": pessoa, "adotar": adotar,
            "adotar_pessoa": adotar_pessoa, "movimento_de_fora": movimento_de_fora, "para_editar": lambda t: None}
DE_FORA = ("adotar", "adotar_pessoa", "movimento_de_fora")


# --- Saídas ---
def gravar_glb(t):
    bpy.ops.export_scene.gltf(filepath=t["saida"], export_format="GLB", export_yup=True, export_apply=False, export_normals=True,
                              export_tangents=False, export_animations=bool(t.get("animacoes")), export_extras=False,
                              export_copyright=t.get("credito", ""), export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_image_format="NONE" if t.get("sem_imagens") else "AUTO")


def gravar_fbx(t):
    """Unreal: tudo já em centímetros, escala 1. Unity: metros, com o giro de eixo gravado dentro da malha (menos em gente:
    ali quem gira é a Unity). A cor do vértice vai com a curva sRGB: em oito bits, é ela que guarda os tons escuros."""
    centimetros = t.get("escala", 1.0) == 100.0
    for img in bpy.data.images:
        img.filepath_raw = Path(img.name).stem + ".png"      # a engine procura a textura pelo nome
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 0.01 if centimetros else 1.0
    bpy.ops.export_scene.fbx(filepath=t["saida"], object_types={"ARMATURE", "MESH", "EMPTY"}, add_leaf_bones=False,
                             apply_scale_options="FBX_SCALE_NONE" if centimetros else "FBX_SCALE_ALL",
                             bake_space_transform=bool(t.get("eixo_na_malha")), mesh_smooth_type="FACE",
                             use_mesh_modifiers=False, path_mode="STRIP", axis_forward="-Z", axis_up="Y", colors_type="SRGB",
                             bake_anim=bool(t.get("animacoes")), bake_anim_use_nla_strips=False, bake_anim_use_all_actions=False,
                             bake_anim_simplify_factor=0.0)


def gravar_blend(t):
    """Para um artista abrir e editar: um arquivo só, com as texturas dentro."""
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=t["saida"], compress=True)


GRAVAR = {".glb": gravar_glb, ".fbx": gravar_fbx, ".blend": gravar_blend}


def medir():
    """O que ficou na cena antes de gravar: conferido depois, no arquivo, por outro leitor (tools/export/check_resources.gd)."""
    menor, maior, tri, nomes = Vector((math.inf,) * 3), Vector((-math.inf,) * 3), 0, []
    for o in malhas():
        nomes.append(o.name)
        o.data.calc_loop_triangles()
        if e_colisao(o) or o.name.startswith("UCX_") or "colonly" in o.name:
            continue
        tri += len(o.data.loop_triangles)
        for v in o.data.vertices:
            p = o.matrix_world @ v.co
            menor = Vector(map(min, menor, p))
            maior = Vector(map(max, maior, p))
    ossos = [b.name for o in bpy.data.objects if o.type == "ARMATURE" for b in o.data.bones]
    return {"triangulos": tri, "min": [round(x, 4) for x in menor], "max": [round(x, 4) for x in maior], "malhas": sorted(nomes),
            "ossos": ossos}


def descrever():
    """Peças, caixa e materiais como o manifesto da base os quer (o de quem nasce do código é o Godot que escreve)."""
    pecas, materiais, vertices, cantos = [], {}, {}, []
    for o in sorted(malhas(), key=lambda o: o.name):
        if not e_colisao(o) and nivel(o) == 0:   # do Blender (frente −Y) para o glTF (frente +z)
            cantos += [(p.x, p.z, -p.y) for p in (o.matrix_world @ v.co for v in o.data.vertices)]
        usados = [s.material for s in o.material_slots if s.material]
        pecas.append({"nome": o.name, "triangulos": len(o.data.loop_triangles), "vertices": len(o.data.vertices),
                      "materiais": ["colisao"] if e_colisao(o) else sorted({m.name for m in usados})})
        for m in usados if not e_colisao(o) else ():
            materiais[m.name] = m
            vertices[m.name] = vertices.get(m.name, False) or bool(o.data.color_attributes)
    lista = []
    for nome, m in sorted(materiais.items()):
        p = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.use_nodes else None
        valor = lambda campo, reserva: p.inputs[campo].default_value if p else reserva      # noqa: B023, E731
        cor, alfa = valor("Base Color", (0.8, 0.8, 0.8, 1.0)), valor("Alpha", 1.0)
        ligada = {l.to_socket.name for l in m.node_tree.links if p and l.to_node == p} if p else set()
        lista.append({"nome": nome, "cor": "#FFFFFFFF" if "Base Color" in ligada else _em_texto(cor, alfa),
                      "aspereza": 1.0 if "Roughness" in ligada else round(valor("Roughness", 0.5), 2),
                      "metal": 1.0 if "Metallic" in ligada else round(valor("Metallic", 0.0), 2),
                      "transparente": alfa < 1.0, "dois_lados": not m.use_backface_culling, "cor_do_vertice": vertices[nome], "sem_filtro": False})
    return {"pecas": pecas, "materiais": lista, "min": [round(min(c), 3) for c in zip(*cantos)], "max": [round(max(c), 3) for c in zip(*cantos)]}


def _em_texto(cor, alfa):
    """A cor do Blender é linear; a das fichas, sRGB em hexadecimal."""
    curva = lambda c: 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055      # noqa: E731
    return "#" + "".join(f"{round(255 * min(max(v, 0.0), 1.0)):02X}" for v in (*map(curva, cor[:3]), alfa))


def fazer(t):
    limpar()
    abrir(t["entrada"])
    PREPAROS[t["preparo"]](t)
    bpy.context.view_layer.update()
    saida = Path(t["saida"])
    saida.parent.mkdir(parents=True, exist_ok=True)
    medidas = medir()
    if t["preparo"] in DE_FORA:
        medidas["descricao"] = descrever()
        medidas["quadros"] = bpy.context.scene.frame_end if t.get("animacoes") else 0
    GRAVAR[saida.suffix](t)
    if not saida.is_file():
        raise RuntimeError("o Blender não gravou o arquivo")
    return medidas


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    pedido = json.loads(Path(args[0]).read_text(encoding="utf-8"))
    falhas = 0
    for t in pedido["trabalhos"]:
        linha = {"id": t["id"], "saida": t["saida"]}
        try:
            linha.update(fazer(t))
        except Recusado as e:
            falhas += 1
            linha["erro"] = str(e)
        except Exception as e:                        # um recurso com defeito não derruba os outros
            falhas += 1
            linha["erro"] = f"{type(e).__name__}: {e}"
            traceback.print_exc()
        print("@" + json.dumps(linha, ensure_ascii=False), flush=True)
    sys.exit(1 if falhas else 0)


if __name__ == "__main__":
    main()
