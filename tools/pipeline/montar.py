"""Monta no Blender um pedaço da cidade, só com os arquivos da base: relevo, malhas de célula e cada peça no lugar.

    python montar.py pedido.json          (quem escreve o pedido é tools/studio/mapa.py)

Serve a quem vai desenhar em cima da cidade de verdade, e é a prova do mapa exportado: com `foto`, a cena é fotografada do
mesmo ponto que o jogo, e as duas imagens têm de mostrar as mesmas coisas nos mesmos lugares.

Eixos do arquivo: X leste, Y norte, Z para cima, em metros e com a origem do jogo. São os mesmos do QGIS.
"""

import json
import math
import sys
from array import array
from pathlib import Path

import bpy
from mathutils import Vector


def linear(cor):
    """`#RRGGBB`, em sRGB, nos números lineares do Blender."""
    c = [int(cor[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


*CORES_DO_CHAO, CIDADE = [linear(c) for c in json.loads((Path(__file__).parent / "perfis.json").read_text(encoding="utf-8"))["relevo"]["cores"].values()]
AGUA = (0.03, 0.10, 0.14)
PINTURA = "veiculo_pintura"


def colecao(nome, dentro=None):
    c = bpy.data.collections.new(nome)
    (dentro or bpy.context.scene.collection).children.link(c)
    return c


def imagem(arquivo, cor):
    img = bpy.data.images.load(str(arquivo), check_existing=True)
    img.colorspace_settings.name = "sRGB" if cor else "Non-Color"
    return img


def material(d, pasta, texturas):
    """O material de materiais.json em nós: cor da textura vezes a do vértice (onde a máscara manda), aspereza e metal."""
    m = bpy.data.materials.new(d["nome"])
    m.use_nodes = True
    m.use_backface_culling = not d["dois_lados"]
    nos, liga = m.node_tree.nodes, m.node_tree.links.new
    fim = nos["Principled BSDF"]
    fim.inputs["Roughness"].default_value, fim.inputs["Metallic"].default_value = d["aspereza"], 0.0

    def pintada(arquivo, cor):
        t = nos.new("ShaderNodeTexImage")
        t.image = imagem(arquivo, cor)
        t.interpolation = "Closest" if d["sem_filtro"] else "Linear"
        return t.outputs["Color"]
    cor = pintada((pasta / "texturas" / d["texturas"]["cor"]).resolve(), True) if "cor" in d["texturas"] else None
    if cor and d["cor_do_vertice"]:
        mistura = nos.new("ShaderNodeMix")
        mistura.data_type, mistura.blend_type = "RGBA", "MULTIPLY"
        mistura.inputs["Factor"].default_value = 1.0
        mascara = texturas / f"{d['nome']}_mascara.png"
        if mascara.is_file():
            canais = nos.new("ShaderNodeSeparateColor")
            liga(pintada(mascara, False), canais.inputs["Color"])
            liga(canais.outputs["Red"], mistura.inputs["Factor"])
        vertice = nos.new("ShaderNodeVertexColor")
        liga(cor, mistura.inputs["A"])
        liga(vertice.outputs["Color"], mistura.inputs["B"])
        cor = mistura.outputs["Result"]
    if cor:
        liga(cor, fim.inputs["Base Color"])
    if "acabamento" in d["texturas"]:
        canais = nos.new("ShaderNodeSeparateColor")
        liga(pintada((pasta / "texturas" / d["texturas"]["acabamento"]).resolve(), False), canais.inputs["Color"])
        liga(canais.outputs["Green"], fim.inputs["Roughness"])
        liga(canais.outputs["Blue"], fim.inputs["Metallic"])
    return m


def liso(nome, cor, aspereza=0.9):
    m = bpy.data.materials.new(nome)
    m.use_nodes = True
    fim = m.node_tree.nodes["Principled BSDF"]
    fim.inputs["Base Color"].default_value = (*cor, 1.0)
    fim.inputs["Roughness"].default_value = aspereza
    return m


def tingir(m):
    """A lataria pega a cor do objeto: um modelo só serve para carros de todas as cores."""
    nos, liga = m.node_tree.nodes, m.node_tree.links.new
    fim = nos["Principled BSDF"].inputs["Base Color"]
    for l in list(fim.links):
        m.node_tree.links.remove(l)
    liga(nos.new("ShaderNodeObjectInfo").outputs["Color"], fim)


def linear(hexa):
    canais = [int(hexa[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in canais] + [1.0]


def trazer(arquivo):
    """As malhas de um GLB, sem a colisão e só no nível mais próximo. Devolve [(malha, matriz)]."""
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(arquivo))
    novos = [o for o in bpy.data.objects if o not in antes]
    bpy.context.view_layer.update()
    fora = [(o.data, o.matrix_world.copy()) for o in novos if o.type == "MESH" and "_col_" not in o.name and ("_LOD" not in o.name or "_LOD0" in o.name)]
    for o in novos:
        bpy.data.objects.remove(o, do_unlink=True)
    for m in {m for malha, _ in fora for m in malha.materials if m and m.name.startswith(PINTURA)}:
        tingir(m)
    return fora


def por(nome, pecas, destino, pos, giro, escala=1.0, cor=""):
    """A frente de tudo na base é −Y do Blender; no mapa, giro 0 olha para o norte. Daí a meia-volta."""
    dono = bpy.data.objects.new(nome, None)
    dono.empty_display_size = 0.3
    dono.location, dono.rotation_euler, dono.scale = pos, (0.0, 0.0, math.radians(giro + 180.0)), (escala,) * 3
    destino.objects.link(dono)
    for malha, matriz in pecas:
        o = bpy.data.objects.new(malha.name, malha)
        o.parent, o.matrix_local = dono, matriz
        if cor:
            o.color = linear(cor)
        destino.objects.link(o)


def relevo(r, destino):
    lado, passo, (x0, z0) = r["lado"], r["passo"], r["origem"]
    altura = array("f")
    altura.frombytes(Path(r["alturas"]).read_bytes())
    cobre = Path(r["cobertura"]).read_bytes()
    i0, j0, i1, j1 = r["recorte"]
    quantos, pontos, cores = i1 - i0 + 1, [], []
    for j in range(j0, j1 + 1):
        for i in range(i0, i1 + 1):
            a = j * lado + i
            pontos.append((x0 + i * passo, -(z0 + j * passo), altura[a]))
            pesos = [c / 255.0 for c in cobre[a * 4:a * 4 + 4]]
            resto = max(0.0, 1.0 - sum(pesos))
            cores.extend([sum(p * c[k] for p, c in zip(pesos, CORES_DO_CHAO)) + resto * CIDADE[k] for k in range(3)] + [1.0])
    def aberto(a):                          # a boca do túnel: o meio do quadrado cai dentro dela
        x, y = pontos[a][0] + passo / 2, pontos[a][1] - passo / 2
        return any(b["min"][0] < x < b["max"][0] and b["min"][1] < -y < b["max"][1] for b in r["bocas"])
    faces = [(a, a + quantos, a + quantos + 1, a + 1) for j in range(j1 - j0) for a in range(j * quantos, j * quantos + quantos - 1) if not aberto(a)]
    malha = bpy.data.meshes.new("relevo")
    malha.from_pydata(pontos, [], faces)
    malha.shade_smooth()
    malha.color_attributes.new("Color", "FLOAT_COLOR", "POINT").data.foreach_set("color", cores)
    m = liso("relevo", CIDADE)
    cor = m.node_tree.nodes.new("ShaderNodeVertexColor")
    m.node_tree.links.new(cor.outputs["Color"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    malha.materials.append(m)
    destino.objects.link(bpy.data.objects.new("relevo", malha))
    bpy.ops.mesh.primitive_plane_add(size=4000.0, location=(pontos[0][0], pontos[0][1], r["agua"]))
    bpy.context.object.name = "agua"
    bpy.context.object.data.materials.append(liso("agua", AGUA, 0.15))


def montar(p):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cena = bpy.context.scene
    cena.unit_settings.system = "METRIC"
    relevo(p["relevo"], colecao("relevo"))
    pasta = Path(p["mapa"])
    prontos = {d["nome"]: material(d, pasta, Path(p["texturas"])) for d in json.loads((pasta / "materiais.json").read_text(encoding="utf-8"))["materiais"]}
    camadas = {}
    for c in p["celulas"]:
        pecas = trazer(c["arquivo"])
        for malha, _ in pecas:
            for i, m in enumerate(malha.materials):
                malha.materials[i] = prontos.get(m.name.split(".")[0], m)
        nome = c["id"].split("_")[0]
        camadas.setdefault(nome, None)
        camadas[nome] = camadas[nome] or colecao(nome)
        por(c["id"], pecas, camadas[nome], c["pos"], 0.0)
    pecas_ = colecao("pecas")
    for ident, r in p["pecas"].items():
        malhas = trazer(r["arquivo"])
        dela = colecao(ident, pecas_)
        for n, q in enumerate(r["lugares"]):
            por(f"{ident}_{n}", malhas, dela, q["pos"], q["giro"], q.get("escala", 1.0), q.get("cor", ""))
    return len(bpy.data.objects)


def fotografar(f):
    """Do mesmo ponto e com a mesma lente que o jogo; a luz é só para enxergar."""
    cena = bpy.context.scene
    lente = bpy.data.cameras.new("foto")
    camera = bpy.data.objects.new("foto", lente)
    cena.collection.objects.link(camera)
    camera.location = f["pos"]
    camera.rotation_euler = (Vector(f["olhar"]) - Vector(f["pos"])).to_track_quat("-Z", "Y").to_euler()
    lente.sensor_fit, lente.angle, lente.clip_end = "VERTICAL", math.radians(f["abertura"]), 5000.0
    sol = bpy.data.objects.new("sol", bpy.data.lights.new("sol", "SUN"))
    sol.data.energy, sol.data.angle, sol.rotation_euler = 3.2, 0.01, (math.radians(48), math.radians(12), math.radians(35))
    cena.collection.objects.link(sol)
    cena.world = bpy.data.worlds.new("ceu")
    cena.world.use_nodes = True
    fundo = cena.world.node_tree.nodes["Background"]
    fundo.inputs["Color"].default_value, fundo.inputs["Strength"].default_value = (0.45, 0.62, 0.85, 1.0), 0.8
    cena.camera = camera
    cena.render.engine = "CYCLES"
    cena.cycles.samples, cena.cycles.use_denoising, cena.cycles.max_bounces = f.get("amostras", 24), True, 3
    cena.view_settings.view_transform = "Standard"
    cena.render.resolution_x, cena.render.resolution_y = f["tamanho"]
    cena.render.filepath = f["saida"]
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    p = json.loads(Path(args[0]).read_text(encoding="utf-8"))
    print(f"[montar] {montar(p)} objetos", flush=True)
    if p.get("foto"):
        fotografar(p["foto"])
        print("[montar] foto", p["foto"]["saida"], flush=True)
    if p.get("saida"):
        bpy.ops.file.pack_all()
        Path(p["saida"]).parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=p["saida"], compress=True)
        print("[montar] pronto", p["saida"], flush=True)


if __name__ == "__main__":
    main()
