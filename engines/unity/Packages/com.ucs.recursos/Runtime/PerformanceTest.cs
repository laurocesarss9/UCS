using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using Unity.Profiling;
using UnityEngine;
using UnityEngine.Android;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace UCS
{
    /// <summary>
    /// A mesma volta de desempenho da base (`src/gameplay/benchmark.gd`): sete lugares, a mesma câmera e o mesmo relatório. O
    /// arquivo que sai daqui abre em `ucs desempenho`, e compara a Unity com o Godot lugar por lugar.
    ///
    /// Começa por `autoStart`, pelo menu do componente ou com `-teste-desempenho` na linha de comando; no Android, com
    /// `adb shell am start -n <pacote>/<atividade> -e unity -teste-desempenho`.
    /// </summary>
    public sealed class PerformanceTest : MonoBehaviour
    {
        [Serializable]
        public struct Take
        {
            public string id, title, weather;
            public float hour, seconds;
            public Vector3[] path;
            public Vector3 lookFrom, lookTo;
        }

        public const string Flag = "-teste-desempenho";
        const int Format = 1;
        const float Patience = 20f;                         // s a mais para o que ainda está carregando
        const float MB = 1048576f;

        /// <summary>Hora e clima de cada lugar, para o dia e a chuva do jogo, quando existirem.</summary>
        public static event Action<float, string> Staging;
        /// <summary>Quanta gente, quantos figurantes e quantos carros há em cena: quem os cria diz como contar.</summary>
        public static Func<int> People = () => 0, Extras = () => 0, Cars = () => 0;

        public bool autoStart;
        public float warmUp = 7f, fieldOfView = 72f;
        public Take[] takes = Array.Empty<Take>();
        [Tooltip("O ID de cada nível de qualidade na base: é por ele que o relatório acha a meta.")] public string[] profiles = Array.Empty<string>();
        public CellStreamer streamer;

        string notice;
        float opened = -1f;

        public bool Running { get; private set; }

        IEnumerator Start()
        {
            bool asked = Asked();
            while (streamer != null && streamer.PendingCount > 0)
                yield return null;
            opened = Time.realtimeSinceStartup;
            if (!asked && !autoStart)
                yield break;
            yield return Run();
            if (asked)
                Application.Quit();
        }

        static bool Asked()
        {
            if (Application.platform != RuntimePlatform.Android)
                return Environment.GetCommandLineArgs().Contains(Flag);
            // a Unity não garante que a linha de comando do Android chegue ao C#: lê direto do pedido que abriu o jogo
            using var intent = AndroidApplication.currentActivity.Call<AndroidJavaObject>("getIntent");
            return (intent.Call<string>("getStringExtra", "unity") ?? "").Contains(Flag);
        }

        [ContextMenu("Medir agora")]
        public void Begin()
        {
            if (!Running && Application.isPlaying)
                StartCoroutine(Run());
        }

        IEnumerator Run()
        {
            var view = Camera.main;
            if (view == null || takes.Length == 0)
            {
                Debug.LogError("[ucs] teste de desempenho sem câmera principal ou sem lugares: monte a cidade de novo");
                yield break;
            }
            Running = true;
            var guide = view.GetComponent<FlyCamera>();
            if (guide != null)
                guide.enabled = false;
            var (place, turn, angle) = (view.transform.position, view.transform.rotation, view.fieldOfView);
            int limit = Application.targetFrameRate, sync = QualitySettings.vSyncCount;
            QualitySettings.vSyncCount = 0;
            Application.targetFrameRate = Application.isMobilePlatform ? Mathf.RoundToInt(Refresh()) : -1;      // no celular, a tela é o teto
            view.fieldOfView = fieldOfView;
            var whole = new Samples();
            var done = new List<Scene>();
            using (var meter = new Meter())
                for (int i = 0; i < takes.Length; i++)
                {
                    notice = $"Medindo {i + 1} de {takes.Length}: {takes[i].title}";
                    yield return Film(view.transform, takes[i], meter, whole, done);
                }
            var report = new Report
            {
                formato = Format, quando = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ss", CultureInfo.InvariantCulture) + "Z",
                jogo = Application.version, engine = "Unity " + Application.unityVersion, aparelho = Device.Read(), ajuste = Setup.Read(profiles),
                abrir_s = opened, cenas = done.ToArray(), total = Digest(whole, new Scene { id = "total", nome = "a volta toda" }),
            };
            view.transform.SetPositionAndRotation(place, turn);
            view.fieldOfView = angle;
            QualitySettings.vSyncCount = sync;
            Application.targetFrameRate = limit;
            if (guide != null)
                guide.enabled = true;
            string text = JsonUtility.ToJson(report, true), file = Save(report, text);
            GUIUtility.systemCopyBuffer = text;
            notice = "Relatório copiado, e gravado em " + file;
            Debug.Log("[ucs] " + notice);
            Running = false;
        }

        IEnumerator Film(Transform view, Take take, Meter meter, Samples whole, List<Scene> done)
        {
            Staging?.Invoke(take.hour, take.weather);
            float began = Time.realtimeSinceStartup;
            Aim(view, take, 0f);
            if (streamer != null)
                streamer.Refresh();
            float waited = 0f;
            while (waited < warmUp || waited < warmUp + Patience && streamer != null && streamer.PendingCount > 0)
            {
                yield return null;
                waited += Time.unscaledDeltaTime;
            }
            float mounted = (Time.realtimeSinceStartup - began - Mathf.Min(waited, warmUp)) * 1000f;
            notice = null;                                  // letra na tela também custa quadro
            yield return null;
            var samples = new Samples();
            double cpu = Meter.CpuSeconds();
            for (float t = 0f; t < take.seconds;)
            {
                Aim(view, take, t / take.seconds);
                yield return null;
                t += Time.unscaledDeltaTime;
                meter.Read(samples, streamer);
            }
            double spent = Meter.CpuSeconds() - cpu;
            float seen = FindObjectsByType<Renderer>().Count(r => r.isVisible);
            samples.Count("objetos", seen, samples.frame.Count);
            whole.Add(samples);
            done.Add(Digest(samples, new Scene
            {
                id = take.id, nome = take.title, montar_ms = Round(Mathf.Max(0f, mounted), 1), memoria_mb = meter.MemoryMb, video_mb = meter.VideoMb,
                nucleos = cpu > 0.0 ? Round((float)(spent / Mathf.Max(0.001f, take.seconds)), 2) : 0f,
            }));
        }

        /// <summary>A câmera no ponto `k` (0 a 1) do caminho. Os pontos estão à mesma distância um do outro.</summary>
        static void Aim(Transform view, Take take, float k)
        {
            float at = Mathf.Clamp01(k) * (take.path.Length - 1);
            int i = Mathf.Min(Mathf.FloorToInt(at), Mathf.Max(0, take.path.Length - 2));
            view.position = take.path.Length < 2 ? take.path[0] : Vector3.Lerp(take.path[i], take.path[i + 1], at - i);
            view.LookAt(Vector3.Lerp(take.lookFrom, take.lookTo, k));
        }

        void OnGUI()
        {
            if (notice != null)
                GUI.Label(new Rect(24f, 24f, Screen.width - 48f, 80f), notice);
        }

        static string Save(Report report, string text)
        {
            string folder = Path.Combine(Application.persistentDataPath, "desempenho");
            string file = Path.Combine(folder, $"desempenho_{report.ajuste.perfil}_{report.quando.Substring(0, 19).Replace(":", "-")}.json");
            Directory.CreateDirectory(folder);
            File.WriteAllText(file, text);
            return file;
        }

        static float Refresh() => (float)Screen.currentResolution.refreshRateRatio.value;

        static float Round(float value, int places) => (float)Math.Round(value, places);

        // --- medir ---

        /// <summary>O que foi anotado, quadro a quadro.</summary>
        public sealed class Samples
        {
            public readonly List<float> frame = new List<float>(4096), logic = new List<float>(4096), draw = new List<float>(4096), gpu = new List<float>(4096);
            public readonly Dictionary<string, (double sum, double most)> counts = new Dictionary<string, (double, double)>();

            public void Count(string what, double value, int times = 1)
            {
                counts.TryGetValue(what, out var so);
                counts[what] = (so.sum + value * times, Math.Max(so.most, value));
            }

            public void Add(Samples other)
            {
                frame.AddRange(other.frame);
                logic.AddRange(other.logic);
                draw.AddRange(other.draw);
                gpu.AddRange(other.gpu);
                foreach (var c in other.counts)
                {
                    counts.TryGetValue(c.Key, out var so);
                    counts[c.Key] = (so.sum + c.Value.sum, Math.Max(so.most, c.Value.most));
                }
            }
        }

        /// <summary>Os contadores da própria Unity. Contador que o aparelho não tem fica em zero, e o leitor o ignora.</summary>
        sealed class Meter : IDisposable
        {
            readonly FrameTiming[] timing = new FrameTiming[1];
            readonly ProfilerRecorder draws = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Draw Calls Count"),
                triangles = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Triangles Count"),
                memory = ProfilerRecorder.StartNew(ProfilerCategory.Memory, "System Used Memory"),
                video = ProfilerRecorder.StartNew(ProfilerCategory.Memory, "Gfx Used Memory");

            public int MemoryMb => InMb(memory);
            public int VideoMb => InMb(video);

            static int InMb(ProfilerRecorder what) => what.Valid ? Mathf.RoundToInt(what.LastValue / MB) : 0;

            public void Read(Samples to, CellStreamer streamer)
            {
                FrameTimingManager.CaptureFrameTimings();
                bool timed = FrameTimingManager.GetLatestTimings(1, timing) > 0;
                to.frame.Add(Time.unscaledDeltaTime * 1000f);
                to.logic.Add(timed ? (float)timing[0].cpuMainThreadFrameTime : 0f);
                to.draw.Add(timed ? (float)timing[0].cpuRenderThreadFrameTime : 0f);
                to.gpu.Add(timed ? (float)timing[0].gpuFrameTime : 0f);
                to.Count("desenhos", draws.Valid ? draws.LastValue : 0);
                to.Count("triangulos", triangles.Valid ? triangles.LastValue : 0);
                to.Count("gente", People());
                to.Count("figurantes", Extras());
                to.Count("carros", Cars());
                to.Count("celulas", streamer != null ? streamer.LoadedCount : 0);
            }

            /// <summary>Segundos de processador gastos até agora em todas as linhas de execução; −1 se o aparelho não diz.</summary>
            public static double CpuSeconds()
            {
                try
                {
                    using var me = System.Diagnostics.Process.GetCurrentProcess();
                    return me.TotalProcessorTime.TotalSeconds;
                }
                catch (Exception)
                {
                    return -1.0;
                }
            }

            public void Dispose()
            {
                draws.Dispose();
                triangles.Dispose();
                memory.Dispose();
                video.Dispose();
            }
        }

        // --- o relatório: os nomes são os do arquivo, iguais nas três engines ---

        [Serializable] public sealed class Spread { public float media, p95, pior; }
        [Serializable] public sealed class Amount { public int media, maior; }

        [Serializable]
        public sealed class Scene
        {
            public string id, nome;
            public float montar_ms;
            public int memoria_mb, video_mb;
            public float nucleos;
            public int quadros;
            public float segundos, fps, fps_piores_1;
            public Spread quadro_ms, jogo_ms, desenho_ms, placa_ms;
            public float acima_de_34_ms, acima_de_50_ms;
            public Amount desenhos, objetos, triangulos, gente, figurantes, carros, celulas;
        }

        [Serializable]
        public sealed class Device
        {
            public string sistema, plataforma, modelo, processador, placa, api;
            public int nucleos, memoria_mb;
            public bool por_software;

            /// <summary>Nada aqui diz quem joga: nem nome, nem pasta, nem número de série.</summary>
            public static Device Read() => new Device
            {
                sistema = SystemInfo.operatingSystem, plataforma = Application.platform == RuntimePlatform.Android ? "Android" : Application.platform.ToString(),
                modelo = Application.isMobilePlatform ? SystemInfo.deviceModel : "", processador = SystemInfo.processorType, nucleos = SystemInfo.processorCount,
                memoria_mb = SystemInfo.systemMemorySize, placa = SystemInfo.graphicsDeviceName, api = SystemInfo.graphicsDeviceVersion,
                por_software = IsSoftware(SystemInfo.graphicsDeviceName),
            };

            public static bool IsSoftware(string adapter)
            {
                string name = adapter.ToLowerInvariant();
                return name == "" || name.Contains("llvmpipe") || name.Contains("swiftshader") || name.Contains("basic render") || name.Contains("null device");
            }
        }

        [Serializable]
        public sealed class Setup
        {
            public string perfil, renderizador;
            public int[] tela;
            public float escala;
            public int hz;
            public bool sem_vsync, versao_exportada;

            public static Setup Read(string[] profiles)
            {
                int level = QualitySettings.GetQualityLevel();
                var urp = GraphicsSettings.currentRenderPipeline as UniversalRenderPipelineAsset;
                return new Setup
                {
                    perfil = level < profiles.Length ? profiles[level] : QualitySettings.names[level].ToLowerInvariant(),
                    renderizador = "URP, " + SystemInfo.graphicsDeviceType, tela = new[] { Screen.width, Screen.height },
                    escala = urp != null ? Round(urp.renderScale, 2) : 1f, hz = Mathf.RoundToInt(Refresh()),
                    sem_vsync = QualitySettings.vSyncCount == 0 && !Application.isMobilePlatform, versao_exportada = !Application.isEditor && !Debug.isDebugBuild,
                };
            }
        }

        [Serializable]
        public sealed class Report
        {
            public int formato;
            public string quando, jogo, engine;
            public Device aparelho;
            public Setup ajuste;
            public float abrir_s;
            public Scene[] cenas;
            public Scene total;
        }

        /// <summary>Médias, o que passa em 95% dos quadros, o pior e quanto havia em cena: a mesma conta da base.</summary>
        public static Scene Digest(Samples s, Scene to)
        {
            int n = to.quadros = s.frame.Count;
            if (n == 0)
                return to;
            var frames = s.frame.OrderBy(ms => ms).ToArray();
            float total = frames.Sum();
            int worst = Math.Max(1, n / 100);
            to.segundos = Round(total / 1000f, 2);
            to.fps = Round(1000f * n / total, 1);
            to.fps_piores_1 = Round(1000f * worst / frames.Skip(n - worst).Sum(), 1);
            to.quadro_ms = Of(s.frame);
            to.jogo_ms = Of(s.logic);
            to.desenho_ms = Of(s.draw);
            to.placa_ms = Of(s.gpu);
            to.acima_de_34_ms = Round(frames.Count(ms => ms > 34f) / (float)n, 3);
            to.acima_de_50_ms = Round(frames.Count(ms => ms > 50f) / (float)n, 3);
            Amount Mean(string what) =>
                s.counts.TryGetValue(what, out var c) ? new Amount { media = (int)Math.Round(c.sum / n), maior = (int)Math.Round(c.most) } : new Amount();
            to.desenhos = Mean("desenhos");
            to.objetos = Mean("objetos");
            to.triangulos = Mean("triangulos");
            to.gente = Mean("gente");
            to.figurantes = Mean("figurantes");
            to.carros = Mean("carros");
            to.celulas = Mean("celulas");
            return to;
        }

        static Spread Of(List<float> values)
        {
            var sorted = values.OrderBy(v => v).ToArray();
            return new Spread
            {
                media = Round(sorted.Average(), 2),
                p95 = Round(sorted[Math.Min(sorted.Length - 1, (int)(sorted.Length * 0.95f))], 2),
                pior = Round(sorted[sorted.Length - 1], 2),
            };
        }
    }
}
