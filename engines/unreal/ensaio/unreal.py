"""Um editor da Unreal de mentira: só o que os scripts do UCS usam, para ensaiá-los sem a engine.

Os nomes de classe, propriedade, função e parâmetro são os da API Python da Unreal, e documentacao.py os confere um a um com a
referência oficial. O que o importador usar e não estiver aqui dá erro no ensaio, como daria no editor: depois de acrescentar um
nome, rode a conferência. Parâmetro que começa com `_` é só do ensaio.

O que ele imita de verdade:
- propriedade que só o editor alcança (`EDITOR`) não aceita ponto, e valor de tipo errado é recusado;
- estrutura devolvida é cópia: mudou, tem de gravar de volta;
- importar lê o arquivo do pacote e devolve as malhas com a medida que elas têm na Unreal (../../leitores.py);
- ligar nó de material a uma entrada que não existe devolve False, sem erro nenhum.

`defeitos` liga as falhas que a engine já mostrou a alguém, para provar que o importador as percebe. O que o ensaio não
prova: que a Unreal de verdade se comporta assim. Isso só abrindo o editor.
"""

import copy
import struct
import wave
from pathlib import Path

import leitores

disco, gravados, registro, defeitos, console = {}, set(), [], set(), {}


def zerar(projeto="/projeto"):
    for c in (disco, gravados, registro, defeitos, console):
        c.clear()
    Paths.projeto = str(projeto)
    disco["/Interchange/Pipelines/DefaultAssetsPipeline"] = InterchangeGenericAssetsPipeline()
    disco["/Engine/EngineMaterials/DefaultNormal"] = Texture2D()


def log(texto):
    registro.append(("", texto))


def log_warning(texto):
    registro.append(("aviso", texto))


def log_error(texto):
    registro.append(("erro", texto))


# --- a base: enumeração, estrutura e objeto ---
class EnumBase:
    def __init__(self, nome):
        self.nome = nome

    def __deepcopy__(self, _):
        return self                             # cada valor é um só: dá para comparar com `is`


def _enum(nome, membros):
    classe = type(nome, (EnumBase,), {})
    for m in membros.split():
        setattr(classe, m, classe(m))
    return classe


def _combina(padrao, valor):
    if padrao is None or valor is None:
        return True
    if isinstance(padrao, bool):
        return isinstance(valor, bool)
    if isinstance(padrao, float):
        return isinstance(valor, (int, float)) and not isinstance(valor, bool)
    if isinstance(padrao, list):
        return isinstance(valor, (list, tuple))
    return isinstance(valor, type(padrao))


class _Coisa:
    LIVRES, EDITOR, SO_LEITURA = {}, {}, ()

    def __init__(self):
        proprias = {}
        for classe in reversed(type(self).__mro__):
            for tabela in ("LIVRES", "EDITOR"):
                proprias.update(copy.deepcopy(vars(classe).get(tabela, {})))
        object.__setattr__(self, "_p", proprias)

    def _livre(self, nome):
        return any(nome in vars(c).get("LIVRES", {}) for c in type(self).__mro__)

    def __getattr__(self, nome):
        if nome.startswith("__") or nome == "_p" or not self._livre(nome):
            raise AttributeError(f"'{type(self).__name__}' object has no attribute '{nome}'")
        return self._devolver(nome)

    def __setattr__(self, nome, valor):
        if not self._livre(nome) or nome in self.SO_LEITURA:
            raise AttributeError(f"'{type(self).__name__}': attribute '{nome}' is not writable or does not exist")
        self.set_editor_property(nome, valor)

    def _devolver(self, nome):
        valor = self._p[nome]
        return copy.deepcopy(valor) if isinstance(valor, StructBase) or isinstance(valor, list) and valor and isinstance(valor[0], StructBase) else valor

    def get_editor_property(self, nome):
        if nome not in self._p:
            raise Exception(f"{type(self).__name__}: Failed to find property '{nome}'")
        return self._devolver(nome)

    def set_editor_property(self, nome, valor):
        if nome not in self._p:
            raise Exception(f"{type(self).__name__}: Failed to find property '{nome}'")
        if not _combina(self._p[nome], valor):
            raise TypeError(f"{type(self).__name__}.{nome}: cannot nativize {type(valor).__name__} as {type(self._p[nome]).__name__}")
        self._p[nome] = str(valor) if isinstance(self._p[nome], str) else valor
        self._mudou()

    def _mudou(self):
        for caminho, ativo in disco.items():
            if ativo is self:
                gravados.discard(caminho)


class StructBase(_Coisa):
    CAMPOS = ()

    def __init__(self, *args, **nomes):
        super().__init__()
        for nome, valor in {**dict(zip(self.CAMPOS, args)), **nomes}.items():
            self.set_editor_property(nome, valor)

    def _mudou(self):
        pass


class Object(_Coisa):
    def __deepcopy__(self, _):
        return self                             # a cópia de uma estrutura aponta para os mesmos objetos

    def get_name(self):
        return next((c.rpartition("/")[2] for c, a in disco.items() if a is self), type(self).__name__)

    def get_path_name(self):
        return next((f"{c}.{c.rpartition('/')[2]}" for c, a in disco.items() if a is self), f"/Engine/Transient.{type(self).__name__}_0")


class Name(str):
    pass


class Vector(StructBase):
    CAMPOS, LIVRES = ("x", "y", "z"), {"x": 0.0, "y": 0.0, "z": 0.0}


class Rotator(StructBase):
    CAMPOS, LIVRES = ("roll", "pitch", "yaw"), {"roll": 0.0, "pitch": 0.0, "yaw": 0.0}


class Transform(StructBase):
    """No editor o giro vira quatérnio; aqui fica como foi dado, para o ensaio ler."""
    LIVRES = {"translation": Vector(), "rotation": Rotator(), "scale3d": Vector(1.0, 1.0, 1.0)}

    def __init__(self, location=None, rotation=None, scale=None):
        super().__init__(translation=location or Vector(), rotation=rotation or Rotator(), scale3d=scale or Vector(1.0, 1.0, 1.0))


class LinearColor(StructBase):
    CAMPOS, LIVRES = ("r", "g", "b", "a"), {"r": 0.0, "g": 0.0, "b": 0.0, "a": 0.0}


class Color(StructBase):
    CAMPOS, LIVRES = ("b", "g", "r", "a"), {"b": 0, "g": 0, "r": 0, "a": 0}


class Box(StructBase):
    CAMPOS, LIVRES = ("min", "max"), {"min": Vector(), "max": Vector()}


class BoxSphereBounds(StructBase):
    CAMPOS, LIVRES = ("origin", "box_extent"), {"origin": Vector(), "box_extent": Vector()}


class SoftObjectPath(StructBase):
    def __init__(self, path_string=""):
        super().__init__()
        self.__dict__["_caminho"] = path_string


# --- o que o jogo de verdade guarda no disco ---
CollisionTraceFlag = _enum("CollisionTraceFlag", "CTF_USE_DEFAULT CTF_USE_COMPLEX_AS_SIMPLE")
TextureCompressionSettings = _enum("TextureCompressionSettings", "TC_DEFAULT TC_NORMALMAP TC_EDITOR_ICON")
TextureFilter = _enum("TextureFilter", "TF_DEFAULT TF_NEAREST")
TextureMipGenSettings = _enum("TextureMipGenSettings", "TMGS_FROM_TEXTURE_GROUP TMGS_NO_MIPMAPS")
TextureAddress = _enum("TextureAddress", "TA_WRAP TA_CLAMP")


class MaterialInterface(Object):
    pass


class MeshNaniteSettings(StructBase):
    LIVRES = {"enabled": False}


class StaticMaterial(StructBase):
    LIVRES = {"material_interface": None, "material_slot_name": ""}


class SkeletalMaterial(StaticMaterial):
    pass


class BodySetup(Object):
    EDITOR = {"collision_trace_flag": CollisionTraceFlag.CTF_USE_DEFAULT}


class StaticMesh(Object):
    LIVRES = {"static_materials": []}
    EDITOR = {"complex_collision_mesh": None, "body_setup": None}

    def __init__(self):
        super().__init__()
        self._p["body_setup"] = BodySetup()
        self.__dict__.update(_malha=None, _nanite=MeshNaniteSettings(), _colisoes=0, _uv_inteiro=False)

    def get_bounding_box(self):
        return Box(*[Vector(*lado) for lado in self._malha.caixa])

    def set_material(self, material_index, new_material):
        if not isinstance(new_material, MaterialInterface):
            raise TypeError("StaticMesh.set_material: new_material")
        self._p["static_materials"][material_index].material_interface = new_material
        self._mudou()


class Skeleton(Object):
    def __init__(self, _ossos=()):
        super().__init__()
        self.__dict__.update(_ossos=list(_ossos))

    def get_reference_pose(self):
        pose = AnimPose()
        pose.__dict__["_ossos"] = self._ossos
        return pose


class PhysicsAsset(Object):
    pass


class SkeletalMesh(Object):
    LIVRES, SO_LEITURA = {"skeleton": None, "physics_asset": None, "materials": []}, ("skeleton", "physics_asset")

    def get_imported_bounds(self):
        a, b = self._malha.caixa
        return BoxSphereBounds(Vector(*[(x + y) / 2.0 for x, y in zip(a, b)]), Vector(*[(y - x) / 2.0 for x, y in zip(a, b)]))


class AnimSequence(Object):
    pass


class AnimPose(StructBase):
    pass


class AnimPoseExtensions:
    @staticmethod
    def get_bone_names(pose):
        return [Name(o) for o in pose._ossos]


class AnimationLibrary:
    @staticmethod
    def get_sequence_length(animation_sequence_base):
        return animation_sequence_base._segundos


class Texture2D(Object):
    LIVRES = {"address_x": TextureAddress.TA_WRAP, "address_y": TextureAddress.TA_WRAP, "srgb": True, "filter": TextureFilter.TF_DEFAULT,
              "compression_settings": TextureCompressionSettings.TC_DEFAULT, "never_stream": False,
              "mip_gen_settings": TextureMipGenSettings.TMGS_FROM_TEXTURE_GROUP}


class SoundClass(Object):
    pass


class SoundWave(Object):
    LIVRES, EDITOR, SO_LEITURA = {"sound_class_object": None}, {"looping": False}, ("sound_class_object",)


# --- arquivos do projeto ---
class EditorAssetLibrary:
    @staticmethod
    def _certo(caminho):
        return caminho.partition(".")[0]

    @classmethod
    def does_asset_exist(cls, asset_path):
        return cls._certo(asset_path) in disco

    @staticmethod
    def does_directory_exist(directory_path):
        return any(c.startswith(directory_path.rstrip("/") + "/") for c in disco)

    @classmethod
    def load_asset(cls, asset_path):
        if cls._certo(asset_path) not in disco:
            log_error(f"load_asset: {asset_path} não existe")
            return None
        return disco[cls._certo(asset_path)]

    @staticmethod
    def list_assets(directory_path, recursive=True, include_folder=False):
        pasta = directory_path.rstrip("/") + "/"
        return [f"{c}.{c.rpartition('/')[2]}" for c in sorted(disco) if c.startswith(pasta) and (recursive or "/" not in c[len(pasta):])]

    @staticmethod
    def make_directory(directory_path):
        return True

    @classmethod
    def duplicate_asset(cls, source_asset_path, destination_asset_path):
        if source_asset_path not in disco or destination_asset_path in disco:
            return None
        disco[destination_asset_path] = type(disco[source_asset_path])()
        return disco[destination_asset_path]

    @classmethod
    def rename_asset(cls, source_asset_path, destination_asset_path):
        disco[destination_asset_path] = disco.pop(cls._certo(source_asset_path))
        return True

    @classmethod
    def delete_asset(cls, asset_path_to_delete):
        return disco.pop(cls._certo(asset_path_to_delete), None) is not None

    @staticmethod
    def save_loaded_asset(asset_to_save, only_if_is_dirty=True):
        gravados.update(c for c, a in disco.items() if a is asset_to_save)
        return True

    @staticmethod
    def save_directory(directory_path, only_if_is_dirty=True, recursive=True):
        gravados.update(c for c in disco if c.startswith(directory_path))
        return True

    @staticmethod
    def set_metadata_tag(object, tag, value):
        object.__dict__.setdefault("_marcas", {})[tag] = value
        object._mudou()

    @staticmethod
    def get_metadata_tag(object, tag):
        return object.__dict__.get("_marcas", {}).get(tag, "")


class Paths:
    projeto = "/projeto"

    @staticmethod
    def project_dir():
        return Paths.projeto

    @staticmethod
    def project_saved_dir():
        return Paths.projeto + "/Saved"

    @staticmethod
    def convert_relative_path_to_full(path):
        return path


class SystemLibrary:
    @staticmethod
    def execute_console_command(world_context_object, command):
        nome, _, valor = command.partition(" ")
        console[nome] = valor

    @staticmethod
    def collect_garbage():
        pass


class ScopedSlowTask:
    def __init__(self, work, desc=""):
        self.total, self.feito = work, 0.0

    def __enter__(self):
        return self

    def __exit__(self, *erro):
        return False

    def make_dialog(self, can_cancel=False):
        pass

    def should_cancel(self):
        return False

    def enter_progress_frame(self, work=1.0, desc=""):
        self.feito += work


# --- importar ---
class AssetImportTask(Object):
    LIVRES = {"filename": "", "destination_path": "", "destination_name": "", "automated": False, "replace_existing": False, "save": False}


class _Fabrica(Object):
    pass


class MaterialFactoryNew(_Fabrica):
    pass


class MaterialInstanceConstantFactoryNew(_Fabrica):
    pass


class SoundClassFactory(_Fabrica):
    pass


class FoliageType_InstancedStaticMeshFactory(_Fabrica):
    pass


class AssetTools:
    @staticmethod
    def create_asset(asset_name, package_path, asset_class, factory):
        if f"{package_path}/{asset_name}" in disco or not isinstance(factory, _Fabrica):
            return None
        disco[f"{package_path}/{asset_name}"] = asset_class()
        return disco[f"{package_path}/{asset_name}"]

    @staticmethod
    def import_asset_tasks(import_tasks):
        for t in import_tasks:
            arquivo, caminho = Path(t.filename), f"{t.destination_path}/{t.destination_name}"
            if not arquivo.is_file() or f"sem:{t.destination_name}" in defeitos:
                log_error(f"import: {arquivo}")
                continue
            if arquivo.suffix == ".png":
                novo = Texture2D()
                novo.__dict__["_lado"] = struct.unpack(">II", arquivo.read_bytes()[16:24])
            else:
                novo = SoundWave()
                with wave.open(str(arquivo)) as w:
                    novo.__dict__["_segundos"] = w.getnframes() / w.getframerate()
            disco[caminho] = novo


class AssetToolsHelpers:
    @staticmethod
    def get_asset_tools():
        return AssetTools()


InterchangeForceMeshType = _enum("InterchangeForceMeshType", "IFMT_NONE IFMT_STATIC_MESH IFMT_SKELETAL_MESH")
InterchangeVertexColorImportOption = _enum("InterchangeVertexColorImportOption", "IVCIO_IGNORE IVCIO_REPLACE")
InterchangeMeshCollision = _enum("InterchangeMeshCollision", "NONE CONVEX10DOP_X")
InterchangeCombineStaticMeshesBehavior = _enum("InterchangeCombineStaticMeshesBehavior", "ALL VISIBLE_ONLY DO_NOT_COMBINE")
InterchangeCombineSkeletalMeshesBehavior = _enum("InterchangeCombineSkeletalMeshesBehavior", "BY_SKELETON BY_SKELETON_VISIBLE_ONLY DO_NOT_COMBINE")


class _Parte(Object):
    pass


class InterchangeGenericCommonMeshesProperties(_Parte):
    LIVRES = {"force_all_mesh_as_type": InterchangeForceMeshType.IFMT_NONE, "recompute_normals": False, "recompute_tangents": False,
              "vertex_color_import_option": InterchangeVertexColorImportOption.IVCIO_IGNORE, "use_full_precision_u_vs": False}


class InterchangeGenericCommonSkeletalMeshesAndAnimationsProperties(_Parte):
    LIVRES = {"skeleton": None, "import_only_animations": False}


class InterchangeGenericMeshPipeline(_Parte):
    LIVRES = {"import_static_meshes": True, "import_skeletal_meshes": True,
              "combine_static_meshes_behavior": InterchangeCombineStaticMeshesBehavior.ALL,
              "combine_skeletal_meshes_behavior": InterchangeCombineSkeletalMeshesBehavior.BY_SKELETON,
              "collision": True, "import_collision_according_to_mesh_name": True, "one_convex_hull_per_ucx": True, "build_nanite": True,
              "fallback_collision_type": InterchangeMeshCollision.CONVEX10DOP_X, "generate_lightmap_u_vs": False, "create_physics_asset": True,
              "physics_asset": None}


class InterchangeGenericAnimationPipeline(_Parte):
    LIVRES = {"import_animations": True, "import_bone_tracks": True}


class InterchangeGenericTexturePipeline(_Parte):
    LIVRES = {"import_textures": True}


class InterchangeGenericMaterialPipeline(_Parte):
    LIVRES, SO_LEITURA = {"import_materials": True, "texture_pipeline": None}, ("texture_pipeline",)

    def __init__(self):
        super().__init__()
        self._p["texture_pipeline"] = InterchangeGenericTexturePipeline()


class InterchangeGenericAssetsPipeline(Object):
    LIVRES = {"asset_name": "", "use_source_name_for_asset": False, "asset_type_sub_folders": False, "scene_name_sub_folder": False,
              "common_meshes_properties": None, "common_skeletal_meshes_and_animations_properties": None, "mesh_pipeline": None,
              "animation_pipeline": None, "material_pipeline": None}
    SO_LEITURA = ("common_meshes_properties", "common_skeletal_meshes_and_animations_properties", "mesh_pipeline", "animation_pipeline",
                  "material_pipeline")

    def __init__(self):
        super().__init__()
        self._p.update(common_meshes_properties=InterchangeGenericCommonMeshesProperties(), mesh_pipeline=InterchangeGenericMeshPipeline(),
                       common_skeletal_meshes_and_animations_properties=InterchangeGenericCommonSkeletalMeshesAndAnimationsProperties(),
                       animation_pipeline=InterchangeGenericAnimationPipeline(), material_pipeline=InterchangeGenericMaterialPipeline())


class ImportAssetParameters(StructBase):
    LIVRES = {"is_automated": False, "replace_existing": False, "override_pipelines": []}


class InterchangeManager:
    @staticmethod
    def get_interchange_manager_scripted():
        return InterchangeManager()

    @staticmethod
    def create_source_data(file_name):
        return file_name

    @staticmethod
    def import_asset(content_path, source_data, import_asset_parameters):
        e = disco[import_asset_parameters.override_pipelines[0]._caminho.partition(".")[0]]
        arquivo = Path(source_data)
        if not import_asset_parameters.is_automated:
            raise Exception("a janela de importação abriu e ficou esperando alguém")
        if arquivo.suffix == ".glb":
            _estaticas(arquivo, content_path, e)
        elif arquivo.suffix == ".fbx" and console.get("Interchange.FeatureFlags.Import.FBX") == "1" and "sem_fbx" not in defeitos:
            _esqueletica(arquivo, content_path, e)
        else:
            log_error(f"Interchange: nada importa {arquivo.name}")


def _torta(m):
    """Os dois defeitos de medida mais comuns: unidade perdida e eixo trocado."""
    if "escala" in defeitos:
        m.pontos = [tuple(v / 100.0 for v in p) for p in m.pontos]
    if "eixo" in defeitos:
        m.pontos = [(y, x, z) for x, y, z in m.pontos]
    return m


def _lugares(classe, nomes):
    fora = []
    for n, nome in enumerate(nomes):
        s = classe()
        s.material_slot_name = str(n) if "lugar_numerado" in defeitos else nome
        fora.append(s)
    return fora


def _estaticas(arquivo, destino, e):
    ordem = [m for m in leitores.glb(arquivo).values()]
    if e.mesh_pipeline.combine_static_meshes_behavior is not InterchangeCombineStaticMeshesBehavior.DO_NOT_COMBINE:
        ordem = ordem[:1]                       # juntou tudo numa malha: as outras não aparecem na pasta
    for m in ordem:
        nome = f"Mesh_{ordem.index(m)}" if "outro_nome" in defeitos else m.nome
        ativo = disco.get(f"{destino}/{nome}") or StaticMesh()
        ativo._p["static_materials"] = _lugares(StaticMaterial, m.materiais)
        nanite = MeshNaniteSettings()
        nanite.enabled = e.mesh_pipeline.build_nanite
        ativo.__dict__.update(_malha=_torta(m), _nanite=nanite, _uv_inteiro=e.common_meshes_properties.use_full_precision_u_vs,
                              _colisoes=m.colisoes if e.mesh_pipeline.collision and "sem_colisao" not in defeitos else 0)
        disco[f"{destino}/{nome}"] = ativo
        ativo._mudou()


def _esqueletica(arquivo, destino, e):
    f = leitores.fbx(arquivo)
    if f["eixos"] != ((1, 1), (2, 1), (0, 1)) or f["unidade"] != 1.0:
        raise Exception(f"{arquivo.name}: eixos ou unidade que o ensaio não conhece")
    juntos = e.common_skeletal_meshes_and_animations_properties
    esqueleto = juntos.skeleton
    if juntos.import_only_animations:
        if esqueleto is None or set(f["ossos"]) - set(esqueleto._ossos):
            log_error(f"Interchange: {arquivo.name} tem ossos que o esqueleto não tem")
            return
        a = AnimSequence()
        a.__dict__.update(_segundos=f["segundos"] * (0.5 if "movimento_curto" in defeitos else 1.0), _esqueleto=esqueleto)
        disco[f"{destino}/{arquivo.stem}"] = a
        return
    m, = f["malhas"].values()
    if [round(v) for v in m.giro] != [-90, 0, 0]:
        raise Exception(f"{arquivo.name}: a malha não está em pé como a Blender grava")
    m.pontos = [(x, -y, z) for x, y, z in m.pontos]
    ativo = disco.get(f"{destino}/{m.nome}") or SkeletalMesh()
    if esqueleto is None:
        esqueleto = disco[f"{destino}/{m.nome}_Skeleton"] = Skeleton(f["ossos"])
    if e.mesh_pipeline.create_physics_asset:
        disco[f"{destino}/{m.nome}_PhysicsAsset"] = PhysicsAsset()
    ativo._p.update(skeleton=esqueleto, materials=_lugares(SkeletalMaterial, m.materiais),
                    physics_asset=e.mesh_pipeline.physics_asset or disco.get(f"{destino}/{m.nome}_PhysicsAsset"))
    ativo.__dict__["_malha"] = _torta(m)
    disco[f"{destino}/{m.nome}"] = ativo


class StaticMeshEditorSubsystem:
    @staticmethod
    def get_nanite_settings(static_mesh):
        return copy.deepcopy(static_mesh._nanite)

    @staticmethod
    def set_nanite_settings(static_mesh, nanite_settings, apply_changes=True):
        static_mesh.__dict__["_nanite"] = copy.deepcopy(nanite_settings)
        static_mesh._mudou()

    @staticmethod
    def get_convex_collision_count(static_mesh):
        return static_mesh._colisoes

    @staticmethod
    def set_convex_decomposition_collisions(static_mesh, hull_count, max_hull_verts, hull_precision):
        if "colisao_nao_refaz" in defeitos:
            return False
        static_mesh.__dict__["_colisoes"] = hull_count
        static_mesh._mudou()
        return True


# --- materiais ---
MaterialProperty = _enum("MaterialProperty", "MP_BASE_COLOR MP_ROUGHNESS MP_METALLIC MP_AMBIENT_OCCLUSION MP_EMISSIVE_COLOR MP_NORMAL MP_OPACITY MP_OPACITY_MASK")
MaterialSamplerType = _enum("MaterialSamplerType", "SAMPLERTYPE_COLOR SAMPLERTYPE_LINEAR_COLOR SAMPLERTYPE_NORMAL")
BlendMode = _enum("BlendMode", "BLEND_OPAQUE BLEND_MASKED BLEND_TRANSLUCENT")
TranslucencyLightingMode = _enum("TranslucencyLightingMode", "TLM_VOLUMETRIC_NON_DIRECTIONAL TLM_SURFACE_PER_PIXEL_LIGHTING")
LandscapeLayerBlendType = _enum("LandscapeLayerBlendType", "LB_WEIGHT_BLEND LB_ALPHA_BLEND")


class Material(MaterialInterface):
    LIVRES = {"blend_mode": BlendMode.BLEND_OPAQUE, "used_with_nanite": False, "used_with_skeletal_mesh": False,
              "used_with_instanced_static_meshes": False}
    EDITOR = {"translucency_lighting_mode": TranslucencyLightingMode.TLM_VOLUMETRIC_NON_DIRECTIONAL}
    SO_LEITURA = ("blend_mode", "used_with_nanite", "used_with_skeletal_mesh", "used_with_instanced_static_meshes")

    def __init__(self):
        super().__init__()
        self.__dict__.update(_nos=[], _saidas={}, _pronto=False)


class MaterialInstanceBasePropertyOverrides(StructBase):
    EDITOR = {"override_two_sided": False, "two_sided": False}


class MaterialInstanceConstant(MaterialInterface):
    EDITOR = {"base_property_overrides": MaterialInstanceBasePropertyOverrides()}

    def __init__(self):
        super().__init__()
        self.__dict__.update(_pai=None, _valores={})


class MaterialExpression(Object):
    """`ENTRADAS` e `SAIDAS` são os nomes que os pinos têm no editor; a primeira saída também atende por vazio."""
    ENTRADAS, SAIDAS = (), ("",)

    def __init__(self):
        super().__init__()
        self.__dict__["_entradas"] = {}


_CANAIS = ("", "R", "G", "B", "A")


class MaterialExpressionConstant(MaterialExpression):
    LIVRES = {"r": 0.0}


class MaterialExpressionConstant3Vector(MaterialExpression):
    LIVRES, SAIDAS = {"constant": LinearColor()}, _CANAIS[:4]


class MaterialExpressionScalarParameter(MaterialExpression):
    EDITOR = {"parameter_name": "", "default_value": 0.0}


class MaterialExpressionVectorParameter(MaterialExpression):
    EDITOR, SAIDAS = {"parameter_name": "", "default_value": LinearColor(), "use_custom_primitive_data": False, "primitive_data_index": 0}, _CANAIS


class MaterialExpressionTextureSampleParameter2D(MaterialExpression):
    LIVRES, EDITOR = {"texture": None, "sampler_type": MaterialSamplerType.SAMPLERTYPE_COLOR}, {"parameter_name": ""}
    SAIDAS = _CANAIS


class MaterialExpressionVertexColor(MaterialExpression):
    SAIDAS = _CANAIS


class MaterialExpressionMultiply(MaterialExpression):
    ENTRADAS = ("A", "B")


class MaterialExpressionLinearInterpolate(MaterialExpression):
    ENTRADAS = ("A", "B", "Alpha")


class MaterialExpressionPower(MaterialExpression):
    EDITOR, ENTRADAS = {"const_exponent": 2.0}, ("Base", "Exp")


class MaterialExpressionStaticSwitchParameter(MaterialExpression):
    EDITOR, ENTRADAS = {"parameter_name": "", "default_value": False}, ("True", "False")


class LayerBlendInput(StructBase):
    EDITOR = {"layer_name": "", "blend_type": LandscapeLayerBlendType.LB_WEIGHT_BLEND, "const_layer_input": Vector(), "preview_weight": 0.0}


class MaterialExpressionLandscapeLayerBlend(MaterialExpression):
    EDITOR = {"layers": []}


class MaterialExpressionLandscapeVisibilityMask(MaterialExpression):
    pass


class MaterialEditingLibrary:
    @staticmethod
    def create_material_expression(material, expression_class, node_pos_x=0, node_pos_y=0):
        no = expression_class()
        material._nos.append(no)
        return no

    @staticmethod
    def connect_material_expressions(from_expression, from_output_name, to_expression, to_input_name):
        if from_output_name not in from_expression.SAIDAS or to_input_name not in to_expression.ENTRADAS or f"entrada:{to_input_name}" in defeitos:
            return False
        to_expression._entradas[to_input_name] = (from_expression, from_output_name)
        return True

    @staticmethod
    def connect_material_property(from_expression, from_output_name, property_):
        if from_output_name not in from_expression.SAIDAS or not isinstance(property_, MaterialProperty):
            return False
        dono, = (m for m in disco.values() if isinstance(m, Material) and any(n is from_expression for n in m._nos))
        dono._saidas[property_.nome] = (from_expression, from_output_name)
        return True

    @staticmethod
    def layout_material_expressions(material):
        pass

    @staticmethod
    def recompile_material(material):
        material.__dict__["_pronto"] = True

    @staticmethod
    def set_material_instance_parent(instance, new_parent):
        instance.__dict__["_pai"] = new_parent
        instance._mudou()

    @staticmethod
    def _por(instance, parameter_name, value, classe):
        raiz = instance._pai
        while isinstance(raiz, MaterialInstanceConstant):
            raiz = raiz._pai
        if not any(isinstance(n, classe) and n.get_editor_property("parameter_name") == parameter_name for n in raiz._nos):
            log_error(f"{raiz.get_name()} não tem o parâmetro {parameter_name}")
            return False
        instance._valores[parameter_name] = value
        instance._mudou()
        return True

    @classmethod
    def set_material_instance_scalar_parameter_value(cls, instance, parameter_name, value):
        return cls._por(instance, parameter_name, float(value), MaterialExpressionScalarParameter)

    @classmethod
    def set_material_instance_vector_parameter_value(cls, instance, parameter_name, value):
        return cls._por(instance, parameter_name, value, MaterialExpressionVectorParameter)

    @classmethod
    def set_material_instance_texture_parameter_value(cls, instance, parameter_name, value):
        if not isinstance(value, Texture2D):
            raise TypeError("set_material_instance_texture_parameter_value: value")
        return cls._por(instance, parameter_name, value, MaterialExpressionTextureSampleParameter2D)

    @classmethod
    def set_material_instance_static_switch_parameter_value(cls, instance, parameter_name, value):
        return cls._por(instance, parameter_name, bool(value), MaterialExpressionStaticSwitchParameter)

    @staticmethod
    def update_material_instance(instance):
        pass


# --- o nível ---
ComponentMobility = _enum("ComponentMobility", "STATIC STATIONARY MOVABLE")
HorizTextAligment = _enum("HorizTextAligment", "EHTA_LEFT EHTA_CENTER")
VerticalTextAligment = _enum("VerticalTextAligment", "EVRTA_TEXT_TOP EVRTA_TEXT_CENTER")
AttachmentRule = _enum("AttachmentRule", "KEEP_RELATIVE KEEP_WORLD SNAP_TO_TARGET")


class SceneComponent(Object):
    LIVRES, SO_LEITURA = {"mobility": ComponentMobility.STATIC}, ("mobility",)

    def set_mobility(self, new_mobility):
        self._p["mobility"] = new_mobility


class PrimitiveComponent(SceneComponent):
    LIVRES, SO_LEITURA = {"cast_shadow": True}, ("cast_shadow",)


class StaticMeshComponent(PrimitiveComponent):
    LIVRES, SO_LEITURA = {"static_mesh": None}, ("static_mesh",)

    def __init__(self):
        super().__init__()
        self.__dict__["_por_cima"] = {}

    def set_material(self, element_index, material):
        self._por_cima[element_index] = material


class TextRenderComponent(PrimitiveComponent):
    LIVRES = {"text": "", "world_size": 0.0, "text_render_color": Color(), "horizontal_alignment": HorizTextAligment.EHTA_LEFT,
              "vertical_alignment": VerticalTextAligment.EVRTA_TEXT_TOP}
    SO_LEITURA = ("text", "world_size", "text_render_color", "horizontal_alignment", "vertical_alignment")

    def set_text(self, value):
        self.set_editor_property("text", value)

    def set_world_size(self, value):
        self.set_editor_property("world_size", value)

    def set_text_render_color(self, value):
        self.set_editor_property("text_render_color", value)

    def set_horizontal_alignment(self, value):
        self.set_editor_property("horizontal_alignment", value)

    def set_vertical_alignment(self, value):
        self.set_editor_property("vertical_alignment", value)


class LightComponent(SceneComponent):
    pass


class DirectionalLightComponent(LightComponent):
    LIVRES, SO_LEITURA = {"atmosphere_sun_light": False}, ("atmosphere_sun_light",)


class SkyLightComponent(LightComponent):
    LIVRES, SO_LEITURA = {"real_time_capture": False}, ("real_time_capture",)


class ExponentialHeightFogComponent(SceneComponent):
    LIVRES, SO_LEITURA = {"fog_density": 0.02}, ("fog_density",)


class CameraComponent(SceneComponent):
    LIVRES = {"field_of_view": 90.0}

    def set_field_of_view(self, field_of_view):
        self.field_of_view = field_of_view


class Actor(Object):
    LIVRES = {"tags": [], "is_spatially_loaded": True}
    PARTES = {}

    def __init__(self):
        super().__init__()
        for classe in type(self).__mro__:
            for nome, tipo in vars(classe).get("PARTES", {}).items():
                self._p[nome] = tipo()
        self.__dict__.update(_nome="", _pasta="", _lugar=None, _giro=None, _escala=Vector(1.0, 1.0, 1.0), _pai=None)

    def set_actor_label(self, new_actor_label, mark_dirty=True):
        self.__dict__["_nome"] = new_actor_label

    def get_actor_label(self, create_if_none=True):
        return self._nome

    def set_folder_path(self, new_folder_path):
        self.__dict__["_pasta"] = new_folder_path

    def set_actor_scale3d(self, new_scale3d):
        self.__dict__["_escala"] = new_scale3d

    def attach_to_actor(self, parent_actor, socket_name, location_rule, rotation_rule, scale_rule, weld_simulated_bodies=True):
        self.__dict__["_pai"] = parent_actor
        return True


class StaticMeshActor(Actor):
    LIVRES, SO_LEITURA, PARTES = {"static_mesh_component": None}, ("static_mesh_component",), {"static_mesh_component": StaticMeshComponent}


class TextRenderActor(Actor):
    LIVRES, SO_LEITURA, PARTES = {"text_render": None}, ("text_render",), {"text_render": TextRenderComponent}


class DirectionalLight(Actor):
    LIVRES, SO_LEITURA, PARTES = {"light_component": None}, ("light_component",), {"light_component": DirectionalLightComponent}


class SkyLight(Actor):
    LIVRES, SO_LEITURA, PARTES = {"light_component": None}, ("light_component",), {"light_component": SkyLightComponent}


class ExponentialHeightFog(Actor):
    LIVRES, SO_LEITURA, PARTES = {"component": None}, ("component",), {"component": ExponentialHeightFogComponent}


class CameraActor(Actor):
    LIVRES, SO_LEITURA, PARTES = {"camera_component": None}, ("camera_component",), {"camera_component": CameraComponent}


class SkyAtmosphere(Actor):
    pass


class VolumetricCloud(Actor):
    pass


class PlayerStart(Actor):
    pass


class World(Object):
    def __init__(self, _particionado=False):
        super().__init__()
        self.__dict__.update(_atores=[], _instancias={}, _particionado=_particionado)


class BodyInstance(StructBase):
    EDITOR = {"collision_profile_name": ""}


class FoliageType_InstancedStaticMesh(Object):
    LIVRES = {"mesh": None, "override_materials": []}
    EDITOR = {"body_instance": BodyInstance(), "enable_density_scaling": True}


class InstancedFoliageActor:
    @staticmethod
    def add_instances(world_context_object, foliage_type, transforms):
        if foliage_type.mesh is None or not all(isinstance(t, Transform) for t in transforms):
            raise TypeError("InstancedFoliageActor.add_instances")
        world_context_object._instancias.setdefault(foliage_type.get_name(), []).extend(transforms)

    @staticmethod
    def remove_all_instances(world_context_object, foliage_type):
        world_context_object._instancias.pop(foliage_type.get_name(), None)


class MathLibrary:
    @staticmethod
    def find_look_at_rotation(start, target):
        import math
        x, y, z = target.x - start.x, target.y - start.y, target.z - start.z
        return Rotator(0.0, math.degrees(math.atan2(z, math.hypot(x, y))), math.degrees(math.atan2(y, x)))


class UnrealEditorSubsystem:
    aberto = None

    @classmethod
    def get_editor_world(cls):
        cls.aberto = cls.aberto or World()
        return cls.aberto


class LevelEditorSubsystem:
    @staticmethod
    def new_level(asset_path, is_partitioned_world=False):
        disco[asset_path] = UnrealEditorSubsystem.aberto = World(is_partitioned_world)
        return True

    @staticmethod
    def load_level(asset_path):
        UnrealEditorSubsystem.aberto = disco.get(asset_path)
        return asset_path in disco

    @staticmethod
    def save_current_level():
        gravados.update(c for c, a in disco.items() if a is UnrealEditorSubsystem.aberto)
        return True


class EditorActorSubsystem:
    @staticmethod
    def get_all_level_actors():
        return list(UnrealEditorSubsystem.get_editor_world()._atores)

    @staticmethod
    def destroy_actors(actors_to_destroy):
        mundo = UnrealEditorSubsystem.get_editor_world()
        mundo.__dict__["_atores"] = [a for a in mundo._atores if not any(a is b for b in actors_to_destroy)]
        return True

    @staticmethod
    def spawn_actor_from_class(actor_class, location, rotation=None, transient=False):
        a = actor_class()
        a.__dict__.update(_lugar=location, _giro=rotation or Rotator())
        UnrealEditorSubsystem.get_editor_world()._atores.append(a)
        return a

    @classmethod
    def spawn_actor_from_object(cls, object_to_use, location, rotation=None, transient=False):
        if not isinstance(object_to_use, StaticMesh):
            raise TypeError("spawn_actor_from_object: só malha, aqui")
        a = cls.spawn_actor_from_class(StaticMeshActor, location, rotation)
        a.static_mesh_component._p["static_mesh"] = object_to_use
        return a


def get_editor_subsystem(subsystem):
    return subsystem()


zerar()
