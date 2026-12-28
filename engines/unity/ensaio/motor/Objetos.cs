// Imitação da Unity para o ensaio (ver Matematica.cs): objetos, componentes, malhas, materiais e terreno. Guarda o que os scripts
// fazem e recusa o que a Unity recusaria: mexer em objeto destruído, pôr numa propriedade que o sombreador não tem, dar ao
// terreno uma tabela do tamanho errado.
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;

namespace UnityEngine
{
    public sealed class UnityException : Exception { public UnityException(string texto) : base(texto) { } }

    [AttributeUsage(AttributeTargets.Field)] public sealed class TooltipAttribute : Attribute { public TooltipAttribute(string texto) { } }
    [AttributeUsage(AttributeTargets.Field)] public sealed class RangeAttribute : Attribute { public RangeAttribute(float min, float max) { } }
    [AttributeUsage(AttributeTargets.Field)] public sealed class SerializeField : Attribute { }
    [AttributeUsage(AttributeTargets.Method)] public sealed class ContextMenu : Attribute { public ContextMenu(string nome) { } }
    [AttributeUsage(AttributeTargets.Class)] public sealed class ExecuteAlways : Attribute { }
    [AttributeUsage(AttributeTargets.Class)] public sealed class DefaultExecutionOrder : Attribute { public int order; public DefaultExecutionOrder(int order) { this.order = order; } }
    [AttributeUsage(AttributeTargets.Class, AllowMultiple = true)]
    public sealed class RequireComponent : Attribute { public Type m_Type0; public RequireComponent(Type tipo) { m_Type0 = tipo; } }

    public enum PrimitiveType { Sphere, Capsule, Cylinder, Cube, Plane, Quad }
    public enum LightShadows { None, Hard, Soft }
    public enum LODFadeMode { None, CrossFade, SpeedTree }
    public enum TextureFormat { RGBA32 = 4 }
    public enum TextureWrapMode { Repeat, Clamp, Mirror, MirrorOnce }
    public enum FilterMode { Point, Bilinear, Trilinear }

    public class Object
    {
        internal bool morto, arquivado;                      // arquivado: mora num arquivo do projeto, e não na cena
        public string name { get; set; } = "";

        public static bool operator ==(Object a, Object b) => Vivo(a) || Vivo(b) ? ReferenceEquals(a, b) : true;
        public static bool operator !=(Object a, Object b) => !(a == b);
        public static implicit operator bool(Object o) => Vivo(o);
        static bool Vivo(Object o) => !(o is null) && !o.morto;
        public override bool Equals(object o) => ReferenceEquals(this, o);
        public override int GetHashCode() => System.Runtime.CompilerServices.RuntimeHelpers.GetHashCode(this);
        public override string ToString() => $"{name} ({GetType().Name})";

        internal void Usar()
        {
            if (morto)
                throw new UnityException($"{GetType().Name} já foi destruído, e o código ainda mexe nele");
        }

        public static void DestroyImmediate(Object o)
        {
            if (o is null)
                return;
            if (o.arquivado)
                throw new UnityException($"DestroyImmediate num arquivo do projeto: {o}");
            Apagar(o);
        }

        public static void Destroy(Object o)
        {
            if (!Application.isPlaying)
                throw new UnityException("Destroy fora do jogo: no editor é DestroyImmediate");
            Apagar(o);
        }

        static void Apagar(Object o)
        {
            if (o is GameObject g)
                g.Apagar();
            else if (o is Component c)
            {
                if (c is Transform)
                    throw new UnityException("não se destrói um Transform: destrua o GameObject");
                c.gameObject.Tirar(c);
            }
            o.morto = true;
        }

        public static T Instantiate<T>(T original, Transform pai) where T : Object
        {
            if (!(original is GameObject g))
                throw new NotSupportedException(typeof(T).Name);
            var copia = g.Copia(pai);
            copia.name = g.name + "(Clone)";
            copia.Ligar();
            return (T)(Object)copia;
        }

        public static T[] FindObjectsByType<T>() where T : Object =>
            SceneManagement.SceneManager.abertas.SelectMany(c => c.raizes).SelectMany(r => r.GetComponentsInChildren<T>(false)).ToArray();
    }

    public class ScriptableObject : Object
    {
        public static T CreateInstance<T>() where T : ScriptableObject => (T)Activator.CreateInstance(typeof(T), true);
    }

    public sealed class GameObject : Object
    {
        readonly List<Component> pecas = new List<Component>();
        internal Transform lugar;
        internal SceneManagement.Cena cena;
        bool ativo = true, desligando;
        internal int estatico;

        public GameObject(string name)
        {
            this.name = name;
            lugar = new Transform { gameObject = this };
            pecas.Add(lugar);
            if (!Montagem.fora)                              // o que nasce na importação não está em cena nenhuma
                SceneManagement.SceneManager.Pousar(this);
        }

        public Transform transform { get { Usar(); return lugar; } }
        public GameObject gameObject => this;
        public SceneManagement.Scene scene => new SceneManagement.Scene(lugar.root.gameObject.cena);
        public int layer { get; set; }
        public bool activeSelf => ativo;
        public bool activeInHierarchy => ativo && (lugar.parent is null || lugar.parent.gameObject.activeInHierarchy);

        public void SetActive(bool sim)
        {
            Usar();
            if (desligando)
                throw new UnityException($"GameObject is already being activated or deactivated: {name}");
            if (ativo == sim)
                return;
            ativo = sim;
            if (sim)
            {
                if (activeInHierarchy)
                    Ligar();
                return;
            }
            desligando = true;
            foreach (var c in GetComponentsInChildren<MonoBehaviour>(true).Where(c => c.ligado))
                c.Ligar(false);
            desligando = false;
        }

        /// <summary>Acorda quem pediu para vir antes; entre os outros a Unity não promete ordem, e aqui vem o último primeiro.</summary>
        internal void Ligar()
        {
            foreach (var c in GetComponentsInChildren<MonoBehaviour>(false).Reverse().OrderBy(c => c.Vez).ToArray())
                if (c.gameObject.activeInHierarchy)          // quem acordou antes pode ter desligado este
                    c.Ligar(true);
        }

        public T AddComponent<T>() where T : Component => (T)Por(typeof(T));

        internal Component Por(Type tipo)
        {
            Usar();
            if (tipo == typeof(RectTransform))
            {
                VirarRect();
                return lugar;
            }
            foreach (RequireComponent r in tipo.GetCustomAttributes(typeof(RequireComponent), true))
                if (r.m_Type0 == typeof(RectTransform))
                    VirarRect();
                else if (!pecas.Any(r.m_Type0.IsInstanceOfType))
                    Por(r.m_Type0);
            if (typeof(LODGroup).IsAssignableFrom(tipo) && pecas.Any(tipo.IsInstanceOfType))
                throw new UnityException($"{name} já tem {tipo.Name}");
            var c = (Component)Activator.CreateInstance(tipo, true);
            c.gameObject = this;
            pecas.Add(c);
            if (c is MonoBehaviour m && activeInHierarchy && !Montagem.fora)
                m.Ligar(true);
            return c;
        }

        /// <summary>Um componente de texto troca o Transform por um RectTransform: quem guardou o antigo ficou com um objeto morto.</summary>
        void VirarRect()
        {
            if (lugar is RectTransform)
                return;
            var novo = new RectTransform { gameObject = this };
            novo.Herdar(lugar);
            pecas[0] = novo;
            lugar.morto = true;
            lugar = novo;
        }

        internal void Tirar(Component c) => pecas.Remove(c);

        internal void Apagar()
        {
            foreach (var m in GetComponentsInChildren<MonoBehaviour>(true).Where(m => m.ligado))
                m.Ligar(false);
            foreach (var filho in lugar.filhos.ToArray())
                DestroyImmediate(filho.gameObject);
            lugar.Soltar();
            cena?.raizes.Remove(this);
            foreach (var c in pecas)
                c.morto = true;
        }

        public T GetComponent<T>() where T : class { Usar(); return pecas.OfType<T>().FirstOrDefault(); }
        public bool TryGetComponent<T>(out T c) where T : class => (c = GetComponent<T>()) != null;
        public T[] GetComponents<T>() => pecas.OfType<T>().ToArray();
        public T[] GetComponentsInChildren<T>(bool includeInactive) => Todos(includeInactive).SelectMany(g => g.pecas.OfType<T>()).ToArray();
        public T GetComponentInChildren<T>(bool includeInactive) where T : class => GetComponentsInChildren<T>(includeInactive).FirstOrDefault();

        IEnumerable<GameObject> Todos(bool inativos)
        {
            Usar();
            if (inativos || ativo)
                return new[] { this }.Concat(lugar.filhos.SelectMany(f => f.gameObject.Todos(inativos)));
            return Array.Empty<GameObject>();
        }

        internal GameObject Copia(Transform pai)
        {
            var par = new Dictionary<Object, Object>();
            var nova = Copia(par);
            foreach (var c in par.Values.OfType<Component>().ToArray())
                foreach (var campo in Campos(c.GetType()))
                    campo.SetValue(c, Trocar(campo.GetValue(c), par));
            nova.lugar.SetParent(pai, false);
            return nova;
        }

        GameObject Copia(Dictionary<Object, Object> par)
        {
            var g = new GameObject(name) { layer = layer, ativo = ativo, estatico = estatico };
            par[this] = g;
            foreach (var c in pecas)
            {
                if (c is RectTransform)
                    g.VirarRect();
                Component d = g.lugar;
                if (c is Transform t)
                    g.lugar.Copiar(t);
                else
                {
                    g.pecas.Add(d = (Component)Activator.CreateInstance(c.GetType(), true));
                    d.gameObject = g;
                    foreach (var campo in Campos(c.GetType()))
                        campo.SetValue(d, campo.GetValue(c));
                }
                par[c] = d;
            }
            foreach (var filho in lugar.filhos)
                filho.gameObject.Copia(par).lugar.SetParent(g.lugar, false);
            return g;
        }

        static readonly Dictionary<Type, FieldInfo[]> campos = new Dictionary<Type, FieldInfo[]>();

        /// <summary>Os campos que a cópia leva: os do componente, e não o dono nem o que só existe com o jogo andando.</summary>
        static FieldInfo[] Campos(Type tipo)
        {
            if (campos.TryGetValue(tipo, out var c))
                return c;
            var fora = new List<FieldInfo>();
            for (var t = tipo; t != typeof(Component); t = t.BaseType)
                if (t != typeof(MonoBehaviour) && !typeof(Transform).IsAssignableFrom(t))
                    fora.AddRange(t.GetFields(BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.DeclaredOnly).Where(f => !f.IsInitOnly));
            return campos[tipo] = typeof(Transform).IsAssignableFrom(tipo) ? Array.Empty<FieldInfo>() : fora.ToArray();
        }

        static object Trocar(object valor, Dictionary<Object, Object> par)
        {
            if (valor is Object o && !(o is null) && par.TryGetValue(o, out var outro))
                return outro;
            if (valor is LOD[] niveis)
                return niveis.Select(n => new LOD(n.screenRelativeTransitionHeight, (Renderer[])Trocar(n.renderers, par))).ToArray();
            if (valor is Array lista && typeof(Object).IsAssignableFrom(lista.GetType().GetElementType()))
            {
                var nova = (Array)lista.Clone();
                for (int i = 0; i < nova.Length; i++)
                    nova.SetValue(Trocar(nova.GetValue(i), par), i);
                return nova;
            }
            return valor;
        }

        public static GameObject CreatePrimitive(PrimitiveType tipo)
        {
            var g = new GameObject(tipo.ToString());
            float lado = tipo == PrimitiveType.Plane ? 10f : 1f;
            var malha = new Mesh { name = tipo.ToString(), bounds = new Bounds(Vector3.zero, new Vector3(lado, tipo == PrimitiveType.Plane ? 0f : 1f, lado)), indices = new uint[] { 600 } };
            g.AddComponent<MeshFilter>().sharedMesh = malha;
            g.AddComponent<MeshRenderer>();
            g.AddComponent<MeshCollider>().sharedMesh = malha;
            return g;
        }
    }

    /// <summary>Ligado enquanto o editor monta um modelo: o que nasce aí é arquivo, e não cena.</summary>
    static class Montagem { public static bool fora; }

    public class Component : Object
    {
        GameObject dono;
        public GameObject gameObject { get { Usar(); return dono; } internal set => dono = value; }
        public new string name { get => gameObject.name; set => gameObject.name = value; }
        public Transform transform => gameObject.transform;
        public T GetComponent<T>() where T : class => gameObject.GetComponent<T>();
        public bool TryGetComponent<T>(out T c) where T : class => gameObject.TryGetComponent(out c);
        public T[] GetComponentsInChildren<T>(bool includeInactive) => gameObject.GetComponentsInChildren<T>(includeInactive);
    }

    public class Transform : Component
    {
        internal readonly List<Transform> filhos = new List<Transform>();
        Transform pai;
        Vector3 pos, escala = Vector3.one;
        Quaternion giro = Quaternion.identity;

        /// <summary>O lugar em relação ao pai: num RectTransform, sai das âncoras.</summary>
        internal virtual Vector3 Onde { get => pos; set => pos = value; }
        internal virtual Vector3 Escala => escala;

        public Transform parent => pai;
        public Transform root => pai is null ? this : pai.root;
        public int childCount => filhos.Count;
        public Transform GetChild(int i) => filhos[i];
        public Transform Find(string nome) => filhos.FirstOrDefault(f => f.name == nome);

        public Vector3 localPosition { get { Usar(); return Onde; } set { Usar(); Onde = value; } }
        public Quaternion localRotation { get { Usar(); return giro; } set { Usar(); giro = value; } }
        public Vector3 localScale { get { Usar(); return Escala; } set { Usar(); escala = value; } }
        public Vector3 lossyScale => pai is null ? Escala : Vector3.Scale(pai.lossyScale, Escala);
        public Vector3 position { get => pai is null ? Onde : pai.localToWorldMatrix.MultiplyPoint3x4(Onde); set { Usar(); Onde = pai is null ? value : pai.worldToLocalMatrix.MultiplyPoint3x4(value); } }
        public Quaternion rotation { get => pai is null ? giro : pai.rotation * giro; set { Usar(); giro = pai is null ? value : Quaternion.Inverse(pai.rotation) * value; } }
        public Vector3 eulerAngles => rotation.eulerAngles;
        public Vector3 forward => rotation * Vector3.forward;
        public Matrix4x4 localToWorldMatrix { get { Usar(); var eu = Matrix4x4.TRS(Onde, giro, Escala); return pai is null ? eu : pai.localToWorldMatrix * eu; } }
        public Matrix4x4 worldToLocalMatrix => localToWorldMatrix.inverse;

        public void SetPositionAndRotation(Vector3 p, Quaternion q) { position = p; rotation = q; }
        public void SetLocalPositionAndRotation(Vector3 p, Quaternion q) { localPosition = p; localRotation = q; }
        public void LookAt(Vector3 onde) => rotation = Quaternion.LookRotation(onde - position);

        public void SetParent(Transform novo, bool worldPositionStays = true)
        {
            Usar();
            var (p, q) = (position, rotation);
            var topo = this;
            while (topo.pai != null)
                topo = topo.pai;
            var cena = topo.gameObject.cena;
            Soltar();
            gameObject.cena?.raizes.Remove(gameObject);
            gameObject.cena = null;
            pai = novo;
            if (!(novo is null))
            {
                novo.Usar();
                novo.filhos.Add(this);
            }
            else if (cena != null)
                (gameObject.cena = cena).raizes.Add(gameObject);
            if (worldPositionStays)
                SetPositionAndRotation(p, q);
        }

        internal void Soltar() { pai?.filhos.Remove(this); pai = null; }
        internal virtual void Copiar(Transform de) => (pos, giro, escala) = (de.pos, de.giro, de.escala);

        internal void Herdar(Transform de)
        {
            Copiar(de);
            pai = de.pai;
            if (!(pai is null))
                pai.filhos[pai.filhos.IndexOf(de)] = this;
            foreach (var f in de.filhos)
            {
                f.pai = this;
                filhos.Add(f);
            }
        }
    }

    public class Behaviour : Component { public bool enabled { get; set; } = true; }

    public sealed class Coroutine { internal System.Collections.IEnumerator passos; }

    public class MonoBehaviour : Behaviour
    {
        internal static readonly HashSet<MonoBehaviour> ligados = new HashSet<MonoBehaviour>();
        static readonly Dictionary<(Type, string), MethodInfo> metodos = new Dictionary<(Type, string), MethodInfo>();
        internal bool ligado, comecou;
        internal readonly List<Stack<System.Collections.IEnumerator>> rotinas = new List<Stack<System.Collections.IEnumerator>>();

        public Coroutine StartCoroutine(System.Collections.IEnumerator passos)
        {
            rotinas.Add(new Stack<System.Collections.IEnumerator>(new[] { passos }));
            return new Coroutine { passos = passos };
        }

        internal MethodInfo Metodo(string nome)
        {
            if (metodos.TryGetValue((GetType(), nome), out var m))
                return m;
            for (var t = GetType(); m == null && t != typeof(MonoBehaviour); t = t.BaseType)
                m = t.GetMethod(nome, BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.DeclaredOnly, null, Type.EmptyTypes, null);
            return metodos[(GetType(), nome)] = m;
        }

        internal object Chamar(string nome) => Metodo(nome)?.Invoke(this, null);
        internal int Vez => ((DefaultExecutionOrder)Attribute.GetCustomAttribute(GetType(), typeof(DefaultExecutionOrder)))?.order ?? 0;

        /// <summary>Fora do jogo, só acorda quem pede com [ExecuteAlways].</summary>
        internal void Ligar(bool sim)
        {
            if (ligado == sim || !Application.isPlaying && !Attribute.IsDefined(GetType(), typeof(ExecuteAlways)))
                return;
            ligado = sim;
            if (sim)
                ligados.Add(this);
            else
                ligados.Remove(this);
            Chamar(sim ? "OnEnable" : "OnDisable");
        }
    }

    // --- o que se vê ---

    public sealed class Mesh : Object
    {
        internal uint[] indices = Array.Empty<uint>();        // quantos índices em cada pedaço
        public Bounds bounds { get; set; }
        public int subMeshCount => indices.Length;
        public uint GetIndexCount(int i) => indices[i];
    }

    public sealed class MeshFilter : Component { public Mesh sharedMesh { get; set; } }

    public class Renderer : Component
    {
        Material[] materiais = Array.Empty<Material>();
        public bool enabled { get; set; } = true;
        public bool isVisible => enabled;
        public bool receiveShadows { get; set; } = true;
        public Rendering.ShadowCastingMode shadowCastingMode { get; set; } = Rendering.ShadowCastingMode.On;
        public Material[] sharedMaterials { get => (Material[])materiais.Clone(); set => materiais = (Material[])value.Clone(); }      // é sempre uma cópia
        public Material sharedMaterial { get => materiais.FirstOrDefault(); set => materiais = new[] { value }; }
    }

    public sealed class MeshRenderer : Renderer { }
    public sealed class SkinnedMeshRenderer : Renderer { public Mesh sharedMesh { get; set; } public Transform[] bones { get; set; } }

    public class Collider : Component { }
    public sealed class MeshCollider : Collider { public Mesh sharedMesh { get; set; } public bool convex { get; set; } }
    public sealed class TerrainCollider : Collider { public TerrainData terrainData { get; set; } }

    public struct LOD
    {
        public float screenRelativeTransitionHeight;
        public Renderer[] renderers;
        public LOD(float altura, Renderer[] quem) { screenRelativeTransitionHeight = altura; renderers = quem; }
    }

    public sealed class LODGroup : Component
    {
        LOD[] niveis = Array.Empty<LOD>();
        public float size { get; set; } = 1f;
        public Vector3 localReferencePoint { get; set; }
        public LODFadeMode fadeMode { get; set; }
        public int lodCount => niveis.Length;
        public LOD[] GetLODs() => (LOD[])niveis.Clone();

        public void SetLODs(LOD[] novos)
        {
            for (int i = 1; i < novos.Length; i++)
                if (novos[i].screenRelativeTransitionHeight >= novos[i - 1].screenRelativeTransitionHeight)
                    throw new UnityException($"{name}: a altura do nível {i} tem de ser menor que a do anterior");
            niveis = (LOD[])novos.Clone();
        }

        public void RecalculateBounds()
        {
            Vector3 min = Vector3.positiveInfinity, max = Vector3.negativeInfinity;
            foreach (var r in niveis.SelectMany(n => n.renderers))
            {
                var malha = r is SkinnedMeshRenderer pele ? pele.sharedMesh : r.GetComponent<MeshFilter>().sharedMesh;
                var m = transform.worldToLocalMatrix * r.transform.localToWorldMatrix;
                for (int c = 0; c < 8; c++)
                {
                    var p = m.MultiplyPoint3x4(new Vector3((c & 1) == 0 ? malha.bounds.min.x : malha.bounds.max.x, (c & 2) == 0 ? malha.bounds.min.y : malha.bounds.max.y,
                        (c & 4) == 0 ? malha.bounds.min.z : malha.bounds.max.z));
                    (min, max) = (Vector3.Min(min, p), Vector3.Max(max, p));
                }
            }
            localReferencePoint = (min + max) * 0.5f;
            size = Mathf.Max(max.x - min.x, Mathf.Max(max.y - min.y, max.z - min.z));
        }
    }

    public sealed class Light : Behaviour
    {
        public Color color { get; set; } = Color.white;
        public float intensity { get; set; } = 1f;
        public LightShadows shadows { get; set; }
    }

    public sealed class Camera : Behaviour
    {
        public float fieldOfView { get; set; } = 60f;
        public float nearClipPlane { get; set; } = 0.3f;
        public float farClipPlane { get; set; } = 1000f;
        internal bool principal = true;                      // a câmera de uma cena nova já nasce com a etiqueta MainCamera
        public static Camera main => FindObjectsByType<Camera>().FirstOrDefault(c => c.principal && c.enabled);
    }

    public sealed class AudioClip : Object { }

    // --- movimento ---

    public struct HumanLimit { public bool useDefaultValues { get; set; } }
    public struct HumanBone { public string boneName { get; set; } public string humanName { get; set; } public HumanLimit limit; }
    public struct SkeletonBone { public string name { get; set; } }
    public struct HumanDescription { public HumanBone[] human; public SkeletonBone[] skeleton; }

    public sealed class Avatar : Object
    {
        public bool isValid { get; internal set; }
        public bool isHuman { get; internal set; }
        public HumanDescription humanDescription { get; internal set; }
    }

    public class Motion : Object
    {
        public bool isLooping { get; internal set; }
        public bool isHumanMotion { get; internal set; }
    }

    public sealed class AnimationClip : Motion { public float length { get; internal set; } }

    // --- sombreador, material e textura ---

    /// <summary>Lido do próprio arquivo .shader: assim o ensaio sabe que propriedade, chave e passe existem.</summary>
    public sealed class Shader : Object
    {
        internal static readonly Dictionary<string, Shader> todos = new Dictionary<string, Shader>();
        internal static readonly Dictionary<string, float> globais = new Dictionary<string, float>();
        static readonly List<string> nomes = new List<string>();
        internal readonly Dictionary<string, string> propriedades = new Dictionary<string, string>();       // nome → tipo no arquivo
        internal readonly HashSet<string> chaves = new HashSet<string>(), passes = new HashSet<string>();

        public int maximumLOD { get; set; } = -1;
        public static Shader Find(string nome) => todos.TryGetValue(nome, out var s) ? s : null;
        public static int PropertyToID(string nome) { if (!nomes.Contains(nome)) nomes.Add(nome); return nomes.IndexOf(nome); }
        public static void SetGlobalFloat(int id, float valor) => globais[nomes[id]] = valor;
    }

    public sealed class Material : Object
    {
        internal readonly Dictionary<string, object> valores = new Dictionary<string, object>();
        internal readonly HashSet<string> chaves = new HashSet<string>(), passesDesligados = new HashSet<string>();
        internal readonly Dictionary<string, string> etiquetas = new Dictionary<string, string>();
        internal int mudancas, gravadas = -1;                // o que mudou depois da última gravação se perde ao fechar a Unity
        Shader sombreador;

        public Material(Shader s) { sombreador = s ?? throw new ArgumentNullException(nameof(s)); }
        public Material(Material de) { CopyPropertiesFromMaterial(de); }

        public Shader shader { get => sombreador; set { sombreador = value; mudancas++; } }
        public int renderQueue { get; set; } = -1;
        public bool enableInstancing { get; set; }

        void Por(string nome, object valor, params string[] tipos)
        {
            if (!sombreador.propriedades.TryGetValue(nome, out string tipo) || !tipos.Contains(tipo))
                throw new UnityException($"{name}: o sombreador {sombreador.name} não tem {nome} como {tipos[0]}");
            valores[nome] = valor;
            mudancas++;
        }

        public void SetFloat(string nome, float valor) => Por(nome, valor, "Float", "Range");
        public void SetColor(string nome, Color cor) => Por(nome, cor, "Color");
        public void SetTexture(string nome, Texture t) => Por(nome, t, "2D");
        public float GetFloat(string nome) { SaberDe(nome); return valores.TryGetValue(nome, out object v) ? (float)v : 0f; }
        public Color GetColor(string nome) { SaberDe(nome); return valores.TryGetValue(nome, out object v) ? (Color)v : Color.white; }
        public Texture GetTexture(string nome) { SaberDe(nome); return valores.TryGetValue(nome, out object v) ? (Texture)v : null; }

        void SaberDe(string nome)
        {
            if (!sombreador.propriedades.ContainsKey(nome))
                throw new UnityException($"{name}: o sombreador {sombreador.name} não tem {nome}");
        }

        public void EnableKeyword(string chave)
        {
            if (!sombreador.chaves.Contains(chave))
                throw new UnityException($"{name}: nenhum passe de {sombreador.name} tem a chave {chave}");
            mudancas += chaves.Add(chave) ? 1 : 0;
        }

        public void DisableKeyword(string chave) => mudancas += chaves.Remove(chave) ? 1 : 0;
        public bool IsKeywordEnabled(string chave) => chaves.Contains(chave);
        public void SetOverrideTag(string nome, string valor) { etiquetas[nome] = valor; mudancas++; }

        public void SetShaderPassEnabled(string passe, bool ligado)
        {
            if (!sombreador.passes.Contains(passe))
                throw new UnityException($"{name}: nenhum passe de {sombreador.name} tem LightMode = {passe}");
            mudancas += (ligado ? passesDesligados.Remove(passe) : passesDesligados.Add(passe)) ? 1 : 0;
        }

        public void CopyPropertiesFromMaterial(Material de)
        {
            sombreador = de.sombreador;
            valores.Clear();
            foreach (var v in de.valores)
                valores[v.Key] = v.Value;
            chaves.Clear();
            chaves.UnionWith(de.chaves);
            passesDesligados.Clear();
            passesDesligados.UnionWith(de.passesDesligados);
            (renderQueue, enableInstancing) = (de.renderQueue, de.enableInstancing);
            mudancas++;
        }
    }

    public class Texture : Object { public int width { get; internal set; } public int height { get; internal set; } }

    public sealed class Texture2D : Texture
    {
        internal Color32[] pontos;                            // de baixo para cima, como na Unity

        public Texture2D(int largura, int altura, TextureFormat formato, bool reducoes) { (width, height) = (largura, altura); pontos = new Color32[largura * altura]; }

        public Color32[] GetPixels32() => (Color32[])pontos.Clone();
        public void Apply() { }

        public void SetPixels(Color[] cores)
        {
            if (cores.Length != width * height)
                throw new UnityException($"SetPixels com {cores.Length} cores numa imagem de {width} por {height}");
            byte B(float v) => (byte)Mathf.RoundToInt(Mathf.Clamp01(v) * 255f);
            pontos = cores.Select(c => new Color32 { r = B(c.r), g = B(c.g), b = B(c.b), a = B(c.a) }).ToArray();
        }
    }

    public static class ImageConversion
    {
        static readonly byte[] PNG = { 137, 80, 78, 71, 13, 10, 26, 10 };

        static int Inteiro(byte[] b, int i) => b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3];

        internal static (int largura, int altura) Medida(byte[] dados) => (Inteiro(dados, 16), Inteiro(dados, 20));

        /// <summary>PNG de 8 bits, com ou sem alfa.</summary>
        public static bool LoadImage(this Texture2D t, byte[] dados)
        {
            if (!dados.Take(8).SequenceEqual(PNG) || dados[24] != 8 || dados[25] != 6 && dados[25] != 2 || dados[28] != 0)
                return false;
            var (largura, altura) = Medida(dados);
            int canais = dados[25] == 6 ? 4 : 3, passo = largura * canais;
            using var tudo = new MemoryStream();
            for (int i = 8; i < dados.Length; i += Inteiro(dados, i) + 12)
                if (System.Text.Encoding.ASCII.GetString(dados, i + 4, 4) == "IDAT")
                    tudo.Write(dados, i + 8, Inteiro(dados, i));
            tudo.Position = 2;                               // os dois primeiros bytes são do zlib
            using var aberto = new MemoryStream();
            using (var solto = new DeflateStream(tudo, CompressionMode.Decompress))
                solto.CopyTo(aberto);
            byte[] cru = aberto.ToArray(), antes = new byte[passo], linha = new byte[passo];
            var pontos = new Color32[largura * altura];
            for (int y = 0, onde = 0; y < altura; y++)
            {
                int filtro = cru[onde++];
                for (int x = 0; x < passo; x++)
                {
                    int a = x >= canais ? linha[x - canais] : 0, b = antes[x], c = x >= canais ? antes[x - canais] : 0, p = a + b - c;
                    int pa = Math.Abs(p - a), pb = Math.Abs(p - b), pc = Math.Abs(p - c);
                    int soma = filtro switch { 0 => 0, 1 => a, 2 => b, 3 => (a + b) / 2, _ => pa <= pb && pa <= pc ? a : pb <= pc ? b : c };
                    linha[x] = (byte)(cru[onde++] + soma);
                }
                for (int x = 0; x < largura; x++)
                    pontos[(altura - 1 - y) * largura + x] = new Color32
                    {
                        r = linha[x * canais], g = linha[x * canais + 1], b = linha[x * canais + 2], a = canais == 4 ? linha[x * canais + 3] : (byte)255,
                    };
                (antes, linha) = (linha, antes);
            }
            (t.width, t.height, t.pontos) = (largura, altura, pontos);
            return true;
        }

        public static byte[] EncodeToPNG(this Texture2D t)
        {
            var cru = new byte[(t.width * 4 + 1) * t.height];
            for (int y = 0, i = 0; y < t.height; y++)
            {
                cru[i++] = 0;
                for (int x = 0; x < t.width; x++)
                {
                    var p = t.pontos[(t.height - 1 - y) * t.width + x];
                    (cru[i], cru[i + 1], cru[i + 2], cru[i + 3]) = (p.r, p.g, p.b, p.a);
                    i += 4;
                }
            }
            uint a = 1, b = 0;
            foreach (byte v in cru)
                b = (b + (a = (a + v) % 65521)) % 65521;
            using var z = new MemoryStream();
            z.Write(new byte[] { 0x78, 0x9C }, 0, 2);
            using (var curto = new DeflateStream(z, CompressionLevel.Optimal, true))
                curto.Write(cru, 0, cru.Length);
            z.Write(Ordem(b << 16 | a), 0, 4);
            return PNG.Concat(Bloco("IHDR", Ordem((uint)t.width).Concat(Ordem((uint)t.height)).Concat(new byte[] { 8, 6, 0, 0, 0 }).ToArray()))
                .Concat(Bloco("IDAT", z.ToArray())).Concat(Bloco("IEND", Array.Empty<byte>())).ToArray();
        }

        static byte[] Ordem(uint v) => new[] { (byte)(v >> 24), (byte)(v >> 16), (byte)(v >> 8), (byte)v };

        static byte[] Bloco(string nome, byte[] dados)
        {
            var corpo = System.Text.Encoding.ASCII.GetBytes(nome).Concat(dados).ToArray();
            uint crc = 0xFFFFFFFF;
            foreach (byte v in corpo)
            {
                crc ^= v;
                for (int k = 0; k < 8; k++)
                    crc = (crc & 1) != 0 ? crc >> 1 ^ 0xEDB88320 : crc >> 1;
            }
            return Ordem((uint)dados.Length).Concat(corpo).Concat(Ordem(~crc)).ToArray();
        }
    }

    // --- terreno ---

    public sealed class TerrainLayer : Object
    {
        public Texture2D diffuseTexture { get; set; }
        public Vector2 tileSize { get; set; }
        public float metallic { get; set; }
        public float smoothness { get; set; }
    }

    public sealed class TerrainData : Object
    {
        int lado = 33, pintura = 512;
        TerrainLayer[] camadas = Array.Empty<TerrainLayer>();
        internal float[,] alturas = new float[33, 33];
        internal float[,,] quanto;
        internal bool[,] inteiro;
        internal int mudancas, gravadas = -1;

        public int heightmapResolution
        {
            get => lado;
            set
            {
                if (value < 33 || value > 4097 || (value - 1 & value - 2) != 0)
                    throw new UnityException($"heightmapResolution = {value}: tem de ser uma potência de dois mais um");
                size = Vector3.Scale(size, new Vector3((value - 1f) / (lado - 1f), 1f, (value - 1f) / (lado - 1f)));       // por isso o tamanho vem depois
                (lado, alturas, inteiro) = (value, new float[value, value], null);
                mudancas++;
            }
        }

        public Vector3 size { get; set; } = new Vector3(32f, 600f, 32f);
        public int holesResolution => lado - 1;
        public int alphamapResolution { get => pintura; set { pintura = value; quanto = null; mudancas++; } }
        public int baseMapResolution { get; set; }
        public TerrainLayer[] terrainLayers { get => camadas; set { camadas = value; quanto = null; mudancas++; } }
        public Texture2D[] alphamapTextures { get; private set; } = Array.Empty<Texture2D>();

        static void Cabe(string oque, int tem, int devia) { if (tem != devia) throw new UnityException($"{oque}: a tabela tem {tem}, e devia ter {devia}"); }

        public void SetHeights(int x, int y, float[,] novas)
        {
            Cabe("SetHeights", novas.GetLength(0), lado);
            Cabe("SetHeights", novas.GetLength(1), lado);
            alturas = novas;
            mudancas++;
        }

        public void SetAlphamaps(int x, int y, float[,,] novas)
        {
            Cabe("SetAlphamaps", novas.GetLength(0), pintura);
            Cabe("SetAlphamaps", novas.GetLength(1), pintura);
            Cabe("SetAlphamaps (camadas)", novas.GetLength(2), camadas.Length);
            quanto = novas;
            alphamapTextures = Enumerable.Range(0, (camadas.Length + 3) / 4).Select(i => new Texture2D(pintura, pintura, TextureFormat.RGBA32, true) { name = "SplatAlpha " + i }).ToArray();
            mudancas++;
        }

        public void SetHoles(int x, int y, bool[,] novos)
        {
            Cabe("SetHoles", novos.GetLength(0), lado - 1);
            Cabe("SetHoles", novos.GetLength(1), lado - 1);
            inteiro = novos;
            mudancas++;
        }
    }

    public sealed class Terrain : Behaviour
    {
        public TerrainData terrainData { get; set; }
        public Material materialTemplate { get; set; }
        public bool drawInstanced { get; set; }
        public bool drawTreesAndFoliage { get; set; } = true;
        public bool allowAutoConnect { get; set; }
        public float heightmapPixelError { get; set; } = 5f;
        public float basemapDistance { get; set; } = 1000f;
        public Rendering.ShadowCastingMode shadowCastingMode { get; set; }
        public static void SetConnectivityDirty() { }

        public static GameObject CreateTerrainGameObject(TerrainData dados)
        {
            var g = new GameObject("Terrain");
            g.AddComponent<Terrain>().terrainData = dados;
            g.AddComponent<TerrainCollider>().terrainData = dados;
            return g;
        }
    }
}
