// Imitação da Unity para o ensaio (ver Matematica.cs): a interface (uGUI), o dedo na tela e os aparelhos do Input System que os
// botões de tela criam. As regras são as dos fontes públicos dos dois pacotes: quem está por cima recebe o toque, quem recebeu
// é avisado quando o dedo sai, e botão de tela sem o aparelho registrado não faz nada.
using System;
using System.Collections.Generic;
using System.Linq;
using Newtonsoft.Json.Linq;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace UnityEngine
{
    public enum RenderMode { ScreenSpaceOverlay, ScreenSpaceCamera, WorldSpace }

    public interface ICanvasRaycastFilter { bool IsRaycastLocationValid(Vector2 sp, Camera eventCamera); }

    public sealed class Sprite : Object { internal Texture2D imagem; }
    public sealed class CanvasRenderer : Component { }

    public sealed class CanvasGroup : Behaviour, ICanvasRaycastFilter
    {
        public float alpha { get; set; } = 1f;
        public bool blocksRaycasts { get; set; } = true;
        public bool IsRaycastLocationValid(Vector2 sp, Camera eventCamera) => blocksRaycasts;
    }

    [RequireComponent(typeof(RectTransform))]
    public sealed class Canvas : Behaviour
    {
        public RenderMode renderMode { get; set; } = RenderMode.WorldSpace;
        public float scaleFactor => GetComponent<CanvasScaler>()?.Escala ?? 1f;
    }

    /// <summary>
    /// As âncoras são frações do retângulo do pai, e o resto é distância até elas. A folha da interface (Canvas) é do tamanho da
    /// tela, dividido pela escala dela, com o meio no meio da tela.
    /// </summary>
    public sealed class RectTransform : Transform
    {
        public Vector2 anchorMin { get; set; } = Vector2.one * 0.5f;
        public Vector2 anchorMax { get; set; } = Vector2.one * 0.5f;
        public Vector2 pivot { get; set; } = Vector2.one * 0.5f;
        public Vector2 anchoredPosition { get; set; }
        public Vector2 sizeDelta { get; set; } = Vector2.one * 100f;

        Canvas Folha => GetComponent<Canvas>() is { renderMode: RenderMode.ScreenSpaceOverlay } folha ? folha : null;
        Rect Pai => parent is RectTransform p ? p.rect : default;
        Vector2 Ancora => Pai.position + Vector2.Scale(Pai.size, anchorMin + Vector2.Scale(anchorMax - anchorMin, pivot));

        public Rect rect
        {
            get
            {
                var folha = Folha;
                var tamanho = folha != null ? new Vector2(Screen.width, Screen.height) / folha.scaleFactor : sizeDelta + Vector2.Scale(Pai.size, anchorMax - anchorMin);
                return new Rect(Vector2.Scale(tamanho, pivot) * -1f, tamanho);
            }
        }

        internal override Vector3 Escala => Folha is { } folha ? Vector3.one * folha.scaleFactor : base.Escala;

        internal override Vector3 Onde
        {
            get
            {
                Vector3 onde = Folha != null ? new Vector2(Screen.width, Screen.height) * 0.5f : Ancora + anchoredPosition;
                return new Vector3(onde.x, onde.y, base.Onde.z);
            }
            set { base.Onde = value; anchoredPosition = (Vector2)value - Ancora; }
        }

        public Vector2 offsetMin
        {
            get => anchoredPosition - Vector2.Scale(sizeDelta, pivot);
            set { var mais = value - offsetMin; sizeDelta -= mais; anchoredPosition += Vector2.Scale(mais, Vector2.one - pivot); }
        }

        public Vector2 offsetMax
        {
            get => anchoredPosition + Vector2.Scale(sizeDelta, Vector2.one - pivot);
            set { var mais = value - offsetMax; sizeDelta += mais; anchoredPosition += Vector2.Scale(mais, pivot); }
        }

        internal override void Copiar(Transform de)
        {
            base.Copiar(de);
            if (de is RectTransform r)
                (anchorMin, anchorMax, pivot, anchoredPosition, sizeDelta) = (r.anchorMin, r.anchorMax, r.pivot, r.anchoredPosition, r.sizeDelta);
            else
                anchoredPosition = de.Onde;                  // o Transform que virou RectTransform fica onde estava
        }
    }

    public static class RectTransformUtility
    {
        public static bool ScreenPointToLocalPointInRectangle(RectTransform onde, Vector2 ponto, Camera camera, out Vector2 dentro)
        {
            dentro = onde.worldToLocalMatrix.MultiplyPoint3x4(ponto);        // na folha por cima da tela, o ponto da tela é o do mundo
            return true;
        }
    }
}

namespace UnityEngine.UI
{
    [RequireComponent(typeof(RectTransform)), RequireComponent(typeof(CanvasRenderer))]
    public abstract class Graphic : MonoBehaviour
    {
        public Color color { get; set; } = Color.white;
        public bool raycastTarget { get; set; } = true;
        public RectTransform rectTransform => (RectTransform)transform;
    }

    public sealed class Image : Graphic, ICanvasRaycastFilter
    {
        public Sprite sprite { get; set; }
        public bool IsRaycastLocationValid(Vector2 sp, Camera eventCamera) => true;
    }

    public sealed class RaycastReceiver : Graphic { }

    [RequireComponent(typeof(Canvas))] public sealed class GraphicRaycaster : MonoBehaviour { }

    [RequireComponent(typeof(Canvas))]
    public sealed class CanvasScaler : MonoBehaviour
    {
        public enum ScaleMode { ConstantPixelSize, ScaleWithScreenSize, ConstantPhysicalSize }
        public enum ScreenMatchMode { MatchWidthOrHeight, Expand, Shrink }
        public ScaleMode uiScaleMode { get; set; }
        public ScreenMatchMode screenMatchMode { get; set; }
        public Vector2 referenceResolution { get; set; } = new Vector2(800f, 600f);

        internal float Escala
        {
            get
            {
                float x = Screen.width / referenceResolution.x, y = Screen.height / referenceResolution.y;
                return uiScaleMode != ScaleMode.ScaleWithScreenSize ? 1f : screenMatchMode == ScreenMatchMode.Expand ? Math.Min(x, y) : screenMatchMode == ScreenMatchMode.Shrink ? Math.Max(x, y) : x;
            }
        }
    }

    [ExecuteAlways, RequireComponent(typeof(RectTransform))]
    public sealed class SafeArea : MonoBehaviour
    {
        [Flags] public enum SafeAreaMode { Top = 1, Right = 2, Bottom = 4, Left = 8 }
        [Flags] public enum AlignmentMode { CenterHorizontally = 1, CenterVertically = 2 }
        SafeAreaMode bordas;
        AlignmentMode meio;
        public ScreenOrientation ReferenceOrientation { get; set; } = ScreenOrientation.Portrait;
        public SafeAreaMode Edges { get => bordas; set => bordas = value; }
        public AlignmentMode Alignment { get => meio; set => meio = value; }

        void OnEnable() => Update();

        void Update()
        {
            if (ReferenceOrientation != Screen.orientation && ((int)bordas % 15 != 0 || (int)meio % 3 != 0))
                throw new NotSupportedException("o ensaio só sabe girar a área segura com todas as bordas, ou nenhuma, e os dois centros");
            Rect livre = Screen.safeArea;
            float l = Screen.width, a = Screen.height;
            float esquerda = bordas.HasFlag(SafeAreaMode.Left) ? livre.x : 0f, direita = bordas.HasFlag(SafeAreaMode.Right) ? l - livre.xMax : 0f;
            float baixo = bordas.HasFlag(SafeAreaMode.Bottom) ? livre.y : 0f, cima = bordas.HasFlag(SafeAreaMode.Top) ? a - livre.yMax : 0f;
            if (meio.HasFlag(AlignmentMode.CenterHorizontally))
                esquerda = direita = Math.Max(esquerda, direita);
            if (meio.HasFlag(AlignmentMode.CenterVertically))
                baixo = cima = Math.Max(baixo, cima);
            var caixa = (RectTransform)transform;
            (caixa.anchorMin, caixa.anchorMax) = (new Vector2(esquerda / l, baixo / a), new Vector2(1f - direita / l, 1f - cima / a));
            caixa.offsetMin = caixa.offsetMax = Vector2.zero;
        }
    }
}

namespace UnityEngine.EventSystems
{
    public sealed class EventSystem : MonoBehaviour { }

    public sealed class PointerEventData
    {
        public int pointerId { get; internal set; }
        public Vector2 position { get; internal set; }
        public Vector2 delta { get; internal set; }
        public bool useDragThreshold { get; set; }
        public Camera pressEventCamera => null;              // na folha por cima da tela não há câmera
        internal Vector2 comeco;
        internal GameObject apertou, arrasta;
        internal bool arrastando;
    }

    public interface IPointerDownHandler { void OnPointerDown(PointerEventData eventData); }
    public interface IPointerUpHandler { void OnPointerUp(PointerEventData eventData); }
    public interface IInitializePotentialDragHandler { void OnInitializePotentialDrag(PointerEventData eventData); }
    public interface IDragHandler { void OnDrag(PointerEventData eventData); }

    /// <summary>O dedo na tela, levado à interface como o InputSystemUIInputModule leva.</summary>
    static class Dedo
    {
        const float FOLGA = 10f;                             // pontos que o dedo anda antes de contar como arrastar, se ninguém pede menos
        static readonly Dictionary<int, PointerEventData> dedos = new Dictionary<int, PointerEventData>();

        public static void Encostar(int id, Vector2 onde)
        {
            var d = dedos[id] = new PointerEventData { pointerId = id, position = onde, comeco = onde, useDragThreshold = true };
            var alvo = EmCima(onde);
            d.apertou = Quem<IPointerDownHandler>(alvo);
            Avisar<IPointerDownHandler>(d.apertou, h => h.OnPointerDown(d));
            d.arrasta = Quem<IDragHandler>(alvo);
            Avisar<IInitializePotentialDragHandler>(d.arrasta, h => h.OnInitializePotentialDrag(d));
        }

        public static void Mover(int id, Vector2 onde)
        {
            var d = dedos[id];
            (d.delta, d.position) = (onde - d.position, onde);
            if (d.arrasta == null || d.delta.magnitude == 0f)
                return;
            d.arrastando |= !d.useDragThreshold || (onde - d.comeco).magnitude >= FOLGA;
            if (!d.arrastando)
                return;
            if (d.apertou != d.arrasta)                      // apertou uma coisa e arrasta outra: a primeira é solta
            {
                Avisar<IPointerUpHandler>(d.apertou, h => h.OnPointerUp(d));
                d.apertou = null;
            }
            Avisar<IDragHandler>(d.arrasta, h => h.OnDrag(d));
        }

        public static void Soltar(int id)
        {
            var d = dedos[id];
            dedos.Remove(id);
            Avisar<IPointerUpHandler>(d.apertou, h => h.OnPointerUp(d));
        }

        /// <summary>O que o toque acerta: do que se desenha por último para o que se desenha primeiro.</summary>
        internal static GameObject EmCima(Vector2 onde)
        {
            if (!Object.FindObjectsByType<InputSystem.UI.InputSystemUIInputModule>().Any(m => m.enabled && m.GetComponent<EventSystem>()?.enabled == true))
                return null;
            return Object.FindObjectsByType<GraphicRaycaster>().SelectMany(r => r.GetComponentsInChildren<Graphic>(false)).LastOrDefault(g => Acerta(g, onde))?.gameObject;
        }

        static bool Acerta(Graphic g, Vector2 onde)
        {
            if (!g.enabled || !g.raycastTarget || !g.rectTransform.rect.Contains(g.transform.worldToLocalMatrix.MultiplyPoint3x4(onde)))
                return false;
            for (var t = g.transform; t != null; t = t.parent)
                if (t.gameObject.GetComponents<ICanvasRaycastFilter>().Any(f => ((Behaviour)f).enabled && (t == g.transform || !(f is Graphic { raycastTarget: false })) && !f.IsRaycastLocationValid(onde, null)))
                    return false;
            return true;
        }

        /// <summary>O primeiro que sabe responder, do que foi tocado para cima.</summary>
        static GameObject Quem<T>(GameObject alvo) where T : class
        {
            for (var t = alvo == null ? null : alvo.transform; t != null; t = t.parent)
                if (Ouvem<T>(t.gameObject).Any())
                    return t.gameObject;
            return null;
        }

        static IEnumerable<T> Ouvem<T>(GameObject g) where T : class => g.GetComponents<T>().Where(h => !(h is Behaviour b) || b.enabled).ToArray();

        static void Avisar<T>(GameObject quem, Action<T> oque) where T : class
        {
            if (quem != null && quem.activeInHierarchy)
                foreach (var h in Ouvem<T>(quem))
                    oque(h);
        }
    }
}

namespace UnityEngine.InputSystem
{
    /// <summary>Um aparelho que nasceu de um desenho em JSON, com o valor de cada controle.</summary>
    sealed class Virtual : InputDevice { public string desenho; public readonly Dictionary<string, object> valores = new Dictionary<string, object>(); }

    public static class InputSystem
    {
        internal static readonly Dictionary<string, Dictionary<string, string>> desenhos = new Dictionary<string, Dictionary<string, string>>();        // aparelho → controle → tipo
        internal static readonly List<Virtual> ligados = new List<Virtual>();

        public static void RegisterLayout(string json, string name = null, object matches = null)
        {
            var d = JObject.Parse(json);
            var controles = d["controls"].ToDictionary(c => (string)c["name"], c => (string)c["layout"]);      // nome repetido para aqui
            foreach (var c in controles)
                if (c.Value != "Button" && c.Value != "Stick")
                    throw new UnityException($"o ensaio não conhece o controle {c.Key}, do tipo {c.Value}");
            string nome = name ?? (string)d["name"];
            desenhos[nome] = controles;
            foreach (var velho in ligados.Where(v => v.desenho == nome).ToArray())
                Ligar(nome, ligados.IndexOf(velho));         // quem estava ligado ao velho fica falando com ninguém
        }

        public static object LoadLayout(string name) => desenhos.TryGetValue(name, out var d) ? d : null;

        internal static Virtual Ligar(string nome, int lugar = -1)
        {
            var novo = new Virtual { desenho = nome };
            foreach (var c in desenhos[nome])
                novo.valores[c.Key] = c.Value == "Stick" ? Vector2.zero : (object)0f;
            if (lugar < 0)
                ligados.Add(novo);
            else
                ligados[lugar] = novo;
            return novo;
        }

        /// <summary>O que o jogo leria em `&lt;aparelho&gt;/controle`; sem o aparelho ligado, nada.</summary>
        internal static T Valor<T>(string aparelho, string controle) =>
            ligados.FirstOrDefault(v => v.desenho == aparelho) is { } v && v.valores.TryGetValue(controle, out object valor) ? (T)valor : default;
    }

    public sealed class Touchscreen : InputDevice { public static Touchscreen current { get; internal set; } }

    public sealed class InputAction { public string name { get; internal set; } }
    public sealed class InputActionMap { public string name { get; internal set; } public IReadOnlyList<InputAction> actions { get; internal set; } }
    public sealed class InputActionAsset : ScriptableObject { public IReadOnlyList<InputActionMap> actionMaps { get; internal set; } = Array.Empty<InputActionMap>(); }
}

namespace UnityEngine.InputSystem.UI
{
    public sealed class InputSystemUIInputModule : MonoBehaviour { }
}

namespace UnityEngine.InputSystem.OnScreen
{
    public abstract class OnScreenControl : MonoBehaviour
    {
        static readonly Dictionary<Virtual, HashSet<OnScreenControl>> quem = new Dictionary<Virtual, HashSet<OnScreenControl>>();
        Virtual aparelho;
        string controle;

        protected abstract string controlPathInternal { get; set; }

        protected virtual void OnEnable()
        {
            string[] partes = controlPathInternal.Split('/');
            string nome = partes[0].Trim('<', '>');
            if (!InputSystem.desenhos.TryGetValue(nome, out var controles))
            {
                Debug.LogError($"Could not create device with layout '{nome}' used in '{GetType().Name}' component");
                return;
            }
            if (partes.Length != 2 || !controles.ContainsKey(partes[1]))
            {
                Debug.LogError($"Cannot find control with path '{controlPathInternal}' on device of type '{nome}'");
                return;
            }
            aparelho = InputSystem.ligados.FirstOrDefault(v => v.desenho == nome) ?? InputSystem.Ligar(nome);
            controle = partes[1];
            if (!quem.TryGetValue(aparelho, out var outros))
                quem[aparelho] = outros = new HashSet<OnScreenControl>();
            outros.Add(this);
        }

        protected virtual void OnDisable()
        {
            if (aparelho == null)
                return;
            SentDefaultValueToControl();
            quem[aparelho].Remove(this);
            if (quem[aparelho].Count == 0)
                InputSystem.ligados.Remove(aparelho);        // o último leva o aparelho embora
            aparelho = null;
        }

        protected void SendValueToControl<TValue>(TValue valor) where TValue : struct
        {
            if (aparelho == null)
                return;
            if (aparelho.valores[controle].GetType() != typeof(TValue))
                throw new ArgumentException($"The control path {controlPathInternal} yields a control which is not an InputControl with value type {typeof(TValue).Name}");
            aparelho.valores[controle] = valor;
        }

        protected void SentDefaultValueToControl()
        {
            if (aparelho != null)
                aparelho.valores[controle] = Activator.CreateInstance(aparelho.valores[controle].GetType());
        }
    }
}
