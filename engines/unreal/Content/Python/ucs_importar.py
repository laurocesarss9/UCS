"""Importa o pacote do UCS e confere cada recurso contra as medidas da base.

No editor, na linha de comando do Output Log (modo Cmd):

    py ucs_importar.py calibracao          comece por esta: um cubo e três setas mostram se eixo, escala e cor batem
    py ucs_importar.py viatura banca_jornal
    py ucs_importar.py veiculos            uma categoria inteira; `materiais` e `audio` também valem
    py ucs_importar.py                     tudo
    py ucs_importar.py --pacote=D:/ucs/build/recursos/unreal      o pacote está em outra pasta (o normal é <projeto>/Recursos)

Rodar de novo só refaz o que mudou no pacote. O que foi importado e o que não bateu fica em Saved/UCS/importacao.txt.

Nada é escondido: recurso que não entra, medida que não bate, material que falta e colisão que o importador perdeu aparecem
no relatório, com o ID. O que esta máquina não consegue ver (se ficou bonito) é com quem está na frente da tela.
"""

import sys
from pathlib import Path

import unreal

if __name__ == "__main__":                  # o editor guarda o módulo da primeira vez: sem isto, script atualizado só valeria ao reabrir
    sys.modules.pop("ucs_pacote", None)

import ucs_pacote as pacote
from ucs_pacote import Erro, RAIZ

VERSAO = "1"                                # muda quando o que se faz com o arquivo muda: tudo é importado de novo
MARCA = "UCS.assinatura"
PAI, PAI_VIDRO = "M_UCS_Superficie", "M_UCS_Vidro"
PINTURA = "veiculo_pintura"
ESTEIRA = "/Interchange/Pipelines/DefaultAssetsPipeline"      # a de fábrica: a nossa é uma cópia dela, com as nossas escolhas
MAPAS = ("cor", "acabamento", "mascara", "luz")
USO_DO_SOM = ("mundo", "interface", "ambiente", "musica", "voz")

Editor = unreal.EditorAssetLibrary
Materiais = unreal.MaterialEditingLibrary
P = unreal.MaterialProperty


class Relatorio:
    def __init__(self):
        self.certos, self.iguais, self.avisos, self.erros = 0, 0, [], []

    def aviso(self, quem, texto):
        self.avisos.append(f"{quem}: {texto}")
        unreal.log_warning(f"[ucs] {quem}: {texto}")

    def erro(self, quem, texto):
        self.erros.append(f"{quem}: {texto}")
        unreal.log_error(f"[ucs] {quem}: {texto}")

    def resumo(self):
        return (f"{self.certos} importados e conferidos, {self.iguais} já estavam em dia, {len(self.avisos)} aviso(s), "
                f"{len(self.erros)} erro(s)")

    def gravar(self, nome):
        pasta = Path(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_saved_dir())) / "UCS"
        pasta.mkdir(parents=True, exist_ok=True)
        linhas = [self.resumo()] + ["ERRO   " + e for e in self.erros] + ["AVISO  " + a for a in self.avisos]
        (pasta / nome).write_text("\n".join(linhas) + "\n", encoding="utf-8")
        (unreal.log_error if self.erros else unreal.log)(f"[ucs] {self.resumo()}. Relatório: {pasta / nome}")
        return pasta / nome


class Importador:
    def __init__(self, livro, relatorio=None):
        self.livro, self.fora = livro, relatorio or Relatorio()
        self.malhas = unreal.get_editor_subsystem(unreal.StaticMeshEditorSubsystem)
        self.ferramentas = unreal.AssetToolsHelpers.get_asset_tools()
        self.instancias, self.sem_opcao = {}, set()
        # o FBX só passa pelo Interchange com esta chave ligada; o DefaultEngine.ini do modelo já liga, isto é a garantia
        mundo = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
        unreal.SystemLibrary.execute_console_command(mundo, "Interchange.FeatureFlags.Import.FBX 1")

    # --- entrada ---
    def importar(self, pedidos=()):
        ids = [p for p in pedidos if p not in ("materiais", "audio")]
        recursos = self.livro.escolher(ids) if ids or not pedidos else []
        materiais = sorted(self.livro.materiais) if "materiais" in pedidos else self.livro.materiais_de(recursos)
        sons = list(self.livro.audio.values()) if not pedidos or "audio" in pedidos else []
        with unreal.ScopedSlowTask(len(recursos) + 3, "Pacote do UCS") as tarefa:
            tarefa.make_dialog(True)
            if materiais:
                try:
                    tarefa.enter_progress_frame(1, "Texturas")
                    self.texturas(self.livro.texturas_de(materiais))
                    tarefa.enter_progress_frame(1, "Materiais")
                    self.materiais(materiais)
                except Erro as erro:            # sem material a forma ainda se confere: segue, e o erro fica no relatório
                    self.fora.erro("materiais", str(erro))
            for n, r in enumerate(recursos):
                if tarefa.should_cancel():
                    self.fora.aviso("importação", f"parada por quem importava, em {n} de {len(recursos)}")
                    break
                tarefa.enter_progress_frame(1, r["nome"])
                self.recurso(r)
                if n % 50 == 49:
                    unreal.SystemLibrary.collect_garbage()
            tarefa.enter_progress_frame(1, "Sons")
            self.sons(sons)
        Editor.save_directory(RAIZ, only_if_is_dirty=True, recursive=True)
        return self.fora

    def recurso(self, r):
        for a in r["arquivos"]:
            try:
                if r["tipo"] == "movimento":
                    self.movimento(r, a)
                elif a["preparo"] in pacote.ESQUELETO:
                    self.esqueleto(r, a)
                elif a["preparo"] == pacote.SO_COLISAO:
                    self.colisao_da_celula(r, a)
                else:
                    self.estatica(r, a)
            except (Erro, OSError, KeyError, TypeError, AttributeError) as erro:
                self.fora.erro(r["id"], f"{a['arquivo']}: {type(erro).__name__}: {erro}")

    # --- igual ao da última vez? ---
    def _em_dia(self, caminho, assinatura):
        if not Editor.does_asset_exist(caminho):
            return False
        if Editor.get_metadata_tag(Editor.load_asset(caminho), MARCA) != assinatura:
            return False
        self.fora.iguais += 1
        return True

    def _pronto(self, ativo, assinatura):
        Editor.set_metadata_tag(ativo, MARCA, assinatura)
        Editor.save_loaded_asset(ativo)
        self.fora.certos += 1

    def _achar(self, destino, nome, tipo, novos=()):
        """O que acabou de ser importado, com o nome que o pacote promete. Se a engine deu outro nome ao único que chegou desse
        tipo, ele é renomeado; se chegou outra coisa, é erro."""
        caminho = f"{destino}/{nome}"
        ativo = Editor.load_asset(caminho) if Editor.does_asset_exist(caminho) else None
        if isinstance(ativo, tipo):
            return ativo
        outros = [n for n in novos if isinstance(Editor.load_asset(n), tipo)]
        if ativo is None and len(outros) == 1 and Editor.rename_asset(outros[0], caminho):
            self.fora.aviso(nome, f"entrou como {outros[0].rpartition('.')[2]} e foi renomeado")
            return Editor.load_asset(caminho)
        raise Erro(f"depois de importar não existe {caminho} do tipo {tipo.__name__}; chegou {', '.join(novos) or 'nada'}. Veja o Message Log")

    def _opcoes(self, alvo, **valores):
        """Liga as opções do importador. Uma que esta versão da engine não conheça é avisada uma vez, e quem decide se fez
        falta são as conferências depois de importar."""
        for nome, valor in valores.items():
            try:
                alvo.set_editor_property(nome, valor)
            except Exception as erro:           # o editor lança tipos diferentes conforme a versão
                if nome not in self.sem_opcao:
                    self.sem_opcao.add(nome)
                    self.fora.aviso("importador", f"esta versão da engine recusou a opção `{nome}`: {erro}")

    # --- texturas ---
    def texturas(self, nomes):
        """Só grava de novo as que mudaram. Paleta não se mistura com o vizinho: sem filtro, sem compressão, sem redução."""
        destino, paletas, lista = f"{RAIZ}/texturas", self.livro.sem_filtro(), []
        for nome in sorted(set(nomes) | set(self._de_fabrica().values())):
            t = self.livro.texturas[nome]
            marca = self.livro.assinatura(t["arquivo"], extra=f"{VERSAO}{t['srgb']}{nome in paletas}")
            if not self._em_dia(f"{destino}/{nome}", marca):
                lista.append((nome, t, marca, self._tarefa(t["arquivo"], destino, nome)))
        self.ferramentas.import_asset_tasks([l[3] for l in lista])
        for nome, t, marca, _ in lista:
            try:
                ativo = self._achar(destino, nome, unreal.Texture2D)
                paleta = nome in paletas
                ativo.set_editor_property("srgb", t["srgb"])
                if t["tipo"] == "normal":
                    ativo.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
                elif paleta:
                    ativo.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_EDITOR_ICON)
                    ativo.set_editor_property("filter", unreal.TextureFilter.TF_NEAREST)
                    ativo.set_editor_property("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)
                    ativo.set_editor_property("never_stream", True)
                borda = unreal.TextureAddress.TA_WRAP if t["repete"] else unreal.TextureAddress.TA_CLAMP
                ativo.set_editor_property("address_x", borda)
                ativo.set_editor_property("address_y", borda)
                self._pronto(ativo, marca)
            except Erro as erro:
                self.fora.erro(nome, str(erro))

    def _tarefa(self, arquivo, destino, nome):
        t = unreal.AssetImportTask()
        t.filename, t.destination_path, t.destination_name = str(self.livro.pasta / arquivo), destino, nome
        t.automated, t.replace_existing, t.save = True, True, False
        return t

    def _de_fabrica(self):
        """Uma textura de cada tipo para o material-pai: a de fábrica tem de ser do mesmo jeito das que vão entrar no lugar."""
        achadas = {}
        for t in self.livro.texturas.values():
            if t["tipo"] in MAPAS and t["nome"] not in self.livro.sem_filtro():
                achadas.setdefault(t["tipo"], t["nome"])
        falta = [tipo for tipo in MAPAS if tipo not in achadas]
        if falta:
            raise Erro(f"o pacote não tem textura de {', '.join(falta)}. Na base do jogo: ucs recursos-exportar texturas --engines unreal")
        return achadas

    # --- materiais ---
    def materiais(self, nomes):
        """Dois pais escritos aqui e uma instância por material do pacote: trocar o visual da cidade é mexer nos pais."""
        destino, falta = f"{RAIZ}/materiais", set()
        pai = self._pai(destino, PAI, self._superficie)
        vidro = self._pai(destino, PAI_VIDRO, self._vidro)
        for nome in nomes:
            m = self.livro.materiais[nome]
            caminho = f"{destino}/MI_{nome}"
            instancia = Editor.load_asset(caminho) if Editor.does_asset_exist(caminho) else self.ferramentas.create_asset(
                f"MI_{nome}", destino, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
            Materiais.set_material_instance_parent(instancia, vidro if m["transparente"] else pai)
            cor = pacote.cor_linear(m["cor"])
            Materiais.set_material_instance_vector_parameter_value(instancia, "Cor", unreal.LinearColor(*cor))
            for parametro, valor in (("Aspereza", m["aspereza"]), ("Metal", m["metal"])):
                Materiais.set_material_instance_scalar_parameter_value(instancia, parametro, valor)
            if not m["transparente"]:
                for tipo in (*MAPAS, "normal"):
                    tem = tipo in m["texturas"]
                    Materiais.set_material_instance_static_switch_parameter_value(instancia, f"Tem{tipo.capitalize()}", tem)
                    if tem:
                        textura = Editor.load_asset(f"{RAIZ}/texturas/{m['texturas'][tipo]}")
                        if textura is None:
                            falta.add(m["texturas"][tipo])
                            continue
                        Materiais.set_material_instance_texture_parameter_value(instancia, f"Textura{tipo.capitalize()}", textura)
                Materiais.set_material_instance_static_switch_parameter_value(instancia, "CorDoVertice", m["cor_do_vertice"])
                Materiais.set_material_instance_static_switch_parameter_value(instancia, "CorDoAtor", m["nome"] == PINTURA)
            if m["dois_lados"]:
                ajuste = instancia.get_editor_property("base_property_overrides")
                ajuste.set_editor_property("override_two_sided", True)
                ajuste.set_editor_property("two_sided", True)
                instancia.set_editor_property("base_property_overrides", ajuste)
            Materiais.update_material_instance(instancia)
            Editor.save_loaded_asset(instancia)
            self.instancias[nome] = instancia
        for t in sorted(falta):
            self.fora.erro("materiais", f"a textura {t} não entrou")

    def _pai(self, destino, nome, montar):
        """O pai é seu depois de criado: se já existe, fica como está, com tudo que alguém tiver acrescentado."""
        if Editor.does_asset_exist(f"{destino}/{nome}"):
            return Editor.load_asset(f"{destino}/{nome}")
        m = self.ferramentas.create_asset(nome, destino, unreal.Material, unreal.MaterialFactoryNew())
        self._opcoes(m, used_with_nanite=True, used_with_skeletal_mesh=True, used_with_instanced_static_meshes=True)
        try:
            montar(m)
        except Erro:
            Editor.delete_asset(f"{destino}/{nome}")     # meio material enganaria a próxima importação
            raise
        Materiais.layout_material_expressions(m)
        Materiais.recompile_material(m)
        Editor.save_loaded_asset(m)
        return m

    @staticmethod
    def _no(m, classe, **ajustes):
        n = Materiais.create_material_expression(m, classe, 0, 0)
        for nome, valor in ajustes.items():
            n.set_editor_property(nome, valor)
        return n

    @staticmethod
    def _liga(de, saida, para, entrada):
        """Nome de entrada ou saída que a versão da engine não reconhece vira erro, e não um material preto."""
        if not Materiais.connect_material_expressions(de, saida, para, entrada):
            raise Erro(f"material: não deu para ligar `{saida}` em `{entrada}`")

    @staticmethod
    def _sai(de, saida, propriedade):
        if not Materiais.connect_material_property(de, saida, propriedade):
            raise Erro(f"material: não deu para ligar `{saida}` em {propriedade}")

    def _superficie(self, m):
        """cor = textura × cor do material; onde a máscara manda (ou em tudo, sem máscara), × cor do vértice. Nos carros, a
        cor do ator toma o lugar da de fábrica quando alguém a escreve (alfa 1).

        A cor do vértice chega em sRGB (a engine guarda 8 bits assim) e é levada para linear antes de multiplicar.
        """
        def chave(nome, sim, nao, sai_sim="", sai_nao=""):
            c = self._no(m, unreal.MaterialExpressionStaticSwitchParameter, parameter_name=nome, default_value=False)
            self._liga(sim, sai_sim, c, "True")
            self._liga(nao, sai_nao, c, "False")
            return c

        def vezes(a, sai_a, b, sai_b):
            v = self._no(m, unreal.MaterialExpressionMultiply)
            self._liga(a, sai_a, v, "A")
            self._liga(b, sai_b, v, "B")
            return v

        def mistura(a, sai_a, b, sai_b, quanto, sai_quanto):
            v = self._no(m, unreal.MaterialExpressionLinearInterpolate)
            self._liga(a, sai_a, v, "A")
            self._liga(b, sai_b, v, "B")
            self._liga(quanto, sai_quanto, v, "Alpha")
            return v

        textura = {}
        for tipo, nome in self._de_fabrica().items():
            cor = self.livro.texturas[nome]["srgb"]
            textura[tipo] = self._no(m, unreal.MaterialExpressionTextureSampleParameter2D, parameter_name=f"Textura{tipo.capitalize()}",
                                     texture=Editor.load_asset(f"{RAIZ}/texturas/{nome}"),
                                     sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_COLOR if cor else unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
        um = self._no(m, unreal.MaterialExpressionConstant, r=1.0)
        fabrica = self._no(m, unreal.MaterialExpressionVectorParameter, parameter_name="Cor", default_value=unreal.LinearColor(1, 1, 1, 1))
        ator = self._no(m, unreal.MaterialExpressionVectorParameter, parameter_name="CorPintada", default_value=unreal.LinearColor(1, 1, 1, 0),
                        use_custom_primitive_data=True, primitive_data_index=0)
        cor = chave("CorDoAtor", mistura(fabrica, "", ator, "", ator, "A"), fabrica)
        cor = chave("TemCor", vezes(textura["cor"], "", cor, ""), cor)
        vertice = self._no(m, unreal.MaterialExpressionPower, const_exponent=2.2)
        self._liga(self._no(m, unreal.MaterialExpressionVertexColor), "", vertice, "Base")
        onde = chave("TemMascara", textura["mascara"], um, "R")
        self._sai(chave("CorDoVertice", mistura(cor, "", vezes(cor, "", vertice, ""), "", onde, ""), cor), "", P.MP_BASE_COLOR)
        for parametro, canal, propriedade in (("Aspereza", "G", P.MP_ROUGHNESS), ("Metal", "B", P.MP_METALLIC)):
            numero = self._no(m, unreal.MaterialExpressionScalarParameter, parameter_name=parametro, default_value=1.0)
            self._sai(chave("TemAcabamento", vezes(textura["acabamento"], canal, numero, ""), numero), "", propriedade)
        self._sai(chave("TemAcabamento", textura["acabamento"], um, "R"), "", P.MP_AMBIENT_OCCLUSION)
        reta = self._no(m, unreal.MaterialExpressionConstant3Vector, constant=unreal.LinearColor(0, 0, 1, 1))
        relevo = self._no(m, unreal.MaterialExpressionTextureSampleParameter2D, parameter_name="TexturaNormal",
                          texture=Editor.load_asset("/Engine/EngineMaterials/DefaultNormal"), sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL)
        self._sai(chave("TemNormal", relevo, reta), "", P.MP_NORMAL)
        # janela acesa: fica apagada até o ciclo do dia escrever `Janelas` (0 de dia, 1 ou mais à noite)
        janelas = self._no(m, unreal.MaterialExpressionScalarParameter, parameter_name="Janelas", default_value=0.0)
        apagado = self._no(m, unreal.MaterialExpressionConstant, r=0.0)
        self._sai(chave("TemLuz", vezes(textura["luz"], "", janelas, ""), apagado), "", P.MP_EMISSIVE_COLOR)

    def _vidro(self, m):
        m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
        m.set_editor_property("translucency_lighting_mode", unreal.TranslucencyLightingMode.TLM_SURFACE_PER_PIXEL_LIGHTING)
        cor = self._no(m, unreal.MaterialExpressionVectorParameter, parameter_name="Cor", default_value=unreal.LinearColor(0, 0, 0, 0.5))
        self._sai(cor, "", P.MP_BASE_COLOR)
        self._sai(cor, "A", P.MP_OPACITY)
        for parametro, propriedade in (("Aspereza", P.MP_ROUGHNESS), ("Metal", P.MP_METALLIC)):
            self._sai(self._no(m, unreal.MaterialExpressionScalarParameter, parameter_name=parametro, default_value=0.0), "", propriedade)

    # --- malhas ---
    def _esteira(self, esqueletica=False):
        """As escolhas do importador (Interchange), sempre as mesmas: nada depende do que alguém deixou marcado na janela.

        É uma cópia da esteira de fábrica guardada no projeto, porque a importação a procura pelo caminho.
        """
        caminho = f"{RAIZ}/Ferramentas/Esteira_{'ossos' if esqueletica else 'malhas'}"
        e = Editor.load_asset(caminho) if Editor.does_asset_exist(caminho) else Editor.duplicate_asset(ESTEIRA, caminho)
        if e is None:
            raise Erro(f"não achei a esteira de fábrica {ESTEIRA}: ligue o plugin Interchange Framework")
        tipos = unreal.InterchangeForceMeshType
        self._opcoes(e, asset_name="", use_source_name_for_asset=True, asset_type_sub_folders=False, scene_name_sub_folder=False)
        self._opcoes(e.common_meshes_properties, force_all_mesh_as_type=tipos.IFMT_SKELETAL_MESH if esqueletica else tipos.IFMT_STATIC_MESH,
                     vertex_color_import_option=unreal.InterchangeVertexColorImportOption.IVCIO_REPLACE,
                     recompute_normals=False, recompute_tangents=True, use_full_precision_u_vs=False)
        self._opcoes(e.common_skeletal_meshes_and_animations_properties, import_only_animations=False, skeleton=None)
        # o vidro é uma malha à parte no mesmo arquivo, e continua à parte
        self._opcoes(e.mesh_pipeline, import_static_meshes=not esqueletica, import_skeletal_meshes=esqueletica,
                     combine_static_meshes_behavior=unreal.InterchangeCombineStaticMeshesBehavior.DO_NOT_COMBINE,
                     combine_skeletal_meshes_behavior=unreal.InterchangeCombineSkeletalMeshesBehavior.BY_SKELETON,
                     collision=True, import_collision_according_to_mesh_name=True, one_convex_hull_per_ucx=True,
                     fallback_collision_type=unreal.InterchangeMeshCollision.NONE, build_nanite=not esqueletica, generate_lightmap_u_vs=False,
                     create_physics_asset=False, physics_asset=None)
        self._opcoes(e.animation_pipeline, import_animations=False)
        self._opcoes(e.material_pipeline, import_materials=False)
        self._opcoes(e.material_pipeline.texture_pipeline, import_textures=False)
        return e

    def _trazer(self, arquivo, destino, esteira):
        """Importa um arquivo e devolve o que apareceu na pasta."""
        antes = set(Editor.list_assets(destino, recursive=False)) if Editor.does_directory_exist(destino) else set()
        escolhas = unreal.ImportAssetParameters()
        escolhas.is_automated, escolhas.replace_existing = True, True
        escolhas.override_pipelines = [unreal.SoftObjectPath(esteira.get_path_name())]
        gerente = unreal.InterchangeManager.get_interchange_manager_scripted()
        gerente.import_asset(destino, unreal.InterchangeManager.create_source_data(str(self.livro.pasta / arquivo)), escolhas)
        return sorted(set(Editor.list_assets(destino, recursive=False)) - antes)

    def _instancia(self, r, lugar, dono):
        """O material do pacote para um lugar da malha, pelo nome que ele tem no arquivo."""
        ident = r["materiais"].get(lugar, "")
        if ident and ident not in self.instancias and Editor.does_asset_exist(f"{RAIZ}/materiais/MI_{ident}"):
            self.instancias[ident] = Editor.load_asset(f"{RAIZ}/materiais/MI_{ident}")
        if ident not in self.instancias:
            self.fora.aviso(r["id"], f"{dono}: o lugar `{lugar}` ficou sem material")
        return self.instancias.get(ident)

    def _vestir(self, r, malha, esperada, ordem):
        """Põe em cada lugar da malha o material do pacote. A engine guarda o nome do arquivo; se guardar o número dele, serve."""
        for n, lugar in enumerate(str(m.material_slot_name) for m in malha.static_materials):
            if lugar not in r["materiais"]:
                numero = int(lugar) if lugar.isdigit() else -1
                lugar = ordem[numero] if 0 <= numero < len(ordem) else esperada[n] if n < len(esperada) else lugar
            instancia = self._instancia(r, lugar, malha.get_name())
            if instancia is not None:
                malha.set_material(n, instancia)
        if len(malha.static_materials) != len(esperada):
            self.fora.erro(r["id"], f"{malha.get_name()}: {len(malha.static_materials)} materiais, e o arquivo tem {len(esperada)}")

    def estatica(self, r, a):
        destino, (esperadas, ordem) = self.livro.destino(r), pacote.ler_glb(self.livro.pasta / a["arquivo"])
        principal = f"{destino}/SM_{r['id']}"
        marca = self.livro.assinatura(a["arquivo"], extra=VERSAO)
        if self._em_dia(principal, marca):
            return
        esteira = self._esteira()
        # numa malha do tamanho de uma célula, meia precisão desloca a textura do piso em vários centímetros
        self._opcoes(esteira.common_meshes_properties, use_full_precision_u_vs=r["tipo"] == "celula")
        novos = self._trazer(a["arquivo"], destino, esteira)
        caixa = None
        for nome, m in esperadas.items():
            malha = self._achar(destino, nome, unreal.StaticMesh, novos if len(esperadas) == 1 else ())
            self._vestir(r, malha, m["materiais"], ordem)
            vidro = nome.endswith(pacote.VIDRO)
            nanite = self.malhas.get_nanite_settings(malha)
            if nanite.enabled == vidro:                  # a Nanite não desenha o que é transparente
                nanite.enabled = not vidro
                self.malhas.set_nanite_settings(malha, nanite, True)
            self._colisao(r, malha, m["colisoes"])
            lados = _lados(malha)
            caixa = lados if caixa is None else [[min(p) for p in zip(caixa[0], lados[0])], [max(p) for p in zip(caixa[1], lados[1])]]
            Editor.save_loaded_asset(malha)
        self._medir(a, caixa)
        self._pronto(Editor.load_asset(principal), marca)

    def _colisao(self, r, malha, esperadas):
        achadas = self.malhas.get_convex_collision_count(malha)
        if achadas == esperadas:
            return
        if esperadas and self.malhas.set_convex_decomposition_collisions(malha, esperadas, 16, 100000):
            self.fora.aviso(r["id"], f"{malha.get_name()}: a colisão do arquivo não entrou ({achadas} de {esperadas}); a engine calculou outra. Confira no editor")
        else:
            self.fora.erro(r["id"], f"{malha.get_name()}: {achadas} peças de colisão, e o arquivo tem {esperadas}")

    @staticmethod
    def _medir(a, caixa):
        diferenca = pacote.cabe(caixa, (a["caixa"]["min"], a["caixa"]["max"]))
        if diferenca is not None:
            raise Erro(f"a medida não bate: {diferenca:.1f} cm de diferença. Chegou {_caixa(caixa)}, era {_caixa([a['caixa']['min'], a['caixa']['max']])}")

    def colisao_da_celula(self, r, a):
        """`SMC_` não se vê: é a malha simples em que se pisa e se bate, no lugar da que se desenha."""
        destino, nome = self.livro.destino(r), f"SMC_{r['id']}"
        marca = self.livro.assinatura(a["arquivo"], extra=VERSAO)
        if not self._em_dia(f"{destino}/{nome}", marca):
            esteira = self._esteira()
            self._opcoes(esteira.mesh_pipeline, build_nanite=False, collision=False)
            simples = self._achar(destino, nome, unreal.StaticMesh, self._trazer(a["arquivo"], destino, esteira))
            self._medir(a, _lados(simples))
            self._pronto(simples, marca)
        malha, simples = self._achar(destino, f"SM_{r['id']}", unreal.StaticMesh), Editor.load_asset(f"{destino}/{nome}")
        if malha.get_editor_property("complex_collision_mesh") != simples:
            malha.set_editor_property("complex_collision_mesh", simples)
            malha.get_editor_property("body_setup").set_editor_property("collision_trace_flag", unreal.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE)
            Editor.save_loaded_asset(malha)

    # --- gente, veículo com ossos e movimento ---
    @staticmethod
    def _manequim():
        caminho = f"{RAIZ}/personagens/SK_manequim"
        if not Editor.does_asset_exist(caminho):
            raise Erro("o `manequim` não entrou, e é dele que sai o esqueleto de gente e de movimento")
        return Editor.load_asset(caminho)

    def esqueleto(self, r, a):
        """Veículo tem o esqueleto dele, um osso por peça. Gente divide o do `manequim`: um movimento serve para todo mundo."""
        destino, nome, gente = self.livro.destino(r), f"SK_{r['id']}", r["tipo"] == "pessoa"
        marca = self.livro.assinatura(a["arquivo"], extra=VERSAO)
        if self._em_dia(f"{destino}/{nome}", marca):
            return
        esteira, emprestado = self._esteira(True), gente and r["id"] != "manequim"
        self._opcoes(esteira.mesh_pipeline, create_physics_asset=not emprestado, physics_asset=self._manequim().physics_asset if emprestado else None)
        self._opcoes(esteira.common_skeletal_meshes_and_animations_properties, skeleton=self._manequim().skeleton if emprestado else None)
        malha = self._achar(destino, nome, unreal.SkeletalMesh, self._trazer(a["arquivo"], destino, esteira))
        if malha.skeleton is None:
            raise Erro("a malha entrou sem esqueleto")
        lugares = list(malha.materials)
        for m in lugares:
            m.material_interface = self._instancia(r, str(m.material_slot_name), nome) or m.material_interface
        malha.set_editor_property("materials", lugares)
        b = malha.get_imported_bounds()
        o, m = b.origin, b.box_extent
        self._medir(a, [[o.x - m.x, o.y - m.y, o.z - m.z], [o.x + m.x, o.y + m.y, o.z + m.z]])
        if gente:
            self._ossos(malha)
        self._pronto(malha, marca)

    def _ossos(self, malha):
        """Os ossos chegam com os nomes da base; `ossos` do pacote diz qual é qual no manequim da Unreal, para o IK Retargeter."""
        tem = {str(n) for n in unreal.AnimPoseExtensions.get_bone_names(malha.skeleton.get_reference_pose())}
        falta = [o["osso"] for o in self.livro.dados.get("ossos", ()) if o["osso"] not in tem]
        if falta:
            raise Erro("o esqueleto chegou sem estes ossos: " + ", ".join(falta))

    def movimento(self, r, a):
        destino, nome = self.livro.destino(r), f"A_{r['id']}"
        marca = self.livro.assinatura(a["arquivo"], extra=VERSAO)
        if self._em_dia(f"{destino}/{nome}", marca):
            return
        esteira = self._esteira(True)
        self._opcoes(esteira.common_skeletal_meshes_and_animations_properties, import_only_animations=True, skeleton=self._manequim().skeleton)
        self._opcoes(esteira.animation_pipeline, import_animations=True, import_bone_tracks=True)
        ativo = self._achar(destino, nome, unreal.AnimSequence, self._trazer(a["arquivo"], destino, esteira))
        dura = unreal.AnimationLibrary.get_sequence_length(ativo)
        if abs(dura - r["segundos"]) > 0.05:
            raise Erro(f"o movimento dura {dura:.2f} s, e na base {r['segundos']:.2f} s")
        self._pronto(ativo, marca)

    # --- sons ---
    def sons(self, lista):
        """Cada uso (mundo, interface, ambiente, música) é uma classe de som: é nela que o volume das configurações manda."""
        destino, classes, novos = f"{RAIZ}/audio", {}, []
        for uso in USO_DO_SOM if lista else ():
            caminho = f"{destino}/SC_{uso}"
            classes[uso] = Editor.load_asset(caminho) if Editor.does_asset_exist(caminho) else self.ferramentas.create_asset(
                f"SC_{uso}", destino, unreal.SoundClass, unreal.SoundClassFactory())
        for s in lista:
            marca = self.livro.assinatura(s["arquivo"], extra=f"{VERSAO}{s['ciclo']}{s['uso']}")
            if not self._em_dia(f"{destino}/{s['id']}", marca):
                novos.append((s, marca, self._tarefa(s["arquivo"], destino, s["id"])))
        self.ferramentas.import_asset_tasks([n[2] for n in novos])
        for s, marca, _ in novos:
            try:
                som = self._achar(destino, s["id"], unreal.SoundWave)
                som.set_editor_property("looping", s["ciclo"])
                som.set_editor_property("sound_class_object", classes.get(s["uso"]))
                self._pronto(som, marca)
            except Erro as erro:
                self.fora.erro(s["id"], str(erro))


def chao(livro, fora=None):
    """O material de partida do Landscape: uma cor por camada do relevo, com os nomes que a importação das camadas usa. É só
    para enxergar o mapa; o chão de verdade se faz por cima dele, e o que existir não é tocado."""
    def montar(m):
        camadas = []
        for c in livro.mapa["relevo"]["camadas"]:
            camada = unreal.LayerBlendInput()
            for nome, valor in (("layer_name", c["nome"]), ("blend_type", unreal.LandscapeLayerBlendType.LB_WEIGHT_BLEND),
                                ("const_layer_input", unreal.Vector(*pacote.cor_linear(c["cor"])[:3])),
                                ("preview_weight", 1.0 if c["nome"] == "cidade" else 0.0)):
                camada.set_editor_property(nome, valor)
            camadas.append(camada)
        mistura = Importador._no(m, unreal.MaterialExpressionLandscapeLayerBlend, layers=camadas)
        Importador._sai(mistura, "", P.MP_BASE_COLOR)
        Importador._sai(Importador._no(m, unreal.MaterialExpressionConstant, r=0.9), "", P.MP_ROUGHNESS)
        # sem esta máscara, a ferramenta Visibility não abre buraco no terreno, e a boca do túnel fica tampada
        m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_MASKED)
        Importador._sai(Importador._no(m, unreal.MaterialExpressionLandscapeVisibilityMask), "", P.MP_OPACITY_MASK)
    return Importador(livro, fora)._pai(f"{RAIZ}/materiais", "M_UCS_Chao", montar)


def _lados(malha):
    b = malha.get_bounding_box()
    return [[b.min.x, b.min.y, b.min.z], [b.max.x, b.max.y, b.max.z]]


def _caixa(c):
    return " a ".join("(" + ", ".join(f"{v:.0f}" for v in p) + ")" for p in c)


def pasta_do_pacote(argumentos):
    for a in argumentos:
        if a.startswith("--pacote="):
            return a.split("=", 1)[1]
    return Path(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())) / "Recursos"


def principal(argumentos):
    try:
        livro = pacote.Pacote(pasta_do_pacote(argumentos))
        fora = Importador(livro).importar([a for a in argumentos if not a.startswith("--")])
    except Erro as erro:
        unreal.log_error(f"[ucs] {erro}")
        return None
    fora.gravar("importacao.txt")
    return fora


if __name__ == "__main__":
    principal(sys.argv[1:])
