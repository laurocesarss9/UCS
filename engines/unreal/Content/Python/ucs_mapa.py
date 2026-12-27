"""Monta a cidade do UCS num mapa com World Partition, com o que o ucs_importar.py já trouxe.

No editor, na linha de comando do Output Log (modo Cmd):

    py ucs_mapa.py relevo                      só mostra os números do Landscape, que se cria à mão uma vez
    py ucs_mapa.py --perto=-252,-205 --raio=150      um pedaço em volta de um ponto (metros, como na base do jogo)
    py ucs_mapa.py                             a cidade inteira

Montar de novo apaga e refaz só o que este script pôs (os atores com a marca `ucs_mapa`). O que foi posto à mão, o
Landscape e a luz, que são seus depois de criados, ficam como estão. Relatório em Saved/UCS/mapa.txt.

A regra do mapa: o que se repete vira instância (muro, poste, árvore, carro parado); o que tem nome próprio vira ator com
esse nome, porque é por ele que missão e investigação acham o lugar.
"""

import math
import sys
import time

import unreal

if __name__ == "__main__":                  # o editor guarda os módulos da primeira vez: ver ucs_importar.py
    for nome in ("ucs_importar", "ucs_pacote"):
        sys.modules.pop(nome, None)

import ucs_importar
import ucs_pacote as pacote
from ucs_pacote import Erro, RAIZ

MAPA = f"{RAIZ}/Mapas/L_Cidade"
MARCA = "ucs_mapa"                          # atores deste script: são refeitos a cada montagem
MARCA_CENARIO = "ucs_cenario"               # luz, céu, começo e câmeras: nascem uma vez e passam a ser seus
ALTURA_DO_TEXTO = 0.62                      # da placa que a letra ocupa
LARGURA_DA_LETRA = 0.62                     # da altura dela: segura o texto comprido dentro da placa
SOL = (0.0, -42.0, 35.0)                    # rolagem, inclinação e giro: tarde, vindo do mar

Editor = unreal.EditorAssetLibrary


class Montagem:
    def __init__(self, livro, relatorio=None):
        self.livro, self.fora = livro, relatorio or ucs_importar.Relatorio()
        self.atores = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
        self.nivel = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
        self.ferramentas = unreal.AssetToolsHelpers.get_asset_tools()
        self.contas = {"celulas": 0, "instancias": 0, "atores": 0, "textos": 0}

    def montar(self, centro=None, raio=0.0):
        self.abrir()
        self.limpar()
        lotes, celulas = self.livro.lotes(centro, raio), self.livro.celulas(centro, raio)
        with unreal.ScopedSlowTask(len(celulas) + len(lotes["instancias"]) + 3, "Cidade do UCS") as tarefa:
            tarefa.make_dialog(True)
            for c in celulas:
                if tarefa.should_cancel():
                    self.fora.aviso("mapa", "montagem parada por quem montava")
                    break
                tarefa.enter_progress_frame(1, c["id"])
                self.celula(c)
            for chave in sorted(lotes["instancias"]):
                if tarefa.should_cancel():
                    break
                tarefa.enter_progress_frame(1, chave[0])
                self.instancias(chave, lotes["instancias"][chave])
            tarefa.enter_progress_frame(1, "Lugares com nome")
            for ident, c in lotes["atores"]:
                self.peca(ident, c)
            tarefa.enter_progress_frame(1, "Letreiros")
            for t in lotes["textos"]:
                self.letreiro(t)
            tarefa.enter_progress_frame(1, "Luz e câmeras")
            self.cenario()
        for ident, c in lotes["escondidos"]:
            self.fora.aviso("mapa", f"`{c.get('id', ident)}` fica fora: é carro da história, e quem o põe na rua é a missão")
        if not self.nivel.save_current_level():
            self.fora.erro("mapa", f"não deu para gravar {MAPA}")
        self.fora.certos = sum(self.contas.values())
        return self.fora

    # --- o nível ---
    def abrir(self):
        if Editor.does_asset_exist(MAPA):
            pronto = self.nivel.load_level(MAPA)
        else:
            Editor.make_directory(MAPA.rpartition("/")[0])
            pronto = self.nivel.new_level(MAPA, is_partitioned_world=True)
        if not pronto:
            raise Erro(f"não abri nem criei {MAPA}")
        self.mundo = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()

    def limpar(self):
        velhos = [a for a in self.atores.get_all_level_actors() if MARCA in [str(t) for t in a.tags]]
        if velhos:
            self.atores.destroy_actors(velhos)
        if Editor.does_directory_exist(f"{RAIZ}/Mapas/Tipos"):
            for caminho in Editor.list_assets(f"{RAIZ}/Mapas/Tipos", recursive=False):
                unreal.InstancedFoliageActor.remove_all_instances(self.mundo, Editor.load_asset(caminho))

    def _ator(self, ativo, nome, pos, giro=0.0, escala=1.0, pasta="", marcas=(MARCA,), longe=False):
        a = self.atores.spawn_actor_from_object(ativo, unreal.Vector(*pos), unreal.Rotator(0.0, 0.0, giro))
        self._apresentar(a, nome, pasta, marcas, longe)
        if escala != 1.0:
            a.set_actor_scale3d(unreal.Vector(escala, escala, escala))
        return a

    @staticmethod
    def _apresentar(a, nome, pasta, marcas, longe):
        a.set_actor_label(nome)
        a.set_folder_path(f"UCS/{pasta}")
        a.tags = [unreal.Name(m) for m in marcas]
        a.set_editor_property("is_spatially_loaded", not longe)

    def _malha(self, ident, parte=""):
        nome = f"SM_{ident}{parte}"
        caminho = f"{self.livro.destino(self.livro.recursos[ident])}/{nome}"
        return Editor.load_asset(caminho) if Editor.does_asset_exist(caminho) else None

    # --- o que se vê ---
    def celula(self, c):
        """A camada `base` (rua, morro, prédio de longe) fica sempre carregada; o `detalhe` entra quando se chega perto."""
        malha = self._malha(c["id"])
        if malha is None:
            self.fora.erro(c["id"], "a célula não foi importada: py ucs_importar.py mapa")
            return
        self._ator(malha, c["id"], c["pos"], pasta=f"Celulas/{c['camada']}", longe=c["camada"] == "base")
        self.contas["celulas"] += 1

    def instancias(self, chave, lista):
        """O mesmo objeto muitas vezes: a engine desenha todos numa chamada e os separa por célula sozinha."""
        ident, cor = chave
        lugares = [unreal.Transform(unreal.Vector(*p), unreal.Rotator(0.0, 0.0, g), unreal.Vector(e, e, e)) for p, g, e in lista]
        achou = False
        for parte in ("", pacote.VIDRO):
            malha = self._malha(ident, parte)
            if malha is None:
                continue
            achou = True
            unreal.InstancedFoliageActor.add_instances(self.mundo, self._tipo(ident + parte, cor if not parte else "", malha), lugares)
        if achou:
            self.contas["instancias"] += len(lista)
        else:
            self.fora.erro(ident, f"{len(lista)} no mapa e nenhum importado: py ucs_importar.py {ident}")

    def _tipo(self, nome, cor, malha):
        """O que a engine precisa saber de cada objeto repetido. Guardado: mudar distância ou sombra ali vale para todos."""
        pasta, nome = f"{RAIZ}/Mapas/Tipos", f"FT_{nome}" + (f"_{cor.lstrip('#')}" if cor else "")
        if Editor.does_asset_exist(f"{pasta}/{nome}"):
            return Editor.load_asset(f"{pasta}/{nome}")
        t = self.ferramentas.create_asset(nome, pasta, unreal.FoliageType_InstancedStaticMesh, unreal.FoliageType_InstancedStaticMeshFactory())
        t.set_editor_property("mesh", malha)
        corpo = t.get_editor_property("body_instance")
        corpo.set_editor_property("collision_profile_name", "BlockAll")
        t.set_editor_property("body_instance", corpo)
        t.set_editor_property("enable_density_scaling", False)      # um poste não some porque a máquina é fraca
        if cor:
            t.set_editor_property("override_materials", self._pintados(malha, cor))
        Editor.save_loaded_asset(t)
        return t

    def _pintados(self, malha, cor):
        fora = []
        for m in malha.static_materials:
            if str(m.material_slot_name) == ucs_importar.PINTURA:
                fora.append(self._pintura(m.material_interface, cor))
            else:
                fora.append(m.material_interface)
        return fora

    def _pintura(self, pai, cor):
        pasta, nome = f"{RAIZ}/materiais/pinturas", f"MI_pintura_{cor.lstrip('#')}"
        if Editor.does_asset_exist(f"{pasta}/{nome}"):
            return Editor.load_asset(f"{pasta}/{nome}")
        i = self.ferramentas.create_asset(nome, pasta, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        unreal.MaterialEditingLibrary.set_material_instance_parent(i, pai)
        unreal.MaterialEditingLibrary.set_material_instance_vector_parameter_value(i, "Cor", unreal.LinearColor(*pacote.cor_linear(cor)))
        unreal.MaterialEditingLibrary.update_material_instance(i)
        Editor.save_loaded_asset(i)
        return i

    def peca(self, ident, c):
        """Peça com nome próprio: o ID dela vai no nome do ator e numa marca, para missão, rotina e investigação. A que se vê de
        longe não descarrega com a célula."""
        malha, nome, longe = self._malha(ident), c.get("id", ident), bool(self.livro.recursos[ident].get("sempre_carregado"))
        if malha is None:
            self.fora.erro(ident, f"`{nome}` está no mapa e não foi importado: py ucs_importar.py {ident}")
            return
        marcas = (MARCA, f"ucs:{nome}") if "id" in c else (MARCA,)
        a = self._ator(malha, nome, c["pos"], c["giro"], c.get("escala", 1.0), "Lugares" if "id" in c else "Longe", marcas, longe)
        if c.get("cor"):
            for lugar, material in enumerate(self._pintados(malha, c["cor"])):
                a.static_mesh_component.set_material(lugar, material)
        vidro = self._malha(ident, pacote.VIDRO)
        if vidro is not None:
            v = self._ator(vidro, f"{nome}_vidro", c["pos"], c["giro"], c.get("escala", 1.0), "Lugares", longe=longe)
            junto = unreal.AttachmentRule.KEEP_WORLD
            v.attach_to_actor(a, "", junto, junto, junto, False)
        self.contas["atores"] += 1

    def letreiro(self, t):
        """O texto do jogo é escrito pela engine: assim muda de língua sem mexer em textura."""
        a = self.atores.spawn_actor_from_class(unreal.TextRenderActor, unreal.Vector(*t["pos"]), unreal.Rotator(0.0, 0.0, t["giro"]))
        self._apresentar(a, f"letreiro {t['texto']}", "Letreiros", (MARCA,), False)
        c = a.text_render
        c.set_text(t["texto"])
        c.set_horizontal_alignment(unreal.HorizTextAligment.EHTA_CENTER)
        c.set_vertical_alignment(unreal.VerticalTextAligment.EVRTA_TEXT_CENTER)
        c.set_world_size(min(t["altura"] * ALTURA_DO_TEXTO, t["largura"] / max(1, len(t["texto"])) / LARGURA_DA_LETRA))
        vermelho, verde, azul = (int(t["cor"][i:i + 2], 16) for i in (0, 2, 4))
        c.set_text_render_color(unreal.Color(b=azul, g=verde, r=vermelho, a=255))
        c.set_editor_property("cast_shadow", False)
        self.contas["textos"] += 1

    # --- luz, começo e câmeras ---
    def cenario(self):
        """O mínimo para enxergar a cidade e medir nela. Nasce uma vez: depois é de quem cuida da luz."""
        ja = {str(a.get_actor_label()) for a in self.atores.get_all_level_actors() if MARCA_CENARIO in [str(t) for t in a.tags]}

        def novo(classe, nome, pos=(0.0, 0.0, 0.0), giros=(0.0, 0.0, 0.0), pasta="Luz"):
            if nome in ja:
                return None
            a = self.atores.spawn_actor_from_class(classe, unreal.Vector(*pos), unreal.Rotator(*giros))
            self._apresentar(a, nome, pasta, (MARCA_CENARIO,), True)
            return a

        sol = novo(unreal.DirectionalLight, "sol", (0.0, 0.0, 20000.0), SOL)
        if sol:
            sol.light_component.set_editor_property("atmosphere_sun_light", True)
            sol.light_component.set_mobility(unreal.ComponentMobility.MOVABLE)      # o dia anda: a luz não pode ser assada
        novo(unreal.SkyAtmosphere, "atmosfera")
        ceu = novo(unreal.SkyLight, "luz do ceu", (0.0, 0.0, 20000.0))
        if ceu:
            ceu.light_component.set_mobility(unreal.ComponentMobility.MOVABLE)
            ceu.light_component.set_editor_property("real_time_capture", True)
        novo(unreal.VolumetricCloud, "nuvens")
        nevoa = novo(unreal.ExponentialHeightFog, "maresia")
        if nevoa:
            nevoa.component.set_editor_property("fog_density", 0.008)
        inicio = self.livro.mapa["inicio"]
        novo(unreal.PlayerStart, "inicio", [*inicio["pos"][:2], inicio["pos"][2] + 100.0], (0.0, 0.0, inicio["giro"]), "Jogo")
        for c in self.livro.mapa["cenas"]["lista"]:
            de, para = unreal.Vector(*c["camera"][0]), unreal.Vector(*c["olhar"][0])
            r = unreal.MathLibrary.find_look_at_rotation(de, para)
            camera = novo(unreal.CameraActor, f"medir_{c['id']}", c["camera"][0], (0.0, r.pitch, r.yaw), "Medir")
            if camera:
                camera.camera_component.set_field_of_view(self._campo_deitado(self.livro.mapa["cenas"]["campo_de_visao"]))

    @staticmethod
    def _campo_deitado(em_pe, proporcao=16.0 / 9.0):
        """A base diz o campo de visão de cima a baixo; a Unreal pede o de lado a lado."""
        return math.degrees(2.0 * math.atan(math.tan(math.radians(em_pe) / 2.0) * proporcao))


def relevo(livro):
    """A Unreal não cria Landscape por script: estes são os números para digitar em Landscape > Manage > Import from File."""
    r = livro.mapa["relevo"]
    linhas = ["Landscape da cidade (modo Landscape, aba Manage, Import from File):",
              f"  Heightmap File   {livro.pasta / r['arquivo']}",
              f"  Location         X {r['local'][0]:.1f}   Y {r['local'][1]:.1f}   Z {r['local'][2]:.3f}",
              f"  Scale            X {r['escala'][0]:g}   Y {r['escala'][1]:g}   Z {r['escala'][2]:g}",
              f"  Section Size     {r['quads_por_secao']}x{r['quads_por_secao']} Quads",
              f"  Sections Per Component   {r['secoes_por_componente']}x{r['secoes_por_componente']}",
              f"  Number of Components     {r['componentes']} x {r['componentes']}   (resolução {r['lado']} x {r['lado']})",
              f"  Material         {RAIZ}/materiais/M_UCS_Chao",
              "  Camadas          " + "   ".join(f"{c['nome']} = {livro.pasta / c['arquivo']}" for c in r["camadas"]),
              f"  Mar              plano na altura Z {livro.mapa['agua']:g}",
              "Depois, em Sculpt > Visibility, abra a boca do túnel, senão ninguém entra nele:"]
    linhas += [f"  Boca {n}           X {de[0]:g} a {ate[0]:g}   Y {de[1]:g} a {ate[1]:g}" for n, (de, ate) in enumerate(r["bocas"], 1)]
    for l in linhas:
        unreal.log(f"[ucs] {l}")
    return linhas


def principal(argumentos):
    centro, raio = None, 0.0
    try:
        for a in argumentos:
            if a.startswith("--perto="):
                try:
                    centro = pacote.Pacote.do_jogo(*[float(v) for v in a.split("=", 1)[1].split(",")])
                except (TypeError, ValueError):
                    raise Erro("use --perto=x,z em metros, como na base do jogo. Exemplo: --perto=-252,-205")
                raio = raio or 15000.0
            elif a.startswith("--raio="):
                raio = float(a.split("=", 1)[1]) * 100.0
        livro = pacote.Pacote(ucs_importar.pasta_do_pacote(argumentos))
        if "relevo" in argumentos:
            ucs_importar.chao(livro)
            return relevo(livro)
        antes = time.time()
        m = Montagem(livro)
        fora = m.montar(centro, raio)
    except Erro as erro:
        unreal.log_error(f"[ucs] {erro}")
        return None
    unreal.log(f"[ucs] {m.contas['celulas']} células, {m.contas['instancias']} objetos repetidos, {m.contas['atores']} lugares com nome e "
               f"{m.contas['textos']} letreiros em {time.time() - antes:.0f} s")
    fora.gravar("mapa.txt")
    return fora


if __name__ == "__main__":
    principal(sys.argv[1:])
