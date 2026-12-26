"""Cria, no Blender, arquivos como os que vêm de fora, para provar que a esteira os aceita (ou recusa com explicação).

    python exemplos.py <pasta>

- `placa_teste.blend` e `.fbx`: uma placa de rua feita como artista faz: metade modelada e espelhada por modificador, objeto
  girado e com escala negativa, poste separado, colisão no nome que a Unreal usa, e as texturas que o Substance exporta.
- `nome_errado.blend`, `sem_uv.blend`, `material_solto.blend`: o que tem de ser recusado.
- `aceno.fbx`: um movimento num esqueleto com os nomes do Mixamo, em centímetros, com o corpo mais alto que o nosso. O braço
  esquerdo desce 45 graus, o antebraço direito dobra 90 para a frente e o quadril sobe 10 cm e anda 1 m.
- `sem_corpo.fbx`: o mesmo, salvo sem o corpo e fora da pose T. O repouso se perde, e a esteira tem de perceber.
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

MIXAMO = {      # osso: (pai, onde começa), em metros, pose T, olhando para −Y
    "Hips": (None, (0, 0, 1.08)), "Spine": ("Hips", (0, 0, 1.2)), "Spine1": ("Spine", (0, 0, 1.3)), "Spine2": ("Spine1", (0, 0, 1.42)),
    "Neck": ("Spine2", (0, 0, 1.58)), "Head": ("Neck", (0, 0, 1.68)),
    "LeftShoulder": ("Spine2", (0.06, 0, 1.52)), "LeftArm": ("LeftShoulder", (0.2, 0, 1.52)), "LeftForeArm": ("LeftArm", (0.5, 0, 1.52)),
    "LeftHand": ("LeftForeArm", (0.78, 0, 1.52)),
    "RightShoulder": ("Spine2", (-0.06, 0, 1.52)), "RightArm": ("RightShoulder", (-0.2, 0, 1.52)), "RightForeArm": ("RightArm", (-0.5, 0, 1.52)),
    "RightHand": ("RightForeArm", (-0.78, 0, 1.52)),
    "LeftUpLeg": ("Hips", (0.1, 0, 1.0)), "LeftLeg": ("LeftUpLeg", (0.1, 0, 0.54)), "LeftFoot": ("LeftLeg", (0.1, 0, 0.09)),
    "RightUpLeg": ("Hips", (-0.1, 0, 1.0)), "RightLeg": ("RightUpLeg", (-0.1, 0, 0.54)), "RightFoot": ("RightLeg", (-0.1, 0, 0.09)),
}
QUADROS = 30


def novo():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = QUADROS


def caixa(nome, tamanho, material, x0=0.0):
    """Uma caixa com UV, do plano x = x0 para o lado positivo, centrada em y e z."""
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    o = bpy.context.object
    o.name = nome
    o.data.transform(Matrix.Translation((x0 + tamanho[0] / 2, 0, 0)) @ Matrix.Diagonal((*tamanho, 1.0)))
    if material:
        m = bpy.data.materials.get(material) or bpy.data.materials.new(material)
        o.data.materials.append(m)
    return o


def imagem(pasta, nome, cor, modo="sRGB"):
    img = bpy.data.images.new(nome, 64, 64)
    img.colorspace_settings.name = modo
    img.pixels = [*cor, 1.0] * (64 * 64)
    img.filepath_raw = str(pasta / f"{nome}.png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def placa(pasta):
    novo()
    meia = caixa("Chapa", (0.4, 0.04, 0.5), "placa_teste_chapa")
    espelho = meia.modifiers.new("Espelho", "MIRROR")
    espelho.use_axis = (True, False, False)
    # modelada deitada e virada para cima, com escala negativa: em pé e de frente só com o giro e a escala do objeto
    meia.data.transform(Matrix.Rotation(math.radians(90), 4, "X"))
    meia.rotation_euler = Euler((math.radians(-90), 0, 0))
    meia.scale = (-1.0, 1.0, 1.0)
    meia.location = (0, -0.05, 2.0)
    meia.name = "placa_teste_chapa_LOD0"
    poste = caixa("placa_teste_poste_LOD0", (0.06, 0.06, 2.3), "placa_teste_chapa", -0.03)
    poste.location = (0, 0, 1.15)
    batida = caixa("UCX_placa_teste_00", (0.1, 0.1, 2.3), None, -0.05)
    batida.location = (0, 0, 1.15)
    meia.parent = poste
    meia.matrix_parent_inverse = poste.matrix_world.inverted()
    (pasta / "texturas").mkdir(exist_ok=True)
    imagem(pasta / "texturas", "placa_teste_chapa_cor", (0.8, 0.5, 0.1))
    imagem(pasta / "texturas", "placa_teste_chapa_acabamento", (1.0, 0.4, 0.9), "Non-Color")
    imagem(pasta / "texturas", "placa_teste_chapa_normal", (0.5, 0.75, 0.9), "Non-Color")
    bpy.ops.wm.save_as_mainfile(filepath=str(pasta / "placa_teste.blend"))
    bpy.ops.export_scene.fbx(filepath=str(pasta / "placa_teste.fbx"), use_mesh_modifiers=True)


def recusados(pasta):
    novo()
    caixa("Cube.001", (1, 1, 1), "nome_errado_a")
    caixa("nome_errado_b_LOD0", (1, 1, 1), "nome_errado_a")
    bpy.ops.wm.save_as_mainfile(filepath=str(pasta / "nome_errado.blend"))
    novo()
    o = caixa("Cube", (1, 1, 1), "sem_uv_a")
    o.data.uv_layers.remove(o.data.uv_layers[0])
    bpy.ops.wm.save_as_mainfile(filepath=str(pasta / "sem_uv.blend"))
    novo()
    caixa("Cube", (1, 1, 1), "Material.002")
    bpy.ops.wm.save_as_mainfile(filepath=str(pasta / "material_solto.blend"))


def aceno(pasta):
    novo()
    dados = bpy.data.armatures.new("Armature")
    corpo = bpy.data.objects.new("Armature", dados)
    bpy.context.scene.collection.objects.link(corpo)
    bpy.context.view_layer.objects.active = corpo
    bpy.ops.object.mode_set(mode="EDIT")
    for nome, (pai, onde) in MIXAMO.items():
        b = dados.edit_bones.new("mixamorig:" + nome)
        b.head = Vector(onde) * 100.0
        b.tail = b.head + (Vector((10, 0, 0)) if "Arm" in nome or "Hand" in nome or "Shoulder" in nome else Vector((0, 0, 10)))
        b.roll = 0.3 if "Left" in nome else -0.7          # cada programa gira o osso como quer: não pode fazer diferença
        if pai:
            b.parent = dados.edit_bones["mixamorig:" + pai]
    bpy.ops.object.mode_set(mode="POSE")
    corpo.scale = (0.01, 0.01, 0.01)
    bpy.context.view_layer.update()
    for quadro, parte in ((1, 0.0), (31, 1.0)):
        bpy.context.scene.frame_set(quadro)
        for nome, giro in (("LeftArm", Matrix.Rotation(math.radians(45) * parte, 4, "Y")), ("RightForeArm", Matrix.Rotation(math.radians(90) * parte, 4, "Z"))):
            osso = corpo.pose.bones["mixamorig:" + nome]
            osso.rotation_mode = "QUATERNION"
            repouso = osso.bone.matrix_local
            pivo = Matrix.Translation(repouso.translation)
            osso.matrix = pivo @ giro @ pivo.inverted() @ repouso
            osso.keyframe_insert("rotation_quaternion", frame=quadro)
        quadril = corpo.pose.bones["mixamorig:Hips"]
        quadril.matrix = Matrix.Translation(Vector((0, -100, 10)) * parte) @ quadril.bone.matrix_local
        quadril.keyframe_insert("location", frame=quadro)
    bpy.ops.object.mode_set(mode="OBJECT")
    cena = bpy.context.scene
    cena.frame_start, cena.frame_end = 1, 31
    como = {"add_leaf_bones": False, "bake_anim_use_nla_strips": False, "bake_anim_use_all_actions": False}
    bpy.ops.export_scene.fbx(filepath=str(pasta / "sem_corpo.fbx"), object_types={"ARMATURE"}, **como)
    pele = caixa("Corpo", (0.3, 0.2, 0.5), "corpo", -0.15)
    pele.location = (0, 0, 1.3)
    pele.vertex_groups.new(name="mixamorig:Spine1").add(range(len(pele.data.vertices)), 1.0, "REPLACE")
    pele.modifiers.new("Esqueleto", "ARMATURE").object = corpo
    bpy.ops.export_scene.fbx(filepath=str(pasta / "aceno.fbx"), object_types={"ARMATURE", "MESH"}, **como)


if __name__ == "__main__":
    destino = Path(sys.argv[-1])
    destino.mkdir(parents=True, exist_ok=True)
    placa(destino)
    recusados(destino)
    aceno(destino)
    print("exemplos em", destino)
