// Imitação da Unity para o ensaio (ver Matematica.cs): o aplicativo, o relógio, as cenas, a qualidade e os contadores.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;

namespace UnityEngine
{
    public enum RuntimePlatform { LinuxEditor = 16, LinuxPlayer = 13, Android = 11 }
    public enum ColorSpace { Gamma = 0, Linear = 1 }

    public static class Debug
    {
        internal static readonly List<string> avisos = new List<string>(), erros = new List<string>();
        internal static bool mostrar;
        public static bool isDebugBuild => true;
        public static void Log(object o) { if (mostrar) Console.WriteLine("    " + o); }
        public static void LogWarning(object o) { avisos.Add(o.ToString()); Log(o); }
        public static void LogError(object o) => LogError(o, null);
        public static void LogError(object o, Object quem) { erros.Add(o.ToString()); Log(o); }
    }

    public static class Application
    {
        public delegate void LowMemoryCallback();
        public static event LowMemoryCallback lowMemory;
        internal static void FaltouMemoria() => lowMemory?.Invoke();

        internal static bool celular, saiu;
        public static bool isPlaying { get; internal set; }
        public static bool isBatchMode { get; internal set; } = true;
        public static bool isEditor => !celular;
        public static bool isMobilePlatform => celular;
        public static RuntimePlatform platform => celular ? RuntimePlatform.Android : RuntimePlatform.LinuxEditor;
        public static string persistentDataPath => Path.GetFullPath("dados_do_jogo");
        public static string version => "0.1";
        public static string unityVersion => "6000.7.0f1 (ensaio)";
        public static int targetFrameRate { get; set; } = -1;
        public static void Quit() => saiu = true;
    }

    /// <summary>O pouco do Java que se usa: o pedido que abriu o jogo.</summary>
    public sealed class AndroidJavaObject : IDisposable
    {
        internal string nome;
        public T Call<T>(string metodo, params object[] a) => (T)(metodo switch
        {
            "getIntent" when nome == "atividade" => new AndroidJavaObject { nome = "pedido" },
            "getStringExtra" when nome == "pedido" => Android.AndroidApplication.extras.TryGetValue((string)a[0], out var texto) ? texto : (object)null,
            _ => throw new Exception($"AndroidJavaException: java.lang.NoSuchMethodError: {nome}.{metodo}"),
        });
        public void Dispose() { if (nome == "atividade") throw new Exception("a atividade é da Unity: não se descarta"); }
    }

    public static class Time
    {
        public static float unscaledTime { get; internal set; }
        public static float unscaledDeltaTime { get; internal set; }
        public static float realtimeSinceStartup => unscaledTime;
        public static int frameCount { get; internal set; }
    }

    public class YieldInstruction { }

    public class AsyncOperation : YieldInstruction
    {
        Action<AsyncOperation> avisar;
        public bool isDone { get; private set; }
        public event Action<AsyncOperation> completed { add { if (isDone) value(this); else avisar += value; } remove => avisar -= value; }
        internal void Terminar() { isDone = true; avisar?.Invoke(this); }
    }

    /// <summary>O jogo andando: um quadro por chamada, com as cenas chegando alguns quadros depois de pedidas.</summary>
    static class Relogio
    {
        static readonly List<(int quando, Action oque)> fila = new List<(int, Action)>();
        static int quadro;
        public static int espera = 6;                        // quadros entre pedir uma cena e ela chegar
        public static float quadroMs = 1000f / 60f;

        public static void Depois(Action oque) => fila.Add((quadro + espera, oque));

        public static void Comecar()
        {
            Application.isPlaying = true;
            foreach (var raiz in SceneManagement.SceneManager.abertas.SelectMany(c => c.raizes).ToArray())
                raiz.Ligar();
        }

        public static void Parar()
        {
            foreach (var m in MonoBehaviour.ligados.ToArray())
                m.Ligar(false);
            fila.Clear();
            Application.isPlaying = false;
        }

        public static void Quadro()
        {
            Time.frameCount = ++quadro;
            Time.unscaledDeltaTime = quadroMs / 1000f;
            Time.unscaledTime += Time.unscaledDeltaTime;
            foreach (var (_, oque) in fila.Where(f => f.quando <= quadro).ToArray())
                oque();
            fila.RemoveAll(f => f.quando <= quadro);
            foreach (var m in MonoBehaviour.ligados.Where(m => !m.comecou).ToArray())
            {
                m.comecou = true;
                if (m.Chamar("Start") is IEnumerator passos)
                    m.StartCoroutine(passos);
            }
            foreach (var m in MonoBehaviour.ligados.Where(m => m.enabled && m.Metodo("Update") != null).OrderBy(m => m.Vez).ToArray())
                if (m.ligado)
                    m.Chamar("Update");
            foreach (var m in MonoBehaviour.ligados.Where(m => m.rotinas.Count > 0).ToArray())
                foreach (var rotina in m.rotinas.ToArray())
                    if (!Andar(rotina))
                        m.rotinas.Remove(rotina);
        }

        /// <summary>Uma rotina que devolve outra espera a outra acabar; no mesmo quadro em que acaba, a de cima segue.</summary>
        static bool Andar(Stack<IEnumerator> rotina)
        {
            while (rotina.Count > 0)
            {
                if (!rotina.Peek().MoveNext())
                    rotina.Pop();
                else if (rotina.Peek().Current is IEnumerator dentro)
                    rotina.Push(dentro);
                else
                    return true;
            }
            return false;
        }
    }

    public static class Resources
    {
        internal static readonly Dictionary<string, Object> tudo = new Dictionary<string, Object>();
        internal static int limpezas;
        public static T Load<T>(string onde) where T : Object => tudo.TryGetValue(onde, out var o) ? o as T : null;
        public static AsyncOperation UnloadUnusedAssets() { limpezas++; return new AsyncOperation(); }
    }

    public static class QualitySettings
    {
        internal static string[] nomes = { "Mobile", "PC" };
        static int nivel;
        public static event Action<int, int> activeQualityLevelChanged;
        public static string[] names => nomes;
        public static int count => nomes.Length;
        public static int vSyncCount { get; set; }
        public static int GetQualityLevel() => nivel;
        public static void SetQualityLevel(int novo) { int antes = nivel; nivel = novo; activeQualityLevelChanged?.Invoke(antes, novo); }
    }

    public struct RefreshRate { public uint numerator, denominator; public double value => (double)numerator / denominator; }
    public struct Resolution { public RefreshRate refreshRateRatio => new RefreshRate { numerator = 60, denominator = 1 }; }
    public enum ScreenOrientation { Portrait = 1, PortraitUpsideDown = 2, LandscapeLeft = 3, LandscapeRight = 4, AutoRotation = 5 }

    public static class Screen
    {
        internal static (int, int) tela = (1920, 1080);
        internal static Rect? livre;                         // o que sobra sem furo de câmera nem canto redondo
        public static int width => tela.Item1;
        public static int height => tela.Item2;
        public static Rect safeArea => livre ?? new Rect(0f, 0f, width, height);
        public static ScreenOrientation orientation { get; set; } = ScreenOrientation.LandscapeLeft;
        public static Resolution currentResolution => default;
    }
    public static class GUI { public static void Label(Rect onde, string texto) { } }
    public static class GUIUtility { public static string systemCopyBuffer { get; set; } = ""; }
    public sealed class GUILayoutOption { }
    public static class GUILayout { public static bool Button(string texto, params GUILayoutOption[] ajustes) => false; }

    public static class SystemInfo
    {
        public static string operatingSystem => "Linux (ensaio)";
        public static string processorType => "processador de mentira";
        public static int processorCount => 8;
        public static int systemMemorySize => 16000;
        public static string deviceModel => "aparelho de mentira";
        public static string graphicsDeviceName => "llvmpipe (ensaio)";
        public static string graphicsDeviceVersion => "Vulkan 1.3";
        public static Rendering.GraphicsDeviceType graphicsDeviceType => Rendering.GraphicsDeviceType.Vulkan;
    }

    /// <summary>Como a de verdade: só campos públicos de classes marcadas com [Serializable], na ordem em que foram escritos.</summary>
    public static class JsonUtility
    {
        public static string ToJson(object o, bool bonito)
        {
            var fora = new StringBuilder();
            Escrever(fora, o, o.GetType(), bonito ? "\n" : "");
            return fora.ToString();
        }

        static void Escrever(StringBuilder s, object o, Type tipo, string linha)
        {
            string dentro = linha == "" ? "" : linha + "    ";
            if (tipo == typeof(string))
                s.Append('"').Append(((string)o ?? "").Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\n", "\\n")).Append('"');
            else if (tipo == typeof(bool))
                s.Append((bool)o ? "true" : "false");
            else if (tipo.IsPrimitive)
                s.Append(Convert.ToString(o, CultureInfo.InvariantCulture));
            else if (tipo.IsArray)
            {
                s.Append('[');
                int i = 0;
                foreach (object um in (Array)o ?? Array.CreateInstance(tipo.GetElementType(), 0))
                {
                    s.Append(i++ > 0 ? "," : "").Append(dentro);
                    Escrever(s, um, tipo.GetElementType(), dentro);
                }
                s.Append(linha).Append(']');
            }
            else
            {
                if (!tipo.IsSerializable)
                    throw new UnityException($"{tipo.Name} não tem [Serializable]: sairia vazio no JSON");
                o ??= Activator.CreateInstance(tipo);         // a Unity nunca grava null: grava o objeto vazio
                s.Append('{');
                int i = 0;
                foreach (var campo in tipo.GetFields(BindingFlags.Instance | BindingFlags.Public).Where(c => !c.IsInitOnly))
                {
                    s.Append(i++ > 0 ? "," : "").Append(dentro).Append('"').Append(campo.Name).Append("\": ");
                    Escrever(s, campo.GetValue(o), campo.FieldType, dentro);
                }
                s.Append(linha).Append('}');
            }
        }
    }

    public struct FrameTiming { public double cpuFrameTime, cpuMainThreadFrameTime, cpuRenderThreadFrameTime, gpuFrameTime; }

    public static class FrameTimingManager
    {
        public static void CaptureFrameTimings() { }

        public static uint GetLatestTimings(uint quantos, FrameTiming[] onde)
        {
            onde[0] = new FrameTiming { cpuFrameTime = 9.0, cpuMainThreadFrameTime = 6.0, cpuRenderThreadFrameTime = 3.0, gpuFrameTime = 8.0 };
            return 1;
        }
    }
}

namespace Unity.Profiling
{
    public readonly struct ProfilerCategory
    {
        readonly string nome;
        ProfilerCategory(string nome) { this.nome = nome; }
        public static ProfilerCategory Render => new ProfilerCategory("Render");
        public static ProfilerCategory Memory => new ProfilerCategory("Memory");
        public override string ToString() => nome;
    }

    public struct ProfilerRecorder : IDisposable
    {
        /// <summary>Os contadores que a documentação da Unity lista, com um valor qualquer.</summary>
        static readonly Dictionary<string, long> contadores = new Dictionary<string, long>
        {
            ["Render/Draw Calls Count"] = 420, ["Render/Triangles Count"] = 900000, ["Memory/System Used Memory"] = 800L << 20, ["Memory/Gfx Used Memory"] = 300L << 20,
        };

        string qual;
        internal static int abertos;
        public bool Valid => qual != null;
        public long LastValue => contadores[qual];

        public static ProfilerRecorder StartNew(ProfilerCategory categoria, string nome, int capacity = 1)
        {
            if (!contadores.ContainsKey($"{categoria}/{nome}"))
                throw new UnityEngine.UnityException($"não há contador {categoria}/{nome}");
            abertos++;
            return new ProfilerRecorder { qual = $"{categoria}/{nome}" };
        }

        public void Dispose() => abertos--;
    }
}

namespace UnityEngine.Pool
{
    public sealed class ObjectPool<T> where T : class
    {
        readonly Stack<T> parados = new Stack<T>();
        readonly Func<T> criar;
        readonly Action<T> aoSair, aoVoltar, aoApagar;
        readonly bool conferir;
        readonly int maximo;

        public ObjectPool(Func<T> createFunc, Action<T> actionOnGet = null, Action<T> actionOnRelease = null, Action<T> actionOnDestroy = null,
            bool collectionCheck = true, int defaultCapacity = 10, int maxSize = 10000) =>
            (criar, aoSair, aoVoltar, aoApagar, conferir, maximo) = (createFunc, actionOnGet, actionOnRelease, actionOnDestroy, collectionCheck, maxSize);

        public int CountInactive => parados.Count;

        public T Get()
        {
            var um = parados.Count > 0 ? parados.Pop() : criar();
            aoSair?.Invoke(um);
            return um;
        }

        public void Release(T um)
        {
            if (conferir && parados.Contains(um))
                throw new InvalidOperationException("devolvido duas vezes");
            aoVoltar?.Invoke(um);
            if (parados.Count < maximo)
                parados.Push(um);
            else
                aoApagar?.Invoke(um);
        }

        public void Clear()
        {
            foreach (var um in parados)
                aoApagar?.Invoke(um);
            parados.Clear();
        }
    }
}

namespace UnityEngine.Android
{
    public static class AndroidApplication
    {
        internal static readonly System.Collections.Generic.Dictionary<string, object> extras = new System.Collections.Generic.Dictionary<string, object>();
        public static AndroidJavaObject currentActivity =>
            Application.platform == RuntimePlatform.Android ? new AndroidJavaObject { nome = "atividade" } : throw new System.Exception("AndroidJavaException: fora do Android");
    }
}

namespace UnityEngine.SceneManagement
{
    public enum LoadSceneMode { Single, Additive }

    /// <summary>O que há numa cena aberta. O arquivo dela é este mesmo objeto, guardado em `gravadas`.</summary>
    sealed class Cena
    {
        public string nome = "", arquivo = "";
        public bool aberta = true;
        public readonly List<GameObject> raizes = new List<GameObject>();
    }

    public struct Scene
    {
        internal readonly Cena cena;
        internal Scene(Cena cena) { this.cena = cena; }
        public string name => cena.nome;
        public string path => cena.arquivo;
        public bool isLoaded => cena != null && cena.aberta;
        public bool IsValid() => cena != null;
        public GameObject[] GetRootGameObjects() => cena.raizes.ToArray();
    }

    public static class SceneManager
    {
        internal static readonly List<Cena> abertas = new List<Cena> { new Cena() };
        internal static readonly Dictionary<string, List<GameObject>> gravadas = new Dictionary<string, List<GameObject>>();      // arquivo → o que há nele
        internal static Cena ativa = abertas[0];
        internal static string[] naLista = Array.Empty<string>();             // as cenas que vão no jogo final
        internal static int carregando, maisCarregando;

        internal static void Pousar(GameObject g) { g.cena = ativa; ativa.raizes.Add(g); }

        public static void MoveGameObjectToScene(GameObject g, Scene cena)
        {
            if (g.lugar.parent != null)
                throw new UnityException($"{g.name} não está na raiz: só a raiz muda de cena");
            g.cena.raizes.Remove(g);
            g.cena = cena.cena;
            cena.cena.raizes.Add(g);
        }

        public static AsyncOperation LoadSceneAsync(string nome, LoadSceneMode modo)
        {
            string arquivo = naLista.FirstOrDefault(c => Path.GetFileNameWithoutExtension(c) == nome);
            if (arquivo == null)
            {
                Debug.LogError($"Scene '{nome}' couldn't be loaded because it has not been added to the active build profile");
                return null;
            }
            return Trazer(arquivo);
        }

        internal static AsyncOperation Trazer(string arquivo)
        {
            var pronta = new AsyncOperation();
            maisCarregando = Math.Max(maisCarregando, ++carregando);
            Relogio.Depois(() =>
            {
                carregando--;
                var cena = new Cena { nome = Path.GetFileNameWithoutExtension(arquivo), arquivo = arquivo };
                abertas.Add(cena);
                var antes = ativa;
                ativa = cena;
                foreach (var raiz in gravadas[arquivo])
                    raiz.Copia(null).Ligar();
                ativa = antes;
                foreach (var raiz in cena.raizes)
                    raiz.cena = cena;
                pronta.Terminar();
            });
            return pronta;
        }

        public static AsyncOperation UnloadSceneAsync(string nome)
        {
            var cena = abertas.FirstOrDefault(c => c.nome == nome);
            if (cena == null)
                return null;
            var pronta = new AsyncOperation();
            Relogio.Depois(() =>
            {
                foreach (var raiz in cena.raizes.ToArray())
                    Object.DestroyImmediate(raiz);
                cena.aberta = false;
                abertas.Remove(cena);
                pronta.Terminar();
            });
            return pronta;
        }
    }
}
