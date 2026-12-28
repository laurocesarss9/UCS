// Imitação do editor da Unity para o ensaio (ver Matematica.cs). O projeto é a pasta atual, e o banco de arquivos mora na
// memória. Importar um FBX de verdade é da Unity: aqui o conteúdo de cada um já vem lido por ensaiar.py, em modelos.json, e as
// regras são as dela: um nó só na raiz vira a raiz, o x troca de sinal, `_LOD` cria o grupo e o que o script pede acontece.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text.RegularExpressions;
using Newtonsoft.Json.Linq;
using UnityEngine;
using UnityEngine.InputSystem;
using Object = UnityEngine.Object;

namespace UnityEditor
{
    [Flags] public enum ImportAssetOptions { Default = 0, ForceUpdate = 1, ForceSynchronousImport = 8 }

    /// <summary>O que o ensaio estraga de propósito, para saber se os scripts percebem.</summary>
    static class Defeitos { public static readonly HashSet<string> ligados = new HashSet<string>(); public static bool Tem(string qual) => ligados.Contains(qual); }

    /// <summary>Um FBX já lido (ver ensaiar.py). Medidas nas unidades e nos eixos do arquivo.</summary>
    sealed class Lido
    {
        public sealed class No { public string nome, tipo; public int pai; public float[] pos, giro, escala; }
        public sealed class Malha { public int no; public float[] min, max; public Dictionary<string, int> triangulos; public bool pele; }
        public float unidade, segundos;
        public No[] nos;
        public Malha[] malhas;
        internal static Dictionary<string, Lido> todos;      // "veiculos/viatura.fbx" → o que há nele
        internal static Dictionary<string, string> ossos;    // osso → nome no Humanoid
    }

    sealed class Arquivo
    {
        public AssetImporter importador;
        public Object principal;
        public readonly List<Object> tudo = new List<Object>();
        public DateTime data;
    }

    public static class AssetDatabase
    {
        internal static readonly Dictionary<string, Arquivo> banco = new Dictionary<string, Arquivo>();
        internal static HashSet<Object> sujos = new HashSet<Object>();
        internal static readonly List<string> importados = new List<string>();         // cada importação feita, para contar
        static readonly HashSet<string> fila = new HashSet<string>();
        static int travas;
        internal static bool importando;

        static readonly Dictionary<string, Func<AssetImporter>> importadores = new Dictionary<string, Func<AssetImporter>>
        {
            [".fbx"] = () => new ModelImporter(), [".png"] = () => new TextureImporter(), [".wav"] = () => new AudioImporter(), [".ogg"] = () => new AudioImporter(),
            [".inputactions"] = () => new InputActionImporter(),
        };

        static void Livre()
        {
            if (importando)
                throw new UnityException("AssetDatabase não pode ser chamado durante a importação de um arquivo");
        }

        static string Certo(string onde)
        {
            if (onde.Contains('\\') || Path.IsPathRooted(onde) || !onde.StartsWith("Assets/") && !onde.StartsWith("ProjectSettings/") && !onde.StartsWith("Packages/"))
                throw new UnityException($"caminho fora do projeto: {onde}");
            return onde;
        }

        public static void Refresh(ImportAssetOptions ajuste = ImportAssetOptions.Default)
        {
            Livre();
            if (travas > 0)
                return;
            foreach (string cru in Directory.EnumerateFiles("Assets", "*", SearchOption.AllDirectories).OrderBy(a => a, StringComparer.Ordinal))
            {
                string onde = cru.Replace('\\', '/');
                if (!importadores.TryGetValue(Path.GetExtension(onde), out var criar))
                    continue;
                if (!banco.TryGetValue(onde, out var a))
                    banco[onde] = a = new Arquivo { importador = criar() };
                else if (a.data == File.GetLastWriteTimeUtc(onde) && !a.importador.mexido)
                    continue;
                a.importador.assetPath = onde;
                Importar(onde);
            }
        }

        public static void Refresh() => Refresh(ImportAssetOptions.Default);

        public static void ImportAsset(string onde) => ImportAsset(onde, ImportAssetOptions.Default);

        public static void ImportAsset(string onde, ImportAssetOptions ajuste)
        {
            Livre();
            if (!banco.ContainsKey(Certo(onde)))
                banco[onde] = new Arquivo { importador = importadores[Path.GetExtension(onde)]() };
            banco[onde].importador.assetPath = onde;
            if (travas > 0)
                fila.Add(onde);
            else
                Importar(onde);
        }

        public static void StartAssetEditing() { Livre(); travas++; }

        public static void StopAssetEditing()
        {
            if (--travas > 0)
                return;
            foreach (string onde in fila.OrderBy(o => o, StringComparer.Ordinal).ToArray())
                Importar(onde);
            fila.Clear();
        }

        static void Importar(string onde)
        {
            var a = banco[onde];
            foreach (var o in a.tudo)                        // quem guardou o objeto de antes ficou com um objeto morto
                Matar(o);
            a.tudo.Clear();
            (importando, Montagem.fora) = (true, true);
            try
            {
                a.importador.Montar(onde, a.tudo);
                a.principal = a.tudo.FirstOrDefault();
                if (a.principal is GameObject g)
                    foreach (var tipo in AppDomain.CurrentDomain.GetAssemblies().SelectMany(t => t.GetTypes()).Where(t => t.IsSubclassOf(typeof(AssetPostprocessor))))
                    {
                        var depois = (AssetPostprocessor)Activator.CreateInstance(tipo);
                        (depois.assetPath, depois.assetImporter) = (onde, a.importador);
                        tipo.GetMethod("OnPostprocessModel", BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic)?.Invoke(depois, new object[] { g });
                    }
            }
            finally
            {
                (importando, Montagem.fora) = (false, false);
            }
            foreach (var o in a.tudo)
                o.arquivado = true;
            (a.data, a.importador.mexido) = (File.GetLastWriteTimeUtc(onde), false);
            importados.Add(onde);
        }

        static void Matar(Object o)
        {
            if (o is GameObject g)
                foreach (var t in g.GetComponentsInChildren<Transform>(true))
                    t.gameObject.morto = true;
            o.morto = true;
        }

        public static void CreateAsset(Object o, string onde)
        {
            Livre();
            if (!Directory.Exists(Path.GetDirectoryName(Certo(onde))))
                throw new UnityException($"a pasta de {onde} não existe");
            if (o.arquivado || banco.ContainsKey(onde))
                throw new UnityException($"{onde}: {(o.arquivado ? "o objeto já é de outro arquivo" : "já existe, e o que havia nele se perderia")}");
            string devia = o is Material ? ".mat" : o is TerrainLayer ? ".terrainlayer" : ".asset";
            if (Path.GetExtension(onde) != devia)
                throw new UnityException($"{onde}: {o.GetType().Name} se grava em {devia}");
            File.WriteAllText(onde, o.GetType().Name);
            var a = new Arquivo { importador = new NativeFormatImporter { assetPath = onde }, principal = o, data = File.GetLastWriteTimeUtc(onde) };
            a.tudo.Add(o);
            o.arquivado = true;
            o.name = Path.GetFileNameWithoutExtension(onde);
            banco[onde] = a;
            Gravar(o);
        }

        public static void AddObjectToAsset(Object o, Object dono)
        {
            var a = banco.Values.FirstOrDefault(b => b.principal == dono) ?? throw new UnityException($"{dono} não é um arquivo do projeto");
            a.tudo.Add(o);
            o.arquivado = true;
        }

        public static bool Contains(Object o) => o.arquivado;
        public static string GetAssetPath(Object o) => banco.FirstOrDefault(b => b.Value.tudo.Contains(o)).Key ?? "";

        public static T LoadAssetAtPath<T>(string onde) where T : Object
        {
            Certo(onde);
            Emprestar(onde);
            return banco.TryGetValue(onde, out var a) ? a.tudo.OfType<T>().FirstOrDefault() : null;
        }

        public static Object[] LoadAllAssetsAtPath(string onde)
        {
            Certo(onde);
            Emprestar(onde);
            return banco.TryGetValue(onde, out var a) ? a.tudo.ToArray() : Array.Empty<Object>();
        }

        /// <summary>O que já existe em qualquer projeto: as folhas de ajuste e os dados que vêm com a URP.</summary>
        static void Emprestar(string onde)
        {
            if (banco.ContainsKey(onde))
                return;
            Object o = onde == "ProjectSettings/QualitySettings.asset" ? Folha.Qualidade : onde == "ProjectSettings/ProjectSettings.asset" ? Folha.Jogo
                : onde == UnityEngine.Rendering.Universal.UniversalRenderPipelineAsset.packagePath + "/Runtime/Data/PostProcessData.asset"
                    ? ScriptableObject.CreateInstance<UnityEngine.Rendering.Universal.PostProcessData>() : (Object)null;
            if (o == null)
                return;
            o.arquivado = true;
            var a = new Arquivo { importador = new NativeFormatImporter { assetPath = onde }, principal = o };
            a.tudo.Add(o);
            banco[onde] = a;
        }

        public static void WriteImportSettingsIfDirty(string onde)
        {
            Livre();
            var i = banco[Certo(onde)].importador;
            if (sujos.Remove(i))
                i.gravado = i.userData;
        }

        public static void SaveAssets() { Livre(); foreach (var o in sujos.Where(o => !(o is AssetImporter)).ToArray()) SaveAssetIfDirty(o); }

        public static void SaveAssetIfDirty(Object o)
        {
            if (sujos.Remove(o))
                Gravar(o);
        }

        static void Gravar(Object o)
        {
            if (o is Material m)
                m.gravadas = m.mudancas;
            if (o is TerrainData t)
                t.gravadas = t.mudancas;
        }

        /// <summary>O que mudou na memória e não foi para o disco: some quando a Unity fecha.</summary>
        internal static IEnumerable<string> PorGravar() => banco.Where(b =>
            b.Value.importador.userData != b.Value.importador.gravado || b.Value.principal is Material m && m.gravadas != m.mudancas || b.Value.principal is TerrainData t && t.gravadas != t.mudancas)
            .Select(b => b.Key);
    }

    // --- quem importa o quê ---

    public abstract class AssetImporter : Object
    {
        public struct SourceAssetIdentifier : IEquatable<SourceAssetIdentifier>
        {
            public Type type;
            public string name;
            public SourceAssetIdentifier(Type type, string name) { this.type = type; this.name = name; }
            public bool Equals(SourceAssetIdentifier o) => type == o.type && name == o.name;
        }

        internal readonly Dictionary<SourceAssetIdentifier, Object> trocas = new Dictionary<SourceAssetIdentifier, Object>();
        internal string gravado = "";
        internal bool mexido;                                // mudou no .meta sem importar: a próxima atualização importa de novo
        string dados = "";
        public string assetPath { get; internal set; }
        public string userData { get => dados; set { mexido |= dados != value; dados = value; } }
        public static AssetImporter GetAtPath(string onde) => AssetDatabase.banco.TryGetValue(onde, out var a) ? a.importador : null;
        public void AddRemap(SourceAssetIdentifier qual, Object por) => trocas[qual] = por ?? throw new ArgumentNullException(nameof(por));
        public void SaveAndReimport() { gravado = dados; AssetDatabase.sujos.Remove(this); AssetDatabase.ImportAsset(assetPath); }
        internal virtual void Montar(string onde, List<Object> fora) { }
    }

    public sealed class NativeFormatImporter : AssetImporter { }

    public abstract class AssetPostprocessor
    {
        public string assetPath { get; internal set; }
        public AssetImporter assetImporter { get; internal set; }
        public virtual uint GetVersion() => 0;
    }

    public enum TextureImporterType { Default = 0, NormalMap = 1, Sprite = 8 }
    public enum SpriteImportMode { None, Single, Multiple, Polygon }
    public enum TextureImporterAlphaSource { None, FromInput, FromGrayScale }
    public enum TextureImporterCompression { Uncompressed, Compressed, CompressedHQ, CompressedLQ }
    public enum TextureImporterFormat { Automatic = -1, RGBA32 = 4, ASTC_4x4 = 48, ASTC_5x5 = 49, ASTC_6x6 = 50 }

    public sealed class TextureImporterPlatformSettings
    {
        public string name { get; set; }
        public bool overridden { get; set; }
        public int maxTextureSize { get; set; } = 2048;
        public TextureImporterFormat format { get; set; } = TextureImporterFormat.Automatic;
    }

    public sealed class TextureImporter : AssetImporter
    {
        internal readonly Dictionary<string, TextureImporterPlatformSettings> aparelhos = new Dictionary<string, TextureImporterPlatformSettings>();
        public TextureImporterType textureType { get; set; }
        public SpriteImportMode spriteImportMode { get; set; }
        public TextureImporterAlphaSource alphaSource { get; set; }
        public TextureImporterCompression textureCompression { get; set; } = TextureImporterCompression.Compressed;
        public TextureWrapMode wrapMode { get; set; }
        public FilterMode filterMode { get; set; } = FilterMode.Bilinear;
        public bool sRGBTexture { get; set; } = true;
        public bool alphaIsTransparency { get; set; }
        public bool mipmapEnabled { get; set; } = true;
        public bool streamingMipmaps { get; set; }
        public bool isReadable { get; set; }
        public int anisoLevel { get; set; } = 1;

        public TextureImporterPlatformSettings GetPlatformTextureSettings(string aparelho) =>
            aparelhos.TryGetValue(aparelho, out var a) ? a : new TextureImporterPlatformSettings { name = aparelho };

        public void SetPlatformTextureSettings(TextureImporterPlatformSettings a) => aparelhos[a.name] = a;

        internal override void Montar(string onde, List<Object> fora)
        {
            var (largura, altura) = ImageConversion.Medida(File.ReadAllBytes(onde));
            var imagem = new Texture2D(1, 1, TextureFormat.RGBA32, true) { name = Path.GetFileNameWithoutExtension(onde), width = largura, height = altura };
            if (!Defeitos.Tem("textura"))
                fora.Add(imagem);
            if (textureType == TextureImporterType.Sprite && spriteImportMode == SpriteImportMode.Single && !Defeitos.Tem("desenho"))
                fora.Add(new Sprite { name = imagem.name, imagem = imagem });
        }
    }

    /// <summary>
    /// O arquivo de ações do Input System. A Unity aceita calada um nome de tecla que não existe, e a tecla só não funciona: aqui
    /// tudo tem de existir.
    /// </summary>
    public sealed class InputActionImporter : AssetImporter
    {
        static readonly HashSet<string> controles = new HashSet<string>((
            "Keyboard: escape space enter tab equals minus upArrow downArrow leftArrow rightArrow leftShift rightShift shift leftAlt rightAlt alt leftCtrl rightCtrl ctrl pageUp pageDown "
            + "home end insert delete backspace numpadPlus numpadMinus numpadEnter numpadMultiply numpadDivide numpadPeriod "
            + string.Join(" ", "abcdefghijklmnopqrstuvwxyz0123456789".Select(c => c.ToString())) + " " + string.Join(" ", Enumerable.Range(0, 10).Select(n => "numpad" + n)) + " "
            + string.Join(" ", Enumerable.Range(1, 24).Select(n => "f" + n))
            + "|Mouse: leftButton rightButton middleButton forwardButton backButton scroll scroll/up scroll/down scroll/left scroll/right delta position"
            + "|Gamepad: buttonSouth buttonEast buttonWest buttonNorth start select leftStickPress rightStickPress leftShoulder rightShoulder leftTrigger rightTrigger "
            + string.Join(" ", new[] { "dpad", "leftStick", "rightStick" }.SelectMany(d => new[] { d, d + "/up", d + "/down", d + "/left", d + "/right" }))
            + "|Touchscreen: primaryTouch/press primaryTouch/tap press").Split('|').SelectMany(d => d.Substring(d.IndexOf(' ') + 1).Split(' ').Select(c => $"<{d.Substring(0, d.IndexOf(':'))}>/{c}")));

        static void So(JToken o, string campos, string oque)
        {
            string sobra = string.Join(" ", ((JObject)o).Properties().Select(p => p.Name).Except(campos.Split(' ')));
            if (sobra != "")
                throw new UnityException($"{oque}: a Unity não conhece {sobra}");
        }

        internal override void Montar(string onde, List<Object> fora)
        {
            var d = JObject.Parse(File.ReadAllText(onde));
            So(d, "version name maps controlSchemes", onde);
            var ids = new HashSet<Guid>();
            string Nome(JToken o, HashSet<string> outros)
            {
                string nome = (string)o["name"];
                if (o["id"] != null && !ids.Add(Guid.Parse((string)o["id"])) || outros?.Add(nome) == false)
                    throw new UnityException($"{onde}: {nome} tem nome ou id repetido");
                return nome;
            }
            var jeitos = new HashSet<string>();
            foreach (var c in d["controlSchemes"])
            {
                So(c, "name bindingGroup devices", "jeito de jogar");
                foreach (var a in c["devices"])
                    So(a, "devicePath isOptional isOR", "aparelho de um jeito de jogar");
                jeitos.Add((string)c["bindingGroup"]);
            }
            var (mapas, nomes) = (new List<InputActionMap>(), new HashSet<string>());
            foreach (var m in d["maps"])
            {
                So(m, "name id actions bindings", "mapa de ações");
                string mapa = Nome(m, nomes);
                var acoes = new HashSet<string>();
                foreach (var a in m["actions"])
                {
                    So(a, "name type id expectedControlType processors interactions initialStateCheck priority", "ação");
                    Nome(a, acoes);
                    if (!new[] { "Value", "Button", "PassThrough" }.Contains((string)a["type"]))
                        throw new UnityException($"{a["name"]}: tipo de ação {a["type"]}");
                }
                bool composta = false;
                foreach (var l in m["bindings"])
                {
                    So(l, "name id path interactions processors groups action isComposite isPartOfComposite", "ligação");
                    Nome(l, null);
                    string caminho = (string)l["path"], quem = $"{mapa}/{l["action"]}: {caminho}";
                    if (!acoes.Contains((string)l["action"]))
                        throw new UnityException(quem + " é de uma ação que não existe");
                    if ((bool)l["isPartOfComposite"] && (!composta || !new[] { "up", "down", "left", "right" }.Contains((string)l["name"])))
                        throw new UnityException(quem + " é parte de quê?");
                    composta = (bool)l["isComposite"] || (bool)l["isPartOfComposite"];
                    if ((bool)l["isComposite"] ? caminho != "2DVector" : !controles.Contains(caminho) && !caminho.StartsWith("<UcsTouch>/"))
                        throw new UnityException(quem + " não existe no Input System");
                    if (((string)l["groups"]).Split(';', StringSplitOptions.RemoveEmptyEntries).Any(g => !jeitos.Contains(g)))
                        throw new UnityException($"{quem} é do jeito de jogar {l["groups"]}, que não existe");
                }
                mapas.Add(new InputActionMap { name = mapa, actions = acoes.Select(a => new InputAction { name = a }).ToArray() });
            }
            if (!Defeitos.Tem("acoes"))
                fora.Add(new InputActionAsset { name = Path.GetFileNameWithoutExtension(onde), actionMaps = mapas });
        }
    }

    public enum AudioClipLoadType { DecompressOnLoad, CompressedInMemory, Streaming }
    public enum AudioCompressionFormat { PCM, Vorbis, ADPCM }
    public struct AudioImporterSampleSettings { public AudioClipLoadType loadType; public AudioCompressionFormat compressionFormat; public float quality; public bool preloadAudioData; }

    public sealed class AudioImporter : AssetImporter
    {
        public AudioImporterSampleSettings defaultSampleSettings { get; set; }
        public bool forceToMono { get; set; }
        public bool loadInBackground { get; set; }
        internal override void Montar(string onde, List<Object> fora) { if (!Defeitos.Tem("som")) fora.Add(new AudioClip { name = Path.GetFileNameWithoutExtension(onde) }); }
    }

    public enum ModelImporterIndexFormat { Auto, UInt16, UInt32 }
    public enum ModelImporterMeshCompression { Off, Low, Medium, High }
    public enum ModelImporterNormals { Import, Calculate, None }
    public enum ModelImporterTangents { Import, CalculateLegacy, None = 2, CalculateMikk = 3 }
    public enum ModelImporterAnimationType { None, Legacy, Generic, Human }
    public enum ModelImporterAvatarSetup { NoAvatar, CreateFromThisModel, CopyFromOther }
    public enum ModelImporterMaterialImportMode { None, ImportStandard, ImportViaMaterialDescription }
    public enum ModelImporterAnimationCompression { Off, KeyframeReduction, KeyframeReductionAndCompression, Optimal }

    public sealed class ModelImporterClipAnimation
    {
        public string takeName { get; set; }
        public string name { get; set; }
        public float firstFrame { get; set; }
        public float lastFrame { get; set; }
        public bool loopTime { get; set; }
        public bool lockRootRotation { get; set; }
        public bool lockRootHeightY { get; set; }
        public bool lockRootPositionXZ { get; set; }
        public bool keepOriginalOrientation { get; set; }
        public bool keepOriginalPositionY { get; set; }
        public bool keepOriginalPositionXZ { get; set; }
    }

    public sealed class ModelImporter : AssetImporter
    {
        const float QUADROS = 60f;

        public float globalScale { get; set; } = 1f;
        public bool useFileScale { get; set; } = true;
        public bool bakeAxisConversion { get; set; }
        public bool importVisibility { get; set; } = true;
        public bool importCameras { get; set; } = true;
        public bool importLights { get; set; } = true;
        public bool importBlendShapes { get; set; } = true;
        public bool importConstraints { get; set; }
        public bool preserveHierarchy { get; set; }
        public bool addCollider { get; set; }
        public bool generateSecondaryUV { get; set; }
        public bool generateMeshLods { get; set; }
        public bool isReadable { get; set; }
        public bool weldVertices { get; set; } = true;
        public bool importAnimation { get; set; } = true;
        public ModelImporterIndexFormat indexFormat { get; set; }
        public ModelImporterMeshCompression meshCompression { get; set; }
        public ModelImporterNormals importNormals { get; set; }
        public ModelImporterTangents importTangents { get; set; } = ModelImporterTangents.CalculateMikk;
        public ModelImporterAnimationType animationType { get; set; } = ModelImporterAnimationType.Generic;
        public ModelImporterAvatarSetup avatarSetup { get; set; }
        public ModelImporterMaterialImportMode materialImportMode { get; set; } = ModelImporterMaterialImportMode.ImportViaMaterialDescription;
        public ModelImporterAnimationCompression animationCompression { get; set; }
        public Avatar sourceAvatar { get; set; }
        public HumanDescription humanDescription { get; set; } = new HumanDescription { human = Array.Empty<HumanBone>(), skeleton = Array.Empty<SkeletonBone>() };
        public ModelImporterClipAnimation[] clipAnimations { get; set; } = Array.Empty<ModelImporterClipAnimation>();

        Lido Conteudo => Lido.todos[assetPath.Substring("Assets/UCS/".Length)];

        public ModelImporterClipAnimation[] defaultClipAnimations => Conteudo.segundos <= 0f ? Array.Empty<ModelImporterClipAnimation>()
            : new[] { new ModelImporterClipAnimation { takeName = "Take 001", name = "Take 001", firstFrame = 0f, lastFrame = Conteudo.segundos * QUADROS } };

        static Quaternion Giro(float[] g)                    // Euler do FBX: x, depois y, depois z, na mão direita
        {
            var q = Quaternion.Euler(0f, 0f, g[2]) * Quaternion.Euler(0f, g[1], 0f) * Quaternion.Euler(g[0], 0f, 0f);
            return new Quaternion(q.x, -q.y, -q.z, q.w);
        }

        internal override void Montar(string onde, List<Object> fora)
        {
            var lido = Conteudo;
            float metro = globalScale * (useFileScale ? lido.unidade * 0.01f : 1f) * (Defeitos.Tem("escala") ? 0.01f : 1f);
            var nos = lido.nos.Select(n => new GameObject(n.nome)).ToArray();
            for (int i = 0; i < nos.Length; i++)
            {
                var n = lido.nos[i];
                if (n.pai >= 0)
                    nos[i].transform.SetParent(nos[n.pai].transform, false);
                nos[i].transform.localPosition = new Vector3(-n.pos[0], n.pos[1], n.pos[2]) * metro;
                nos[i].transform.localRotation = Giro(n.giro);
                nos[i].transform.localScale = new Vector3(n.escala[0], n.escala[1], n.escala[2]);
            }
            var soltos = nos.Where((_, i) => lido.nos[i].pai < 0).ToArray();
            var raiz = soltos.Length == 1 && !preserveHierarchy ? soltos[0] : new GameObject("");      // um só na raiz vira a raiz
            foreach (var solto in soltos.Where(s => s != raiz))
                solto.transform.SetParent(raiz.transform, false);
            raiz.name = Path.GetFileNameWithoutExtension(onde);
            fora.Add(raiz);
            var gerados = new Dictionary<string, Material>();
            foreach (var m in lido.malhas)
            {
                if (Defeitos.Tem("nivel") && lido.nos[m.no].nome.EndsWith("_LOD1") || Defeitos.Tem("colisao") && lido.nos[m.no].nome.Contains("_col_"))
                    continue;
                float lado = Defeitos.Tem("espelho") ? 1f : -1f;
                Vector3 a = new Vector3(lado * m.min[0], m.min[1], m.min[2]) * metro, b = new Vector3(lado * m.max[0], m.max[1], m.max[2]) * metro;
                var malha = new Mesh
                {
                    name = lido.nos[m.no].nome, bounds = new Bounds((a + b) * 0.5f, new Vector3(Mathf.Abs(b.x - a.x), Mathf.Abs(b.y - a.y), Mathf.Abs(b.z - a.z))),
                    indices = m.triangulos.Values.Select(t => (uint)((Defeitos.Tem("triangulos") ? t * 9 / 10 : t) * 3)).ToArray(),
                };
                fora.Add(malha);
                Renderer r;
                if (m.pele)
                {
                    var pele = nos[m.no].AddComponent<SkinnedMeshRenderer>();
                    pele.sharedMesh = malha;
                    pele.bones = nos.Where((_, i) => lido.nos[i].tipo == "LimbNode").Select(o => o.transform).ToArray();
                    r = pele;
                }
                else
                {
                    nos[m.no].AddComponent<MeshFilter>().sharedMesh = malha;
                    r = nos[m.no].AddComponent<MeshRenderer>();
                }
                r.sharedMaterials = m.triangulos.Keys.Select(nome => DeMaterial(nome, gerados)).ToArray();
            }
            fora.AddRange(gerados.Values);
            Niveis(raiz);
            Esqueleto(lido, raiz, fora);
            if (importAnimation)
                Movimentos(lido, fora);
        }

        Material DeMaterial(string nome, Dictionary<string, Material> gerados)
        {
            if (trocas.TryGetValue(new SourceAssetIdentifier(typeof(Material), nome), out var troca) && troca != null && !Defeitos.Tem("material"))
                return (Material)troca;
            if (!gerados.TryGetValue(nome, out var m))
                gerados[nome] = m = new Material(Shader.todos["UCS/Surface"]) { name = nome };
            return m;
        }

        static void Niveis(GameObject raiz)
        {
            var niveis = raiz.GetComponentsInChildren<Renderer>(true).Where(r => Regex.IsMatch(r.name, @"_LOD\d+$"))
                .GroupBy(r => r.name.Substring(r.name.LastIndexOf("_LOD", StringComparison.Ordinal))).OrderBy(g => g.Key, StringComparer.Ordinal).ToArray();
            if (niveis.Length > 0)
                raiz.AddComponent<LODGroup>().SetLODs(niveis.Select((g, i) => new LOD(0.5f / (i + 1), g.ToArray())).ToArray());
        }

        void Esqueleto(Lido lido, GameObject raiz, List<Object> fora)
        {
            if (animationType != ModelImporterAnimationType.Human || avatarSetup != ModelImporterAvatarSetup.CreateFromThisModel)
                return;
            var ossos = lido.nos.Where(n => Lido.ossos.ContainsKey(n.nome)).ToArray();
            if (humanDescription.human.Length == 0)          // ninguém disse qual osso é qual: a Unity adivinha
            {
                var nomes = ossos.Select(o => o.nome).ToArray();
                if (Defeitos.Tem("ossos") && nomes.Length > 2)
                    (nomes[1], nomes[2]) = (nomes[2], nomes[1]);
                var d = humanDescription;
                d.human = ossos.Select((o, i) => new HumanBone { boneName = nomes[i], humanName = Lido.ossos[o.nome] }).ToArray();
                d.skeleton = lido.nos.Select(n => new SkeletonBone { name = n.nome }).ToArray();
                humanDescription = d;
            }
            bool certo = !Defeitos.Tem("avatar") && ossos.Length == Lido.ossos.Count;
            fora.Add(new Avatar { name = raiz.name + "Avatar", isValid = certo, isHuman = certo, humanDescription = humanDescription });
        }

        void Movimentos(Lido lido, List<Object> fora)
        {
            var trechos = clipAnimations.Length > 0 ? clipAnimations : defaultClipAnimations;
            bool gente = animationType == ModelImporterAnimationType.Human && avatarSetup == ModelImporterAvatarSetup.CopyFromOther && sourceAvatar != null && sourceAvatar.isValid;
            foreach (var t in trechos)
                fora.Add(new AnimationClip
                {
                    name = t.name, length = (t.lastFrame - t.firstFrame) / QUADROS * (Defeitos.Tem("duracao") ? 0.5f : 1f), isLooping = t.loopTime && !Defeitos.Tem("ciclo"), isHumanMotion = gente,
                });
            fora.Add(new AnimationClip { name = "__preview__Take 001", length = lido.segundos });
        }
    }

    // --- o resto do editor ---

    [AttributeUsage(AttributeTargets.Method, AllowMultiple = true)]
    public sealed class MenuItem : Attribute { public string menuItem; public int priority; public MenuItem(string itemName) { menuItem = itemName; } }

    public static class EditorUtility
    {
        internal static bool barra;
        public static void DisplayProgressBar(string titulo, string texto, float quanto)
        {
            if (quanto < 0f || quanto > 1f)
                throw new UnityException($"barra de progresso em {quanto}");
            barra = true;
        }
        public static void ClearProgressBar() => barra = false;
        public static void SetDirty(Object o) => AssetDatabase.sujos.Add(o ?? throw new ArgumentNullException(nameof(o)));
    }

    public static class EditorApplication { internal static int? saida; public static void Exit(int codigo) => saida = codigo; }

    [Flags] public enum StaticEditorFlags { ContributeGI = 1, BatchingStatic = 4, ReflectionProbeStatic = 64 }
    public static class GameObjectUtility { public static void SetStaticEditorFlags(GameObject g, StaticEditorFlags quais) => g.estatico = (int)quais; }

    public static class PrefabUtility
    {
        public static Object InstantiatePrefab(Object modelo, Transform pai)
        {
            if (!(modelo is GameObject g) || !modelo.arquivado)
                throw new UnityException($"InstantiatePrefab quer um modelo do projeto, e recebeu {modelo}");
            return g.Copia(pai);
        }

        /// <summary>Guarda uma cópia como arquivo: o que está na cena continua na cena.</summary>
        public static GameObject SaveAsPrefabAsset(GameObject raiz, string onde, out bool gravou)
        {
            gravou = false;
            if (AssetDatabase.banco.ContainsKey(onde) || !Directory.Exists(Path.GetDirectoryName(onde)) || Path.GetExtension(onde) != ".prefab")
                return null;
            Montagem.fora = true;
            var copia = raiz.Copia(null);
            Montagem.fora = false;
            File.WriteAllText(onde, "prefab");
            var a = new Arquivo { importador = new NativeFormatImporter { assetPath = onde }, principal = copia, data = File.GetLastWriteTimeUtc(onde) };
            a.tudo.Add(copia);
            copia.arquivado = gravou = true;
            AssetDatabase.banco[onde] = a;
            return copia;
        }
    }

    public class EditorWindow : ScriptableObject { public static T GetWindow<T>(string titulo) where T : EditorWindow => CreateInstance<T>(); }

    public static class EditorGUILayout
    {
        public static void LabelField(string texto, params GUILayoutOption[] ajustes) { }
        public static string TextField(string texto, params GUILayoutOption[] ajustes) => texto;
        public static float FloatField(string nome, float valor, params GUILayoutOption[] ajustes) => valor;
        public static void Space() { }
    }

    public abstract class ShaderGUI { public virtual void ValidateMaterial(Material material) { } }

    public sealed class EditorBuildSettingsScene
    {
        public string path { get; set; }
        public bool enabled { get; set; }
        public EditorBuildSettingsScene(string path, bool enabled) { this.path = path; this.enabled = enabled; }
    }

    public static class EditorBuildSettings
    {
        static EditorBuildSettingsScene[] cenas = Array.Empty<EditorBuildSettingsScene>();
        public static EditorBuildSettingsScene[] scenes
        {
            get => (EditorBuildSettingsScene[])cenas.Clone();
            set { cenas = value; UnityEngine.SceneManagement.SceneManager.naLista = value.Where(c => c.enabled).Select(c => c.path).ToArray(); }
        }
    }

    // --- as folhas de ajuste ---

    /// <summary>Um valor de uma folha: número, texto, objeto, lista ou grupo de campos.</summary>
    sealed class No
    {
        public object valor;
        public List<No> itens;
        public Dictionary<string, No> campos;
        public static No Grupo(params (string, object)[] c) => new No { campos = c.ToDictionary(p => p.Item1, p => p.Item2 as No ?? new No { valor = p.Item2 }) };
        public static No Lista(params No[] n) => new No { itens = n.ToList() };
        public No Copia() => new No { valor = valor, itens = itens?.Select(i => i.Copia()).ToList(), campos = campos?.ToDictionary(c => c.Key, c => c.Value.Copia()) };
    }

    sealed class Folha : ScriptableObject
    {
        public No conteudo;

        static No Nivel(string nome) => No.Grupo(("name", nome), ("customRenderPipeline", null), ("vSyncCount", 1), ("lodBias", 1f), ("maximumLODLevel", 3), ("shadowDistance", 40f),
            ("skinWeights", 2), ("anisotropicTextures", 1), ("globalTextureMipmapLimit", 1), ("streamingMipmapsActive", false), ("streamingMipmapsMemoryBudget", 512f),
            ("excludedTargetPlatforms", No.Lista(new No { valor = "Standalone" })));

        public static readonly Folha Qualidade = new Folha
        {
            name = "QualitySettings", conteudo = No.Grupo(("m_CurrentQuality", 1), ("m_QualitySettings", No.Lista(Nivel("Mobile"), Nivel("PC"))),
                ("m_PerPlatformDefaultQuality", No.Lista(No.Grupo(("first", "Android"), ("second", 0))))),
        };

        public static readonly Folha Jogo = new Folha { name = "ProjectSettings", conteudo = No.Grupo(("activeInputHandler", 0)) };

        public void Gravada()
        {
            if (this != Qualidade)
                return;
            QualitySettings.nomes = conteudo.campos["m_QualitySettings"].itens.Select(n => (string)n.campos["name"].valor).ToArray();
            QualitySettings.SetQualityLevel((int)conteudo.campos["m_CurrentQuality"].valor);
        }
    }

    public sealed class SerializedObject
    {
        readonly Object alvo;
        readonly No copia;

        public SerializedObject(Object alvo)
        {
            this.alvo = alvo ?? throw new ArgumentNullException(nameof(alvo));
            copia = alvo is Folha f ? f.conteudo.Copia() : new No { campos = Campos().ToDictionary(c => c.Name, c => new No { valor = c.GetValue(alvo) }) };
        }

        IEnumerable<FieldInfo> Campos() => alvo.GetType().GetFields(BindingFlags.Instance | BindingFlags.NonPublic).Where(c => c.Name.StartsWith("m_"));
        public SerializedProperty FindProperty(string nome) => copia.campos.TryGetValue(nome, out var n) ? new SerializedProperty(n) : null;

        public bool ApplyModifiedPropertiesWithoutUndo()
        {
            if (alvo is Folha f)
            {
                f.conteudo = copia.Copia();
                f.Gravada();
            }
            else
                foreach (var c in Campos())
                    c.SetValue(alvo, copia.campos[c.Name].valor);
            return true;
        }
    }

    public sealed class SerializedProperty
    {
        readonly No no;
        internal SerializedProperty(No no) { this.no = no; }
        public SerializedProperty FindPropertyRelative(string nome) => no.campos.TryGetValue(nome, out var n) ? new SerializedProperty(n) : null;
        public SerializedProperty GetArrayElementAtIndex(int i) => new SerializedProperty(no.itens[i]);
        public void ClearArray() => no.itens.Clear();
        public int arraySize { get => no.itens.Count; set { while (no.itens.Count < value) no.itens.Add(no.itens.Last().Copia()); no.itens.RemoveRange(value, no.itens.Count - value); } }

        /// <summary>Pôr um número numa caixa de texto não dá erro na Unity: só não acontece nada. Aqui dá.</summary>
        T Ler<T>() => no.valor is T v ? v : throw new UnityException($"o campo guarda {no.valor?.GetType().Name ?? "nada"}, e não {typeof(T).Name}");
        void Por<T>(T v) { Ler<T>(); no.valor = v; }
        public int intValue { get => Ler<int>(); set => Por(value); }
        public bool boolValue { get => Ler<bool>(); set => Por(value); }
        public float floatValue { get => Ler<float>(); set => Por(value); }
        public string stringValue { get => Ler<string>(); set => Por(value); }
        public Object objectReferenceValue { get => (Object)no.valor; set => no.valor = value; }
    }

    // --- a versão final ---

    public enum BuildTarget { StandaloneWindows64 = 19, Android = 13, StandaloneLinux64 = 24 }
    public enum ScriptingImplementation { Mono2x = 0, IL2CPP = 1 }
    public enum UIOrientation { Portrait = 0, LandscapeRight = 2, LandscapeLeft = 3, AutoRotation = 4 }
    public enum AndroidSdkVersions { AndroidApiLevelAuto = 0, AndroidApiLevel26 = 26, AndroidApiLevel36 = 36 }
    public enum AndroidArchitecture : uint { None = 0, ARM64 = 2 }
    public enum MobileTextureSubtarget { Generic = 0, ASTC = 6 }
    public static class EditorUserBuildSettings { public static MobileTextureSubtarget androidBuildSubtarget { get; set; } }

    public static class PlayerSettings
    {
        internal static readonly Dictionary<string, object> porAparelho = new Dictionary<string, object>();
        static string nome = "Projeto";
        /// <summary>A Unity aceita qualquer nome, e com um destes no Windows o persistentDataPath vem vazio.</summary>
        public static string productName
        {
            get => nome;
            set => nome = value.IndexOfAny("<>:\"/\\|?*".ToCharArray()) < 0 ? value : throw new ArgumentException($"no Windows não há pasta com o nome {value}");
        }
        public static ColorSpace colorSpace { get; set; }
        public static bool enableFrameTimingStats { get; set; }
        public static bool bakeCollisionMeshes { get; set; }
        public static bool gcIncremental { get; set; }
        public static UIOrientation defaultInterfaceOrientation { get; set; }
        public static bool allowedAutorotateToLandscapeLeft { get; set; }
        public static bool allowedAutorotateToLandscapeRight { get; set; }
        public static bool allowedAutorotateToPortrait { get; set; } = true;
        public static bool allowedAutorotateToPortraitUpsideDown { get; set; } = true;
        public static void SetScriptingBackend(Build.NamedBuildTarget onde, ScriptingImplementation qual) => porAparelho[$"{onde.TargetName} backend"] = qual;
        public static void SetMobileMTRendering(Build.NamedBuildTarget onde, bool sim) => porAparelho[$"{onde.TargetName} mt"] = sim;
        public static void SetUseDefaultGraphicsAPIs(BuildTarget onde, bool sim) => porAparelho[$"{onde} padrao"] = sim;
        public static void SetGraphicsAPIs(BuildTarget onde, UnityEngine.Rendering.GraphicsDeviceType[] quais) => porAparelho[$"{onde} apis"] = string.Join(" ", quais);
        public static void SetStaticBatchingForPlatform(BuildTarget onde, bool sim) => porAparelho[$"{onde} batching"] = sim;

        public static class Android
        {
            public static AndroidArchitecture targetArchitectures { get; set; }
            public static AndroidSdkVersions minSdkVersion { get; set; }
            public static AndroidSdkVersions targetSdkVersion { get; set; }
            public static bool optimizedFramePacing { get; set; }
        }
    }
}

namespace UnityEditor.Build
{
    public readonly struct NamedBuildTarget
    {
        public string TargetName { get; }
        NamedBuildTarget(string nome) { TargetName = nome; }
        public static readonly NamedBuildTarget Android = new NamedBuildTarget("Android"), Standalone = new NamedBuildTarget("Standalone");
    }
}

namespace UnityEditor.AssetPackage
{
    public static class Package
    {
        public static void Import(string packagePath, bool interactive)
        {
            if (!File.Exists(packagePath))
                throw new FileNotFoundException(packagePath);
            Resources.tudo["TMP Settings"] = ScriptableObject.CreateInstance<ScriptableObject>();
        }
    }
}

namespace UnityEditor.SceneManagement
{
    using UnityEngine.SceneManagement;

    public enum NewSceneSetup { EmptyScene, DefaultGameObjects }
    public enum NewSceneMode { Single, Additive }
    public enum OpenSceneMode { Single, Additive, AdditiveWithoutLoading }

    public static class EditorSceneManager
    {
        internal static int gravacoes;

        static Cena Nova(bool sozinha)
        {
            if (sozinha)
                foreach (var velha in SceneManager.abertas.ToArray())
                    Fechar(velha);
            var cena = new Cena();
            SceneManager.abertas.Add(cena);
            if (sozinha)
                SceneManager.ativa = cena;                   // a que abre junto não vira a ativa: objeto novo nasce na primeira
            return cena;
        }

        static void Fechar(Cena cena)
        {
            foreach (var raiz in cena.raizes.ToArray())
                Object.DestroyImmediate(raiz);
            cena.aberta = false;
            SceneManager.abertas.Remove(cena);
        }

        public static bool SaveCurrentModifiedScenesIfUserWantsTo() => true;

        public static Scene NewScene(NewSceneSetup comeco, NewSceneMode modo)
        {
            if (modo == NewSceneMode.Additive && SceneManager.abertas.Any(c => c.arquivo == ""))
                throw new InvalidOperationException("Cannot create a new scene additively with an untitled scene unsaved.");
            var cena = Nova(modo == NewSceneMode.Single);
            if (comeco == NewSceneSetup.DefaultGameObjects)
            {
                new GameObject("Main Camera").AddComponent<Camera>();
                new GameObject("Directional Light").AddComponent<Light>();
            }
            return new Scene(cena);
        }

        public static Scene OpenScene(string onde, OpenSceneMode modo)
        {
            if (!SceneManager.gravadas.TryGetValue(onde, out var conteudo))
                throw new FileNotFoundException(onde);
            var aberta = SceneManager.abertas.FirstOrDefault(c => c.arquivo == onde);
            if (aberta != null && modo != OpenSceneMode.Single)
                return new Scene(aberta);
            var cena = Nova(modo == OpenSceneMode.Single);
            (cena.arquivo, cena.nome) = (onde, Path.GetFileNameWithoutExtension(onde));
            Copiar(conteudo, cena);
            return new Scene(cena);
        }

        static void Copiar(List<GameObject> de, Cena para)
        {
            var antes = SceneManager.ativa;
            SceneManager.ativa = para;
            foreach (var raiz in de)
                raiz.Copia(null);
            SceneManager.ativa = antes;
        }

        public static bool SaveScene(Scene cena, string onde)
        {
            if (!cena.isLoaded || !Directory.Exists(Path.GetDirectoryName(onde)) || Path.GetExtension(onde) != ".unity")
                return false;
            File.WriteAllText(onde, "cena");
            (cena.cena.arquivo, cena.cena.nome) = (onde, Path.GetFileNameWithoutExtension(onde));
            var guardada = new Cena();
            Copiar(cena.cena.raizes, guardada);
            foreach (var velha in SceneManager.gravadas.TryGetValue(onde, out var antes) ? antes.ToArray() : Array.Empty<GameObject>())
                Object.DestroyImmediate(velha);
            SceneManager.gravadas[onde] = guardada.raizes;
            gravacoes++;
            return true;
        }

        public static bool CloseScene(Scene cena, bool tirar)
        {
            if (SceneManager.abertas.Count < 2)
                return false;
            Fechar(cena.cena);
            return true;
        }
    }
}
